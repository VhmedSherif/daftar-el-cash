#!/usr/bin/env python3
"""Generates Android launcher mipmap icons for Daftar El Cash."""

from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
RES_DIR = ROOT / "android" / "app" / "src" / "main" / "res"


def main() -> None:
    size = 1024
    img = Image.new("RGBA", (size, size), (18, 132, 120, 255))
    draw = ImageDraw.Draw(img)

    for y in range(size):
        t = y / (size - 1)
        r = int(18 + (9 - 18) * t)
        g = int(132 + (84 - 132) * t)
        b = int(120 + (77 - 120) * t)
        draw.line([(0, y), (size, y)], fill=(r, g, b, 255))

    draw.rounded_rectangle([266, 234, 666, 764], radius=64, fill=(7, 64, 58, 255))
    draw.rounded_rectangle([396, 454, 734, 714], radius=52, fill=(7, 64, 58, 255))
    draw.rounded_rectangle([250, 215, 650, 745], radius=60, fill=(212, 154, 58, 255))
    draw.rounded_rectangle([312, 215, 645, 680], radius=48, fill=(248, 250, 252, 255))
    draw.rectangle([302, 215, 318, 685], fill=(168, 112, 32, 255))
    draw.rectangle([558, 215, 588, 395], fill=(224, 168, 72, 255))
    draw.rounded_rectangle([282, 675, 632, 722], radius=22, fill=(226, 232, 240, 255))
    draw.polygon([(335, 705), (378, 705), (378, 775), (356, 756), (335, 775)], fill=(230, 174, 76, 255))

    pts = [(455, 457), (555, 357), (598, 400), (702, 296)]
    draw.line(pts, fill=(15, 118, 110, 255), width=32, joint="curve")
    for px, py in pts:
        draw.ellipse([px - 16, py - 16, px + 16, py + 16], fill=(15, 118, 110, 255))
    draw.polygon([(702, 296), (642, 296), (702, 356)], fill=(15, 118, 110, 255))

    mipmaps = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    for folder, px in mipmaps.items():
        out = RES_DIR / folder
        out.mkdir(parents=True, exist_ok=True)
        img.convert("RGB").resize((px, px), Image.Resampling.LANCZOS).save(out / "ic_launcher.png")
    print("Launcher icons generated in", RES_DIR)


if __name__ == "__main__":
    main()
