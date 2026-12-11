"""Re-cut footwear from the generated picture (0.3.1): the whole shoe below its top edge, minus the bare skin.

The diff cut kept only what the parser called shoe, so toe caps and soles were lost and Eva's toes showed through
closed shoes. Here the shoe is every non-background pixel of the edit below the shoe's top line (the highest
non-skin pixels under the knees: boot shafts and socks count), less the skin that matches the base (sandal
toes stay the base's own, so they follow the skin-tone setting). Writes art-src/items/<id>/main.png (the old cut
goes to art-src/_removed_<date>/shoes_before_recut/).
Usage: uv run tools/artgen/recut_shoes.py [--only id,id] [--preview out.png] [--write]
"""
import argparse, json, shutil
from datetime import date
from pathlib import Path
import numpy as np
from PIL import Image
from scipy import ndimage

REPO = Path(__file__).resolve().parents[2]
ap = argparse.ArgumentParser()
ap.add_argument("--only")
ap.add_argument("--preview")
ap.add_argument("--write", action="store_true")
ap.add_argument("--skin-tol", type=int, default=110, help="colour distance under which edit skin counts as the base's own (lower for tan shoes)")
ap.add_argument("--closed", action="store_true", help="closed shoes in skin-like colours: keep everything below the shoe top")
ap.add_argument("--models", default="", help="also re-cut these models' starter shoes (ids <model>__...), e.g. girl6,woman20")
a = ap.parse_args()

picks = {}
for f in sorted((REPO / "art-src/export").glob("picks_*.json")):
    for iid, p in json.loads(f.read_text(encoding="utf-8")).items():
        if "_shoes_" in iid and p.get("seed") and ("__" not in iid or iid.split("__")[0] in a.models.split(",")):
            picks[iid] = p
if a.only:
    picks = {k: v for k, v in picks.items() if k in a.only.split(",")}


def hsv(im):
    return np.asarray(im.convert("HSV")).astype(np.int16)


def recut(iid, p):
    base = Image.open(REPO / p["job"]["base"]).convert("RGB")
    W, H = base.size
    src = Image.open(REPO / p["source"]).convert("RGB").resize((W, H), Image.LANCZOS)
    S = np.asarray(src).astype(np.int16); B = np.asarray(base).astype(np.int16)
    yy = np.mgrid[0:H, 0:W][0]
    light = (S.min(2) > 232) | ((S.max(2) - S.min(2) < 14) & (S.min(2) > 185))  # white + the grey floor shadow
    # background is only the light area joined to the picture's edge: white soles and toe caps sit inside outlines
    lab, _ = ndimage.label(light)
    edge = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    # ... and light areas that are background in the base too (the gap between the legs)
    base_light = (B.min(2) > 225)
    for k in range(1, lab.max() + 1):
        m = lab == k
        if k not in edge and base_light[m].mean() > 0.6:
            edge.add(k)
    bg = np.isin(lab, list(edge))
    hs = hsv(src)
    skin = (hs[..., 0] >= 7) & (hs[..., 0] <= 30) & (hs[..., 1] >= 45) & (hs[..., 1] <= 165) & (hs[..., 2] >= 120)
    low = yy > 0.72 * H                                  # below the knees: shorts and skirts end above
    shoe_like = ~bg & ~skin & low
    shoe_like = ndimage.binary_opening(shoe_like, np.ones((3, 3)))
    # the shoe = non-skin parts that reach the feet (shorts and leg outlines do not)
    lab, n = ndimage.label(shoe_like)
    feet_ids = set(np.unique(lab[int(0.9 * H):])) - {0}
    shoe = np.isin(lab, list(feet_ids))
    rows = np.nonzero(shoe.sum(1) >= 6)[0]
    if not len(rows):
        return None
    top = max(int(rows.min()) - 3, int(0.72 * H))
    fg = ~bg & (yy >= top)
    if top <= int(0.72 * H) + 1:
        print(iid, "warning: shoe top not found below the knees")
    fg = ndimage.binary_fill_holes(ndimage.binary_closing(fg, np.ones((5, 5)))) & ~bg | (fg & ~bg)
    base_skin = np.abs(S - B).sum(2) < a.skin_tol
    keep = fg & ~(skin & base_skin) if not a.closed else fg.copy()
    # above the ankles all bare skin is Eva's own leg (any shade of it), and thin leg outlines go
    upper = yy < 0.86 * H
    legish = (hs[..., 0] >= 7) & (hs[..., 0] <= 30) & (hs[..., 1] >= 70) & (hs[..., 2] >= 80)  # (cream fur stays)
    keep &= ~(upper & (skin | legish))
    # narrow upright strips (the leg's edge line) go; boot shafts, socks and straps are wider than 17 px
    keep = np.where(upper, ndimage.binary_opening(ndimage.binary_opening(keep, np.ones((7, 7))), np.ones((1, 17))), keep)
    keep = ndimage.binary_opening(keep, np.ones((3, 3)))
    lab, n = ndimage.label(keep)
    if n:
        sz = np.bincount(lab.ravel()); sz[0] = 0
        keep = np.isin(lab, np.nonzero(sz >= 0.03 * sz.max())[0])
    # the generated sole can end a little above Eva's toes: move the shoe down until the soles cover them
    feet = (np.asarray(Image.open(REPO / p["job"]["base"]).convert("RGBA"))[..., 3] > 128) if Image.open(REPO / p["job"]["base"]).mode == "RGBA" else None
    if feet is None:
        hb = hsv(base)
        feet = (hb[..., 0] >= 7) & (hb[..., 0] <= 30) & (hb[..., 1] >= 45) & (hb[..., 2] >= 100)
    feet &= yy >= top
    shift = 0
    cols = [x for x in range(W) if keep[:, x].any() and feet[:, x].any()]
    if cols:
        gaps = [int(np.nonzero(feet[:, x])[0].max()) - int(np.nonzero(keep[:, x])[0].max()) for x in cols]
        shift = int(np.clip(np.percentile(gaps, 85), 0, 18))
    if shift:
        keep = np.roll(keep, shift, axis=0); keep[:shift] = False
        S = np.roll(S, shift, axis=0)
    soft = ndimage.gaussian_filter(keep.astype(np.float32), 0.7)
    out = np.dstack([S, np.clip(soft * 255, 0, 255)]).astype(np.uint8)
    print(iid, "top", top, "moved down", shift)
    return Image.fromarray(out, "RGBA"), base


tiles = []
stamp = date.today().isoformat()
for iid, p in picks.items():
    r = recut(iid, p)
    if r is None:
        print("no shoe found:", iid); continue
    cut, base = r
    if a.preview:
        c = Image.new("RGBA", base.size, (255, 240, 245, 255)); c.alpha_composite(base.convert("RGBA"))
        c.alpha_composite(cut)
        W, H = base.size
        tiles.append(c.crop((int(W * .22), int(H * .80), int(W * .78), H)).convert("RGB").resize((280, 120)))
    if a.write:
        dst = REPO / "art-src/items" / iid / "main.png"
        bak = REPO / f"art-src/_removed_{stamp}/shoes_before_recut/{iid}_main.png"
        bak.parent.mkdir(parents=True, exist_ok=True)
        if dst.exists() and not bak.exists():
            shutil.copy2(dst, bak)
        cut.save(dst)
        print("recut", iid)
if a.preview:
    s = Image.new("RGB", (280 * 4, 120 * ((len(tiles) + 3) // 4)), "white")
    for i, t in enumerate(tiles): s.paste(t, ((i % 4) * 280, (i // 4) * 120))
    s.save(a.preview)
