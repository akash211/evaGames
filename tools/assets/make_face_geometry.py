"""Face geometry + tint masks for the 0.3 makeup studio (ARCHITECTURE 4.7: makeup is tints through face masks).
No generation: everything is measured on the exported base image.

  uv run tools/assets/make_face_geometry.py --app app

Writes app/assets/makeup/:
  face_geometry.json   template-space points/curves: upper lash line per eye (polyline), brow line, eye boxes,
                       cheek centres, cheekbones, nose tip/bridge, forehead, chin, lip box
  mask_lip.png         soft lip mask (white, mask in alpha), with offset in the json
  mask_lid_<s|m|b>.png lid masks for both eyes (small/medium/bold = how far up towards the brow)
and a review overlay art-src/review/face_geometry.png.
"""
import argparse, json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

REPO = Path(__file__).resolve().parents[2]
EYES = [(343, 419, 492, 563), (565, 418, 714, 558)]  # template px, from make_palettes (region map)
MOUTH = (440, 592, 625, 650)                           # search box for the lips


def alpha_png(mask: Image.Image, path: Path):
    """White with the mask in alpha: the app tints it with ColorFilter(srcIn)."""
    im = Image.new("RGBA", mask.size, (255, 255, 255, 0)); im.putalpha(mask); im.save(path)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--app", type=Path, default=REPO / "app")
    a = ap.parse_args()
    assets = a.app / "assets"
    pack = json.loads((assets / "packs/core/pack.json").read_text(encoding="utf-8"))
    base = pack["base"]
    ox, oy = base["offset"]
    im = Image.open(assets / base["file"]).convert("RGBA").resize(tuple(base["size"]), Image.LANCZOS)
    canvas = Image.new("RGBA", (1024, 2048)); canvas.alpha_composite(im, (ox, oy))
    rgb = np.asarray(canvas)[:, :, :3].astype(np.float32)
    lum = rgb @ np.array([0.299, 0.587, 0.114], np.float32)

    geo = {"version": 1, "space": "template 1024x2048, front view", "eyes": []}
    lid_curves = []
    for (x0, y0, x1, y1) in EYES:
        # upper lash line: per column, the first dark pixel in a band from ~60 px above the eye centre down to
        # just below it (the brows and the hair sit above the band)
        yc = (y0 + y1) / 2 + 6
        pts, low = [], []
        for x in range(x0, x1, 3):
            top = int(yc - 60)
            col = lum[top:int(yc + 8), x]
            dark = np.nonzero(col < 85)[0]
            if len(dark):
                # the upper lid edge is the bottom of the first dark run (painted lashes sit on top of it)
                k = int(dark[0])
                while k + 1 < len(col) and col[k + 1] < 110 and k < dark[0] + 9:  # not on into the iris
                    k += 1
                pts.append((x, top + k - 1))
            # lower lid: scanning up from below the eye, the first darker line
            colb = lum[int(yc):int(yc + 60), x]
            below = np.nonzero(colb[::-1] < 125)[0]
            if len(below):
                low.append((x, int(yc + 60 - 1 - below[0])))
        pts = np.array(pts, np.float32)
        ys = ndimage.median_filter(pts[:, 1], size=7)
        # a lid is a smooth arc: robust quadratic fit (refit without the worst outliers)
        keep = np.ones(len(ys), bool)
        for _ in range(3):
            coef = np.polyfit(pts[keep, 0], ys[keep], 2)
            res = np.abs(np.polyval(coef, pts[:, 0]) - ys)
            keep = res <= max(2.5, np.percentile(res, 75))
        ys = np.polyval(coef, pts[:, 0])
        lash = [(float(x), float(y)) for x, y in zip(pts[:, 0], ys)]
        lowp = np.array(low, np.float32) if low else np.zeros((0, 2), np.float32)
        lower = []
        if len(lowp) > 6:
            ly = ndimage.uniform_filter1d(ndimage.median_filter(lowp[:, 1], size=7), size=5)
            lower = [(float(x), float(y)) for x, y in zip(lowp[:, 0], ly)]
        # brow: the lid's upper limit, a curve ~52 px above the lash line, flatter (brows arch less than lids)
        lash_mid = float(np.median(ys))
        brow = [(x, lash_mid - 52 + (y - lash_mid) * 0.35) for x, y in lash]
        cx = (x0 + x1) / 2
        geo["eyes"].append({"box": [x0, y0, x1, y1], "centre": [cx, (y0 + y1) / 2],
                            "lash": [[round(x, 1), round(y, 1)] for x, y in lash],
                            "brow": [[round(x, 1), round(y, 1)] for x, y in brow],
                            "lower": [[round(x, 1), round(y, 1)] for x, y in lower]})
        lid_curves.append((lash, brow))

    left, right = geo["eyes"]
    lc, rc = left["centre"], right["centre"]
    mid_x = (lc[0] + rc[0]) / 2
    eye_y = (lc[1] + rc[1]) / 2
    span = rc[0] - lc[0]

    # lips: in the mouth box, pixels redder than the surrounding skin
    x0, y0, x1, y1 = MOUTH
    box = rgb[y0:y1, x0:x1]
    red = box[:, :, 0] - box[:, :, 1]
    skin_red = np.median(red)
    m = (red > skin_red + 14) & (lum[y0:y1, x0:x1] > 60)
    m = ndimage.binary_opening(m, iterations=1)
    lab, n = ndimage.label(m)
    if n:
        sizes = np.bincount(lab.ravel()); sizes[0] = 0
        m = lab == sizes.argmax()
    m = ndimage.binary_closing(m, iterations=3)
    m = ndimage.binary_fill_holes(m)
    ys, xs = np.nonzero(m)
    lip_box = [int(x0 + xs.min()), int(y0 + ys.min()), int(x0 + xs.max() + 1), int(y0 + ys.max() + 1)]
    lip = Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.6))
    pad = 6
    full = Image.new("L", (1024, 2048)); full.paste(lip, (x0, y0))
    crop_box = (lip_box[0] - pad, lip_box[1] - pad, lip_box[2] + pad, lip_box[3] + pad)
    out = assets / "makeup"; out.mkdir(parents=True, exist_ok=True)
    alpha_png(full.crop(crop_box), out / "mask_lip.png")
    geo["lip"] = {"box": lip_box, "mask": "makeup/mask_lip.png", "offset": list(crop_box[:2]),
                  "size": [crop_box[2] - crop_box[0], crop_box[3] - crop_box[1]],
                  "centre": [(lip_box[0] + lip_box[2]) / 2, (lip_box[1] + lip_box[3]) / 2]}

    # lid masks: between the lash line and a curve part-way up to the brow, feathered; under the eye nothing
    lids = {}
    for name, frac in (("s", 0.3), ("m", 0.48), ("b", 0.68)):
        mask = Image.new("L", (1024, 2048))
        d = ImageDraw.Draw(mask)
        for lash, brow in lid_curves:
            bx = np.array([p[0] for p in brow]) if brow else None
            top = []
            xs_ = [p[0] for p in lash]
            for x, y in lash:
                by = np.interp(x, bx, [p[1] for p in brow]) if bx is not None and len(bx) else y - 60
                u = (x - xs_[0]) / max(1.0, xs_[-1] - xs_[0])
                taper = np.sin(np.pi * np.clip(u, 0, 1)) ** 0.6  # meets the lash line at both corners
                top.append((x, y - (y - by) * frac * taper))
            poly = [(x, y + 2) for x, y in lash] + top[::-1]
            d.polygon(poly, fill=255)
        mask = mask.filter(ImageFilter.GaussianBlur(6))
        bb = mask.getbbox()
        alpha_png(mask.crop(bb), out / f"mask_lid_{name}.png")
        lids[name] = {"mask": f"makeup/mask_lid_{name}.png", "offset": [bb[0], bb[1]], "size": [bb[2] - bb[0], bb[3] - bb[1]]}
    geo["lids"] = lids

    face_w = span * 1.9
    cheek_y = eye_y + span * 0.39
    geo.update({
        "cheeks": [[lc[0] - span * 0.1, cheek_y], [rc[0] + span * 0.1, cheek_y]],
        "cheekRadius": span * 0.32,
        "cheekbones": [[lc[0] - span * 0.2, eye_y + span * 0.22], [rc[0] + span * 0.2, eye_y + span * 0.22]],
        "noseTip": [mid_x, eye_y + span * 0.32],
        "noseBridge": [mid_x, eye_y],
        "forehead": [mid_x, eye_y - span * 0.62],
        "browCentre": [mid_x, eye_y - span * 0.38],
        "chin": [mid_x, geo["lip"]["centre"][1] + span * 0.4],
        "faceBox": [mid_x - face_w / 2, eye_y - span * 0.95, mid_x + face_w / 2, geo["lip"]["centre"][1] + span * 0.55],
        "eyeSpan": span,
    })
    # stickers: never on the innerwear area (camisole + shorts, from the modesty fixture), only on the doll
    inner = np.asarray(Image.open(a.app / "test/fixtures/innerwear_mask.png").convert("L")) > 127
    lab, n = ndimage.label(ndimage.binary_closing(inner, iterations=4))
    sizes = np.bincount(lab.ravel()); sizes[0] = 0
    no = []
    for i in np.nonzero(sizes > 500)[0]:
        ys_, xs_ = np.nonzero(lab == i)
        no.append([int(xs_.min() + ox - 24), int(ys_.min() + oy - 30), int(xs_.max() + ox + 24), int(ys_.max() + oy + 24)])
    geo["noStickers"] = no
    bb = canvas.getchannel("A").getbbox()
    geo["dollBox"] = list(bb)
    (out / "face_geometry.json").write_text(json.dumps(geo, indent=1), encoding="utf-8")

    # review overlay
    rv = canvas.crop((290, 330, 770, 780)).copy()
    d = ImageDraw.Draw(rv)
    sh = lambda p: (p[0] - 290, p[1] - 330)
    for e in geo["eyes"]:
        d.line([sh(p) for p in e["lash"]], fill=(0, 200, 255, 255), width=2)
        if e["lower"]:
            d.line([sh(p) for p in e["lower"]], fill=(255, 200, 0, 255), width=2)
    lidm = Image.new("RGBA", rv.size, (180, 80, 255, 0))
    lm = Image.new("L", (1024, 2048)); lm.paste(Image.open(out / "mask_lid_m.png").getchannel("A"), tuple(lids["m"]["offset"]))
    lidm.putalpha(lm.crop((290, 330, 770, 780)).point(lambda v: v // 2))
    rv.alpha_composite(lidm)
    lpm = Image.new("RGBA", rv.size, (255, 0, 80, 0))
    lpm.putalpha(full.crop((290, 330, 770, 780)).point(lambda v: v // 2))
    rv.alpha_composite(lpm)
    for p in geo["cheeks"]:
        r = geo["cheekRadius"]; c = sh(p)
        d.ellipse([c[0] - r, c[1] - r * 0.7, c[0] + r, c[1] + r * 0.7], outline=(255, 90, 120, 255), width=2)
    for k in ("noseTip", "forehead", "browCentre", "chin"):
        c = sh(geo[k]); d.ellipse([c[0] - 4, c[1] - 4, c[0] + 4, c[1] + 4], fill=(0, 160, 0, 255))
    rv.resize((rv.width * 2, rv.height * 2)).save(REPO / "art-src/review/face_geometry.png")
    print("eyes", [e["centre"] for e in geo["eyes"]], "lip", lip_box, "lids", {k: v["size"] for k, v in lids.items()})


if __name__ == "__main__":
    main()
