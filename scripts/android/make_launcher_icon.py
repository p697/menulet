#!/usr/bin/env python3
"""Render the Android adaptive launcher icon from the iOS Icon Composer layers.

Run after App/Resources/AppIcon.icon changes:
    python3 scripts/android/make_launcher_icon.py
"""
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / "App/Resources/AppIcon.icon/Assets"
RES = ROOT / "android/app/src/main/res"
# Adaptive layers are 108 dp; the iOS 1024 px square maps onto the 66 dp safe zone,
# so the lime on the rim survives circular masks.
DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
CANVAS, ARTWORK = 108, 66


def layers(appearance: str) -> Image.Image:
    art = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    for name in ("glass", "lime"):  # icon.json lists lime above glass
        art.alpha_composite(Image.open(ASSETS / f"{name}-{appearance}.png").convert("RGBA"))
    return art


def place(art: Image.Image, scale: float) -> Image.Image:
    size, inner = round(CANVAS * scale), round(ARTWORK * scale)
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    offset = (size - inner) // 2
    layer.alpha_composite(art.resize((inner, inner), Image.LANCZOS), (offset, offset))
    return layer


def main() -> None:
    color = layers("light")
    # Themed icons tint one silhouette: the tinted artwork's brightness becomes its coverage.
    tinted = layers("tinted")
    mono = Image.new("RGBA", (1024, 1024), (255, 255, 255, 0))
    mono.putalpha(Image.composite(tinted.convert("L"), Image.new("L", tinted.size, 0), tinted.getchannel("A")))
    for density, scale in DENSITIES.items():
        folder = RES / f"mipmap-{density}"
        folder.mkdir(exist_ok=True)
        place(color, scale).save(folder / "ic_launcher_foreground.webp", lossless=True, quality=100)
        place(mono, scale).save(folder / "ic_launcher_monochrome.webp", lossless=True, quality=100)


if __name__ == "__main__":
    main()
