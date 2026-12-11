"""0.4: measure the joint lines ("anchors") of every body and write app/assets/packs/core/bodies.json.

  uv run tools/assets/body_anchors.py [--preview art-src/review/body_anchors.png]

A body's anchors are horizontal lines at the same body landmarks on every body: head top, chin, shoulders, chest,
waist, hips, knees, ankles, soles. Each line has the left and right edge of the body (arms left out) and the centre.
They come from the clothes parser's label map of the body's hair-cap picture (tools/artgen/segment.py, ATR labels),
in template-canvas pixels (1024 x 2048). The app uses them to
  - bend an item drawn for one body onto a close body of the same family (mesh warp between the two sets of lines),
  - place universal items (bags at the hands, hats on the head top, glasses at the eyes, necklaces at the neck).
Hands and eyes are points: hands = the lowest arm pixels on each side, eyes = 45% down the face.
"""
import argparse, json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

REPO = Path(__file__).resolve().parents[2]
W, H = 1024, 2048
# ATR labels (segformer_b2_clothes)
HAT, HAIR, UPPER, SKIRT, PANTS, DRESS, LSHOE, RSHOE, FACE, LLEG, RLEG, LARM, RARM = 1, 2, 4, 5, 6, 7, 9, 10, 11, 12, 13, 14, 15
LINES = ["headTop", "chin", "shoulders", "chest", "waist", "hips", "knees", "ankles", "soles"]
# body -> (family, hair-cap picture); bodies in one family share a pose, so their items can be bent onto each other
BODIES = {
    "girl": ("child", "art-src/template/base_haircap_v1.png"),
    "girl6": ("child", "art-src/template/models/girl6/haircap_v1.png"),
    "girl11": ("child", "art-src/template/models/girl11/haircap_v1.png"),
    "boy7": ("child", "art-src/template/models/boy7/haircap_v1.png"),
    "woman20": ("adult", "art-src/template/models/woman20/haircap_v1.png"),
    "dad": ("adult", "art-src/template/models/dad/haircap_v1.png"),
    "bunny": ("bunny", "art-src/template/models/bunny/haircap_v1.png"),
}


# The parser does not know fur: the bunny's lines are set by hand from its picture (canvas pixels).
def _line(y, l, r):
    return {"y": y, "left": l, "right": r, "centre": (l + r) // 2}


BUNNY = {"lines": {"headTop": _line(560, 300, 724), "chin": _line(1090, 330, 700), "shoulders": _line(1150, 290, 740),
                   "chest": _line(1300, 280, 750), "waist": _line(1450, 270, 760), "hips": _line(1530, 270, 760),
                   "knees": _line(1720, 320, 710), "ankles": _line(1840, 340, 690), "soles": _line(1962, 330, 700)},
         "points": {"leftHand": [168, 1360], "rightHand": [856, 1360], "eyes": [512, 850], "faceWidth": [420, 0]}}


def label_map(path: Path) -> np.ndarray:
    seg = path.with_suffix(".seg.png")
    if not seg.exists():
        import sys
        sys.path.insert(0, str(REPO / "tools/artgen"))
        from segment import labels
        return labels(path, (W, H))
    return np.asarray(Image.open(seg).resize((W, H), Image.NEAREST))


def rows_of(mask):
    r = np.nonzero(mask.any(1))[0]
    return (int(r.min()), int(r.max())) if len(r) else (None, None)


def edges(body_no_arms, y):
    xs = np.nonzero(body_no_arms[max(0, min(H - 1, y))])[0]
    if not len(xs):
        return None
    return [int(xs.min()), int(xs.max())]


def measure(path: Path) -> dict:
    L = label_map(REPO / path)
    body = L > 0
    arms = (L == LARM) | (L == RARM)
    trunk = body & ~arms
    head = (L == HAT) | (L == HAIR) | (L == FACE)
    face = L == FACE
    top, _ = rows_of(head)
    ftop, chin = rows_of(face)
    utop, ubot = rows_of(L == UPPER)
    low = (L == PANTS) | (L == SKIRT) | (L == DRESS)
    ltop, lbot = rows_of(low)
    shoes = (L == LSHOE) | (L == RSHOE)
    stop, _ = rows_of(shoes)
    _, soles = rows_of(body)
    if utop is None:  # the bunny has no clothes: use proportions of the head and the feet
        utop = chin + int(0.03 * H); ubot = chin + int(0.25 * H)
    if ltop is None:
        ltop, lbot = ubot - int(0.02 * H), ubot + int(0.12 * H)
    legs = (L == LLEG) | (L == RLEG)
    lrows = np.nonzero(legs.any(1))[0]
    ankles = stop if stop is not None else (int(lrows.max()) - int(0.03 * H) if len(lrows) else soles - int(0.05 * H))
    # the parser's face label runs down the neck, and a camisole's straps start at the shoulder line
    chin = min(chin, utop - int(0.012 * H))
    if ltop < ubot - int(0.05 * H):  # a long top read as a dress: the hips start where the top ends
        ltop = ubot
    y = {"headTop": top, "chin": chin, "shoulders": utop + int(0.01 * H), "chest": (utop + ubot) // 2,
         "waist": ubot, "hips": ltop + (lbot - ltop) // 3, "knees": (lbot + ankles) // 2, "ankles": ankles,
         "soles": soles}
    y["hips"] = max(y["hips"], y["waist"] + int(0.02 * H))
    y["knees"] = max(y["knees"], y["hips"] + int(0.08 * H))
    y["ankles"] = max(y["ankles"], y["knees"] + int(0.06 * H))
    lines = {}
    for k in LINES:
        e = edges(trunk, y[k] if k not in ("headTop", "soles") else y[k] + (6 if k == "headTop" else -6)) or [0, 0]
        lines[k] = {"y": int(y[k]), "left": e[0], "right": e[1], "centre": (e[0] + e[1]) // 2}
    pts = {}
    for name, lab in (("leftHand", LARM), ("rightHand", RARM)):
        ys, xs = np.nonzero(L == lab)
        if len(ys):
            sel = ys >= ys.max() - 20
            pts[name] = [int(xs[sel].mean()), int(ys.max())]
    if ftop is not None:
        fx = np.nonzero(face.any(0))[0]
        pts["eyes"] = [int((fx.min() + fx.max()) // 2), int(top + 0.58 * (chin - top))]
        pts["faceWidth"] = [int(fx.max() - fx.min()), 0]
    return {"lines": lines, "points": pts}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--preview")
    a = ap.parse_args()
    out = {"version": 1, "notes": "0.4 body types: joint lines and points in template-canvas pixels "
                                  "(tools/assets/body_anchors.py). Items bend only within one family.", "bodies": []}
    tiles = []
    for bid, (fam, pic) in BODIES.items():
        m = BUNNY if bid == "bunny" else measure(Path(pic))
        out["bodies"].append({"id": bid, "family": fam, **m})
        if a.preview:
            im = Image.open(REPO / pic).convert("RGB").resize((W, H))
            d = ImageDraw.Draw(im)
            for k, ln in m["lines"].items():
                d.line([(ln["left"], ln["y"]), (ln["right"], ln["y"])], fill=(255, 0, 80), width=5)
            for p in m["points"].values():
                if p[1]:
                    d.ellipse([p[0] - 12, p[1] - 12, p[0] + 12, p[1] + 12], outline=(0, 120, 255), width=5)
            tiles.append(im.resize((256, 512)))
        print(bid, fam, {k: v["y"] for k, v in m["lines"].items()})
    (REPO / "app/assets/packs/core/bodies.json").write_text(json.dumps(out, indent=1) + "\n", encoding="utf-8")
    if a.preview:
        s = Image.new("RGB", (256 * len(tiles), 512), "white")
        for i, t in enumerate(tiles):
            s.paste(t, (i * 256, 0))
        s.save(REPO / a.preview)


if __name__ == "__main__":
    main()
