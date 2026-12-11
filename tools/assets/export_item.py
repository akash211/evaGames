"""Export one wardrobe item from full-canvas master PNGs into app assets.

Each master part is a PNG at master (2048x4096) or template (1024x2048) size,
painted in place on the body template with transparency everywhere else.

Usage:
  uv run tools/assets/export_item.py --app app --id in_dress_lehenga_peacock \
      --part main=path/to/main.png [--part back=...] [--z 322] [--tags festive,royal]

Writes trimmed WebP parts + a 256px thumbnail and prints the pack.json entry.
"""
import argparse, json, sys
from pathlib import Path
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from PIL import Image
import numpy as np
from common import (HIDE_IN_VIEWS_SLOTS, TEMPLATE_W, TEMPLATE_H, MASTER_W, MASTER_H, THUMB,
                    CATEGORY_TO_SLOT, COLLECTIONS, band_for, MIN_WARDROBE_Z)

PAD = 2
GENERATOR_CANVASES = {(896, 1792), (736, 1440)}  # template_v1, base_haircap_v1


def load_template_space(path: Path) -> Image.Image:
    im = Image.open(path).convert("RGBA")
    if im.size == (MASTER_W, MASTER_H):
        im = im.resize((TEMPLATE_W, TEMPLATE_H), Image.LANCZOS)
    elif im.size in GENERATOR_CANVASES:
        # full-canvas cut at the generator's resolution (autopick / makeup_cut): stretch to template space exactly
        # like extract_item.py's CLI stretches to master, which is how the base and the 0.1 items were placed
        im = im.resize((TEMPLATE_W, TEMPLATE_H), Image.LANCZOS)
    elif im.size != (TEMPLATE_W, TEMPLATE_H):
        sys.exit(f"{path}: size {im.size} is neither master, template nor a generator canvas size")
    return im


def trim(im: Image.Image):
    a = np.asarray(im)[:, :, 3]
    ys, xs = np.nonzero(a > 2)
    if len(xs) == 0:
        sys.exit("part is fully transparent")
    x0, y0 = max(xs.min() - PAD, 0), max(ys.min() - PAD, 0)
    x1, y1 = min(xs.max() + 1 + PAD, im.width), min(ys.max() + 1 + PAD, im.height)
    return im.crop((x0, y0, x1, y1)), (int(x0), int(y0)), (int(x1 - x0), int(y1 - y0))


def save_webp(im: Image.Image, out: Path):
    out.parent.mkdir(parents=True, exist_ok=True)
    # Large painted fabrics: high-quality lossy; small line-heavy parts: lossless.
    if im.width * im.height > 300_000:
        im.save(out, "WEBP", quality=90, method=6, exact=True)
    else:
        im.save(out, "WEBP", lossless=True, method=6, exact=True)


def thumb_box(alpha: np.ndarray):
    """Box (x0, y0, x1, y1) of what the thumbnail should show (0.3 fix: shoes, earrings and bangles were tiny).
    Ignores specks (components under 3% of the biggest, or fainter than alpha 40), and for items made of pieces far
    apart (two earrings, a bangle on each wrist) shows only the biggest cluster when the pieces would leave the
    tile mostly empty (the biggest cluster covers under 45% of the whole box)."""
    from scipy import ndimage
    solid = alpha > 40
    lab, n = ndimage.label(solid)
    if n == 0:
        ys, xs = np.nonzero(alpha > 2)
        return xs.min(), ys.min(), xs.max() + 1, ys.max() + 1
    sizes = np.bincount(lab.ravel()); sizes[0] = 0
    keep = sizes >= sizes.max() * 0.03
    mask = keep[lab]
    # clusters: pieces closer than 48 px belong together (a pair of shoes, a jhumka's bell and stud)
    near, k = ndimage.label(ndimage.binary_dilation(mask, iterations=24))
    near = np.where(mask, near, 0)
    weights = np.bincount(near.ravel()); weights[0] = 0
    ys, xs = np.nonzero(mask)
    x0, y0, x1, y1 = xs.min(), ys.min(), xs.max() + 1, ys.max() + 1
    if k > 1:
        cy, cx = np.nonzero(near == weights.argmax())
        c0, c1, c2, c3 = cx.min(), cy.min(), cx.max() + 1, cy.max() + 1
        if (c2 - c0) * (c3 - c1) < 0.45 * (x1 - x0) * (y1 - y0):
            x0, y0, x1, y1 = c0, c1, c2, c3
    return int(x0), int(y0), int(x1), int(y1)


def make_thumb(full_parts: list[Image.Image]) -> Image.Image:
    comp = Image.new("RGBA", (TEMPLATE_W, TEMPLATE_H))
    for p in full_parts:
        comp.alpha_composite(p)
    x0, y0, x1, y1 = thumb_box(np.asarray(comp)[:, :, 3])
    pad = max(4, int(0.04 * max(x1 - x0, y1 - y0)))
    cropped = comp.crop((max(0, x0 - pad), max(0, y0 - pad), min(TEMPLATE_W, x1 + pad), min(TEMPLATE_H, y1 + pad)))
    s = THUMB * 0.88 / max(cropped.size)
    cropped = cropped.resize((max(1, round(cropped.width * s)), max(1, round(cropped.height * s))), Image.LANCZOS)
    thumb = Image.new("RGBA", (THUMB, THUMB))
    # soft contact shadow
    sh = Image.new("RGBA", (THUMB, THUMB))
    sx, sy = (THUMB - cropped.width) // 2, (THUMB - cropped.height) // 2
    shadow_alpha = cropped.getchannel("A").point(lambda v: v * 0.08)
    sh.paste(Image.new("RGBA", cropped.size, (60, 30, 70, 255)), (sx + 3, sy + 5), shadow_alpha)
    thumb.alpha_composite(sh)
    thumb.alpha_composite(cropped, (sx, sy))
    return thumb


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--app", required=True, type=Path)
    ap.add_argument("--id", required=True)
    ap.add_argument("--part", action="append", required=True, help="name=path.png")
    ap.add_argument("--z", type=int)
    ap.add_argument("--tags", default="")
    ap.add_argument("--name", default="")
    ap.add_argument("--bodies", default="", help="0.3 models this item is drawn for, e.g. girl11 (default: girl)")
    ap.add_argument("--split-y", type=int, help="hair only: template-space row; hair below it becomes the 'back' part")
    ap.add_argument("--out-json", type=Path, help="also write the entry to this file")
    a = ap.parse_args()

    if a.id.startswith("hair_"):
        # hairstyles live in assets/hair as core_hair_<hairid>__<part>.webp (ASSET_MANIFEST section 5)
        collection, slot, folder, stem = "core", "hair", "hair", "core_" + a.id
    else:
        collection, category = a.id.split("_")[:2]
        if collection not in COLLECTIONS or category not in CATEGORY_TO_SLOT:
            sys.exit(f"bad id {a.id}: see ASSET_MANIFEST.md section 5")
        slot, folder, stem = CATEGORY_TO_SLOT[category], f"wardrobe/{collection}", a.id

    specs = []
    for spec in a.part:
        pname, path = spec.split("=", 1)
        specs.append((pname, load_template_space(Path(path))))
    if a.split_y is not None:
        # one full hair image -> back (below split_y, drawn behind the body) + front (the rest)
        if len(specs) != 1:
            sys.exit("--split-y needs exactly one --part")
        full = specs[0][1]
        arr = np.asarray(full).copy()
        back = arr.copy(); back[:a.split_y, :, 3] = 0
        front = arr.copy(); front[a.split_y:, :, 3] = 0
        specs = [("front", Image.fromarray(front))]
        if (back[:, :, 3] > 2).sum() > 500:
            specs.insert(0, ("back", Image.fromarray(back)))

    entry_parts, fulls = [], []
    for pname, full in specs:
        fulls.append(full)
        lo, hi = band_for(slot, pname)
        z = a.z if a.z is not None and lo <= a.z <= hi else lo + 2
        if 200 <= z < MIN_WARDROBE_Z:
            sys.exit(f"z {z} is reserved for body/innerwear (200-219)")
        cropped, off, size = trim(full)
        rel = f"{folder}/{stem}__{pname}.webp"
        save_webp(cropped, a.app / "assets" / rel)
        entry_parts.append({"part": pname, "file": rel, "offset": list(off),
                            "size": list(size), "z": z,
                            "group": "head" if slot in {"earrings", "hairAcc", "eyewear", "sticker", "hair", "makeupLid", "makeupBlush", "makeupLip"} else "body"})
    thumb_rel = f"{folder}/{stem}__thumb.webp"
    save_webp(make_thumb(fulls), a.app / "assets" / thumb_rel)

    entry = {"id": a.id, "collection": collection, "slot": slot,
             "name": a.name or a.id.split("_", 2)[2].replace("_", " ").title(),
             "parts": entry_parts, "thumb": thumb_rel,
             "tags": [t for t in a.tags.split(",") if t]}
    bodies = [b for b in a.bodies.split(",") if b]
    if bodies and bodies != ["girl"]:
        entry["bodies"] = bodies
    if slot in HIDE_IN_VIEWS_SLOTS:
        entry["hideInViews"] = True
    print(json.dumps(entry, indent=2))
    if a.out_json:
        a.out_json.parent.mkdir(parents=True, exist_ok=True)
        a.out_json.write_text(json.dumps(entry, indent=2), encoding="utf-8")


if __name__ == "__main__":
    main()
