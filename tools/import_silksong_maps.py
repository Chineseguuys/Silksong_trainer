#!/usr/bin/env python3
"""Import silksong_maps static assets into the Flutter app.

Usage:
    python3 tools/import_silksong_maps.py /path/to/silksong_maps [dest]

Converts data/items.js (window.SILKSONG_DATA) into a plain JSON file under
gui/assets/map/, copies icons and (when the Sea of Sorrow layout from
tools/rebuild_map_from_game.py is present) moves the DLC island maps into
their own non-overlapping panels using tools/dlc_map_layout.json.

When tools/dlc_map_layout.json exists the script keeps the already rebuilt
map.webp (5632x3015, island panels separated) instead of copying the
upstream map.webp, which has all DLC island maps stacked in one spot.

When tools/bellway_stations.json exists the upstream 'bellway' markers
(which were placed on BellBench pay-to-unlock props) are replaced with the
12 real Bellway fast-travel stations.

When tools/tube_stations.json exists the 7 Ventrica / 圣脉枢管 fast-travel
stations extracted from the game's map sprite bundle are added as a 'tube'
category.

When tools/extra_map_items.json exists its items (three flea rescues missing
from the upstream data) are appended to the payload.
"""
from __future__ import annotations

import json
import re
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_DEST = ROOT / "gui" / "assets" / "map"
DEFAULT_LAYOUT = ROOT / "tools" / "dlc_map_layout.json"
DEFAULT_BELLWAY = ROOT / "tools" / "bellway_stations.json"
DEFAULT_TUBE = ROOT / "tools" / "tube_stations.json"
DEFAULT_EXTRA_ITEMS = ROOT / "tools" / "extra_map_items.json"

# Raw upstream area keys that belong to the Sea of Sorrow island maps.
DLC_ISLAND_AREAS = {"Undersea", "BlueIsland", "Bay_Fort", "Galleon", "Kelp_Forest"}


def rewrite_icon_paths(value):
    if isinstance(value, str):
        if value.startswith("assets/icons/"):
            return "assets/map/icons/" + value[len("assets/icons/"):]
        return value
    if isinstance(value, list):
        return [rewrite_icon_paths(v) for v in value]
    if isinstance(value, dict):
        return {k: rewrite_icon_paths(v) for k, v in value.items()}
    return value


def load_raw_items(src: Path) -> dict:
    """Load the upstream items.json (it carries pd/nk/English-name metadata).

    silksong_maps keeps it in scripts/.cache after build_data.py runs, and a
    fresh upstream checkout has it under web/data/items.json.
    """
    candidates = [
        src / "scripts" / ".cache" / "web__data__items.json",
        src / "web" / "data" / "items.json",
    ]
    for path in candidates:
        if path.exists():
            try:
                items = json.loads(path.read_text(encoding="utf-8"))
                return {str(it.get("id")): it for it in items}
            except Exception as exc:
                print(f"Warning: could not parse {path}: {exc}", file=sys.stderr)
    return {}


def apply_dlc_layout(payload: dict, raw_by_id: dict, layout: dict) -> int:
    """Move item markers, labels and estimated room boxes with the DLC island panels."""
    groups = layout["groups"]
    room_groups = layout["room_groups"]
    sea_positions = layout["sea_item_positions"]
    drop_rooms = set(layout.get("drop_rooms", []))
    shifted = 0
    unshifted = []

    for item in payload.get("items", []):
        item_id = str(item.get("id"))
        if item_id in sea_positions:
            item["x"], item["y"] = sea_positions[item_id]
            continue
        raw = raw_by_id.get(item_id)
        room = raw.get("room") if raw else None
        group = room_groups.get(room)
        if group:
            dx, dy = groups[group]["shift"]
            item["x"] = round(item["x"] + dx, 3)
            item["y"] = round(item["y"] + dy, 3)
            shifted += 1
        elif raw and raw.get("area") in DLC_ISLAND_AREAS:
            unshifted.append((item_id, room, raw.get("area")))

    if unshifted:
        print(
            f"Warning: {len(unshifted)} DLC item(s) not assigned to an island panel: "
            f"{unshifted[:5]}",
            file=sys.stderr,
        )

    # Replace misplaced DLC labels with one title per panel + section header.
    removed = set(layout.get("remove_label_texts", []))
    labels = [lab for lab in payload.get("labels", []) if lab.get("text") not in removed]
    labels.extend(layout.get("labels", []))
    payload["labels"] = labels

    # Move estimated room boxes that belong to an island panel; drop the shared raft box.
    rooms = []
    for room in payload.get("rooms", []):
        rid = room.get("id")
        if rid in drop_rooms:
            continue
        group = room_groups.get(rid)
        if group:
            dx, dy = groups[group]["shift"]
            b = room["b"]
            room["b"] = [round(b[0] + dx, 3), round(b[1] + dy, 3), b[2], b[3]]
        rooms.append(room)
    payload["rooms"] = rooms
    payload["bounds"] = layout["bounds"]
    # The game reports positions in raw Game_Map_Hornet coordinates; the map
    # page needs the same per-panel shifts that moved the DLC island markers.
    payload["dlcGroups"] = {
        gid: {"label": g.get("label", gid), "shift": g["shift"]}
        for gid, g in groups.items()
    }
    payload["roomGroups"] = room_groups
    return shifted


def apply_bellway_stations(payload: dict) -> int:
    """Replace upstream BellBench-based 'bellway' markers with real station positions."""
    if not DEFAULT_BELLWAY.exists():
        return 0
    data = json.loads(DEFAULT_BELLWAY.read_text(encoding="utf-8"))
    stations = data.get("stations", [])
    if not stations:
        return 0

    items = payload.get("items", [])
    old = [it for it in items if it.get("cat") == "bellway"]
    if not old:
        return 0

    name = next((it.get("name") for it in old if it.get("name")), None)
    cat_name = next((it.get("catName") for it in old if it.get("catName")), None) or name or "钟道"
    icon = next((it.get("icon") for it in old if it.get("icon")), None)
    if not name:
        name = cat_name
    if not icon:
        icon = next(
            (
                c.get("icon")
                for c in payload.get("categories", [])
                if c.get("id") == "bellway" and c.get("icon")
            ),
            "assets/map/icons/pin_bench_bell.png",
        )

    tip = data.get("station_tip")
    kept = [it for it in items if it.get("cat") != "bellway"]
    for st in stations:
        kept.append({
            "id": str(st["id"]),
            "cat": "bellway",
            "catName": cat_name,
            "name": name,
            "area": str(st["area"]),
            "x": st["x"],
            "y": st["y"],
            "icon": icon,
            "tips": [tip] if tip else [],
            "fish": [],
            "pd": None,
            "nk": None,
            "en": None,
            "key": None,
        })

    payload["items"] = kept
    for cat in payload.get("categories", []):
        if cat.get("id") == "bellway":
            cat["count"] = len(stations)
    print(
        f"Replaced {len(old)} BellBench 'bellway' markers with "
        f"{len(stations)} Bellway station markers"
    )
    return len(stations)


def apply_tube_stations(payload: dict) -> int:
    """Add the 7 Ventrica / 圣脉枢管 fast-travel station markers + category."""
    if not DEFAULT_TUBE.exists():
        return 0
    data = json.loads(DEFAULT_TUBE.read_text(encoding="utf-8"))
    stations = data.get("stations", [])
    cat_info = data.get("category")
    if not stations or not cat_info:
        return 0

    cat_id = str(cat_info["id"])
    icon = cat_info.get("icon")
    name = cat_info.get("name") or cat_id
    items = [it for it in payload.get("items", []) if it.get("cat") != cat_id]
    existing_ids = {str(it.get("id")) for it in items}
    cat_name = cat_info.get("catName") or name

    tip = data.get("station_tip")
    for st in stations:
        item_id = str(st["id"])
        if item_id in existing_ids:
            continue
        tips = [tip] if tip else []
        hint = st.get("hint")
        if hint:
            tips.append(hint)
        items.append({
            "id": item_id,
            "cat": cat_id,
            "catName": cat_name,
            "name": name,
            "area": str(st["area"]),
            "x": st["x"],
            "y": st["y"],
            "icon": icon,
            "tips": tips,
            "fish": [],
            "pd": None,
            "nk": None,
            "en": None,
            "key": None,
        })
        existing_ids.add(item_id)

    payload["items"] = items
    categories = [c for c in payload.get("categories", []) if c.get("id") != cat_id]
    new_cat = {
        "id": cat_id,
        "name": name,
        "group": cat_info.get("group", "extras"),
        "groupName": cat_info.get("groupName", "设施与杂项"),
        "defaultOn": bool(cat_info.get("defaultOn", False)),
        "icon": icon,
        "count": len(stations),
    }
    after_id = cat_info.get("after")
    insert_at = next(
        (i + 1 for i, c in enumerate(categories) if c.get("id") == after_id),
        len(categories),
    )
    categories.insert(insert_at, new_cat)
    payload["categories"] = categories
    print(f"Added {len(stations)} '{cat_id}' station markers: {name}")
    return len(stations)


def apply_extra_items(payload: dict) -> int:
    """Append map items that upstream data omits (e.g. three flea rescues)."""
    if not DEFAULT_EXTRA_ITEMS.exists():
        return 0
    data = json.loads(DEFAULT_EXTRA_ITEMS.read_text(encoding="utf-8"))
    items = payload.get("items", [])
    existing_ids = {str(it.get("id")) for it in items}
    added = 0
    counts = {}
    for raw_item in data.get("items", []):
        item_id = str(raw_item.get("id"))
        if item_id in existing_ids:
            continue
        entry = {k: v for k, v in raw_item.items() if k != "note"}
        # Ensure all fields expected by the Flutter MapItem model exist.
        entry.setdefault("tips", [])
        entry.setdefault("fish", [])
        entry.setdefault("pd", None)
        entry.setdefault("nk", None)
        entry.setdefault("en", None)
        entry.setdefault("key", None)
        entry.pop("note", None)
        items.append(entry)
        existing_ids.add(item_id)
        added += 1
        cat = entry.get("cat")
        if cat:
            counts[cat] = counts.get(cat, 0) + 1
    if added:
        payload["items"] = items
        for cat in payload.get("categories", []):
            cid = cat.get("id")
            if cid in counts:
                cat["count"] = int(cat.get("count") or 0) + counts[cid]
        print(f"Added {added} extra map item(s): {', '.join(sorted(counts))}")
    return added


def main() -> int:
    if len(sys.argv) < 2:
        print(__doc__)
        return 1

    src = Path(sys.argv[1]).resolve()
    dest = Path(sys.argv[2]).resolve() if len(sys.argv) >= 3 else DEFAULT_DEST
    items_js = src / "data" / "items.js"
    map_img = src / "assets" / "map.webp"
    icons_dir = src / "assets" / "icons"

    for p in (items_js, map_img, icons_dir):
        if not p.exists():
            print(f"Missing required path: {p}", file=sys.stderr)
            return 1

    text = items_js.read_text(encoding="utf-8")
    match = re.search(r"window\.SILKSONG_DATA\s*=\s*(\{.*\})\s*;?\s*$", text, re.S)
    if not match:
        print("Could not find window.SILKSONG_DATA in items.js", file=sys.stderr)
        return 1

    payload = json.loads(match.group(1))
    payload = rewrite_icon_paths(payload)

    raw_by_id = load_raw_items(src)
    if not raw_by_id:
        print(
            "Warning: upstream raw items.json not found; pd/nk/en mapping metadata "
            "will be empty and automatic collection sync will be unavailable.",
            file=sys.stderr,
        )

    with_pd = 0
    for item in payload.get("items", []):
        raw = raw_by_id.get(str(item.get("id")))
        item["pd"] = raw.get("pd") if raw else None
        item["nk"] = raw.get("nk") if raw else None
        item["en"] = raw.get("name") if raw else None
        item["key"] = raw.get("key") if raw else None
        if item.get("pd"):
            with_pd += 1

    layout = None
    if DEFAULT_LAYOUT.exists():
        layout = json.loads(DEFAULT_LAYOUT.read_text(encoding="utf-8"))
        shifted = apply_dlc_layout(payload, raw_by_id, layout)
        print(
            f"Applied DLC island layout: {len(layout['groups'])} panels, "
            f"{shifted} item markers moved"
        )
    else:
        print(
            "Note: tools/dlc_map_layout.json not found; DLC island maps stay overlapped. "
            "Run tools/rebuild_map_from_game.py once to separate them.",
            file=sys.stderr,
        )

    bellway_count = apply_bellway_stations(payload)
    tube_count = apply_tube_stations(payload)
    extra_count = apply_extra_items(payload)

    payload["_meta"] = {
        "source": "mrtinotano/SilksongCompletionMap (MIT)",
        "importedFrom": "silksong_maps",
        "note": "Map art, icons and game names belong to Team Cherry.",
        "mappingMetadata": bool(raw_by_id),
        "dlcIslandPanels": bool(layout),
        "bellwayStations": bool(bellway_count),
        "tubeStations": bool(tube_count),
        "extraItems": bool(extra_count),
    }

    dest.mkdir(parents=True, exist_ok=True)
    (dest / "icons").mkdir(parents=True, exist_ok=True)

    (dest / "items.json").write_text(
        json.dumps(payload, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )
    rebuilt_map = dest / "map.webp"
    if layout is not None:
        if not rebuilt_map.exists():
            print(
                f"Warning: {rebuilt_map} is missing; run "
                "tools/rebuild_map_from_game.py to generate the separated map image.",
                file=sys.stderr,
            )
    else:
        shutil.copy2(map_img, dest / "map.webp")

    copied = 0
    for icon in icons_dir.glob("*.png"):
        shutil.copy2(icon, dest / "icons" / icon.name)
        copied += 1

    print(
        f"Imported {len(payload.get('items', []))} items, "
        f"{len(payload.get('categories', []))} categories, "
        f"{copied} icons, {with_pd} pd mappings -> {dest}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
