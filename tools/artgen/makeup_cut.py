"""Clean cut-outs for makeup and face stickers (job 15_makeup). autopick's plain difference cut picks up whole eyes,
skin patches (lighting changes) and stray crumbs, so these items get their own cutter:

  makeup   keep only changed pixels whose colour is near the item's own colour (lids/blush: the median of the
           strongest changes; lips: of the most colourful clear changes), drop specks, feather the edge; alpha follows the strength of the change so it reads as a tint.
  sticker  changed pixels, then only the main shapes (components >= 25% of the biggest), feathered.

  uv run python tools/artgen/makeup_cut.py [--pick id=seed ...]

  uv run python tools/artgen/makeup_cut.py --jobs tools/artgen/jobs/14_accessories.json   (its diff items)

Writes art-src/items/<id>/main.png (full canvas RGBA), updates art-src/export/picks_<job>.json and
art-src/review/picks_<job>_clean.jpg.
"""
import argparse, json, os, sys
from pathlib import Path

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from extract_item import shift_estimate, largest_components

REPO = Path(__file__).resolve().parents[2]
JOB = REPO / "tools/artgen/jobs/15_makeup.json"
MAKEUP = ("makeuplid", "makeupblush", "makeuplip")
# The round-2 job regions for these stop above where the model actually drew them (earrings hang to ~0.33 of the
# height, necklaces to ~0.42), so the cut used to keep only fragments.
REGION_FIX = {"earrings": [0.2, 0.12, 0.8, 0.38], "necklace": [0.28, 0.28, 0.72, 0.46]}


def load(base_p, img_p):
    b = np.asarray(Image.open(base_p).convert("RGB"), np.float32)
    im = Image.open(img_p).convert("RGB")
    if im.size != (b.shape[1], b.shape[0]):
        im = im.resize((b.shape[1], b.shape[0]), Image.LANCZOS)
    d = np.asarray(im, np.float32)
    dy, dx = shift_estimate(b.mean(2), d.mean(2))
    return b, np.roll(d, (dy, dx), axis=(0, 1)), (dy, dx)


def region_box(shape, region):
    h, w = shape[:2]
    x0, y0, x1, y1 = region
    box = np.zeros((h, w), bool); box[int(y0 * h):int(y1 * h), int(x0 * w):int(x1 * w)] = True
    return box


def cut(base_p, img_p, region, kind):
    b, d, shift = load(base_p, img_p)
    diff = np.sqrt(((b - d) ** 2).sum(2))
    box = region_box(b.shape, region)
    if kind not in MAKEUP:  # stickers and other small diff items (jewellery, hair accessories, handhelds)
        mask = (diff > 30) & box
        # open first (drops thin hair strands that moved), then close small holes
        m = Image.fromarray((mask * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.MaxFilter(3))
        m = m.filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.MinFilter(5))
        mask = largest_components(np.asarray(m) > 127, keep_ratio=0.25)
        alpha = mask.astype(np.float32)
    else:
        changed = (diff > 14) & box
        if not changed.any():
            raise ValueError("nothing changed")
        # the item colour: the most colourful clearly-changed pixels (chroma = max - min channel). Picking by
        # change size instead lands on hair that moved a little, which is dark but not colourful.
        # Lips sit next to hair that moves a little, so there it is the most colourful clear change; lids and
        # blush do better with the strongest change (chroma would pick sparkles and lash edges).
        if kind == "makeuplip":
            chroma = d.max(2) - d.min(2)
            clear = changed & (diff > 25)
            if not clear.any():
                raise ValueError("no clear change")
            strong = clear & (chroma >= np.percentile(chroma[clear], 85))
        else:
            strong = changed & (diff >= np.percentile(diff[changed], 85))
        target = np.median(d[strong], 0)
        near = np.sqrt(((d - target) ** 2).sum(2)) < 70
        # the base pixel must be further from the item colour than the new one (it moved towards the colour)
        towards = np.sqrt(((b - target) ** 2).sum(2)) > np.sqrt(((d - target) ** 2).sum(2)) + 10
        mask = changed & near & towards
        m = Image.fromarray((mask * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.MaxFilter(5))
        mask = largest_components(np.asarray(m) > 127, keep_ratio=0.15 if kind != "makeuplip" else 0.4)
        alpha = np.clip((diff - 10) / 45, 0, 1) * mask
        if kind == "makeuplid":
            # eyeshadow belongs on the lid: the model also tinted under the eye, which reads as a mask or bruise.
            # Fade out from just above the pupil centre (dark pixels of the base inside the region) downwards.
            lum = b.mean(2)
            pupils = (lum < 70) & box
            if pupils.any():
                cy = np.median(np.nonzero(pupils)[0]); H = b.shape[0]
                ys = np.arange(H, dtype=np.float32)[:, None]
                alpha = alpha * np.clip((cy - 0.004 * H - ys) / (0.008 * H) + 1, 0, 1)
    a = Image.fromarray((alpha * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.5))
    out = Image.fromarray(d.astype(np.uint8)).convert("RGBA"); out.putalpha(a)
    return out, float(mask.mean()), shift


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pick", action="append", default=[], help="id=seed")
    ap.add_argument("--only", default="", help="comma-separated ids")
    ap.add_argument("--jobs", type=Path, default=JOB, help="job file; only its diff-kind items are cut")
    a = ap.parse_args()
    forced = dict(p.split("=") for p in a.pick)
    spec = json.loads((REPO / a.jobs).read_text(encoding="utf-8"))
    gen = REPO / "art-src/gen" / spec["name"]
    picks_p = REPO / "art-src/export" / f"picks_{spec['name']}.json"
    picks = json.loads(picks_p.read_text(encoding="utf-8")) if picks_p.exists() else {}
    rows = []
    for job in spec["jobs"]:
        if job.get("kind") != "diff":
            continue
        iid = job["id"]; kind = iid.split("_")[1]
        if a.only and iid not in a.only.split(","):
            continue
        region = REGION_FIX.get(kind, job["region"])
        cands = []
        for seed in job["seeds"]:
            p = gen / f"{iid}_s{seed}.png"
            if not p.exists():
                continue
            try:
                c, area, shift = cut(REPO / job["base"], p, region, kind)
            except ValueError as e:
                print(iid, seed, e); continue
            cands.append((seed, c, area, shift))
        if not cands:
            continue
        # prefer an unshifted image, then the one with more (but not runaway) coverage
        best = min(cands, key=lambda t: (abs(t[3][0]) + abs(t[3][1]) > 2, -t[2]))
        if iid in forced:
            best = next(t for t in cands if str(t[0]) == forced[iid])
        out = REPO / "art-src/items" / iid / "main.png"
        out.parent.mkdir(parents=True, exist_ok=True)
        best[1].save(out)
        picks[iid] = {"seed": best[0], "notes": [f"clean cut, area {best[2]:.4f}"],
                      "source": f"art-src/gen/{spec['name']}/{iid}_s{best[0]}.png",
                      "job": {k: job[k] for k in ("kind", "name", "tags", "base") if k in job}}
        print(f"{iid}: seed {best[0]} area {best[2]:.4f}")
        rows.append((iid, cands, best[0], region))
    picks_p.write_text(json.dumps(picks, indent=1), encoding="utf-8")
    sheet(rows, REPO / "art-src/review" / f"picks_{spec['name']}_clean.jpg")


def sheet(rows, out, tw=260, th=170):
    S = Image.new("RGB", (200 + 2 * tw, len(rows) * th), (245, 243, 248)); dr = ImageDraw.Draw(S)
    for r, (iid, cands, chosen, region) in enumerate(rows):
        dr.text((6, r * th + 6), iid, fill=(40, 20, 60))
        for i, (seed, c, area, _) in enumerate(cands):
            W, H = c.size; x0, y0, x1, y1 = region
            crop = c.crop((int(x0 * W), int(y0 * H), int(x1 * W), int(y1 * H)))
            crop.thumbnail((tw - 10, th - 24))
            bg = Image.new("RGB", crop.size, (214, 168, 140)); bg.paste(crop, mask=crop.getchannel("A"))
            x, y = 200 + i * tw, r * th
            S.paste(bg, (x + 5, y + 5))
            dr.text((x + 5, y + th - 16), f"s{seed} area {area:.4f}", fill=(40, 20, 60))
            if seed == chosen:
                dr.rectangle([x + 2, y + 2, x + tw - 3, y + th - 3], outline=(30, 160, 60), width=3)
    S.save(out, quality=85)
    print("sheet", out)


if __name__ == "__main__":
    main()
