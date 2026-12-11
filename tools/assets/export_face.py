"""Face sub-layers for the living face (ARCHITECTURE 5.1, ASSET_MANIFEST face layers).

Each expression state is a Qwen edit of the locked base (tools/artgen/jobs/06_face_states.json) in which only
the eyes and/or mouth change. This tool:
  1. scales the state image to template space exactly like the base (export_base.py),
  2. aligns it to the base (integer shift that best matches the face outside the eyes and mouth),
  3. finds the changed area by difference inside the face mask (parser face label), in the eye boxes and in the
     mouth area, and cuts only that out, with a feathered edge,
  4. matches its colour to the base along the cut edge,
  5. writes a small trimmed WebP + its region map (same rules as the base, tools/assets/recolor.py).

Usage:
  uv run tools/assets/export_face.py --app app --labels art-src/template/base_haircap_v1.seg.png \
      --state eyes:closed=art-src/gen/06_face_states/face_eyes_closed_s1.png \
      --state eyes:giggle=... --state mouth:giggle=... --state mouth:bigsmile=...
Writes app/assets/avatar/core_face_01__<channel>_<state>.webp (+ _region.webp) and art-src/export/core/_face.json.
"""
import argparse, json, os, sys
from pathlib import Path
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from PIL import Image, ImageFilter
from common import TEMPLATE_W, TEMPLATE_H
from export_item import trim
import recolor as rc

FACE_ID = "01"
Z = {"eyes": 500, "mouth": 535}
FEATHER = 10


def load_template_rgb(path: Path) -> np.ndarray:
    im = Image.open(path).convert("RGB").resize((TEMPLATE_W, TEMPLATE_H), Image.LANCZOS)
    return np.asarray(im).astype(float) / 255


def shift(img: np.ndarray, dx: int, dy: int) -> np.ndarray:
    return np.roll(np.roll(img, dy, 0), dx, 1)


def align(state, base, mask) -> tuple[int, int]:
    best, arg = 1e9, (0, 0)
    ys, xs = np.nonzero(mask)
    y0, y1, x0, x1 = ys.min() - 12, ys.max() + 12, xs.min() - 12, xs.max() + 12
    b = base[y0:y1, x0:x1]; m = mask[y0:y1, x0:x1]
    for dy in range(-10, 11):
        for dx in range(-10, 11):
            s = shift(state, dx, dy)[y0:y1, x0:x1]
            err = np.abs(s - b).sum(-1)[m].mean()
            if err < best:
                best, arg = err, (dx, dy)
    return arg


def box_mask(shape, box) -> np.ndarray:
    m = np.zeros(shape, bool)
    x0, y0, x1, y1 = box
    m[max(y0, 0):y1, max(x0, 0):x1] = True
    return m


def feather(mask: np.ndarray) -> np.ndarray:
    """1 inside, smooth falloff to 0 over FEATHER px outside the mask edge."""
    grown = rc._grow(mask, FEATHER // 2)
    a = np.asarray(Image.fromarray((grown * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(FEATHER / 3)))
    return np.maximum(a / 255, mask.astype(float))


def mouth_box(state, base, face, eyes) -> tuple[int, int, int, int]:
    """Bounding box of the changed pixels below the nose, in the middle of the face."""
    eye_bottom = max(e[3] for e in eyes)
    eye_h = eyes[0][3] - eyes[0][1]
    cx = (eyes[0][2] + eyes[1][0]) // 2
    zone = np.zeros(face.shape, bool)
    zone[eye_bottom + int(0.3 * eye_h):, cx - int(1.3 * eye_h):cx + int(1.3 * eye_h)] = True
    diff = np.abs(state - base).sum(-1) > 0.22
    d = rc._shrink(diff & zone & face, 1)
    d = rc._grow(d, 1)
    ys, xs = np.nonzero(d)
    m = 14
    return int(xs.min() - m), int(ys.min() - m), int(xs.max() + m), int(ys.max() + m)


def mouth_keep(rgb, box) -> np.ndarray:
    """Teeth and the inside of the mouth (incl. tongue) keep their painted colours; lips follow the skin."""
    y = rgb @ rc.LUMA
    _, sat = rc.hsv(rgb)
    sub = box_mask(y.shape, box)
    teeth = (sat < 0.22) & (y > 0.6) & sub
    inside = (y < 0.33) & sub
    pts = np.argwhere(teeth | inside)
    if (teeth.sum() < 40) or len(pts) < 3:
        return np.zeros(y.shape, bool)
    return rc._hull_mask(pts, y.shape)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--app", required=True, type=Path)
    ap.add_argument("--labels", required=True, type=Path)
    ap.add_argument("--export", type=Path, default=Path("art-src/export/core"))
    ap.add_argument("--state", action="append", required=True, help="channel:state=path")
    ap.add_argument("--review", type=Path, default=Path("art-src/review/face_layers.png"))
    a = ap.parse_args()
    assets = a.app / "assets"
    base_entry = json.loads((a.export / "_base.json").read_text(encoding="utf-8"))
    geo = np.load(a.export / "_face_geometry.npz")
    eyes = [tuple(int(v) for v in e) for e in geo["eyes"]]
    hair_ref = (geo["href"], geo["sref"])

    canvas = Image.new("RGBA", (TEMPLATE_W, TEMPLATE_H))
    canvas.paste(Image.open(assets / base_entry["file"]).convert("RGBA"), tuple(base_entry["offset"]))
    base_rgba = np.asarray(canvas)
    base = base_rgba[..., :3].astype(float) / 255
    labels = np.asarray(Image.open(a.labels).resize((TEMPLATE_W, TEMPLATE_H), Image.NEAREST))
    # the parser labels the eyes as 'sunglasses' (3) and leaves holes at the mouth: fill the face outline
    face = rc._fill_holes((labels == 11) | (labels == 3))

    m = 12
    eye_boxes = [(x0 - m, y0 - m, x1 + m, y1 + m) for x0, y0, x1, y1 in eyes]
    eye_area = box_mask(face.shape, eye_boxes[0]) | box_mask(face.shape, eye_boxes[1])
    eye_bottom = max(e[3] for e in eyes)
    lower = np.zeros_like(face); lower[eye_bottom + 40:] = True
    # alignment reference: face + hair outline, minus the eyes and the whole lower face (mouth, cheeks change)
    ref_mask = rc._grow(face | (labels == 2), 4) & ~rc._grow(eye_area, 10) & ~lower

    parts, previews = [], []
    for spec in a.state:
        chan_state, path = spec.split("=", 1)
        channel, state = chan_state.split(":")
        state_rgb = load_template_rgb(Path(path))
        dx, dy = align(state_rgb, base, ref_mask)
        state_rgb = shift(state_rgb, dx, dy)
        if channel == "eyes":
            cut = eye_area.copy()
            box = (min(b[0] for b in eye_boxes), min(b[1] for b in eye_boxes),
                   max(b[2] for b in eye_boxes), max(b[3] for b in eye_boxes))
        else:
            box = mouth_box(state_rgb, base, face, eyes)
            cut = box_mask(face.shape, box)
        cut &= rc._grow(face, 2)
        alpha = feather(rc._shrink(cut, FEATHER)) * cut
        # colour match along the edge ring (skin on both sides): remove the edit's overall tint shift
        ring = cut & ~rc._shrink(cut, FEATHER) & face
        offset = np.median(state_rgb[ring] - base[ring], 0)
        state_rgb = np.clip(state_rgb - offset * (1 - 0.0), 0, 1)
        # region map with the base's rules and geometry
        sw, hw, lw, _, _ = rc.region_map(state_rgb, labels, (alpha > 0).astype(np.uint8) * 255, eyes=eyes,
                                         face_mask=face, hair_ref=hair_ref)
        if channel == "mouth":
            keep = mouth_keep(state_rgb, box)
            sw = np.where(keep, 0, sw)
        rgba = np.dstack([state_rgb * 255, alpha * 255]).round().astype(np.uint8)
        im = Image.fromarray(rgba, "RGBA")
        cropped, off, size = trim(im)
        name = f"core_face_{FACE_ID}__{channel}_{state}"
        rel = f"avatar/{name}.webp"
        cropped.save(assets / rel, "WEBP", lossless=True, exact=True)
        reg = rc.region_image(sw, hw, lw).crop((off[0], off[1], off[0] + size[0], off[1] + size[1]))
        reg_rel = f"avatar/{name}_region.webp"
        reg.save(assets / reg_rel, "WEBP", lossless=True, exact=True)
        parts.append({"channel": channel, "state": state, "file": rel, "region": reg_rel, "offset": list(off),
                      "size": list(size), "z": Z[channel], "group": "head", "source": Path(path).as_posix(),
                      "alignShift": [dx, dy]})
        comp = Image.fromarray(base_rgba, "RGBA").copy()
        comp.alpha_composite(im)
        previews.append((f"{channel}:{state} shift {dx},{dy}", comp.crop((300, 300, 724, 720))))
        print(f"{name}: shift ({dx},{dy}), colour offset {np.round(offset * 255, 1)}, box {box}, size {size}")

    face_json = {"id": f"face_{FACE_ID}", "parts": parts,
                 "note": "eyes:half is drawn as eyes:closed at 55% opacity (generated half-lids all closed fully)"}
    (a.export / "_face.json").write_text(json.dumps(face_json, indent=2), encoding="utf-8")
    from PIL import ImageDraw
    sheet = Image.new("RGB", (424 * (len(previews) + 1), 440), (255, 247, 242))
    sheet.paste(Image.fromarray(base_rgba, "RGBA").crop((300, 300, 724, 720)).convert("RGB"), (0, 0))
    ImageDraw.Draw(sheet).text((6, 424), "base (open, smile)", fill=(61, 35, 80))
    for k, (label, im) in enumerate(previews, 1):
        bg = Image.new("RGBA", im.size, (255, 247, 242, 255)); bg.alpha_composite(im)
        sheet.paste(bg.convert("RGB"), (424 * k, 0))
        ImageDraw.Draw(sheet).text((424 * k + 6, 424), label, fill=(61, 35, 80))
    sheet.save(a.review)
    print("wrote", a.export / "_face.json", a.review)


if __name__ == "__main__":
    main()
