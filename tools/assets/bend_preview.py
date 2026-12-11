"""0.4: preview Eva's items bent onto the other child bodies (the same mapping as app/lib/engine/avatar/body_warp.dart).
  uv run tools/assets/bend_preview.py --items id,id,... --out art-src/review/bend_preview.png
Inverse mapping: each target pixel samples the source item at bendPoint(target body -> Eva)."""
import argparse, json
from pathlib import Path
import numpy as np
from PIL import Image

REPO = Path(__file__).resolve().parents[2]
LINES = ["headTop", "chin", "shoulders", "chest", "waist", "hips", "knees", "ankles", "soles"]
W, H = 1024, 2048


def bend_maps(fr, to):
    """For every canvas pixel of `fr` (as x, y grids), the matching point on `to`."""
    ys = np.array([fr["lines"][k]["y"] for k in LINES], float)
    yt = np.array([to["lines"][k]["y"] for k in LINES], float)
    Y, X = np.mgrid[0:H, 0:W].astype(float)
    i = np.clip(np.searchsorted(ys, Y, side="left") - 1, 0, len(ys) - 2)
    t = (Y - ys[i]) / (ys[i + 1] - ys[i])
    ny = yt[i] + t * (yt[i + 1] - yt[i])
    tc = np.clip(t, 0, 1)
    def edge(b, k):
        a = np.array([b["lines"][n][k] for n in LINES], float)
        return a[i] + (a[i + 1] - a[i]) * tc
    sl, sr, tl, tr = edge(fr, "left"), edge(fr, "right"), edge(to, "left"), edge(to, "right")
    sc, tcn = (sl + sr) / 2, (tl + tr) / 2
    nx = np.where(X <= sl, X * tl / np.maximum(sl, 1),
         np.where(X <= sc, tl + (X - sl) / np.maximum(sc - sl, 1) * (tcn - tl),
         np.where(X <= sr, tcn + (X - sc) / np.maximum(sr - sc, 1) * (tr - tcn),
                  tr + (X - sr) / np.maximum(W - sr, 1) * (W - tr))))
    return nx, ny


def main():
    ap = argparse.ArgumentParser(); ap.add_argument("--items", required=True); ap.add_argument("--out", required=True)
    ap.add_argument("--bodies", default="girl6,girl11,boy7")
    a = ap.parse_args()
    B = {b["id"]: b for b in json.loads((REPO / "app/assets/packs/core/bodies.json").read_text())["bodies"]}
    M = {m["id"]: m for m in json.loads((REPO / "app/assets/packs/core/models.json").read_text(encoding="utf-8"))["models"]}
    P = json.loads((REPO / "app/assets/packs/core/pack.json").read_text(encoding="utf-8"))
    items = {i["id"]: i for i in P["items"]}
    def canvas(file, off):
        c = Image.new("RGBA", (W, H), (0, 0, 0, 0)); c.alpha_composite(Image.open(REPO / "app/assets" / file).convert("RGBA"), tuple(off)); return c
    base_eva = canvas(P["base"]["file"], P["base"]["offset"])
    tiles = []
    for bid in a.bodies.split(","):
        mx, my = bend_maps(B[bid], B["girl"])  # target pixel -> Eva pixel
        m = M[bid]; base = canvas(m["base"]["file"], m["base"]["offset"])
        row = []
        for iid in a.items.split(","):
            out = Image.new("RGBA", (W, H), (255, 240, 245, 255)); out.alpha_composite(base)
            for p in items[iid]["parts"]:
                src = np.asarray(canvas(p["file"], p["offset"]))
                xi = np.clip(np.rint(mx).astype(int), 0, W - 1); yi = np.clip(np.rint(my).astype(int), 0, H - 1)
                out.alpha_composite(Image.fromarray(src[yi, xi]))
            row.append(out.convert("RGB").resize((200, 400)))
        tiles.append(row)
    s = Image.new("RGB", (200 * len(tiles[0]), 400 * len(tiles)), "white")
    for r, row in enumerate(tiles):
        for c, t in enumerate(row): s.paste(t, (c * 200, r * 400))
    s.save(REPO / a.out)


if __name__ == "__main__":
    main()
