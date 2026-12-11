"""Rebuilds item thumbnails from the exported parts in the app (no re-export of the parts themselves).
0.3 fix: small items (shoes, earrings, bangles) were drawn tiny in their tiles because the thumbnail framed the
whole trimmed part, specks and the far-apart second earring included. Uses export_item.make_thumb (thumb_box).

  uv run tools/assets/rethumb.py --app app [--only id,id] [--slots shoes,earrings,bangles]
"""
import argparse, json, os, sys
from pathlib import Path
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from PIL import Image
from common import TEMPLATE_W, TEMPLATE_H
from export_item import make_thumb, save_webp


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--app", required=True, type=Path)
    ap.add_argument("--only", default="")
    ap.add_argument("--slots", default="")
    a = ap.parse_args()
    only = {s for s in a.only.split(",") if s}
    slots = {s for s in a.slots.split(",") if s}
    assets = a.app / "assets"
    pack = json.loads((assets / "packs/core/pack.json").read_text(encoding="utf-8"))
    n = 0
    for item in pack["items"]:
        if (only and item["id"] not in only) or (slots and item["slot"] not in slots):
            continue
        full = []
        for p in item["parts"]:
            canvas = Image.new("RGBA", (TEMPLATE_W, TEMPLATE_H))
            im = Image.open(assets / p["file"]).convert("RGBA").resize(tuple(p["size"]), Image.LANCZOS)
            canvas.alpha_composite(im, tuple(p["offset"]))
            full.append(canvas)
        save_webp(make_thumb(full), assets / item["thumb"])
        n += 1
    print(f"rebuilt {n} thumbnails")


if __name__ == "__main__":
    main()
