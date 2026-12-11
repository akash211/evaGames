"""Make a JPEG contact sheet of every PNG in a folder (thumbnails with filenames above).

uv run python tools/artgen/contact_sheet.py art-src/gen/02_spike_items art-src/review/02_spike_items_sheet.jpg
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

TH, COLS, PAD, LABEL = 300, 8, 10, 18


def main(src: str, out: str) -> None:
    files = sorted(Path(src).glob("*.png"))
    if not files:
        sys.exit(f"no PNGs in {src}")
    thumbs = []
    for f in files:
        im = Image.open(f).convert("RGB")
        im.thumbnail((10_000, TH))
        thumbs.append((f.name, im))
    cw = max(t.width for _, t in thumbs)
    cols = min(COLS, len(thumbs))
    rows = (len(thumbs) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * (cw + PAD) + PAD, rows * (TH + LABEL + PAD) + PAD), "white")
    d = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype("arial.ttf", 13)
    except OSError:
        font = ImageFont.load_default()
    for i, (name, t) in enumerate(thumbs):
        x = PAD + (i % cols) * (cw + PAD)
        y = PAD + (i // cols) * (TH + LABEL + PAD)
        label = name
        while d.textlength(label, font=font) > cw and len(label) > 4:
            label = "…" + label[-(len(label) - 2):]
        d.text((x, y), label, fill="black", font=font)
        sheet.paste(t, (x + (cw - t.width) // 2, y + LABEL))
    Path(out).parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out, "JPEG", quality=88)
    print(f"{out}: {len(thumbs)} images")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
