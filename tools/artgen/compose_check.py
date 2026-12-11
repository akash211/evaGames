"""Verification sheet for extracted items.

Clothing items are composited on (a) the bare template and (b) flat green, so leftover skin, face or hair
fragments and halo edges are easy to spot. Hair items are composited on a hair-cap base image.
Each panel is 512x1024.

Usage:
  uv run tools/artgen/compose_check.py --template art-src/template/template_v1.png \
      --hair-base art-src/gen/04_spike_fixes/base_haircap_s2.png \
      --clothes art-src/items/a/main.png art-src/items/b/main.png \
      --hair art-src/items/hair_x/main.png --out art-src/review/extract_check_v2.jpg
"""
import argparse
from pathlib import Path
from PIL import Image, ImageDraw

PANEL = (512, 1024)
GREEN = (0, 200, 70)


def _panel(item: Path, base: Image.Image | None, label: str) -> Image.Image:
    it = Image.open(item).convert("RGBA").resize(PANEL, Image.LANCZOS)
    bg = base.convert("RGBA").resize(PANEL, Image.LANCZOS) if base else Image.new("RGBA", PANEL, GREEN + (255,))
    out = Image.alpha_composite(bg, it).convert("RGB")
    d = ImageDraw.Draw(out)
    d.rectangle([0, 0, PANEL[0], 22], fill=(0, 0, 0))
    d.text((6, 5), label, fill=(255, 255, 255))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--template", required=True, type=Path)
    ap.add_argument("--hair-base", type=Path)
    ap.add_argument("--clothes", nargs="*", type=Path, default=[])
    ap.add_argument("--hair", nargs="*", type=Path, default=[])
    ap.add_argument("--out", required=True, type=Path)
    a = ap.parse_args()

    tpl = Image.open(a.template)
    hb = Image.open(a.hair_base) if a.hair_base else tpl
    panels = []
    for c in a.clothes:
        name = c.parent.name
        panels += [_panel(c, tpl, f"{name} / template"), _panel(c, None, f"{name} / green")]
    for h in a.hair:
        name = h.parent.name
        panels += [_panel(h, hb, f"{name} / hair-cap"), _panel(h, None, f"{name} / green")]
    cols = 4
    rows = (len(panels) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * PANEL[0], rows * PANEL[1]), (255, 255, 255))
    for i, p in enumerate(panels):
        sheet.paste(p, ((i % cols) * PANEL[0], (i // cols) * PANEL[1]))
    a.out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(a.out, quality=90)
    print(f"saved {a.out}  ({len(panels)} panels)")


if __name__ == "__main__":
    main()
