"""0.4 preview: the people's hair-cap pictures with the cap painted dark brown, so wherever a hairstyle leaves the
cap showing it reads as hair, not as a white or purple band. The cap is what the clothes parser calls hat or hair
(ATR labels 1, 2) on the hair-cap picture. Writes art-src/template/models/<m>/haircap_dark_v1.png.
  uv run tools/assets/darken_cap.py [--models dad,boy7]"""
import argparse, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO / "tools/artgen"))
from segment import labels  # noqa: E402

ap = argparse.ArgumentParser(); ap.add_argument("--models", default="woman20,dad,girl6,girl11,boy7"); a = ap.parse_args()
HAIR = np.array([62, 40, 28], np.float32)   # dark brown, like the picked hairstyles
for m in a.models.split(","):
    src = REPO / f"art-src/template/models/{m}/haircap_v1.png"
    im = Image.open(src).convert("RGB"); W, H = im.size
    lab = labels(src, size=(W, H))
    cap = np.isin(lab, [1, 2])
    cap = np.asarray(Image.fromarray((cap * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(3))
                     .filter(ImageFilter.GaussianBlur(1.5))).astype(np.float32)[..., None] / 255
    rgb = np.asarray(im, np.float32)
    lum = rgb.mean(2, keepdims=True)
    shade = HAIR * (0.7 + 0.6 * (lum / max(1.0, float(lum[cap[..., 0] > 0.5].mean() if (cap > 0.5).any() else 1))))
    out = rgb * (1 - cap) + np.clip(shade, 0, 255) * cap
    Image.fromarray(out.astype(np.uint8)).save(src.with_name("haircap_dark_v1.png"))
    print(m, int((cap > 0.5).sum()), "cap pixels")
