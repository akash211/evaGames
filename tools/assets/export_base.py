"""Export the avatar base body (skin + innerwear, no hair beyond a close cap) into app assets.

The base is a generated image on a white background (same canvas as the body template). The clothes parser
(tools/artgen/segment.py) separates figure from background; the floor shadow is dropped.

Usage:
  uv run tools/assets/export_base.py --app app --image art-src/template/base_haircap_v1.png [--out-json entry.json]

Writes app/assets/avatar/core_body_template__base.webp (trimmed, template space 1024x2048) and prints the
pack.json "base" entry. ASSET_MANIFEST section 3: z 200 (skin) with the innerwear painted in for Phase 0.
"""
import argparse, json, os, sys
from pathlib import Path
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "artgen"))
import numpy as np
from PIL import Image, ImageFilter
from common import TEMPLATE_W, TEMPLATE_H
from export_item import trim, save_webp


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--app", required=True, type=Path)
    ap.add_argument("--image", required=True, type=Path)
    ap.add_argument("--out-json", type=Path)
    ap.add_argument("--by-colour", action="store_true",
                    help="figure = everything not near-white (the clothes parser calls a bunny's ears background)")
    ap.add_argument("--rel", default="avatar/core_body_template__base.webp", help="asset path (0.3 models: their own)")
    a = ap.parse_args()

    from segment import labels
    src = Image.open(a.image).convert("RGB")
    if a.by_colour:
        from scipy import ndimage
        arr = np.asarray(src).astype(np.int16)
        bg = (arr > 236).all(2) | ((arr.max(2) - arr.min(2) < 10) & (arr.min(2) > 200))  # white + grey shadow
        # background = only the light pixels joined to the image border (white fur highlights stay)
        lab_, n = ndimage.label(bg)
        edge = set(np.unique(np.concatenate([lab_[0], lab_[-1], lab_[:, 0], lab_[:, -1]]))) - {0}
        fig = ~np.isin(lab_, list(edge))
        lab_, n = ndimage.label(fig)
        if n:
            sizes = np.bincount(lab_.ravel()); sizes[0] = 0
            fig = lab_ == sizes.argmax()
    else:
        lab = labels(a.image)
        fig = lab != 0
    # close small gaps (fingers, strap edges), then keep only the figure, minus pure-white background fringe
    m = Image.fromarray((fig * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.MinFilter(3))
    fig = np.asarray(m) > 127
    rgb = np.asarray(src)
    if not a.by_colour:  # (a white bunny is mostly near-white)
        fig &= ~(rgb > 246).all(2)
    alpha = Image.fromarray((fig * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.7))
    im = src.convert("RGBA"); im.putalpha(alpha)
    im = im.resize((TEMPLATE_W, TEMPLATE_H), Image.LANCZOS)
    cropped, off, size = trim(im)
    rel = a.rel
    save_webp(cropped, a.app / "assets" / rel)
    entry = {"part": "base", "file": rel, "offset": list(off), "size": list(size), "z": 200, "group": "body",
             "includesInnerwear": True}
    print(json.dumps(entry, indent=2))
    if a.out_json:
        a.out_json.write_text(json.dumps(entry, indent=2), encoding="utf-8")


if __name__ == "__main__":
    main()
