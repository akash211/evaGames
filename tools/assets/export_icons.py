"""Export painted UI icons (generated on a white background) as trimmed, transparent WebPs.

The background is the light, low-saturation area connected to the image border (the generator often adds a
pale glow in a corner, so "white" is lenient); the cut is feathered by a pixel.

Usage:
  uv run tools/assets/export_icons.py --app app --size 192 cat_dresses=art-src/gen/08_ui_icons/icon_dresses_s1.png ...
Writes app/assets/ui/icons/<name>.webp and art-src/review/ui_icons.png (on the panel colour).
"""
import argparse
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter


def cut(im: Image.Image) -> Image.Image:
    rgb = np.asarray(im.convert("RGB"), np.float32)
    h, w, _ = rgb.shape
    lum = rgb @ np.array([0.299, 0.587, 0.114], np.float32)
    chroma = rgb.max(2) - rgb.min(2)
    bgish = (lum > 214) & (chroma < 48)
    seen = np.zeros((h, w), bool)
    q = deque()
    for y in range(h):
        for x in (0, w - 1):
            if bgish[y, x] and not seen[y, x]:
                seen[y, x] = True; q.append((y, x))
    for x in range(w):
        for y in (0, h - 1):
            if bgish[y, x] and not seen[y, x]:
                seen[y, x] = True; q.append((y, x))
    while q:
        y, x = q.popleft()
        for ny, nx in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
            if 0 <= ny < h and 0 <= nx < w and bgish[ny, nx] and not seen[ny, nx]:
                seen[ny, nx] = True; q.append((ny, nx))
    fg = Image.fromarray(((~seen) * 255).astype(np.uint8))
    # drop the soft cast shadow specks and close pin-holes, then feather
    fg = fg.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.GaussianBlur(1.0))
    out = im.convert("RGBA")
    out.putalpha(fg)
    box = out.getbbox()
    return out.crop(box) if box else out


def square(im: Image.Image, size: int) -> Image.Image:
    s = size * 0.94 / max(im.size)
    im = im.resize((max(1, round(im.width * s)), max(1, round(im.height * s))), Image.LANCZOS)
    c = Image.new("RGBA", (size, size))
    c.alpha_composite(im, ((size - im.width) // 2, (size - im.height) // 2))
    return c


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--app", required=True, type=Path)
    ap.add_argument("--size", type=int, default=192)
    ap.add_argument("icons", nargs="+", help="name=path.png")
    a = ap.parse_args()
    out_dir = a.app / "assets" / "ui" / "icons"
    out_dir.mkdir(parents=True, exist_ok=True)
    tiles = []
    for spec in a.icons:
        name, path = spec.split("=", 1)
        icon = square(cut(Image.open(path)), a.size)
        icon.save(out_dir / f"{name}.webp", "WEBP", quality=92, method=6, exact=True)
        tiles.append(icon)
        print("saved", out_dir / f"{name}.webp")
    sheet = Image.new("RGBA", (a.size * len(tiles), a.size), (243, 232, 255, 255))
    for i, t in enumerate(tiles):
        sheet.alpha_composite(t, (i * a.size, 0))
    review = Path("art-src/review/ui_icons.png")
    sheet.convert("RGB").save(review)
    print("review", review)


if __name__ == "__main__":
    main()
