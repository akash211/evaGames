"""Gradient-map recolouring for skin and hair (ARCHITECTURE section 4.4). Shared by the asset tool and the previews.

How the app recolours a pixel (lib/engine/avatar/recolor.dart and shaders/recolor.frag do exactly this):
    Y   = 0.299 R + 0.587 G + 0.114 B           (sRGB, 0..1, straight alpha)
    src = sourcePalette[Y]                       (256x1: the painted colour of this region at brightness Y)
    dst = targetPalette[Y]                       (256x1: the wanted colour at that brightness)
    out = clamp(dst * (1 + detail * (rgb / max(src, 1/255) - 1)))   mixed with rgb by the region weight
detail = 1 for skin (= rgb * dst / src), 0.5 for hair (hair rim lights are strongly tinted).
A plain gradient map would throw away everything that is not brightness. Multiplying by dst/src keeps the
painted detail that differs from the average colour at that brightness: the rosy cheeks, the warm rim light,
the lip tint. Region weights come from a region map image (R = skin, G = hair, B = lashes) that matches the layer's size.
Lashes only ever darken: out = rgb * min(1, luma(dst) / luma(src)), so they stay darker than any skin tone.

Region rules (also used for the face sub-layers, tools/assets/export_face.py):
  skin  = face, arms and legs labels of the clothes parser (tools/artgen/segment.py), grown by 3 px to take in
          the lineart, minus innerwear labels, minus lavender pixels next to the innerwear (camisole/shorts
          colour), minus the eye openings (whites, iris stay as painted).
  lashes = lash strokes and brows: darken-only, so they stay darker than any skin tone (painted brown on fair
          skin, deeper on dark skin).
  hair  = hair label (the slicked-down cap), extended above the eyes by colour to the soft painted hairline.
"""
from __future__ import annotations

import colorsys
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

LUMA = np.array([0.299, 0.587, 0.114])
SKIN_DETAIL = 1.0
HAIR_DETAIL = 0.5
SKIN_LABELS = (11, 12, 13, 14, 15)
INNERWEAR_LABELS = (4, 5, 6, 7)  # upper-clothes, skirt, pants, dress
HAIR_LABELS = (2,)

# ART_DIRECTION 4.2 reference mids, very fair -> deep
SKIN_MIDS = ["#FBE3D6", "#F6D2BD", "#EFC1A3", "#E3AE8A", "#D29A74",
             "#BC8160", "#A16A4C", "#86543B", "#6B412E", "#4F2F22"]
# ART_DIRECTION 4.3, the first 6 of 12 (two natural darks, two natural lights, two fun colours)
HAIR_MIDS = {
    "black": ("Black", "#2A2120"),
    "darkbrown": ("Dark brown", "#4A2C1D"),
    "chestnut": ("Chestnut", "#7A4126"),
    "honey": ("Honey blonde", "#C99A55"),
    "rose": ("Rose pink", "#E48DB0"),
    "lavender": ("Lavender", "#A98CD8"),
    # 0.3: palettes only (no new art)
    "strawberry": ("Strawberry blonde", "#D98F62"),
    "burgundy": ("Deep burgundy", "#5C1F2E"),
    "caramel": ("Caramel", "#A9703F"),
    "silverlilac": ("Silver lilac", "#C9BFDD"),
}


# ---------- colour maths ----------
def hex_rgb(h: str) -> np.ndarray:
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], float) / 255


def _lin(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def _gam(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def srgb_to_oklab(rgb):
    r, g, b = np.moveaxis(_lin(np.asarray(rgb, float)), -1, 0)
    l = np.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
    m = np.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
    s = np.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
    return np.stack([0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                     1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                     0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s], -1)


def oklab_to_srgb(lab):
    L, a, b = np.moveaxis(np.asarray(lab, float), -1, 0)
    l = (L + 0.3963377774 * a + 0.2158037573 * b) ** 3
    m = (L - 0.1055613458 * a - 0.0638541728 * b) ** 3
    s = (L - 0.0894841775 * a - 1.2914855480 * b) ** 3
    return _gam(np.stack([4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                          -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                          -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s], -1))


def lch(lab):
    return lab[..., 0], np.hypot(lab[..., 1], lab[..., 2]), np.degrees(np.arctan2(lab[..., 2], lab[..., 1]))


def from_lch(L, C, h):
    r = np.radians(h)
    return np.stack([L, C * np.cos(r), C * np.sin(r)], -1)


# ---------- regions ----------
def _grow(mask: np.ndarray, px: int) -> np.ndarray:
    im = Image.fromarray((mask * 255).astype(np.uint8))
    for _ in range(px):
        im = im.filter(ImageFilter.MaxFilter(3))
    return np.asarray(im) > 127


def _shrink(mask: np.ndarray, px: int) -> np.ndarray:
    return ~_grow(~mask, px)


def hsv(rgb: np.ndarray):
    mx, mn = rgb.max(-1), rgb.min(-1)
    sat = np.where(mx > 1e-6, (mx - mn) / np.maximum(mx, 1e-6), 0)
    return mx, sat


def hue_deg(rgb: np.ndarray) -> np.ndarray:
    r, g, b = np.moveaxis(rgb, -1, 0)
    return (np.degrees(np.arctan2(np.sqrt(3) * (g - b), 2 * r - g - b)) + 360) % 360


def is_lavender(rgb: np.ndarray) -> np.ndarray:
    _, sat = hsv(rgb)
    h = hue_deg(rgb)
    return (h > 235) & (h < 330) & (sat > 0.08)


def eye_keep(rgb: np.ndarray, eyes) -> np.ndarray:
    """Pixels inside the eye boxes that keep their painted colour: the eye opening (whites, iris, pupil and
    catchlights, found as the filled cluster of white / very saturated / dark pixels) and the dark lash strokes.
    Lid skin, creases and lid shadows around them are recoloured with the skin."""
    y = rgb @ LUMA
    _, sat = hsv(rgb)
    keep = np.zeros(y.shape, bool)
    lashes = np.zeros(y.shape, bool)
    for x0, y0, x1, y1 in eyes:
        sub = (slice(y0, y1), slice(x0, x1))
        ys, ss = y[sub], sat[sub]
        # the opening = convex hull of the eye whites (+ pupil): it holds the iris, and stops under the lash
        # line, whose dark saturated strokes look like iris pixels by colour alone
        white = _largest((ss < 0.16) & (ys > 0.55))
        comps = [c for c in _components((ss < 0.16) & (ys > 0.55)) if len(c) > 30]
        pts = np.concatenate(comps + [np.argwhere(ys < 0.1)]) if comps else np.argwhere(white)
        opening = _hull_mask(pts, ys.shape)
        lash = (ys < 0.40) & ~opening
        keep[sub] = opening | lash
        lashes[sub] = lash
    return keep, lashes


def _components(m: np.ndarray):
    from collections import deque
    seen = np.zeros_like(m); H, W = m.shape; out = []
    for sy, sx in zip(*np.nonzero(m)):
        if seen[sy, sx]:
            continue
        q = deque([(sy, sx)]); seen[sy, sx] = True; pts = []
        while q:
            cy, cx = q.popleft(); pts.append((cy, cx))
            for ny, nx in ((cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)):
                if 0 <= ny < H and 0 <= nx < W and m[ny, nx] and not seen[ny, nx]:
                    seen[ny, nx] = True; q.append((ny, nx))
        out.append(np.array(pts))
    return out


def _hull_mask(pts: np.ndarray, shape) -> np.ndarray:
    """Filled convex hull of (row, col) points."""
    P = sorted(set(map(tuple, pts[:, ::-1].tolist())))  # (x, y)
    if len(P) < 3:
        return np.zeros(shape, bool)

    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    lower, upper = [], []
    for p_ in P:
        while len(lower) >= 2 and cross(lower[-2], lower[-1], p_) <= 0:
            lower.pop()
        lower.append(p_)
    for p_ in reversed(P):
        while len(upper) >= 2 and cross(upper[-2], upper[-1], p_) <= 0:
            upper.pop()
        upper.append(p_)
    im = Image.new("L", (shape[1], shape[0]))
    from PIL import ImageDraw
    ImageDraw.Draw(im).polygon(lower[:-1] + upper[:-1], fill=255)
    return np.asarray(im) > 127


def _largest(m: np.ndarray) -> np.ndarray:
    comps = _components(m)
    res = np.zeros_like(m)
    if comps:
        b = max(comps, key=len); res[b[:, 0], b[:, 1]] = True
    return res


def brows(rgb: np.ndarray, face: np.ndarray, eyes) -> np.ndarray:
    """Soft brow weight: pixels clearly darker than the forehead skin in the band above each eye."""
    y = rgb @ LUMA
    w = np.zeros(y.shape)
    for x0, y0, x1, y1 in eyes:
        h = y1 - y0
        sub = (slice(int(y0 - 0.9 * h), int(y0 + 0.05 * h)), slice(x0, x1))
        ref = np.median(y[sub][face[sub]])
        w[sub] = np.clip((ref - y[sub] - 0.05) / 0.12, 0, 1) * face[sub]
    return w


def brow_band(shape, eyes) -> np.ndarray:
    m = np.zeros(shape, bool)
    for x0, y0, x1, y1 in eyes:
        h = y1 - y0
        m[int(y0 - 0.9 * h):int(y0 + 0.05 * h), x0:x1] = True
    return m


def _fill_holes(m: np.ndarray) -> np.ndarray:
    from collections import deque
    H, W = m.shape
    outside = np.zeros_like(m)
    q = deque([(yy, xx) for yy in range(H) for xx in (0, W - 1) if not m[yy, xx]] +
              [(yy, xx) for xx in range(W) for yy in (0, H - 1) if not m[yy, xx]])
    for yy, xx in q:
        outside[yy, xx] = True
    while q:
        cy, cx = q.popleft()
        for ny, nx in ((cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)):
            if 0 <= ny < H and 0 <= nx < W and not m[ny, nx] and not outside[ny, nx]:
                outside[ny, nx] = True; q.append((ny, nx))
    return ~outside


def find_eyes(rgb: np.ndarray, face: np.ndarray) -> list[tuple[int, int, int, int]]:
    """Two eye boxes (x0, y0, x1, y1): the two biggest clusters of dark/white non-skin pixels in the face's
    upper-middle band."""
    ys, xs = np.nonzero(face)
    fy0, fy1 = ys.min(), ys.max()
    band = np.zeros_like(face)
    band[int(fy0 + 0.30 * (fy1 - fy0)):int(fy0 + 0.62 * (fy1 - fy0))] = True
    y = rgb @ LUMA
    _, sat = hsv(rgb)
    cand = face & band & ((y < 0.33) | ((sat < 0.14) & (y > 0.72)) | (sat > 0.66))
    cand = _grow(cand, 2)
    from collections import deque
    seen = np.zeros_like(cand)
    blobs = []
    H, W = cand.shape
    for sy, sx in zip(*np.nonzero(cand)):
        if seen[sy, sx]:
            continue
        q = deque([(sy, sx)]); seen[sy, sx] = True; pts = []
        while q:
            cy, cx = q.popleft(); pts.append((cy, cx))
            for ny, nx in ((cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)):
                if 0 <= ny < H and 0 <= nx < W and cand[ny, nx] and not seen[ny, nx]:
                    seen[ny, nx] = True; q.append((ny, nx))
        blobs.append(np.array(pts))
    blobs.sort(key=len, reverse=True)
    boxes = []
    for b in blobs[:2]:
        y0, x0 = b.min(0); y1, x1 = b.max(0)
        mx, my = int((x1 - x0) * 0.18), int((y1 - y0) * 0.30)
        boxes.append((int(x0 - mx), int(y0 - my), int(x1 + mx), int(y1 + my)))
    return sorted(boxes)


def region_map(rgb: np.ndarray, labels: np.ndarray, alpha: np.ndarray, eyes=None, face_mask=None,
               hair_ref=None):
    """Float weights (skin, hair) for a full template-space image. eyes/face_mask/hair_ref: pass the base's, so
    a face sub-layer is cut with exactly the same rules as the base. Returns (skin, hair, eyes, hair_ref)."""
    lab_skin = np.isin(labels, SKIN_LABELS)
    inner = np.isin(labels, INNERWEAR_LABELS)
    hair = np.isin(labels, HAIR_LABELS)
    face = labels == 11 if face_mask is None else face_mask
    if eyes is None:
        eyes = find_eyes(rgb, face)
    near_inner = _grow(inner, 6)
    # the figure's outline and rim light are often unlabelled (0): take them in up to 8 px from the skin
    rim = (labels == 0) & _grow(lab_skin, 8)
    skin = (_grow(lab_skin, 3) | rim) & ~inner & ~hair & ~(is_lavender(rgb) & near_inner) & (alpha > 0)
    eye_zone = np.zeros_like(skin)
    for x0, y0, x1, y1 in eyes:
        eye_zone[y0:y1, x0:x1] = True
    keep, lashes = eye_keep(rgb, eyes)
    skin &= ~(eye_zone & keep)
    lashes &= eye_zone & (alpha > 0)
    sw = skin.astype(float)
    hw = (hair & (alpha > 0)).astype(float)
    # The parser's hair label stops short of the hairline at the temples. Above the eyes, split face/hair
    # pixels by colour: closer to the hair colour than to the forehead skin = hair, with soft weights so the
    # painted hairline stays soft.
    lab = srgb_to_oklab(rgb)
    if hair_ref is None:
        hair_ref = (np.median(lab[hair & _shrink(hair, 4)], 0), np.median(lab[face & _shrink(face, 8)], 0))
    href, sref = hair_ref
    top = min(e[1] for e in eyes) + int(0.15 * (eyes[0][3] - eyes[0][1]))
    zone = np.zeros_like(skin); zone[:top] = True
    zone &= _grow(hair | face, 3) & ~eye_zone & ~brow_band(skin.shape, eyes) & (alpha > 0)
    dh = np.linalg.norm(lab - href, axis=-1); ds = np.linalg.norm(lab - sref, axis=-1)
    t = np.clip((ds / np.maximum(dh + ds, 1e-6) - 0.35) / 0.3, 0, 1)   # 0 = skin, 1 = hair
    hw = np.where(zone, np.maximum(hw, t), hw)
    sw = np.where(zone, np.minimum(sw, 1 - t), sw)
    sw = np.asarray(Image.fromarray((sw * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))) / 255
    hw = np.asarray(Image.fromarray((hw * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))) / 255
    # never let the blur pull weight onto innerwear
    sw = np.where(inner & ~lab_skin, 0, sw)
    hw = np.where(inner & ~hair, 0, hw)
    lw = np.asarray(Image.fromarray((lashes * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))) / 255
    lw = np.maximum(lw, brows(rgb, face, eyes))
    return sw, hw, lw, eyes, hair_ref


def region_image(sw: np.ndarray, hw: np.ndarray, lw: np.ndarray) -> Image.Image:
    arr = np.stack([sw * 255, hw * 255, lw * 255, np.full_like(sw, 255)], -1).round().astype(np.uint8)
    return Image.fromarray(arr, "RGBA")


# ---------- palettes ----------
def measure_palette(rgb: np.ndarray, weight: np.ndarray) -> np.ndarray:
    """256x3 source palette: median colour of the region per brightness bin, smoothed and filled."""
    sel = weight > 0.95
    px = rgb[sel]
    y = np.clip((px @ LUMA * 255).round().astype(int), 0, 255)
    pal = np.full((256, 3), np.nan)
    for k in range(256):
        m = y == k
        if m.sum() >= 12:
            pal[k] = np.median(px[m], 0)
    valid = np.nonzero(~np.isnan(pal[:, 0]))[0]
    lo, hi = valid.min(), valid.max()
    for c in range(3):
        pal[:, c] = np.interp(np.arange(256), valid, pal[valid, c])
    # beyond the measured range keep the chroma direction and scale brightness
    for k in range(lo):
        pal[k] = pal[lo] * (k + 0.5) / (lo + 0.5)
    for k in range(hi + 1, 256):
        t = (k - hi) / max(255 - hi, 1)
        pal[k] = pal[hi] * (1 - t) + np.ones(3) * t
    # smooth (Gaussian over bins), then pin each entry's luma to its index so src(Y) has brightness Y
    ker = np.exp(-0.5 * (np.arange(-12, 13) / 4.0) ** 2); ker /= ker.sum()
    padded = np.pad(pal, ((12, 12), (0, 0)), mode="edge")
    pal = np.stack([np.convolve(padded[:, c], ker, "valid") for c in range(3)], -1)
    target_y = (np.arange(256) + 0.5) / 256
    pal = pal * (target_y / np.maximum(pal @ LUMA, 1e-4))[:, None]
    return np.clip(pal, 0, 1)


def derive_palette(src: np.ndarray, src_mid: np.ndarray, dst_mid: np.ndarray, kind: str) -> np.ndarray:
    """Target palette: the source's shading curve moved onto a new mid colour in OKLab.
    Lightness differences keep their shape (slightly compressed for darker targets), chroma scales with the
    target's chroma, hue rotates to the target's. For skin, shadows get warmer (redder, a bit more chroma) and
    are kept away from grey/green, as ART_DIRECTION 4.2 asks."""
    sL, sC, sh = lch(srgb_to_oklab(src))
    mL, mC, mh = lch(srgb_to_oklab(src_mid))
    tL, tC, th = lch(srgb_to_oklab(dst_mid))
    ratio = tL / mL
    g = min(1.0, (0.55 if kind == "skin" else 0.6) + 0.45 * ratio)
    L = tL + (sL - mL) * g
    if kind == "skin":
        # shadows scale with the target (a ratio, not a fixed step), so deep tones keep warm, readable shadows
        # instead of sinking to black
        L = np.where(sL < mL, tL * np.power(np.clip(sL / mL, 1e-3, 1), 0.8), L)
    L = np.where(L > 0.93, 0.93 + (L - 0.93) * 0.35, L)
    C = sC * (tC / max(mC, 1e-4))
    h = sh + (th - mh)
    if kind == "skin":
        d = np.clip((mL - sL) / 0.25, 0, 1)        # 0 at mid, 1 in deep shadow
        C = C * (1 + 0.25 * d)
        h = h - 7 * d                               # shadows lean red, never green
        C = np.maximum(C, 0.045 * np.clip(L / 0.35, 0, 1))  # keep chroma: no grey shadows
        C = np.minimum(C, 0.22 * L)                 # ...but no clipped red-black in the deepest lines
        h = np.clip(h, 35, 75)
        hi = np.clip((sL - mL) / 0.2, 0, 1)         # highlights: a touch peachy, not white-grey
        C = np.maximum(C, 0.03 * (1 - hi * 0.5))
    else:
        # hair: keep the target hue (a painted rim light that is yellow on brown hair would turn lime on blonde),
        # and let highlights lose some chroma so they read as shine, not a second colour
        h = th + np.clip((sh - mh) * 0.35, -12, 12)
        hi = np.clip((sL - mL) / 0.3, 0, 1)
        C = C * (1 - 0.45 * hi)
    lab = from_lch(np.clip(L, 0.02, 0.985), np.maximum(C, 0), h)
    return np.clip(oklab_to_srgb(lab), 0, 1)


def save_palette(pal: np.ndarray, out: Path):
    out.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray((pal[None] * 255).round().astype(np.uint8), "RGB").save(out)


def load_palette(path: Path) -> np.ndarray:
    return np.asarray(Image.open(path).convert("RGB"))[0].astype(float) / 255


def recolor(rgba: np.ndarray, sw: np.ndarray, hw: np.ndarray, skin_src, skin_dst, hair_src=None, hair_dst=None,
            lw=None):
    """CPU reference of the app shader. rgba uint8 straight alpha; returns uint8 rgba."""
    rgb = rgba[..., :3].astype(float) / 255

    def lookup(r, pal):
        y = np.clip(r @ LUMA, 0, 1)
        idx = y * 255
        i0 = np.floor(idx).astype(int); i1 = np.minimum(i0 + 1, 255); f = (idx - i0)[..., None]
        return pal[i0] * (1 - f) + pal[i1] * f

    def apply(r, src, dst, detail):
        d = lookup(r, dst)
        return np.clip(d * (1 + detail * (r / np.maximum(lookup(r, src), 1 / 255) - 1)), 0, 1)

    out = rgb
    if skin_dst is not None:
        out = out + (apply(rgb, skin_src, skin_dst, SKIN_DETAIL) - out) * sw[..., None]
        if lw is not None:
            # lashes: darken only, by the skin's brightness ratio, so they stay darker than deep skin tones
            k = np.minimum(1, (lookup(rgb, skin_dst) @ LUMA) / np.maximum(lookup(rgb, skin_src) @ LUMA, 1 / 255))
            out = out + (rgb * k[..., None] - out) * lw[..., None]
    if hair_dst is not None:
        out = out + (apply(rgb, hair_src, hair_dst, HAIR_DETAIL) - out) * hw[..., None]
    res = rgba.copy()
    res[..., :3] = (out * 255).round().astype(np.uint8)
    return res


def palette_entry(pid, name, file, pal):
    """JSON entry with swatch colours (shadow, mid, light) for the picker tiles."""
    def hx(c):
        return "#" + "".join(f"{int(round(v * 255)):02X}" for v in c)
    return {"id": pid, "name": name, "file": file, "swatch": [hx(pal[95]), hx(pal[165]), hx(pal[215])]}


def dumps(obj) -> str:
    return json.dumps(obj, indent=2)
