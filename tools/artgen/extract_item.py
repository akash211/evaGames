"""Cut a generated item out of a "dressed template" image by comparing it with the bare template.

The edit jobs keep pose, face and background fixed, so the pixels that changed are the item.
Output is a full-canvas RGBA PNG at master size (2048x4096), ready for tools/assets/export_item.py.
Always review the result: hands, hair strands and skin hidden by the item may need a manual touch-up.

Usage:
  uv run tools/artgen/extract_item.py --template art-src/template/template_v1.png \
      --dressed art-src/gen/02_spike_items/in_dress_lehenga_peacock_s3.png \
      --out art-src/items/in_dress_lehenga_peacock/main.png [--threshold 28] [--grow 3]
"""
import argparse, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

MASTER = (2048, 4096)


def shift_estimate(a: np.ndarray, b: np.ndarray):
    """Phase correlation on greyscale; returns (dy, dx) to move b onto a."""
    fa, fb = np.fft.fft2(a), np.fft.fft2(b)
    r = fa * np.conj(fb)
    r /= np.abs(r) + 1e-9
    c = np.abs(np.fft.ifft2(r))
    dy, dx = np.unravel_index(np.argmax(c), c.shape)
    h, w = a.shape
    if dy > h // 2: dy -= h
    if dx > w // 2: dx -= w
    return int(dy), int(dx)


def largest_components(mask: np.ndarray, keep_ratio=0.02, min_frac=0.0):
    """Drop specks: keep connected regions larger than keep_ratio of the biggest one
    and larger than min_frac of the whole mask's area."""
    try:
        from scipy import ndimage
        lab, cur = ndimage.label(mask)
        if cur == 0:
            return mask
        sizes = np.bincount(lab.ravel())
        sizes[0] = 0
        big, total = sizes.max(), sizes.sum()
        keep = np.nonzero((sizes >= big * keep_ratio) & (sizes >= total * min_frac) & (sizes > 0))[0]
        return np.isin(lab, keep)
    except ImportError:
        pass
    from collections import deque
    h, w = mask.shape
    lab = np.zeros((h, w), np.int32); sizes = [0]; cur = 0
    for y, x in zip(*np.nonzero(mask)):
        if lab[y, x]: continue
        cur += 1; q = deque([(y, x)]); lab[y, x] = cur; n = 0
        while q:
            cy, cx = q.popleft(); n += 1
            for ny, nx in ((cy+1,cx),(cy-1,cx),(cy,cx+1),(cy,cx-1)):
                if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not lab[ny, nx]:
                    lab[ny, nx] = cur; q.append((ny, nx))
        sizes.append(n)
    if cur == 0: return mask
    big = max(sizes)
    total = sum(sizes)
    keep = {i for i, s in enumerate(sizes) if i and s >= big * keep_ratio and s >= total * min_frac}
    return np.isin(lab, list(keep))


def extract(template: Path, dressed: Path, kind: str = "clothes", threshold: float = 28.0, grow: int = 3,
            floor_cut: float = 0.04, max_shift: int = 12):
    """Cut the item out of `dressed` by comparing with `template`. Returns (RGBA at the template's size,
    coverage). Raises ValueError if the pose drifted by more than max_shift px."""
    from types import SimpleNamespace
    a = SimpleNamespace(template=Path(template), dressed=Path(dressed), kind=kind, threshold=threshold, grow=grow,
                        floor_cut=floor_cut)

    t = Image.open(a.template).convert("RGB")
    d = Image.open(a.dressed).convert("RGB")
    if d.size != t.size:
        d = d.resize(t.size, Image.LANCZOS)
    ta, da = np.asarray(t, np.float32), np.asarray(d, np.float32)

    dy, dx = shift_estimate(ta.mean(2), da.mean(2))
    if abs(dy) > max_shift or abs(dx) > max_shift:
        raise ValueError(f"dressed image is shifted by ({dy},{dx}) px: pose drifted, pick another seed")
    if dy or dx:
        da = np.roll(da, (dy, dx), axis=(0, 1)); print(f"aligned by ({dy},{dx})")

    diff = np.sqrt(((ta - da) ** 2).sum(2))
    mask = diff > a.threshold
    near_white = (da > 242).all(2)
    mask &= ~near_white
    tskin = None
    if a.kind != "diff":
        os.environ.setdefault("TOKENIZERS_PARALLELISM", "false")
        from segment import labels, CLOTHES, HAIR, SKIN
        lab = labels(a.dressed, size=t.size)
        if dy or dx:
            lab = np.roll(lab, (dy, dx), axis=(0, 1))
        keep = np.isin(lab, list(CLOTHES if a.kind == "clothes" else HAIR))
        # widen the parser's mask a little so soft fabric edges are not cut off
        keep = np.asarray(Image.fromarray((keep * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(5))) > 127
        if a.kind == "clothes":
            tlab = labels(a.template, size=t.size)
            tbg = tlab == 0
            tskin = np.isin(tlab, list(SKIN))
            # pale fabric (tulle, white trim) over the flat white background: use a lower threshold there
            mask |= tbg & (diff > a.threshold * 0.4) & ~(da > 250).all(2)
            rows = np.nonzero((~tbg).any(1))[0]
            top, bot = rows[0], rows[-1]
            yy = np.arange(mask.shape[0])[:, None]
            # the parser often calls bare feet "dress": at foot level, redrawn skin stays close to the template colour
            footzone = yy >= bot - 0.07 * (bot - top)
            mask &= ~(tskin & (diff < 70) & footzone)
            # feet that the edit redrew a few px off their template spot: at foot level, drop pixels that match
            # the template within a small shift (fabric and shoes do not match anything nearby)
            y0 = int(bot - 0.07 * (bot - top))
            near = np.asarray(Image.fromarray((tskin * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(25))) > 127
            tz, dz = ta[y0:], da[y0:]
            best = np.full(dz.shape[:2], 1e9, np.float32)
            for sy in range(-10, 11, 2):
                for sx in range(-10, 11, 2):
                    best = np.minimum(best, np.sqrt(((dz - np.roll(tz, (sy, sx), axis=(0, 1))) ** 2).sum(2)))
            moved = np.zeros_like(mask); moved[y0:] = best < 45
            yellowish = (da[..., 1] - da[..., 2]) > 50  # gold trim can sit close to shadowed skin; skin has a small G-B gap
            mask &= ~(moved & near & ~yellowish)
            # floor shadow under the hem: drop background pixels in the last few % of the figure height
            if a.floor_cut:
                mask &= ~(tbg & (yy >= bot - a.floor_cut * (bot - top)))
            mask &= keep
        else:
            mask = keep & ~(da > 232).all(2)
    m = Image.fromarray((mask * 255).astype(np.uint8))
    if a.grow:
        k = a.grow * 2 + 1
        m = m.filter(ImageFilter.MaxFilter(k)).filter(ImageFilter.MinFilter(k))  # close holes
    if a.kind == "hair":
        m = m.filter(ImageFilter.MinFilter(3))  # trim the light halo where hair meets the background
    mask = largest_components(np.asarray(m) > 127)
    if tskin is not None:
        # fill enclosed holes (sparkles, highlights) unless they sit on template skin, e.g. a keyhole neckline
        inv = Image.fromarray(((~mask) * 255).astype(np.uint8)).convert("L")
        ImageDraw.floodfill(inv, (0, 0), 128)
        holes = np.asarray(inv) == 255
        mi = Image.fromarray((mask * 255).astype(np.uint8))
        closed = np.asarray(mi.filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.MinFilter(9))) > 127
        mask |= holes & (~tskin | closed)  # small pin-holes over skin are filled too
        # below the hem: thin stubs and toe bits (redrawn ankles/feet) hang under the skirt near template skin.
        # An opening removes anything thinner than ~2.5% of the canvas width; only applied near the legs/feet
        # in the bottom 15% of the figure, so hem corners over the background are untouched.
        y1 = int(bot - 0.15 * (bot - top))
        k = max(3, int(mask.shape[1] * 0.025) | 1)
        mi = Image.fromarray((mask * 255).astype(np.uint8))
        opened = np.asarray(mi.filter(ImageFilter.MinFilter(k)).filter(ImageFilter.MaxFilter(k))) > 127
        zone = np.zeros_like(mask); zone[y1:] = True
        mask &= ~(zone & near & ~opened)
        # specks: drop any piece smaller than 0.2% of the item's area
        mask = largest_components(mask, keep_ratio=0.0, min_frac=0.002)
    alpha = Image.fromarray((mask * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))

    out = Image.fromarray(da.astype(np.uint8)).convert("RGBA")
    out.putalpha(alpha)
    return out, float(mask.mean())


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--template", required=True, type=Path)
    ap.add_argument("--dressed", required=True, type=Path)
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--threshold", type=float, default=28.0, help="RGB distance that counts as changed")
    ap.add_argument("--grow", type=int, default=3, help="px to close small holes in the mask")
    ap.add_argument("--floor-cut", type=float, default=0.04,
                    help="clothes: fraction of figure height above the soles where background pixels (floor shadow) are dropped; 0 = off")
    ap.add_argument("--kind", choices=["clothes", "hair", "diff"], default="clothes",
                    help="clothes: keep changed pixels the parser calls clothing (drops redrawn face, hair, hands, feet "
                         "and any bare skin, so the innerwear always shows through gaps). hair: keep everything the "
                         "parser calls hair in the new image. diff: raw difference (old behaviour).")
    a = ap.parse_args()
    out, cov = extract(a.template, a.dressed, a.kind, a.threshold, a.grow, a.floor_cut)
    out = out.resize(MASTER, Image.LANCZOS)  # TODO Phase 0: swap for an anime-style upscaler
    a.out.parent.mkdir(parents=True, exist_ok=True)
    out.save(a.out)
    print(f"saved {a.out}  coverage {cov:.1%}")
    if cov < 0.01:
        print("WARNING: almost nothing changed; the edit may have failed")


if __name__ == "__main__":
    main()
