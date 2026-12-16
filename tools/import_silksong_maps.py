#!/usr/bin/env python3
"""Import silksong_maps static assets into the Flutter app.

Usage:
    python3 tools/import_silksong_maps.py /path/to/silksong_maps

Copies map.webp and icons, and converts data/items.js (window.SILKSONG_DATA)
into a plain JSON file under gui/assets/map/.
"""
from __future__ import annotations

import json
import re
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_DEST = ROOT / "gui" / "assets" / "map"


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
    payload["_meta"] = {
        "source": "mrtinotano/SilksongCompletionMap (MIT)",
        "importedFrom": "silksong_maps",
        "note": "Map art, icons and game names belong to Team Cherry.",
    }

    dest.mkdir(parents=True, exist_ok=True)
    (dest / "icons").mkdir(parents=True, exist_ok=True)

    (dest / "items.json").write_text(
        json.dumps(payload, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )
    shutil.copy2(map_img, dest / "map.webp")

    copied = 0
    for icon in icons_dir.glob("*.png"):
        shutil.copy2(icon, dest / "icons" / icon.name)
        copied += 1

    print(
        f"Imported {len(payload.get('items', []))} items, "
        f"{len(payload.get('categories', []))} categories, "
        f"{copied} icons -> {dest}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
