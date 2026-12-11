"""App icon + splash from existing art (no generation): the doll, head to about the waist, in a dress, on a soft
pastel radial background (Blush Mist -> Lilac, ART_DIRECTION 4.1) with a few gradient sparkles.

  uv run python tools/assets/make_app_icon.py --candidates a.png b.png ...   # side-by-side sheet to choose from
  uv run python tools/assets/make_app_icon.py --source art-src/gen/12_dresses/<id>_s<n>.png

Writes (android/app/src/main/res):
  mipmap-anydpi-v26/ic_launcher.xml, ic_launcher_round.xml   adaptive icon: background + foreground + monochrome
  mipmap-<dpi>/ic_launcher_foreground.png, ic_launcher_background.png, ic_launcher_monochrome.png  (108 dp)
  mipmap-<dpi>/ic_launcher.png, ic_launcher_round.png         legacy icons (48 dp) for Android 7.x
  drawable-nodpi/splash_doll.png + drawable(-v21)/launch_background.xml   pre-Android-12 splash
  values-v31/styles.xml (+ values-night-v31)                  Android 12+ splash: pastel colour + the adaptive icon
Review: art-src/review/app_icon_preview.png (round, squircle, square masks at 192 px and 48 px).

The source is a generated image of the girl wearing the dress on a near-white background: the background is removed
by flood-filling near-white from the borders. The face sits inside the 66 dp safe circle of the 108 dp adaptive
canvas; hair and shoulders may run past it (the launcher mask trims them, as intended).
"""
import argparse
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

REPO = Path(__file__).resolve().parents[2]
RES = REPO / "app/android/app/src/main/res"
BLUSH, LILAC, CREAM, LILAC_DEEP = (0xFC, 0xE4, 0xEC), (0xF3, 0xE8, 0xFF), (0xFF, 0xF7, 0xF2), (0xE2, 0xCC, 0xF7)
GOLD, WHITE, RUBY = (0xF9, 0xB9, 0x34), (255, 255, 255), (0xE8, 0x45, 0x7A)
N = 1024  # working size of the 108 dp adaptive canvas
DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}


def cutout(src: Path) -> Image.Image:
    im = Image.open(src).convert("RGB")
    a = np.asarray(im, np.int16)
    light = (a.min(2) > 232) & ((a.max(2) - a.min(2)) < 22)
    lab, _ = ndimage.label(light)
    edge = np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))
    bg = np.isin(lab, edge[edge > 0])
    bg = ndimage.binary_opening(bg, iterations=1)
    alpha = Image.fromarray(((~bg) * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(1.2))
    out = im.convert("RGBA"); out.putalpha(alpha)
    return out


def bust(src: Path) -> Image.Image:
    """Head to about the waist, scaled so the head is ~40% of the canvas wide and its top meets the safe circle."""
    doll = cutout(src)
    W, H = doll.size
    al = np.asarray(doll.getchannel("A")) > 128
    rows = np.nonzero(al.any(1))[0]
    top = rows[0]
    # head width: widest run in the top 22% of the figure (hair included)
    fig_h = rows[-1] - top
    band = al[top: top + int(0.22 * fig_h)]
    cols = np.nonzero(band.any(0))[0]
    head_w = cols[-1] - cols[0]; cx = (cols[0] + cols[-1]) / 2
    s = 0.40 * N / head_w
    doll = doll.resize((round(W * s), round(H * s)), Image.LANCZOS)
    canvas = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    safe_top = N / 2 - 0.33 * N  # 66 dp circle of 108 dp: radius 0.306 N; leave a little air
    canvas.alpha_composite(doll, (round(N / 2 - cx * s), round(safe_top + 0.05 * N - top * s)))
    return canvas


def sparkle(draw: ImageDraw.ImageDraw, x, y, r, colour):
    k = r * 0.28
    draw.polygon([(x, y - r), (x + k, y - k), (x + r, y), (x + k, y + k), (x, y + r), (x - k, y + k), (x - r, y), (x - k, y - k)],
                 fill=colour)


def background() -> Image.Image:
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    d = np.clip(np.hypot(xx - N * 0.5, yy - N * 0.42) / (N * 0.72), 0, 1)[..., None]
    c0, c1, c2 = np.array(CREAM, np.float32), np.array(BLUSH, np.float32), np.array(LILAC_DEEP, np.float32)
    img = np.where(d < 0.5, c0 + (c1 - c0) * (d / 0.5), c1 + (c2 - c1) * ((d - 0.5) / 0.5))
    bg = Image.fromarray(img.astype(np.uint8)).convert("RGBA")
    glow = Image.new("RGBA", (N, N), (0, 0, 0, 0)); g = ImageDraw.Draw(glow)
    # inside the 72 dp the launcher shows (0.167-0.833), clear of the head
    for x, y, r, col in [(0.29, 0.29, 0.045, GOLD), (0.72, 0.26, 0.032, RUBY), (0.74, 0.50, 0.038, GOLD),
                         (0.26, 0.52, 0.028, (0x9B, 0x5D, 0xE5)), (0.66, 0.36, 0.018, WHITE)]:
        sparkle(g, x * N, y * N, r * N, col + (235,))
    halo = glow.filter(ImageFilter.GaussianBlur(10))
    bg.alpha_composite(halo); bg.alpha_composite(glow)
    return bg


def mask(kind: str, size: int) -> Image.Image:
    m = Image.new("L", (size * 4, size * 4), 0); d = ImageDraw.Draw(m); S = size * 4
    if kind == "round":
        d.ellipse([0, 0, S - 1, S - 1], fill=255)
    elif kind == "squircle":
        d.rounded_rectangle([0, 0, S - 1, S - 1], radius=int(S * 0.3), fill=255)
    else:
        d.rounded_rectangle([0, 0, S - 1, S - 1], radius=int(S * 0.08), fill=255)
    return m.resize((size, size), Image.LANCZOS)


def launcher(full: Image.Image, kind: str, size: int) -> Image.Image:
    # the launcher shows the middle 72 dp of the 108 dp canvas
    inset = round(N * 18 / 108)
    view = full.crop((inset, inset, N - inset, N - inset)).resize((size, size), Image.LANCZOS)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0)); out.paste(view, (0, 0), mask(kind, size))
    return out


def preview(full: Image.Image, out: Path, labels=None):
    kinds = ["round", "squircle", "square"]
    P = Image.new("RGB", (3 * 220 + 20, 300), (250, 248, 252)); d = ImageDraw.Draw(P)
    for i, k in enumerate(kinds):
        P.paste(launcher(full, k, 192), (20 + i * 220, 20), launcher(full, k, 192))
        small = launcher(full, k, 48)
        P.paste(small, (20 + i * 220 + 72, 230), small)
        d.text((20 + i * 220, 280), k + (f"  {labels}" if labels else ""), fill=(61, 35, 80))
    return P


def write_android(full_fg: Image.Image, bg: Image.Image, splash: Image.Image):
    full = bg.copy(); full.alpha_composite(full_fg)
    mono = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    mono.putalpha(full_fg.getchannel("A"))
    mono = Image.merge("RGBA", (*[Image.new("L", (N, N), 255)] * 3, full_fg.getchannel("A")))
    for dpi, f in DENSITIES.items():
        d = RES / f"mipmap-{dpi}"; d.mkdir(parents=True, exist_ok=True)
        s = round(108 * f)
        full_fg.resize((s, s), Image.LANCZOS).save(d / "ic_launcher_foreground.png")
        bg.convert("RGB").resize((s, s), Image.LANCZOS).save(d / "ic_launcher_background.png")
        mono.resize((s, s), Image.LANCZOS).save(d / "ic_launcher_monochrome.png")
        L = round(48 * f)
        launcher(full, "square", L).save(d / "ic_launcher.png")
        launcher(full, "round", L).save(d / "ic_launcher_round.png")
    any_ = RES / "mipmap-anydpi-v26"; any_.mkdir(exist_ok=True)
    xml = ('<?xml version="1.0" encoding="utf-8"?>\n<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
           '    <background android:drawable="@mipmap/ic_launcher_background" />\n'
           '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
           '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />\n</adaptive-icon>\n')
    (any_ / "ic_launcher.xml").write_text(xml, encoding="utf-8")
    (any_ / "ic_launcher_round.xml").write_text(xml, encoding="utf-8")
    nod = RES / "drawable-nodpi"; nod.mkdir(exist_ok=True)
    splash.save(nod / "splash_doll.png")
    lb = ('<?xml version="1.0" encoding="utf-8"?>\n<!-- Pre-Android-12 splash: Blush Mist with the doll (tools/assets/make_app_icon.py) -->\n'
          '<layer-list xmlns:android="http://schemas.android.com/apk/res/android">\n'
          '    <item android:drawable="@color/splash_bg" />\n'
          '    <item>\n        <bitmap android:gravity="center" android:src="@drawable/splash_doll" />\n    </item>\n</layer-list>\n')
    for folder in ("drawable", "drawable-v21"):
        (RES / folder / "launch_background.xml").write_text(lb, encoding="utf-8")
    (RES / "values" / "colors.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <color name="splash_bg">#FCE4EC</color>\n</resources>\n', encoding="utf-8")
    v31 = ('<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
           '    <!-- Android 12+ splash: Blush Mist with the adaptive app icon (the doll) -->\n'
           '    <style name="LaunchTheme" parent="@android:style/Theme.Light.NoTitleBar">\n'
           '        <item name="android:windowBackground">@drawable/launch_background</item>\n'
           '        <item name="android:windowSplashScreenBackground">@color/splash_bg</item>\n'
           '        <item name="android:windowSplashScreenAnimatedIcon">@mipmap/ic_launcher_foreground</item>\n'
           '        <item name="android:windowSplashScreenIconBackgroundColor">#F3E8FF</item>\n'
           '    </style>\n'
           '    <style name="NormalTheme" parent="@android:style/Theme.Light.NoTitleBar">\n'
           '        <item name="android:windowBackground">?android:colorBackground</item>\n'
           '    </style>\n</resources>\n')
    for folder in ("values-v31", "values-night-v31"):
        (RES / folder).mkdir(exist_ok=True); (RES / folder / "styles.xml").write_text(v31, encoding="utf-8")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--source", type=Path)
    ap.add_argument("--candidates", nargs="*", type=Path)
    a = ap.parse_args()
    bg = background()
    if a.candidates:
        sheets = []
        for c in a.candidates:
            full = bg.copy(); full.alpha_composite(bust(REPO / c))
            sheets.append(preview(full, None, c.stem[:26]))
        S = Image.new("RGB", (sheets[0].width, sheets[0].height * len(sheets)), "white")
        for i, s in enumerate(sheets):
            S.paste(s, (0, i * s.height))
        out = REPO / "art-src/review/app_icon_candidates.png"; S.save(out); print(out); return
    fg = bust(REPO / a.source)
    full = bg.copy(); full.alpha_composite(fg)
    preview(full, None).save(REPO / "art-src/review/app_icon_preview.png")
    # splash: the composed icon as a soft round medallion, 288 px (centred by the layer-list)
    sp = launcher(full, "round", 288)
    write_android(fg, bg, sp)
    full.convert("RGB").save(REPO / "art-src/review/app_icon_full.png")
    print("icon written from", a.source)


if __name__ == "__main__":
    main()
