"""Pick and normalise the turnaround views of the base (ARCHITECTURE 4.8).

For each view the candidates (generated seeds, optionally mirrored so she faces the right way) are scored
for consistency with the front: figure height and width ratio, and colour histogram of the figure. The best
one is scaled so her height matches the front, feet on the same ground line, centred on the front's feet,
and written to art-src/template/views/base_<view>.png (same 736x1440 canvas as the front). The mirror views
(fl, l, bl) are written too, as mirrors of fr, r, br: the item edits need a base for every view.

Convention: in fr, r and br her face points to the viewer's right (she turns that way under the right arrow).

Usage:
  uv run tools/artgen/turnaround_views.py --front art-src/template/base_haircap_v1.png \
      --cand fr=art-src/gen/07_turnaround_base/base_view_fr_s1.png ... [--cand r=...:flip]
Prints the scores and the pick per view; writes a sheet to art-src/review/turnaround_base.png.
"""
import argparse, json
from pathlib import Path

import numpy as np
from PIL import Image, ImageOps

MIRROR = {"fr": "fl", "r": "l", "br": "bl"}
ORDER = ["f", "fr", "r", "br", "b", "bl", "l", "fl"]


def figure(im: Image.Image):
    a = np.asarray(im.convert("RGB")).astype(np.int16)
    lum = a @ np.array([299, 587, 114]) / 1000
    chroma = a.max(2) - a.min(2)
    m = (lum < 236) | (chroma > 22)
    rows = np.nonzero(m.sum(1) > 3)[0]
    cols = np.nonzero(m.sum(0) > 3)[0]
    top, bot = rows[0], rows[-1]
    left, right = cols[0], cols[-1]
    # feet: the lowest 6% of the figure
    fz = m[int(bot - 0.06 * (bot - top)):bot + 1]
    fx = np.nonzero(fz.any(0))[0]
    feet_cx = (fx[0] + fx[-1]) / 2
    return m, (top, bot, left, right), feet_cx


def hist(im: Image.Image, m: np.ndarray) -> np.ndarray:
    a = np.asarray(im.convert("RGB"))[m] // 32
    h = np.bincount((a[:, 0] * 64 + a[:, 1] * 8 + a[:, 2]).astype(np.int64), minlength=512).astype(np.float64)
    return h / h.sum()


def normalise(im: Image.Image, ref_box, ref_feet, size):
    m, (top, bot, left, right), feet = figure(im)
    s = (ref_box[1] - ref_box[0]) / (bot - top)
    w, h = round(im.width * s), round(im.height * s)
    big = im.convert("RGB").resize((w, h), Image.LANCZOS)
    dx = round(ref_feet - feet * s)
    dy = round(ref_box[1] - bot * s)
    canvas = Image.new("RGB", size, (255, 255, 255))
    canvas.paste(big, (dx, dy))
    return canvas, s


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--front", required=True, type=Path)
    ap.add_argument("--cand", action="append", required=True, help="view=path.png[:flip]")
    ap.add_argument("--out", type=Path, default=Path("art-src/template/views"))
    a = ap.parse_args()

    front = Image.open(a.front).convert("RGB")
    fm, fbox, ffeet = figure(front)
    fh = hist(front, fm)
    f_ratio = (fbox[3] - fbox[2]) / (fbox[1] - fbox[0])

    cands: dict[str, list] = {}
    for spec in a.cand:
        view, rest = spec.split("=", 1)
        flip = rest.endswith(":flip")
        path = Path(rest[:-5] if flip else rest)
        im = Image.open(path).convert("RGB").resize(front.size, Image.LANCZOS)
        if flip:
            im = ImageOps.mirror(im)
        norm, s = normalise(im, fbox, ffeet, front.size)
        m, box, _ = figure(norm)
        hi = np.minimum(hist(norm, m), fh).sum()          # colour consistency, 0..1
        ratio = (box[3] - box[2]) / (box[1] - box[0])
        scale_pen = abs(np.log(s))                         # big rescale = she changed size
        score = hi - 0.8 * scale_pen
        cands.setdefault(view, []).append((score, str(path) + (" (mirrored)" if flip else ""), norm,
                                           dict(hist=round(hi, 3), scale=round(s, 3), wh=round(ratio / f_ratio, 2))))

    a.out.mkdir(parents=True, exist_ok=True)
    picks = {}
    for view, cs in cands.items():
        cs.sort(key=lambda c: -c[0])
        for sc, name, _, info in cs:
            print(f"{view:3} {sc:6.3f} {info} {name}")
        best = cs[0]
        picks[view] = best[1]
        best[2].save(a.out / f"base_{view}.png")
        if view in MIRROR:
            ImageOps.mirror(best[2]).save(a.out / f"base_{MIRROR[view]}.png")
            picks[MIRROR[view]] = f"mirror of {view}"
    front.save(a.out / "base_f.png")
    (a.out / "picks.json").write_text(json.dumps(picks, indent=2), encoding="utf-8")
    sheet = Image.new("RGB", (front.width * 8 // 2, front.height // 2), (255, 255, 255))
    for i, v in enumerate(ORDER):
        p = a.out / f"base_{v}.png"
        if p.exists():
            sheet.paste(Image.open(p).resize((front.width // 2, front.height // 2)), (i * front.width // 2, 0))
    sheet.save("art-src/review/turnaround_base.png")
    print("picks:", json.dumps(picks))


if __name__ == "__main__":
    main()
