"""Clean bag cut-outs: drop what leaked in from the template (arms, hands, white background, faint outlines).

The edit model redraws the whole figure, so a bag's diff cut also keeps a hand or two, white patches where the
arm moved and thin ghost lines of the camisole. Keeps only the bag: pixels that differ from the template, are not
near-white background, not skin, and belong to a big enough solid part (thin lines are opened away).
Usage: uv run tools/assets/clean_handheld.py [--app app] [--preview out.png]
"""
import argparse, json, colorsys
from pathlib import Path
import sys
import numpy as np
from PIL import Image
from scipy import ndimage
sys.path.insert(0, str(Path(__file__).parent))
from export_item import make_thumb, save_webp  # noqa: E402
from common import TEMPLATE_W, TEMPLATE_H  # noqa: E402

ap = argparse.ArgumentParser()
ap.add_argument("--app", default="app")
ap.add_argument("--preview")
ap.add_argument("--only")
a = ap.parse_args()
app = Path(a.app)
pack = json.loads((app / "assets/packs/core/pack.json").read_text(encoding="utf-8"))
b = pack["base"]
base = Image.open(app / "assets" / b["file"]).convert("RGBA")
canvas = (1024, 2048)
bc = Image.new("RGBA", canvas, (255, 255, 255, 0)); bc.alpha_composite(base, tuple(b["offset"]))
B = np.asarray(bc).astype(np.int16)

NO_WHITE = {"we_bag_crossbody_bunny", "we_bag_shoulder_denim"}   # white is part of the bag
NO_SKIN = set()
# arms cannot be told from the straps / the straw is skin-coloured and the weave falls apart: left out of the pack
SKIP = {"we_bag_backpack_star", "we_bag_shoulder_straw"}


def clean(it):
    p = it["parts"][0]
    f = app / "assets" / p["file"]
    im = Image.open(f).convert("RGBA")
    A = np.asarray(im).astype(np.int16)
    ox, oy = p["offset"]; h, w = A.shape[:2]
    Bc = B[oy:oy + h, ox:ox + w]
    rgb = A[..., :3]; al = A[..., 3] > 16
    same = (np.abs(rgb - Bc[..., :3]).sum(2) < 60) & (Bc[..., 3] > 128)   # the template showing through
    hsv = np.asarray(im.convert("RGB").convert("HSV")).astype(np.int16)
    white = (rgb.min(2) > 215) & (rgb.max(2) - rgb.min(2) < 25)
    hue, sat, val = hsv[..., 0], hsv[..., 1], hsv[..., 2]
    skin = (hue >= 5) & (hue <= 25) & (sat > 50) & (sat < 150) & (val > 150)
    if it["id"] in NO_WHITE: white = white & ~ndimage.binary_dilation(~white & al & ~skin & ~same, iterations=12)
    if it["id"] in NO_SKIN: skin = np.zeros_like(skin)
    keep = al & ~same & ~white & ~skin
    keep = ndimage.binary_opening(keep, np.ones((7, 7)))                 # thin ghost lines go
    keep = ndimage.binary_fill_holes(ndimage.binary_closing(keep, np.ones((9, 9)))) & al  # light patches inside the bag stay
    lab, n = ndimage.label(keep)
    if n:
        sz = np.bincount(lab.ravel()); sz[0] = 0
        keep = np.isin(lab, np.nonzero(sz >= max(1500, 0.15 * sz.max()))[0])
    keep = ndimage.binary_dilation(keep, iterations=3) & al            # soft edges back
    out = A.copy(); out[..., 3] = np.where(keep, A[..., 3], 0)
    ys, xs = np.nonzero(out[..., 3] > 0)
    if not len(ys): return None
    y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    return Image.fromarray(out[y0:y1, x0:x1].astype(np.uint8)), [ox + int(x0), oy + int(y0)], im

items = [i for i in pack["items"] if i.get("slot") == "handheld" and i["id"] not in SKIP and (not a.only or i["id"] in a.only.split(","))]
tiles = []
for it in items:
    r = clean(it)
    if r is None: print("empty", it["id"]); continue
    out, off, before = r
    if a.preview:
        for im in (before, out):
            t = Image.new("RGBA", im.size, (60, 60, 90, 255)); t.alpha_composite(im); t = t.convert("RGB"); t.thumbnail((220, 220)); tiles.append(t)
    else:
        p = it["parts"][0]
        out.save(app / "assets" / p["file"], "WEBP", quality=90, method=6)
        p["offset"], p["size"] = off, list(out.size)
        full = Image.new("RGBA", (TEMPLATE_W, TEMPLATE_H)); full.alpha_composite(out, tuple(off))
        save_webp(make_thumb([full]), app / "assets" / it["thumb"])
        print("cleaned", it["id"], off, out.size)
if a.preview:
    cols = 8; s = Image.new("RGB", (220 * cols, 220 * ((len(tiles) + cols - 1) // cols)))
    for i, t in enumerate(tiles): s.paste(t, ((i % cols) * 220, (i // cols) * 220))
    s.save(a.preview)
else:
    if not a.only:
        pack["items"] = [i for i in pack["items"] if i["id"] not in SKIP]
        print("left out", sorted(SKIP))
    (app / "assets/packs/core/pack.json").write_text(json.dumps(pack, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
