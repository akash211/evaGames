"""Export the 360 turnaround views (ARCHITECTURE 4.8, ASSET_MANIFEST 5) into app assets.

1. Base views: art-src/template/views/base_<v>.png (picked + normalised by tools/artgen/turnaround_views.py)
   -> avatar/core_body_template__base_<v>.webp + a region map for skin/hair recolouring.
2. Item views: every generated seed (art-src/gen/09_turnaround_items/<id>__<v>_s<n>.png) is cut out against
   that view's base (tools/artgen/extract_item.py) and scored for consistency with the item's front art:
   colour histogram of the cut-out, plus how much area it covers compared with the front. The best seed per
   view is exported as <front file>_<v>.webp. Override with --pick id:view=seed.
3. Writes art-src/export/core/_views.json (merged into pack.json by build_pack.py --views) and a review
   sheet with every candidate and its score: art-src/review/09_turnaround_items_picks.jpg.

Views are kept at the generator's resolution (736x1440 canvas) and placed in template space (1024x2048),
exactly like the front base, so nothing is upscaled just to be stored.
Mirrorable items only have fr, r, br, b; the app draws fl, l, bl as flipped twins.

Usage: uv run tools/assets/export_views.py --app app [--pick hair_bob_wavy:r=2 ...]
"""
import argparse, json, os, sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "artgen"))
import recolor as rc
from common import TEMPLATE_W, TEMPLATE_H

GENS = [Path("art-src/gen/09_turnaround_items"), Path("art-src/gen/11_turnaround_items_v2")]  # seeds from the 2nd dir show as s101...
VIEWS = Path("art-src/template/views")
EXPORT = Path("art-src/export/core")
CANVAS = (736, 1440)
SX, SY = TEMPLATE_W / CANVAS[0], TEMPLATE_H / CANVAS[1]
BASE_VIEWS = ["fr", "r", "br", "b"]
ALL_VIEWS = ["fr", "r", "br", "b", "bl", "l", "fl"]

# id -> (extract kind, mirrorable)
ITEMS = {
    "we_dress_ballgown_rose": ("clothes", True),
    "jp_dress_yukata_goldfish": ("clothes", False),
    "in_dress_lehenga_peacock": ("clothes", True),
    "hair_bob_wavy": ("hair", True),
    "hair_puffs_curly": ("hair", True),
    "hair_long_wavy": ("hair", True),
}
# rejected by eye even though they scored: (item, view) -> why
DROP = {("hair_puffs_curly", "b"): "fringe painted on the back of her head"}
# how much of the front's area an item roughly covers in each view (side views are narrower)
EXPECTED_AREA = {"fr": 0.9, "r": 0.7, "br": 0.9, "b": 1.0, "bl": 0.9, "l": 0.7, "fl": 0.9}


def trim_place(im: Image.Image, pad=2):
    a = np.asarray(im)[:, :, 3]
    ys, xs = np.nonzero(a > 2)
    x0, y0 = max(xs.min() - pad, 0), max(ys.min() - pad, 0)
    x1, y1 = min(xs.max() + 1 + pad, im.width), min(ys.max() + 1 + pad, im.height)
    crop = im.crop((x0, y0, x1, y1))
    offset = [int(round(x0 * SX)), int(round(y0 * SY))]
    size = [int(round((x1 - x0) * SX)), int(round((y1 - y0) * SY))]
    return crop, (x0, y0, x1, y1), offset, size


def save_webp(im: Image.Image, out: Path, lossless=False):
    out.parent.mkdir(parents=True, exist_ok=True)
    if lossless or im.width * im.height <= 200_000:
        im.save(out, "WEBP", lossless=True, method=6, exact=True)
    else:
        im.save(out, "WEBP", quality=90, method=6, exact=True)


def view_region(rgb: np.ndarray, labels: np.ndarray, alpha: np.ndarray):
    """Region weights for a non-front base view: skin (face, arms, legs + rim), the hair cap, and dark
    details (brows, lashes) that may only get darker. Innerwear is never in any channel."""
    lab_skin = np.isin(labels, rc.SKIN_LABELS + (9, 10))  # the base is barefoot: the parser often calls feet "shoes"
    inner = np.isin(labels, rc.INNERWEAR_LABELS)
    hair = np.isin(labels, rc.HAIR_LABELS)
    eyes = labels == 3
    lum = rgb @ rc.LUMA
    rim = (labels == 0) & rc._grow(lab_skin, 8)
    skin = (rc._grow(lab_skin, 3) | rim) & ~inner & ~hair & ~(rc.is_lavender(rgb) & rc._grow(inner, 6))
    skin &= ~rc._grow(eyes, 1) & (alpha > 0)
    face = labels == 11
    dark = np.zeros_like(skin)
    if face.any():
        dark = face & (lum < 0.6 * np.median(lum[face]))
    lashes = (eyes & (lum < 0.35)) | dark
    skin &= ~dark
    blur = lambda m: np.asarray(Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))) / 255
    sw, hw, lw = blur(skin), blur(hair & (alpha > 0)), blur(lashes)
    sw = np.where(inner & ~lab_skin, 0, sw)
    hw = np.where(inner & ~hair, 0, hw)
    lw = np.where(inner, 0, lw)
    return sw, hw, lw


def export_base_views(app: Path):
    from segment import labels as seg
    out = {}
    for v in BASE_VIEWS:
        path = VIEWS / f"base_{v}.png"
        src = Image.open(path).convert("RGB")
        lab = seg(path)
        fig = lab != 0
        m = Image.fromarray((fig * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.MinFilter(3))
        fig = (np.asarray(m) > 127) & ~(np.asarray(src) > 246).all(2)
        alpha = np.asarray(Image.fromarray((fig * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.7)))
        im = src.convert("RGBA"); im.putalpha(Image.fromarray(alpha))
        crop, box, offset, size = trim_place(im)
        rel = f"avatar/core_body_template__base_{v}.webp"
        save_webp(crop, app / "assets" / rel)
        sw, hw, lw = view_region(np.asarray(src) / 255.0, lab, alpha)
        x0, y0, x1, y1 = box
        reg = rc.region_image(sw[y0:y1, x0:x1], hw[y0:y1, x0:x1], lw[y0:y1, x0:x1])
        reg_rel = f"avatar/core_body_template__base_{v}_region.webp"
        save_webp(reg, app / "assets" / reg_rel, lossless=True)
        out[v] = {"file": reg_rel.replace("_region", ""), "offset": offset, "size": size, "region": reg_rel}
        print("base", v, offset, size)
    return out


def keep_drift(v: str, dressed: Path, cut: Image.Image, kind: str) -> float:
    """Mean RGB distance between a candidate and its view's base on the arms and legs (and, for hairstyles, the
    innerwear) that the cut-out item does not cover: they must not move. A seed that turned her round to face
    the viewer, or redrew her, changes them a lot."""
    from segment import labels as seg
    base_p = VIEWS / f"base_{v}.png"
    base = np.asarray(Image.open(base_p).convert("RGB"), np.float32)
    d = np.asarray(Image.open(dressed).convert("RGB").resize(CANVAS, Image.LANCZOS), np.float32)
    lab = seg(base_p)
    keep = (12, 13, 14, 15, 9, 10) + ((4, 5, 6, 7) if kind == "hair" else ())
    item = np.asarray(cut)[..., 3] > 8
    region = rc._shrink(np.isin(lab, keep) & ~rc._grow(item, 6), 3)
    if region.sum() < 500:
        return 0.0
    return float(np.sqrt(((base - d) ** 2).sum(2))[region].mean())


def hist(px: np.ndarray) -> np.ndarray:
    q = (px // 32).astype(np.int64)
    h = np.bincount(q[:, 0] * 64 + q[:, 1] * 8 + q[:, 2], minlength=512).astype(np.float64)
    return h / max(h.sum(), 1)


def front_ref(iid: str):
    im = Image.open(Path("art-src/items") / iid / "main.png").convert("RGBA").resize(CANVAS, Image.LANCZOS)
    a = np.asarray(im)
    sel = a[..., 3] > 128
    return hist(a[..., :3][sel]), sel.sum()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--app", required=True, type=Path)
    ap.add_argument("--pick", action="append", default=[], help="id:view=seed")
    ap.add_argument("--skip-base", action="store_true")
    ap.add_argument("--extra", action="append", default=[],
                    help="id:view=path: another image to try for that item view (e.g. a dress edit that also drew the bob)")
    a = ap.parse_args()
    from extract_item import extract

    forced = {}
    for p in a.pick:
        k, s = p.split("=")
        forced[tuple(k.split(":"))] = int(s)

    views_json = {"base": {"mirrorable": True, "views": {}}, "items": {}}
    if a.skip_base and (EXPORT / "_views.json").exists():
        views_json["base"] = json.loads((EXPORT / "_views.json").read_text(encoding="utf-8"))["base"]
    else:
        views_json["base"]["views"] = export_base_views(a.app)

    sheet_rows = []
    for iid, (kind, mirrorable) in ITEMS.items():
        entry = json.loads((EXPORT / f"{iid}.json").read_text(encoding="utf-8"))
        front_part = next(p for p in entry["parts"] if p["part"] in ("main", "front"))
        ref_hist, ref_area = front_ref(iid)
        views = BASE_VIEWS if mirrorable else ALL_VIEWS
        item_views = {}
        for v in views:
            cands = [Path(p.split("=", 1)[1]) for p in a.extra if p.split("=", 1)[0] == f"{iid}:{v}"]
            cands += sorted(c for g in GENS for c in g.glob(f"{iid}__{v}_s*.png") if not c.name.endswith(".seg.png"))
            scored = []
            for c in cands:
                seed = int(c.stem.rsplit("_s", 1)[1]) + (100 if c.parent == GENS[1] else 0) + (
                    1000 if c.parent not in GENS or not c.name.startswith(iid) else 0)
                try:
                    cut, cov = extract(VIEWS / f"base_{v}.png", c, kind, max_shift=32)
                except ValueError as e:
                    scored.append((-9.0, seed, c, None, str(e)))
                    continue
                # the rest of her must stay as in the view's base: a seed that turned her to face the viewer
                # (or redrew her) is rejected
                drift = keep_drift(v, c, cut, kind)
                if drift > 30:
                    scored.append((-7.0, seed, c, cut, f"pose/face changed (drift {drift:.0f})"))
                    continue
                arr = np.asarray(cut)
                sel = arr[..., 3] > 128
                if sel.sum() < 2000:
                    scored.append((-5.0, seed, c, cut, "almost nothing changed"))
                    continue
                hi = np.minimum(hist(arr[..., :3][sel]), ref_hist).sum()
                area = sel.sum() / ref_area
                score = hi - 0.35 * abs(np.log(area / EXPECTED_AREA[v]))
                scored.append((score, seed, c, cut, f"hist {hi:.2f} area {area:.2f} drift {drift:.0f}"))
            if not scored:
                print(f"{iid} {v}: no candidates")
                continue
            scored.sort(key=lambda t: -t[0])
            pick = scored[0]
            if (iid, v) in forced:
                pick = next(t for t in scored if t[1] == forced[(iid, v)])
            for t in scored:
                print(f"{iid:26} {v:2} s{t[1]} {t[0]:6.3f} {t[4]}{'  <- pick' if t is pick else ''}")
            sheet_rows.append((iid, v, scored, pick))
            if (iid, v) in DROP:
                print(f"{iid} {v}: dropped ({DROP[(iid, v)]}); the app snaps to the nearest view")
                continue
            if pick[3] is None or (pick[0] <= -5 and (iid, v) not in forced):
                print(f"{iid} {v}: no usable seed; the app snaps to the nearest view")
                continue
            crop, _, offset, size = trim_place(pick[3])
            stem = Path(front_part["file"])
            rel = (stem.parent / f"{stem.stem}_{v}.webp").as_posix()
            save_webp(crop, a.app / "assets" / rel)
            item_views[v] = [{"part": front_part["part"], "file": rel, "offset": offset, "size": size,
                              "z": front_part["z"], "group": front_part["group"],
                              "source": f"{pick[2].as_posix()}"}]
        views_json["items"][iid] = {"mirrorable": mirrorable, "views": item_views}

    (EXPORT / "_views.json").write_text(json.dumps(views_json, indent=2), encoding="utf-8")
    print("wrote", EXPORT / "_views.json")

    # review sheet: one row per item view, candidates left to right, pick outlined
    tw, th = 184, 360
    rows = len(sheet_rows)
    cols = max(len(r[2]) for r in sheet_rows) + 1 if sheet_rows else 1
    sheet = Image.new("RGB", (cols * tw, rows * (th + 18)), (255, 255, 255))
    d = ImageDraw.Draw(sheet)
    for ri, (iid, v, scored, pick) in enumerate(sheet_rows):
        y = ri * (th + 18)
        base = Image.open(VIEWS / f"base_{v}.png").resize((tw, th))
        sheet.paste(base, (0, y + 18))
        d.text((4, y + 2), f"{iid} {v}", fill=(0, 0, 0))
        for ci, t in enumerate(sorted(scored, key=lambda t: t[1])):
            x = (ci + 1) * tw
            sheet.paste(Image.open(t[2]).convert("RGB").resize((tw, th)), (x, y + 18))
            d.text((x + 4, y + 2), f"s{t[1]} {t[0]:.2f}", fill=(0, 0, 0))
            if t is pick:
                d.rectangle((x, y + 18, x + tw - 1, y + 18 + th - 1), outline=(230, 40, 120), width=5)
    sheet.save("art-src/review/09_turnaround_items_picks.jpg", quality=85)
    print("review art-src/review/09_turnaround_items_picks.jpg")


if __name__ == "__main__":
    main()
