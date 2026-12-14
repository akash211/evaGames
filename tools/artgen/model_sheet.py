"""0.4: contact sheet of picked items worn on their own body (cut-out over the body's hair-cap picture).
  uv run tools/artgen/model_sheet.py --picks art-src/export/picks_28_hair_bodies.json --out art-src/review/x.jpg [--body woman20]"""
import argparse, json
from pathlib import Path
from PIL import Image, ImageDraw

REPO = Path(__file__).resolve().parents[2]
ap = argparse.ArgumentParser(); ap.add_argument("--picks", nargs="+", required=True); ap.add_argument("--out", required=True)
ap.add_argument("--body"); ap.add_argument("--cols", type=int, default=8); ap.add_argument("--crop", default="0,0,1,1")
a = ap.parse_args()
cx0, cy0, cx1, cy1 = map(float, a.crop.split(","))
tiles = []
for pf in a.picks:
    for iid, p in json.loads((REPO / pf).read_text(encoding="utf-8")).items():
        body = iid.split("__")[0]
        if a.body and body != a.body: continue
        tw, th = 180, int(360 * (cy1 - cy0) / max(cx1 - cx0, 1e-6) / 2) or 360
        t = Image.new("RGB", (tw, th + 28), (255, 240, 245)); d = ImageDraw.Draw(t)
        d.text((4, 2), iid.split("__")[-1][:30], fill="black")
        if p.get("seed") and (REPO / "art-src/items" / iid / "main.png").exists():
            base = Image.open(REPO / p["job"]["base"]).convert("RGBA")
            cut = Image.open(REPO / "art-src/items" / iid / "main.png").convert("RGBA").resize(base.size)
            c = Image.new("RGBA", base.size, (255, 240, 245, 255)); c.alpha_composite(base); c.alpha_composite(cut)
            W, H = c.size
            t.paste(c.crop((int(W * cx0), int(H * cy0), int(W * cx1), int(H * cy1))).convert("RGB").resize((tw, th)), (0, 28))
            d.text((4, 14), f"s{p['seed']}", fill=(0, 120, 0))
        else:
            d.text((4, 14), "NO USABLE SEED", fill=(200, 0, 0))
        tiles.append(t)
cols = a.cols; tw, th = tiles[0].size
s = Image.new("RGB", (tw * cols, th * ((len(tiles) + cols - 1) // cols)), "white")
for i, t in enumerate(tiles): s.paste(t, ((i % cols) * tw, (i // cols) * th))
s.save(REPO / a.out, quality=88); print(len(tiles), "tiles ->", a.out)
