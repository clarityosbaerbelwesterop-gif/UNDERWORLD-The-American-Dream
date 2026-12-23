#!/usr/bin/env python3
"""T-UI-06: app icon and boot picture (own drawing, no third-party images).
Usage: python Tools/underworld_pipeline/ui/build_icon.py [out_dir]   (needs Pillow + numpy)
Same input -> same bytes. The lettering is DejaVu Sans Bold like the other labels (Docs/ASSET_LICENSES.md)."""
import sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont

FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[3] / "Assets/UI"
STOPS = [(0.0, (22, 20, 36)), (0.34, (112, 52, 74)), (0.60, (240, 128, 72)), (0.72, (255, 196, 120)), (1.0, (60, 28, 38))]


def sunset(n: int) -> Image.Image:
    y = np.linspace(0, 1, n)
    rgb = np.stack([np.interp(y, [s[0] for s in STOPS], [s[1][c] for s in STOPS]) for c in range(3)], -1)
    return Image.fromarray(np.repeat(rgb[:, None], n, 1).astype(np.uint8), "RGB")


def icon(n: int = 1024) -> Image.Image:
    img = sunset(n)
    d = ImageDraw.Draw(img)
    c, r = (n * 0.5, n * 0.47), n * 0.30
    d.ellipse([c[0] - r, c[1] - r, c[0] + r, c[1] + r], fill=(255, 222, 168))
    for i in range(5):                                       # bands across the sun
        y, h = c[1] + r * (0.10 + 0.19 * i), n * (0.008 + 0.0045 * i)
        d.rectangle([0, y, n, y + h], fill=img.getpixel((4, int(y))))
    ink = (17, 14, 23)
    rng = np.random.default_rng(1984)
    x = 0.0
    while x < n:                                             # downtown
        w = n * rng.uniform(0.05, 0.095)
        mid = max(0.0, 1 - abs((x + w / 2) / n - 0.5) * 2)
        top = n * (0.77 - 0.24 * mid ** 1.4 * rng.uniform(0.6, 1.0))
        d.rectangle([x, top, x + w + 1, n], fill=ink)
        for wx in np.arange(x + n * 0.012, x + w - n * 0.012, n * 0.018):
            for wy in np.arange(top + n * 0.02, n * 0.80, n * 0.026):
                if rng.random() < 0.34:
                    d.rectangle([wx, wy, wx + n * 0.007, wy + n * 0.011], fill=(255, 190, 110))
        x += w
    d.rectangle([0, n * 0.80, n, n], fill=ink)
    font = ImageFont.truetype(FONT, int(n * 0.62))
    box = d.textbbox((0, 0), "U", font=font, stroke_width=int(n * 0.012))
    at = (n / 2 - (box[0] + box[2]) / 2, n * 0.52 - (box[1] + box[3]) / 2)
    d.text(at, "U", font=font, fill=(255, 241, 218), stroke_width=int(n * 0.022), stroke_fill=ink)
    mask = Image.new("L", (n, n), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, n - 1, n - 1], n * 0.18, fill=255)
    img.putalpha(mask)
    return img


def boot(w: int = 1920, h: int = 1080) -> Image.Image:
    img = Image.new("RGB", (w, h), (0, 0, 0))
    mark = icon(1024).resize((220, 220), Image.LANCZOS)
    img.paste(mark, ((w - 220) // 2, (h - 220) // 2), mark)
    return img


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    big = icon()
    big.resize((256, 256), Image.LANCZOS).save(OUT / "UW_Icon.png")
    big.resize((256, 256), Image.LANCZOS).save(OUT / "UW_Icon.ico", sizes=[(s, s) for s in (16, 32, 48, 64, 128, 256)])
    boot().save(OUT / "UW_BootSplash.png")
    print("wrote", OUT)
