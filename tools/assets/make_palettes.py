"""Skin + hair recolouring assets (ARCHITECTURE 4.4, ART_DIRECTION 4.2/4.3).

Writes into app/assets:
  avatar/core_body_template__base_region.webp   region map for the base (R = skin, G = hair cap + brows, B = lashes)
  palettes/palette_skinsrc_base.png             the base's painted skin colour per brightness (256x1)
  palettes/palette_hairsrc_<hair id>.png        same for each hairstyle (and the base's hair cap: _cap)
  palettes/palette_skin_01..10.png              target skin tones, very fair -> deep
  palettes/palette_hair_<name>.png              target hair colours
and art-src/export/core/_palettes.json (merged into pack.json by build_pack.py), plus the review sheet
art-src/review/skin_tones.png (CPU reference of the app shader, every tone x 3 hair colours) and checks that no
skin palette has grey or green shadows.

Usage: uv run tools/assets/make_palettes.py --app app --labels art-src/template/base_haircap_v1.seg.png
"""
import argparse, json, os, sys
from pathlib import Path
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from PIL import Image, ImageDraw
from common import TEMPLATE_W, TEMPLATE_H
import recolor as rc

REPO = Path(__file__).resolve().parents[2]


def full_canvas(assets: Path, entry: dict) -> np.ndarray:
    im = Image.open(assets / entry["file"]).convert("RGBA")
    canvas = Image.new("RGBA", (TEMPLATE_W, TEMPLATE_H))
    canvas.paste(im, tuple(entry["offset"]))
    return np.asarray(canvas)


def crop(arr: np.ndarray, entry: dict) -> np.ndarray:
    x, y = entry["offset"]; w, h = entry["size"]
    return arr[y:y + h, x:x + w]


def check_skin_palette(pid: str, pal: np.ndarray, src_mid_idx: int) -> list[str]:
    """Shadows and mids must stay warm: OKLab hue between red-orange and yellow-orange, with real chroma."""
    problems = []
    for k in range(max(20, src_mid_idx - 110), min(250, src_mid_idx + 30), 5):
        L, C, h = rc.lch(rc.srgb_to_oklab(pal[k]))
        if not (20 <= h <= 80):
            problems.append(f"{pid}[{k}] hue {h:.0f} outside warm range (grey-green risk)")
        if L > 0.08 and C < 0.03:
            problems.append(f"{pid}[{k}] chroma {C:.3f} too low (grey)")
    return problems


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--app", required=True, type=Path)
    ap.add_argument("--labels", required=True, type=Path, help="segment.py label map of the base master image")
    ap.add_argument("--pack-json", type=Path, default=Path("art-src/export/core"))
    ap.add_argument("--review", type=Path, default=REPO / "art-src/review/skin_tones.png")
    a = ap.parse_args()
    assets = a.app / "assets"
    exp = a.pack_json
    base_entry = json.loads((exp / "_base.json").read_text(encoding="utf-8"))

    rgba = full_canvas(assets, base_entry)
    rgb = rgba[..., :3].astype(float) / 255
    alpha = rgba[..., 3]
    labels = np.asarray(Image.open(a.labels).resize((TEMPLATE_W, TEMPLATE_H), Image.NEAREST))
    sw, hw, lw, eyes, hair_ref = rc.region_map(rgb, labels, alpha)
    print("eye boxes (template px):", eyes)
    region_rel = "avatar/core_body_template__base_region.webp"
    rc.region_image(crop(sw, base_entry), crop(hw, base_entry), crop(lw, base_entry)).save(assets / region_rel, "WEBP", lossless=True,
                                                                         exact=True)
    np.savez(exp / "_face_geometry.npz", eyes=np.array(eyes), href=hair_ref[0], sref=hair_ref[1])
    # innerwear mask for the app test (pixels that must never change), cropped to the base rect
    inner = np.isin(labels, rc.INNERWEAR_LABELS) & ~rc._grow(np.isin(labels, rc.SKIN_LABELS + rc.HAIR_LABELS), 3)
    inner = rc._shrink(inner, 2) & (alpha > 250)
    fixture = a.app / "test" / "fixtures" / "innerwear_mask.png"
    fixture.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray((crop(inner, base_entry) * 255).astype(np.uint8)).save(fixture)

    pal_dir = assets / "palettes"
    out = {"skinSource": "palettes/palette_skinsrc_base.png", "hairSource": "palettes/palette_hairsrc_cap.png",
           "region": region_rel, "skin": [], "hair": [], "hairItemSources": {}}

    skin_src = rc.measure_palette(rgb, sw)
    rc.save_palette(skin_src, assets / out["skinSource"])
    skin_px = rgb[sw > 0.95]
    skin_mid = np.median(skin_px, 0)
    mid_idx = int(skin_mid @ rc.LUMA * 255)
    cap_src = rc.measure_palette(rgb, hw)
    rc.save_palette(cap_src, assets / out["hairSource"])
    cap_mid = np.median(rgb[hw > 0.95], 0)
    print(f"base skin mid #{''.join(f'{int(v*255):02X}' for v in skin_mid)} (luma idx {mid_idx}),"
          f" cap mid #{''.join(f'{int(v*255):02X}' for v in cap_mid)}")

    problems = []
    skin_pals = {}
    for i, hexmid in enumerate(rc.SKIN_MIDS, 1):
        pid = f"skin_{i:02d}"
        pal = rc.derive_palette(skin_src, skin_mid, rc.hex_rgb(hexmid), "skin")
        rel = f"palettes/palette_{pid}.png"
        rc.save_palette(pal, assets / rel)
        skin_pals[pid] = pal
        problems += check_skin_palette(pid, pal, mid_idx)
        e = rc.palette_entry(pid, f"Skin {i}", rel, pal)
        e["swatch"] = [rc_hex(pal[max(mid_idx - 70, 10)]), rc_hex(pal[mid_idx]), rc_hex(pal[min(mid_idx + 35, 250)])]
        out["skin"].append(e)

    hair_pals = {}
    for hid, (name, hexmid) in rc.HAIR_MIDS.items():
        pal = rc.derive_palette(cap_src, cap_mid, rc.hex_rgb(hexmid), "hair")
        rel = f"palettes/palette_hair_{hid}.png"
        rc.save_palette(pal, assets / rel)
        hair_pals[hid] = (rel, hexmid)
        out["hair"].append({"id": f"hair_{hid}", "name": name, "file": rel, "swatch": [hexmid]})

    # each hairstyle gets its own source palette; the target palettes are shared
    pack = json.loads((exp / "../../../app/assets/packs/core/pack.json").resolve().read_text(encoding="utf-8")) \
        if False else None
    hair_items = {}
    for f in sorted((assets / "hair").glob("core_hair_*__*.webp")):
        if f.stem.endswith("__thumb"):
            continue
        hid = f.stem.split("__")[0].removeprefix("core_")
        hair_items.setdefault(hid, []).append(np.asarray(Image.open(f).convert("RGBA")))
    for hid, parts in hair_items.items():
        px = np.concatenate([p[..., :3][p[..., 3] > 240] for p in parts]).astype(float) / 255
        fake = px[None]  # 1 x N image
        src = rc.measure_palette(fake, np.ones(fake.shape[:2]))
        rel = f"palettes/palette_hairsrc_{hid}.png"
        rc.save_palette(src, assets / rel)
        out["hairItemSources"][hid] = rel

    (exp / "_palettes.json").write_text(json.dumps(out, indent=2), encoding="utf-8")
    for p in problems:
        print("PALETTE PROBLEM", p)

    # review sheet: every skin tone, face close-up + full body, cycling 3 hair colours on the cap
    base_rgba = rgba
    tiles = []
    hair_cycle = ["black", "chestnut", "honey"]
    for i, (pid, pal) in enumerate(skin_pals.items()):
        hc = hair_cycle[i % 3]
        hdst = rc.load_palette(assets / hair_pals[hc][0])
        res = rc.recolor(base_rgba, sw, hw, skin_src, pal, cap_src, hdst, lw)
        im = Image.fromarray(res, "RGBA")
        body = im.crop((60, 90, 970, 2000)).resize((228, 478), Image.LANCZOS)
        face = im.crop((300, 250, 724, 700)).resize((228, 242), Image.LANCZOS)
        tile = Image.new("RGBA", (240, 760), (255, 247, 242, 255))
        tile.alpha_composite(face, (6, 6)); tile.alpha_composite(body, (6, 256))
        d = ImageDraw.Draw(tile)
        sw_cols = out["skin"][i]["swatch"]
        for k, c in enumerate(sw_cols):
            d.rectangle((6 + k * 40, 738, 42 + k * 40, 756), fill=c)
        d.text((130, 740), f"{pid} / {hc}", fill=(61, 35, 80, 255))
        tiles.append(tile)
    orig = Image.fromarray(base_rgba, "RGBA")
    otile = Image.new("RGBA", (240, 760), (255, 247, 242, 255))
    otile.alpha_composite(orig.crop((300, 250, 724, 700)).resize((228, 242), Image.LANCZOS), (6, 6))
    otile.alpha_composite(orig.crop((60, 90, 970, 2000)).resize((228, 478), Image.LANCZOS), (6, 256))
    ImageDraw.Draw(otile).text((10, 740), "painted original", fill=(61, 35, 80, 255))
    sheet = Image.new("RGBA", (240 * 6, 760 * 2), (255, 247, 242, 255))
    for k, t in enumerate([otile] + tiles):
        sheet.alpha_composite(t, ((k % 6) * 240, (k // 6) * 760))
    a.review.parent.mkdir(parents=True, exist_ok=True)
    sheet.convert("RGB").save(a.review)
    # region map preview for the doc / review
    prev = np.asarray(orig.convert("RGB")).astype(float) * 0.35
    prev[..., 0] += sw * 165; prev[..., 1] += hw * 165; prev[..., 2] += lw * 165
    Image.fromarray(prev.clip(0, 255).astype(np.uint8)).crop((60, 90, 970, 2000)).resize((455, 955)).save(
        a.review.with_name("skin_region_map.png"))
    print(f"wrote palettes, region map, {a.review}")
    sys.exit(1 if problems else 0)


def rc_hex(c):
    return "#" + "".join(f"{int(round(v * 255)):02X}" for v in c)


if __name__ == "__main__":
    main()
