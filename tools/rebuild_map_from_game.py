#!/usr/bin/env python3
"""Rebuild gui/assets/map/map.webp with the Sea of Sorrow (悲恸之海) DLC island maps separated.

Root cause of the overlap
-------------------------
In Silksong's map scene, the DLC island maps live under ``GameMapIsolatedSceneGroup`` nodes
(``Game_Map_Hornet/<Area>/<Group>``).  All of those groups were authored in the same scene
coordinates — at runtime the game only ever shows the island you are currently on
(``GameMap.EnableUnlockedAreas`` / ``TryOpenQuickMap``).  The upstream SilksongCompletionMap
``mapimg.py`` composites every ``GameMapScene`` sprite at its raw world transform, so all ten
island maps (加莫加, 劫掠者堡垒, 溺亡海渊, 无畏号 and the six small islands of 地下海) get stacked
on top of each other into one unreadable clump.

What this script does
---------------------
* Reads the installed game's ``maps_assets_all.bundle`` (+ the map sprite atlas) with UnityPy.
* Draws every ``GameMapScene`` the way the in-game map draws it once mapped: rooms whose
  ``initialState`` is ``Rough`` use their ``fullSprite`` (not the rough sketch).
* Keeps the base Pharloom map (all rooms outside an isolated group, including 纺络湾) at its
  original position, and lays the ten isolated island groups out as separate, non-overlapping
  panels in a "悲恸之海" section to the right of the main map (similar to Gamersky's online map).
* Writes ``tools/dlc_map_layout.json`` with the per-group coordinate shifts, new panel labels,
  room -> group mapping and the few sea-only marker positions, so
  ``tools/import_silksong_maps.py`` moves item markers, labels and room outlines accordingly.

Requires a Linux install of Hollow Knight: Silksong with the Sea of Sorrow DLC and the Python
packages ``UnityPy``, ``TypeTreeGeneratorAPI`` and ``Pillow`` (dev-only dependency, like the
upstream data tools).

Usage:
    python3 tools/rebuild_map_from_game.py [--game-dir DIR] [--out-map PATH] [--layout PATH]
"""
from __future__ import annotations

import argparse
import collections
import glob
import json
import os
import sys
from pathlib import Path

import UnityPy
import warnings

warnings.filterwarnings("ignore")

from PIL import Image, ImageChops

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_GAME_DIR = os.environ.get(
    "GAME_DIR",
    os.path.expanduser("~/.local/share/Steam/steamapps/common/Hollow Knight Silksong"),
)
DEFAULT_OUT_MAP = ROOT / "gui" / "assets" / "map" / "map.webp"
DEFAULT_LAYOUT = ROOT / "tools" / "dlc_map_layout.json"

UNITY_VERSION = "6000.0.50f1"
S = 64  # pixels per map unit (same as upstream SilksongCompletionMap)

# ---------------------------------------------------------------------------- panel layout
# Output canvas: the base map keeps its 4380x3015 px area at the left; the DLC panels live in
# the empty strip on the right.  Canvas width is extended to 88 map units (5632 px).
NEW_BOUNDS_WIDTH = 88.0

COL_X = (3520, 4815)       # left x (px) of the two panel columns
COL_GAP = 128              # horizontal gap between the columns (px)
TOP_Y = 340                # y (px) of the top edge of the first row of panels
GAP_Y = 180                # vertical gap between consecutive panels (px)
TITLE_OFFSET_PX = 66       # panel title centre is this many px above the panel top edge
HEADER_PX = (4508, 100)    # centre of the "悲恸之海" section title
SEA_LABEL_PX = (4508, 2800)
SEA_ITEM_Y = 2930

# (isolated group id = last path component, column, Chinese label, game localisation key)
PANELS = [
    ("Bay_Fort", 0, "劫掠者堡垒", "BAY_LOCATION_FORT"),
    ("Kelp_Forest", 0, "溺亡海渊", "BAY_DEEPCAVE"),
    ("Bay_Mansion", 0, "盐沫庄园", "BAY_LOCATION_MANSION"),
    ("Bay_Island_Test", 0, "尖滩礁", "BAY_LOCATION_REEF"),
    ("Bay_Island", 1, "加莫加", "BAY_LOCATION_BLUEISLAND"),
    ("Bay_Island_Clam", 1, "蛤咬湾", "BAY_LOCATION_CLAM"),
    ("Bay_Island_Tavern", 1, "咸壳酒馆", "BAY_LOCATION_TAVERN"),
    ("Bay_Island_Twins", 1, "双子岛", "BAY_LOCATION_TWINS"),
    ("Galleon", 1, "无畏号", "AREA_PIRATE_FLAGSHIP"),
    ("Bay_Island_Pillars", 1, "大石柱群", "BAY_LOCATION_PILLARS"),
]

# Labels from upstream that were placed at the DLC group origins (not at the map art) and are
# replaced by the panel titles above.  纺络湾 stays on the base map.
REMOVE_LABEL_TEXTS = ["加莫加", "劫掠者堡垒", "无畏号", "溺亡海渊"]

SECTION_LABEL = "悲恸之海"
SEA_LABEL = "悲恸之海 · 海面"

# Markers that belong to the open sea / raft rather than to one island panel: placed in a row
# under the DLC panels.
SEA_ITEM_IDS = [
    "bay_raft:RestBench_Boat",
    "bay_raft:fish:0",
    "bay_open_sea:fish:0",
    "bay_treasure_island:fish:0",
]

# Estimated room outlines that upstream drew as a box across the whole island cluster.
DROP_ROOMS = ["Bay_Raft"]


# --------------------------------------------------------------------------------- helpers
def render_layer(parts, ox, oy, w, h):
    """Composite map parts into a transparent RGBA layer for map rect (ox, oy, w, h)."""
    canvas = Image.new("RGBA", (round(w * S), round(h * S)))
    top = oy + h
    for x, y, pw, ph, sp, c, fx, fy, _grp in parts:
        crop = sp.image.convert("RGBA")
        r, off = sp.m_Rect, sp.m_RD.textureRectOffset
        # Unity trims transparent borders when packing sprites: put the trimmed pixels back.
        im = Image.new("RGBA", (round(r.width), round(r.height)))
        im.paste(crop, (round(off.x), round(r.height - off.y - crop.height)))
        im = im.resize((max(1, round(pw * S)), max(1, round(ph * S))), Image.LANCZOS)
        if fx:
            im = im.transpose(Image.FLIP_LEFT_RIGHT)
        if fy:
            im = im.transpose(Image.FLIP_TOP_BOTTOM)
        tint = Image.new("RGBA", im.size, tuple(round(v * 255) for v in (c.r, c.g, c.b, c.a)))
        canvas.alpha_composite(ImageChops.multiply(im, tint), (round((x - ox) * S), round((top - y - ph) * S)))
    return canvas


def bundle_root(data_dir: Path) -> Path:
    aa = data_dir / "StreamingAssets" / "aa"
    for name in ("StandaloneLinux64", "StandaloneWindows64"):
        if (aa / name).is_dir():
            return aa / name
    raise SystemExit(f"Could not find an Addressables build under {aa}")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--game-dir", default=DEFAULT_GAME_DIR)
    ap.add_argument("--out-map", type=Path, default=DEFAULT_OUT_MAP)
    ap.add_argument("--layout", type=Path, default=DEFAULT_LAYOUT)
    args = ap.parse_args()

    game_dir = Path(args.game_dir)
    data_dir = next((p for p in game_dir.iterdir() if p.is_dir() and p.name.endswith("_Data")), None)
    if data_dir is None:
        raise SystemExit(f"No *_Data directory in {game_dir}")
    aa = bundle_root(data_dir)
    if not (aa / "maps_assets_all.bundle").exists():
        raise SystemExit(f"maps_assets_all.bundle not found in {aa}")

    monoscripts = glob.glob(str(aa / "*_monoscripts.bundle"))
    atlases_dir = aa / "atlases_assets_assets" / "sprites" / "_atlases"
    map_atlases = [
        str(atlases_dir / "hornet_map.spriteatlas.bundle"),
        str(atlases_dir / "hornet_map_patch.spriteatlas.bundle"),
    ]
    if not monoscripts:
        raise SystemExit("monoscripts bundle not found")
    for p in map_atlases:
        if not Path(p).exists():
            raise SystemExit(f"Sprite atlas missing: {p}")

    UnityPy.config.FALLBACK_UNITY_VERSION = UNITY_VERSION
    from UnityPy.helpers.TypeTreeGenerator import TypeTreeGenerator

    gen = TypeTreeGenerator(UNITY_VERSION)
    gen.load_local_dll_folder(str(data_dir / "Managed"))
    env = UnityPy.load(monoscripts[0], str(aa / "maps_assets_all.bundle"), *map_atlases)
    env.typetree_generator = gen

    tr, gos, srs, comps = {}, {}, {}, {}
    for o in env.objects:
        t = o.type.name
        if t in ("Transform", "RectTransform"):
            tr[o.path_id] = o.read(check_read=False)
        elif t == "GameObject":
            gos[o.path_id] = o.read(check_read=False)
        elif t == "SpriteRenderer":
            d = o.read(check_read=False)
            srs[d.m_GameObject.path_id] = d
        elif t == "MonoBehaviour":
            try:
                d = o.read()
                cn = d.m_Script.read().m_ClassName
                comps.setdefault(d.m_GameObject.path_id, []).append((cn, d))
            except Exception:
                pass

    g2t = {t.m_GameObject.path_id: p for p, t in tr.items()}

    def chain_t(trid):
        out = []
        while trid in tr:
            out.append(trid)
            father = tr[trid].m_Father.path_id
            if father == 0:
                break
            trid = father
        return out[::-1]

    def chain(go):
        return chain_t(g2t[go])

    def names(go):
        return [gos[tr[t].m_GameObject.path_id].m_Name for t in chain(go)]

    def world_t(trid):
        x = y = 0.0
        sx = sy = 1.0
        for t in chain_t(trid):
            tt = tr[t]
            x += tt.m_LocalPosition.x * sx
            y += tt.m_LocalPosition.y * sy
            sx *= tt.m_LocalScale.x
            sy *= tt.m_LocalScale.y
        return x, y, sx, sy

    # Isolated island scene groups: transform path id -> (group id, full path)
    iso_t = {}
    iso_paths = {}
    for go, lst in comps.items():
        if any(cn == "GameMapIsolatedSceneGroup" for cn, _ in lst):
            tp = g2t[go]
            path = "/".join(names(go))
            iso_t[tp] = path.split("/")[-1]
            iso_paths[path.split("/")[-1]] = path

    def iso_ancestor(go):
        for tid in reversed(chain(go)):
            if tid in iso_t:
                return iso_t[tid]
        return None

    parts = []
    room_groups = {}
    skipped = []
    for go, lst in comps.items():
        for cn, d in lst:
            if cn != "GameMapScene":
                continue
            ns = names(go)
            if not ns or ns[0] != "Game_Map_Hornet":
                continue
            group = iso_ancestor(go)
            if group is not None:
                room_groups[ns[-1]] = group
            sr = srs.get(go)
            if not sr or not sr.m_Sprite.path_id:
                continue
            state = int(d.initialState)  # 0 Hidden, 1 Rough, 2 Full
            full_pid = d.fullSprite.path_id if d.fullSprite else 0
            try:
                if state == 1 and full_pid:
                    sp = d.fullSprite.read()  # mapped appearance of a Rough room
                else:
                    sp = sr.m_Sprite.read()
            except Exception as exc:
                skipped.append((ns[-1], str(exc)[:80]))
                continue
            x, y, sx, sy = world_t(g2t[go])
            w = sp.m_Rect.width / sp.m_PixelsToUnits * abs(sx)
            h = sp.m_Rect.height / sp.m_PixelsToUnits * abs(sy)
            if w < 0.05:
                continue
            parts.append((x - sp.m_Pivot.x * w, y - sp.m_Pivot.y * h, w, h, sp, sr.m_Color, sx < 0, sy < 0, group))

    if not parts:
        raise SystemExit("No map sprites were extracted")

    x0 = min(p[0] for p in parts)
    y0 = min(p[1] for p in parts)
    x1 = max(p[0] + p[2] for p in parts)
    y1 = max(p[1] + p[3] for p in parts)
    bx = round(x0, 3)
    by = round(y0, 3)
    bw_old = round(x1 - x0, 3)
    bh = round(y1 - y0, 3)
    ty = by + bh  # map-space y of the image's top edge
    print(f"original bounds: [{bx}, {by}, {bw_old}, {bh}]  parts={len(parts)}  skipped={len(skipped)}")

    base_parts = [p for p in parts if p[8] is None]
    group_parts = collections.defaultdict(list)
    for p in parts:
        if p[8] is not None:
            group_parts[p[8]].append(p)

    unknown = set(group_parts) - {pid for pid, *_ in PANELS}
    if unknown:
        raise SystemExit(f"Unmapped GameMapIsolatedSceneGroup(s): {sorted(unknown)}")
    missing = {pid for pid, *_ in PANELS} - set(group_parts)
    if missing:
        raise SystemExit(f"Missing expected island group(s): {sorted(missing)}")

    # Base Pharloom map layer: original canvas grid (4380 x 3015).
    base_img = render_layer(base_parts, bx, by, bw_old, bh)
    W_new = round(NEW_BOUNDS_WIDTH * S)
    H_new = base_img.height
    new_bw = round(W_new / S, 3)
    canvas = Image.new("RGBA", (W_new, H_new))
    canvas.alpha_composite(base_img, (0, 0))

    def to_map(px, py):
        return round(bx + px / S, 3), round(ty - py / S, 3)

    col_y = [TOP_Y, TOP_Y]
    col_w = [0, 0]
    panel_layers = {}
    for gid, _col, _label, _key in PANELS:
        plist = group_parts[gid]
        gx0 = min(p[0] for p in plist)
        gy0 = min(p[1] for p in plist)
        gx1 = max(p[0] + p[2] for p in plist)
        gy1 = max(p[1] + p[3] for p in plist)
        layer = render_layer(plist, gx0, gy0, gx1 - gx0, gy1 - gy0)
        panel_layers[gid] = (layer, gx0, gy0, gx1, gy1)

    groups_out = {}
    labels_out = []
    for gid, col, label, key in PANELS:
        layer, gx0, gy0, gx1, gy1 = panel_layers[gid]
        col_w[col] = max(col_w[col], layer.width)
        PX = COL_X[col]
        PY = col_y[col]
        canvas.alpha_composite(layer, (PX, PY))
        # Shift from old scene coordinates to the new panel position.
        dx = bx + PX / S - gx0
        dy = ty - gy1 - PY / S
        groups_out[gid] = {
            "path": iso_paths[gid],
            "label": label,
            "label_key": key,
            "shift": [round(dx, 4), round(dy, 4)],
            "panel_px": [PX, PY, layer.width, layer.height],
            "source_bbox": [round(gx0, 3), round(gy0, 3), round(gx1 - gx0, 3), round(gy1 - gy0, 3)],
        }
        tx, ty_label = to_map(PX + layer.width // 2, PY - TITLE_OFFSET_PX)
        labels_out.append({"text": label, "x": tx, "y": ty_label, "sub": False})
        col_y[col] = PY + layer.height + GAP_Y
        print(f"  {label:6s} ({gid:18s}) px=({PX},{PY}) size={layer.width}x{layer.height} shift=({dx:.3f}, {dy:.3f})")

    header = {"text": SECTION_LABEL, **dict(zip(("x", "y"), to_map(*HEADER_PX))), "sub": False}
    sea_label = {"text": SEA_LABEL, **dict(zip(("x", "y"), to_map(*SEA_LABEL_PX))), "sub": True}
    labels_out = [header] + labels_out + [sea_label]

    sea_px_x = [4508 + off for off in (-330, -110, 110, 330)]
    sea_positions = {}
    for item_id, px in zip(SEA_ITEM_IDS, sea_px_x):
        x, y = to_map(px, SEA_ITEM_Y)
        sea_positions[item_id] = [x, y]

    if max(col_y) > H_new:
        raise SystemExit(f"DLC panels overflow the canvas: {max(col_y)} > {H_new}")

    layout = {
        "version": 1,
        "generated_by": "tools/rebuild_map_from_game.py",
        "note": "Sea of Sorrow DLC island panels separated from raw scene coordinates",
        "bounds": [bx, by, new_bw, bh],
        "image_size": [W_new, H_new],
        "px_per_unit": S,
        "groups": groups_out,
        "room_groups": dict(sorted(room_groups.items())),
        "remove_label_texts": REMOVE_LABEL_TEXTS,
        "labels": labels_out,
        "sea_item_positions": sea_positions,
        "drop_rooms": DROP_ROOMS,
    }
    args.layout.parent.mkdir(parents=True, exist_ok=True)
    args.layout.write_text(json.dumps(layout, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    args.out_map.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(args.out_map, "WEBP", quality=90, method=6)
    size_kb = args.out_map.stat().st_size // 1024
    print(f"wrote {args.out_map} ({W_new}x{H_new}, {size_kb} KB)")
    print(f"wrote {args.layout} ({len(groups_out)} panels, {len(room_groups)} grouped rooms)")
    if skipped:
        print("skipped sprites (missing atlas):", skipped)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
