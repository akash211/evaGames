"""Second pass for handheld bags: remove the generated holding hand around Eva's own hands.

The edit model draws a hand gripping the handle; Eva's base hand is open, so the leftover fingers showed as a
second hand. Around each base hand (skin of the lower arms, dilated) this removes item pixels whose colour is in
the base's own skin palette (fills, shading and outlines), and near-white specks. Thin bits left behind go with an
opening and small-part filter. Writes the part and its thumb back in place.
Usage: uv run tools/assets/clean_bag_hands.py [--app app] [--preview out.png] [--only id,id]
"""
import argparse, json, sys
from pathlib import Path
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
base = Image.new("RGBA", (TEMPLATE_W, TEMPLATE_H))
base.alpha_composite(Image.open(app / "assets" / b["file"]).convert("RGBA"), tuple(b["offset"]))
B = np.asarray(base).astype(np.int16)
H, W = B.shape[:2]
hsv = np.asarray(base.convert("RGB").convert("HSV")).astype(np.int16)
skin = (B[..., 3] > 200) & (hsv[..., 0] <= 28) & (hsv[..., 1] > 40) & (hsv[..., 2] > 90)
yy, xx = np.mgrid[0:H, 0:W]
# hands and forearms: skin below the elbows, outside the body's middle
arms = skin & (yy > 0.52 * H) & (yy < 0.75 * H) & ((xx < 0.36 * W) | (xx > 0.64 * W))
hands = arms & (yy > 0.585 * H)                              # wrists and hands only, where the grip was drawn
hand_zone = ndimage.binary_dilation(hands, iterations=22)
# the base's skin palette (also its outlines: everything inside the arm silhouette), 4-bit bins per channel
arm_all = ndimage.binary_fill_holes(ndimage.binary_dilation(arms, iterations=3)) & (B[..., 3] > 128)
pal = np.zeros((32, 32, 32), bool)
q = (B[arm_all][:, :3] // 8)
pal[q[:, 0], q[:, 1], q[:, 2]] = True
# (no widening: wicker, rope and fur are close to skin)
KEEP_WHITE = {"we_bag_crossbody_bunny"}
SKIP = {"we_bag_crossbody_bunny"}          # cream fur is in the skin palette: the first pass is enough
WHITE_ONLY = {"we_bag_basket_flowers", "in_bag_potli_gold", "jp_bag_kinchaku"}     # the wicker handle is skin-coloured: only the white specks go


def clean(it):
    p = it["parts"][0]
    im = Image.open(app / "assets" / p["file"]).convert("RGBA")
    A = np.asarray(im).astype(np.int16)
    ox, oy = p["offset"]; h, w = A.shape[:2]
    zone = hand_zone[oy:oy + h, ox:ox + w]
    rgb = A[..., :3]; al = A[..., 3] > 16
    q = rgb // 8
    skinlike = pal[q[..., 0], q[..., 1], q[..., 2]]
    white = (rgb.min(2) > 205) & (rgb.max(2) - rgb.min(2) < 30) & (it["id"] not in KEEP_WHITE)
    if it["id"] in WHITE_ONLY: skinlike = np.zeros_like(skinlike)
    drop = zone & al & (skinlike | white)
    keep = al & ~drop
    opened = ndimage.binary_opening(keep, np.ones((5, 5)))
    keep = np.where(zone, opened, keep)                      # only thin leftovers near the hand go
    lab, n = ndimage.label(keep)
    if n:
        sz = np.bincount(lab.ravel()); sz[0] = 0
        keep = np.isin(lab, np.nonzero(sz >= max(400, 0.05 * sz.max()))[0])
    out = A.copy(); out[..., 3] = np.where(keep, A[..., 3], 0)
    ys, xs = np.nonzero(out[..., 3] > 0)
    y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    return Image.fromarray(out[y0:y1, x0:x1].astype(np.uint8)), [ox + int(x0), oy + int(y0)], int(drop.sum())


tiles = []
for it in pack["items"]:
    if it.get("slot") != "handheld" or it["id"] in SKIP or (a.only and it["id"] not in a.only.split(",")):
        continue
    out, off, n = clean(it)
    print(it["id"], "removed", n, "px")
    if a.preview:
        c = base.copy(); bg = Image.new("RGBA", c.size, (255, 240, 245, 255)); bg.alpha_composite(c)
        bg.alpha_composite(out, tuple(off)); tiles.append(bg.crop((0, 1050, 1024, 1650)).convert("RGB").resize((512, 300)))
        continue
    p = it["parts"][0]
    save_webp(out, app / "assets" / p["file"])
    p["offset"], p["size"] = off, list(out.size)
    full = Image.new("RGBA", (TEMPLATE_W, TEMPLATE_H)); full.alpha_composite(out, tuple(off))
    save_webp(make_thumb([full]), app / "assets" / it["thumb"])
if a.preview:
    s = Image.new("RGB", (1024, 300 * ((len(tiles) + 1) // 2)), "white")
    for i, t in enumerate(tiles): s.paste(t, ((i % 2) * 512, (i // 2) * 300))
    s.save(a.preview)
else:
    (app / "assets/packs/core/pack.json").write_text(json.dumps(pack, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
