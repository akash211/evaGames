"""Clothes/body parsing with SegFormer-B2 (mattmdjaga/segformer_b2_clothes, MIT). Runs on CPU.

Labels: 0 background, 1 hat, 2 hair, 3 sunglasses, 4 upper-clothes, 5 skirt, 6 pants, 7 dress, 8 belt,
9 left-shoe, 10 right-shoe, 11 face, 12 left-leg, 13 right-leg, 14 left-arm, 15 right-arm, 16 bag, 17 scarf.
Results are cached next to the image as <name>.seg.png (label map), so each image is parsed once.
"""
from pathlib import Path
import numpy as np
from PIL import Image

MODEL = "mattmdjaga/segformer_b2_clothes"
CLOTHES = {1, 3, 4, 5, 6, 7, 8, 9, 10, 16, 17}
SKIN = {11, 12, 13, 14, 15}
HAIR = {2}
_model = None


def _load():
    global _model
    if _model is None:
        from transformers import SegformerImageProcessor, AutoModelForSemanticSegmentation
        _model = (SegformerImageProcessor.from_pretrained(MODEL),
                  AutoModelForSemanticSegmentation.from_pretrained(MODEL).eval())
    return _model


def labels(path: Path, size: tuple[int, int] | None = None) -> np.ndarray:
    """Label map for an image, optionally resized (nearest) to size=(w, h)."""
    cache = path.with_suffix(".seg.png")
    if cache.exists():
        lab = Image.open(cache)
    else:
        import torch
        proc, model = _load()
        im = Image.open(path).convert("RGB")
        with torch.no_grad():
            logits = model(**proc(images=im, return_tensors="pt")).logits
        up = torch.nn.functional.interpolate(logits, size=im.size[::-1], mode="bilinear", align_corners=False)
        lab = Image.fromarray(up.argmax(1)[0].numpy().astype(np.uint8))
        lab.save(cache)
    if size and lab.size != size:
        lab = lab.resize(size, Image.NEAREST)
    return np.asarray(lab)
