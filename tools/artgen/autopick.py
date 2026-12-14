"""Auto-pick the best seed of each generated item and cut it out (0.2 content round).

  uv run python tools/artgen/autopick.py --jobs tools/artgen/jobs/12_dresses.json [--only id,id]

For every seed: cut the item out (extract_item.extract with the clothes/hair parser, or a region-limited difference
for small items), then score it:
  drift     share of pixels outside the (grown) item that changed vs the base image: pose/face/hair kept?
  modesty   dresses/tops: share of the midriff box covered by the item (ART_DIRECTION: no bare midriff)
  size      item area inside sane limits for its category
Lowest penalty wins. Writes art-src/items/<id>/main.png (full canvas RGBA), art-src/export/picks_<job>.json and a
review sheet art-src/review/picks_<job>.jpg (every candidate; the pick framed green, rejects red).
"""
import argparse, json, os, sys
from pathlib import Path

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from extract_item import extract, shift_estimate, largest_components

REPO = Path(__file__).resolve().parents[2]


def figure_box(base: np.ndarray):
    fg = ~(base > 242).all(2)
    rows, cols = np.nonzero(fg.any(1))[0], np.nonzero(fg.any(0))[0]
    return rows[0], rows[-1], cols[0], cols[-1]


def diff_cut(base_p: Path, img_p: Path, region, threshold: float, drop_head: bool = False, drop_hair: bool = False):
    """Small items: pixels that changed, only inside region (canvas fractions).

    drop_head: leave out the hair and face of the generated image. The 0.3 items are edits of the hair-cap base and
    the local model often draws hair back over the cap (and redraws the eyes): that is not part of a bag or a shoe."""
    b = np.asarray(Image.open(base_p).convert("RGB"), np.float32)
    im = Image.open(img_p).convert("RGB")
    if im.size != (b.shape[1], b.shape[0]):
        im = im.resize((b.shape[1], b.shape[0]), Image.LANCZOS)
    d = np.asarray(im, np.float32)
    dy, dx = shift_estimate(b.mean(2), d.mean(2))
    if abs(dy) > 12 or abs(dx) > 12:
        raise ValueError(f"shifted by ({dy},{dx})")
    d = np.roll(d, (dy, dx), axis=(0, 1))
    diff = np.sqrt(((b - d) ** 2).sum(2))
    h, w = diff.shape
    x0, y0, x1, y1 = region
    box = np.zeros_like(diff, bool); box[int(y0 * h):int(y1 * h), int(x0 * w):int(x1 * w)] = True
    mask = (diff > threshold) & box
    if drop_head or drop_hair:  # drop_hair (face looks): keep the face, leave out hair drawn back over the cap
        from segment import labels
        lab = labels(img_p, size=(w, h))
        head = np.isin(lab, [2, 11] if drop_head else [2])
        head = np.asarray(Image.fromarray((head * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(9))) > 127
        mask &= ~head
    m = Image.fromarray((mask * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.MinFilter(5))
    mask = np.asarray(m) > 127
    if mask.any():
        mask = largest_components(mask, keep_ratio=0.0, min_frac=0.01)
    alpha = Image.fromarray((mask * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.0))
    out = Image.fromarray(d.astype(np.uint8)).convert("RGBA"); out.putalpha(alpha)
    return out, float(mask.mean())


def drift(base_p: Path, img_p: Path, cut: Image.Image) -> float:
    b = np.asarray(Image.open(base_p).convert("RGB"), np.float32)
    im = Image.open(img_p).convert("RGB")
    if im.size != (b.shape[1], b.shape[0]):
        im = im.resize((b.shape[1], b.shape[0]), Image.LANCZOS)
    d = np.asarray(im, np.float32)
    dy, dx = shift_estimate(b.mean(2), d.mean(2))
    d = np.roll(d, (dy, dx), axis=(0, 1))
    a = cut.getchannel("A").resize((b.shape[1], b.shape[0]))
    grown = np.asarray(a.filter(ImageFilter.MaxFilter(31))) > 20
    top, bot, left, right = figure_box(b)
    zone = np.zeros(grown.shape, bool); zone[top:bot, left:right] = True
    zone &= ~grown
    changed = np.sqrt(((b - d) ** 2).sum(2)) > 40
    return float(changed[zone].mean()) if zone.any() else 1.0


def body_bands(body: str | None):
    """0.4: (tummy y0, y1, neck y0, y1) as fractions of the height for a body in bodies.json; None = Eva's template
    fractions. Adults have their tummy and neck much higher than the children."""
    if not body or body == "girl":
        return None
    f = REPO / "app/assets/packs/core/bodies.json"
    b = next((x for x in json.loads(f.read_text())["bodies"] if x["id"] == body), None) if f.exists() else None
    if not b:
        return None
    L = {k: v["y"] / 2048 for k, v in b["lines"].items()}
    ch, wa, chin, sh = L["chest"], L["waist"], L["chin"], L["shoulders"]
    return (ch + 0.45 * (wa - ch), wa - 0.01, chin + 0.25 * (sh - chin), chin + 0.75 * (sh - chin))


def midriff_cover(base_p: Path, cut: Image.Image, img_p: Path | None = None, body: str | None = None) -> float:
    """Share of the tummy band (fixed template fractions: y 0.47-0.55, x centre +-0.06) that is covered:
    inside the garment cut AND not skin-coloured. Skin is sampled from the neck of the generated image, so a
    bare gap under a sheer dupatta still counts as bare. figure_box() is unusable here: the template's warm
    background tint makes it return the whole canvas."""
    W, H = Image.open(base_p).size
    a = np.asarray(cut.getchannel("A").resize((W, H)))
    bb = body_bands(body)
    t0, t1, n0, n1 = bb if bb else (0.47, 0.55, 0.365, 0.38)
    ys, xs = slice(int(t0 * H), int(t1 * H)), slice(int(0.44 * W), int(0.56 * W))
    covered = a[ys, xs] > 128
    if img_p is not None:
        im = np.asarray(Image.open(img_p).convert("RGB").resize((W, H)), np.float32)
        skin = np.median(im[int(n0 * H): max(int(n1 * H), int(n0 * H) + 2), int(0.48 * W): int(0.52 * W)].reshape(-1, 3), 0)
        bare = np.linalg.norm(im[ys, xs] - skin, axis=2) < 28
        covered &= ~bare
    return float(covered.mean())


def skin_mask(im: np.ndarray, tol=30.0) -> np.ndarray:
    """Pixels close to the skin colour sampled at the neck (template fractions)."""
    H, W = im.shape[:2]
    skin = np.median(im[int(0.365 * H): int(0.38 * H), int(0.48 * W): int(0.52 * W)].reshape(-1, 3), 0)
    return np.linalg.norm(im - skin, axis=2) < tol


ARM_ZONES = [(0.0, 0.2, 0.36, 0.62), (0.64, 0.2, 1.0, 0.62)]  # x0, y0, x1, y1: beside the torso, shoulder to hand


def _mask_img(m):
    return Image.fromarray((m * 255).astype(np.uint8))


def arm_moved(base_p: Path, img_p: Path):
    """Bags must not move her arm (0.3 rule). Compares the skin in the arm zones, base vs generated:
    new  = generated arm skin farther than ~12 px from any base skin (an arm in a new place)
    lost = base arm skin farther than ~12 px from any generated skin (the arm left its place; straps/cords cost a bit)
    Calibrated on the 0.2 handheld seeds: raised arms scored new 0.02-0.12 / lost 0.15-0.41, arms kept new <= 0.05 /
    lost <= 0.04, bangles over both wrists lost 0.20. Returns (new, lost, moved)."""
    b = np.asarray(Image.open(base_p).convert("RGB"), np.float32)
    d = np.asarray(Image.open(img_p).convert("RGB").resize((b.shape[1], b.shape[0]), Image.LANCZOS), np.float32)
    dy, dx = shift_estimate(b.mean(2), d.mean(2))
    d = np.roll(d, (dy, dx), axis=(0, 1))
    clean = lambda m: np.asarray(_mask_img(m).filter(ImageFilter.MinFilter(5)).filter(ImageFilter.MaxFilter(5))) > 127
    grow = lambda m: np.asarray(_mask_img(m).filter(ImageFilter.MaxFilter(25))) > 127
    sb, sd = clean(skin_mask(b)), clean(skin_mask(d))
    gb, gd = grow(sb), grow(sd)
    H, W = sb.shape
    new = lost = area = 0
    for x0, y0, x1, y1 in ARM_ZONES:
        sl = (slice(int(y0 * H), int(y1 * H)), slice(int(x0 * W), int(x1 * W)))
        new += int((sd[sl] & ~gb[sl]).sum()); lost += int((sb[sl] & ~gd[sl]).sum()); area += int(sb[sl].sum())
    new, lost = new / max(area, 1), lost / max(area, 1)
    return new, lost, new > ARM_NEW_MAX or lost > ARM_LOST_MAX


def drop_skin(cut: Image.Image, img_p: Path) -> Image.Image:
    """A bag cut never carries skin: removes skin-coloured pixels (a moved hand or arm) from the alpha."""
    im = np.asarray(Image.open(img_p).convert("RGB").resize(cut.size, Image.LANCZOS), np.float32)
    a = np.asarray(cut.getchannel("A")).copy()
    a[skin_mask(im)] = 0
    out = cut.copy(); out.putalpha(Image.fromarray(a))
    return out


ARM_NEW_MAX, ARM_LOST_MAX = 0.06, 0.30

LIMITS = {  # (min area, max area) as a share of the canvas
    "dress": (0.06, 0.45), "hair": (0.02, 0.35), "top": (0.02, 0.2), "bottom": (0.02, 0.25), "shoes": (0.001, 0.03),
    "earrings": (0.00003, 0.004), "necklace": (0.0003, 0.01), "bangles": (0.0003, 0.012), "hairacc": (0.0005, 0.03),
    "handheld": (0.001, 0.04), "bag": (0.001, 0.06), "anklet": (0.0002, 0.006), "watch": (0.0001, 0.004), "makeuplid": (0.00005, 0.004), "makeupblush": (0.0002, 0.008),
    "makeuplip": (0.00005, 0.003), "sticker": (0.00002, 0.003),
}


def bottom_only(cut: Image.Image, img_p: Path):
    """Bottoms: the local model often recolours the innerwear camisole (or adds a top, socks, sleeves) while drawing
    the skirt or trousers; the parser calls those upper-clothes/arms/legs. Keep only skirt, pants, dress and belt
    pixels (grown a little for soft edges), so a bottom never paints over the top or the base above the waist."""
    from segment import labels
    lab = labels(img_p, size=cut.size)
    keep = np.isin(lab, [5, 6, 7, 8])
    keep = np.asarray(Image.fromarray((keep * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(5))) > 127
    a = np.asarray(cut.getchannel("A")).astype(np.float32) * keep
    out = cut.copy(); out.putalpha(Image.fromarray(a.astype(np.uint8)))
    return out, float((a > 127).mean())


def below_chin(cut: Image.Image, base_p: Path) -> Image.Image:
    """0.3 model items: the new models wear their own hair (no hairstyles yet) and the generator keeps redrawing the
    hair cap and the face, which the cut then picks up. Nothing but head items belongs above the chin."""
    from segment import labels
    lab = labels(base_p, size=cut.size)
    # the parser's "face" runs down the neck to the shoulders; the chin sits ~4% of the height above the top edge
    # of the innerwear vest/camisole
    rows = np.nonzero((lab == 4).any(1))[0]
    if not len(rows):
        return cut
    chin = int(rows.min() - 0.04 * lab.shape[0])
    a = np.asarray(cut.getchannel("A")).copy(); a[:chin] = 0
    out = cut.copy(); out.putalpha(Image.fromarray(a))
    return out


HEAD_ITEMS = {"hair", "hairacc", "earrings", "sticker", "stickers", "eyewear", "necklace", "makeup"}


def category(iid: str) -> str:
    iid = iid.split("__", 1)[-1]  # model starter items are "<model>__<item id>"
    if iid.startswith("hair_"):
        return "hair"
    if iid.startswith(("makeup_", "facepaint_")):  # 0.4 face looks: keep the head, low threshold
        return "makeup"
    if iid.startswith("hairacc_"):                # 0.4 bunny head pieces
        return "hairacc"
    return iid.split("_")[1]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--jobs", required=True, type=Path)
    ap.add_argument("--only", default="")
    ap.add_argument("--pick", action="append", default=[], help="id=seed: override the automatic pick")
    a = ap.parse_args()
    spec = json.loads((REPO / a.jobs).read_text(encoding="utf-8"))
    gen = REPO / "art-src/gen" / spec["name"]
    only = {s for s in a.only.split(",") if s}
    forced = dict(p.split("=") for p in a.pick)
    picks_p = REPO / "art-src/export" / f"picks_{spec['name']}.json"
    picks = json.loads(picks_p.read_text(encoding="utf-8")) if picks_p.exists() else {}
    tiles = []
    for job in spec["jobs"]:
        iid = job["id"]
        if only and iid not in only:
            continue
        base = REPO / job["base"]
        cat = category(iid)
        lo, hi = LIMITS.get(cat, (0.0005, 0.5))
        cands = []
        for seed in job["seeds"]:
            p = gen / f"{iid}_s{seed}.png"
            if not p.exists():
                continue
            notes = []
            try:
                if job["kind"] == "diff":
                    thr = 12.0 if cat.startswith("makeup") else 26.0
                    cut, cov = diff_cut(base, p, job["region"], thr,
                                        drop_head=cat not in HEAD_ITEMS, drop_hair=cat == "makeup")
                else:
                    cut, cov = extract(base, p, kind=job["kind"], floor_cut=0.02 if cat == "dress" else 0.04)
                    if cat == "bottom":
                        cut, cov = bottom_only(cut, p)
            except ValueError as e:
                cands.append({"seed": seed, "penalty": 99, "notes": [str(e)], "cut": None}); continue
            if "__" in iid and cat not in HEAD_ITEMS:
                cut = below_chin(cut, base)
            pen = 0.0
            dr = drift(base, p, cut); pen += dr * 10
            notes.append(f"drift {dr:.3f}")
            if not lo <= cov <= hi:
                pen += 5; notes.append(f"area {cov:.4f} outside {lo}-{hi}")
            if job.get("armcheck"):
                new, lost, moved = arm_moved(base, p); notes.append(f"arm new {new:.3f} lost {lost:.3f}")
                if moved:
                    pen += 20; notes.append("ARM MOVED")
                cut = drop_skin(cut, p)
            if cat == "bottom":
                al = np.asarray(cut.getchannel("A")) > 127
                h = al.shape[0]
                al[: int(0.45 * h)] = False  # nothing of a bottom belongs at chest height: trim it
                a2 = np.asarray(cut.getchannel("A")).copy(); a2[: int(0.45 * h)] = 0
                cut = cut.copy(); cut.putalpha(Image.fromarray(a2))
                hi_share = al[: int(0.5 * h)].sum() / max(1, al.sum())
                pen += 10 * hi_share; notes.append(f"above waist {hi_share:.2f}")
            if cat in ("dress", "top") and not iid.startswith("bunny__"):  # the tummy check is for people
                mc = midriff_cover(base, cut, p, (job.get("bodies") or [None])[0]); notes.append(f"midriff {mc:.2f}")
                if mc < 0.85:
                    pen += 20; notes.append("MIDRIFF")
            cands.append({"seed": seed, "penalty": round(pen, 4), "notes": notes, "cut": cut, "cov": cov})
        if not cands:
            print(f"{iid}: no images yet"); continue
        ok = [c for c in cands if c["cut"] is not None]
        best = min(ok, key=lambda c: c["penalty"]) if ok else None
        if iid in forced:
            best = next(c for c in cands if str(c["seed"]) == forced[iid])
        if best is None or (best["penalty"] >= 20 and iid not in forced):  # a hand pick overrides the checks
            print(f"{iid}: NO USABLE SEED", [(c['seed'], c['notes']) for c in cands])
            picks[iid] = {"seed": None, "notes": "no usable seed"}
        else:
            out = REPO / "art-src/items" / iid / "main.png"
            out.parent.mkdir(parents=True, exist_ok=True)
            best["cut"].save(out)
            picks[iid] = {"seed": best["seed"], "penalty": best["penalty"], "notes": best["notes"],
                          "source": f"art-src/gen/{spec['name']}/{iid}_s{best['seed']}.png", "job": {
                              k: job[k] for k in ("kind", "name", "tags", "base") if k in job}}
            print(f"{iid}: seed {best['seed']}  pen {best['penalty']}  {', '.join(best['notes'])}")
        tiles.append((iid, cands, best))
    picks_p.parent.mkdir(parents=True, exist_ok=True)
    picks_p.write_text(json.dumps(picks, indent=1), encoding="utf-8")
    sheet(tiles, REPO / "art-src/review" / f"picks_{spec['name']}.jpg")


def sheet(tiles, out: Path, tw=180, th=330):
    if not tiles:
        return
    cols = max(len(c) for _, c, _ in tiles)
    W, H = cols * tw + 200, len(tiles) * th
    S = Image.new("RGB", (W, H), (245, 243, 248)); dr = ImageDraw.Draw(S)
    for r, (iid, cands, best) in enumerate(tiles):
        dr.text((6, r * th + 6), iid, fill=(40, 20, 60))
        for c_i, c in enumerate(cands):
            x, y = 200 + c_i * tw, r * th
            if c["cut"] is not None:
                im = c["cut"]
                bb = im.getchannel("A").getbbox() or (0, 0, im.width, im.height)
                crop = im.crop(bb); crop.thumbnail((tw - 10, th - 40))
                bg = Image.new("RGB", crop.size, (255, 255, 255)); bg.paste(crop, mask=crop.getchannel("A"))
                S.paste(bg, (x + 5, y + 5))
            col = (30, 160, 60) if c is best else ((200, 40, 40) if c["penalty"] >= 20 else (150, 150, 160))
            dr.rectangle([x + 2, y + 2, x + tw - 3, y + th - 3], outline=col, width=4 if c is best else 1)
            dr.text((x + 6, y + th - 32), f"s{c['seed']} pen {c['penalty']}", fill=(20, 20, 20))
            dr.text((x + 6, y + th - 18), (c["notes"][-1] if c["notes"] else "")[:28], fill=(90, 30, 30))
    out.parent.mkdir(parents=True, exist_ok=True)
    S.save(out, quality=88)
    print("sheet", out)


if __name__ == "__main__":
    main()
