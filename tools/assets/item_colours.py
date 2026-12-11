"""Writes app/assets/packs/core/item_colours.json: each item's main colours (up to 3, most covering first), for
the Challenge's style scorer and AI stylist (colour harmony). Measured from the item's front parts, opaque
pixels only, quantised; near-skin and near-black outline pixels count less. Re-run after adding items.

  uv run tools/assets/item_colours.py --app app
"""
import argparse, colorsys, json
from pathlib import Path
from PIL import Image


def main_colours(images, k=3):
    counts = {}
    for im in images:
        im = im.convert("RGBA")
        im.thumbnail((160, 160))
        for r, g, b, a in im.getdata():
            if a < 200:
                continue
            h, l, s = colorsys.rgb_to_hls(r / 255, g / 255, b / 255)
            if l < 0.12:  # outlines
                continue
            key = (r // 32, g // 32, b // 32)
            w = 0.3 if s < 0.12 else 1.0  # greys and whites count less than colours
            counts[key] = counts.get(key, 0) + w
    if not counts:
        return []
    total = sum(counts.values())
    out = []
    for key, n in sorted(counts.items(), key=lambda kv: -kv[1]):
        if n / total < 0.06 or len(out) == k:
            break
        r, g, b = (c * 32 + 16 for c in key)
        out.append(f"#{r:02X}{g:02X}{b:02X}")
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--app", required=True, type=Path)
    a = ap.parse_args()
    assets = a.app / "assets"
    pack = json.loads((assets / "packs/core/pack.json").read_text(encoding="utf-8"))
    out = {}
    for item in pack["items"]:
        out[item["id"]] = main_colours([Image.open(assets / p["file"]) for p in item["parts"]])
    dst = assets / "packs/core/item_colours.json"
    dst.write_text(json.dumps({"version": 1, "items": out}, indent=1) + "\n", encoding="utf-8")
    print(f"wrote {len(out)} items to {dst}")


if __name__ == "__main__":
    main()
