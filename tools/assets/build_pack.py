"""Assemble a pack.json from entry files written by export_item.py / export_base.py (--out-json).

Usage:
  uv run tools/assets/build_pack.py --app app --pack core --version 0.1.0 --base base.json \
      [--face face.json] [--palettes palettes.json] item1.json item2.json ...
--views: written by export_views.py (turnaround views for the base and items).
--face: written by export_face.py (eye/mouth sub-layers). --palettes: written by make_palettes.py (skin + hair
gradient maps, the base's region map, and the per-hairstyle source palettes, added to each hair item).
"""
import argparse, json
from pathlib import Path


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--app", required=True, type=Path)
    ap.add_argument("--pack", required=True)
    ap.add_argument("--version", required=True)
    ap.add_argument("--base", required=True, type=Path)
    ap.add_argument("--face", type=Path)
    ap.add_argument("--palettes", type=Path)
    ap.add_argument("--views", type=Path, help="written by export_views.py (360 turnaround views)")
    ap.add_argument("items", nargs="+", type=Path)
    a = ap.parse_args()
    pack = {
        "id": a.pack,
        "version": a.version,
        "base": json.loads(a.base.read_text(encoding="utf-8")),
        "items": [json.loads(p.read_text(encoding="utf-8")) for p in a.items],
    }
    if a.face:
        pack["face"] = json.loads(a.face.read_text(encoding="utf-8"))
    if a.palettes:
        pal = json.loads(a.palettes.read_text(encoding="utf-8"))
        pack["base"]["region"] = pal["region"]
        pack["recolor"] = {
            "skinSource": pal["skinSource"], "hairSource": pal["hairSource"],
            "defaultSkin": "skin_05", "defaultHair": "hair_chestnut",
            "skin": pal["skin"], "hair": pal["hair"],
        }
        for item in pack["items"]:
            src = pal["hairItemSources"].get(item["id"])
            if src:
                item["recolor"] = {"kind": "hair", "source": src}
    if a.views:
        views = json.loads(a.views.read_text(encoding="utf-8"))
        pack["base"]["mirrorable"] = views["base"]["mirrorable"]
        pack["base"]["views"] = views["base"]["views"]
        for item in pack["items"]:
            v = views["items"].get(item["id"])
            if v:
                item["mirrorable"] = v["mirrorable"]
                item["views"] = v["views"]
    out = a.app / "assets" / "packs" / a.pack / "pack.json"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(pack, indent=2) + "\n", encoding="utf-8")
    print(f"wrote {out} ({len(pack['items'])} items)")


if __name__ == "__main__":
    main()
