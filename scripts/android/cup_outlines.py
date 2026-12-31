#!/usr/bin/env python3
"""Measure the outline and the colour of every painted glass, for Android's menu styles.

Android composes a page before it opens any picture, so what iOS reads off the prints while painting is measured here once:
how far a glass reaches to either side in each of 48 rows, where its foot stands, how it is held by its rim, and the
colour of the drink in it.
Run it again whenever a print, its matte or `pour.json` changes:  python3 scripts/android/cup_outlines.py
"""

import json
from pathlib import Path

from PIL import Image, ImageChops, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
COAST = ROOT / "Kit/Sources/Ink/Resources/Coast"
OUT = ROOT / "android/app/src/main/assets/cups.json"
FINE = 48
ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"


# The height a kind of glass is filled to, and its height to its width, as in `CupCutout.print`.
SHAPES = {
    "coupe": (1.16, 1.38), "margarita": (1.16, 1.38), "martini": (1.16, 1.89), "nickAndNora": (1.16, 2.2), "flute": (1.12, 4.6),
    "collins": (1.22, 2.9), "hurricane": (1.22, 2.9), "highball": (1.22, 2.5), "wine": (1.22, 1.93), "irishCoffee": (1.27, 2.18),
    "shot": (1.27, 1.44), "rocks": (1.35, 1.28), "snifter": (1.35, 1.28), "teacup": (1.35, 1.12), "copperMug": (1.45, 1.45),
    "julep": (1.45, 1.9), "tiki": (1.45, 2.7),
}


def body_of(cut: dict, glass: str) -> float:
    """The glass without its garnish, as a share of the painted height."""
    filled, slender = SHAPES[glass]
    deep = (cut["foot"] - cut["profile"][0][0]) / 100 * filled
    widest = max(row[1] for row in cut["profile"]) / 50
    return min(1.0, max(0.4, (deep * widest * slender) ** 0.5 / ((cut["foot"] - cut["top"]) / 100)))


def grip_of(picture: Image.Image, box: tuple, axis: float) -> list:
    """How the glass is held in 悬 (iOS `MobileGrip`): half its rim and how far down that lies, and the highest thing over its middle."""
    wide = 200
    high = max(1, round(wide * (box[3] - box[1]) / (box[2] - box[0])))
    alpha = picture.getchannel("A").resize((wide, high), Image.BOX, box=box).load()
    middle = axis * wide

    def reach(share: float) -> float:
        y = min(high - 1, max(0, int(share * high)))
        solid = [x for x in range(wide) if alpha[x, y] > 60]
        return max(0.0, min(middle - solid[0], solid[-1] + 1 - middle)) if solid else 0.0

    # The rim is where the glass has reached its width and keeps it; a balloon goes on growing from there, but slowly.
    widest = max(reach(0.1 + 0.02 * step) for step in range(30))
    rim = 0.0
    while rim < 0.6 and (reach(rim) < widest * 0.6 or max(reach(rim + 0.02), reach(rim + 0.04)) > reach(rim) * 1.08):
        rim += 0.005
    beside = range(max(0, int(middle) - wide // 40), min(wide - 1, int(middle) + wide // 40) + 1)
    crown = 0.0
    while crown < rim and not any(alpha[x, min(high - 1, int(crown * high))] > 60 for x in beside):
        crown += 0.005
    return [round(max(reach(rim), 1.0) / wide, 3), round(rim, 3), round(min(crown, rim), 3)]


def measure(name: str, cut: dict, glass: str) -> dict:
    side = 960
    art = next(path for path in (COAST / f"{name}.jpg", COAST / "plates" / f"{name}.webp", COAST / f"{name}.webp") if path.exists())
    red, _, blue = Image.open(COAST / "pour" / f"{name}.webp").convert("RGB").resize((side, side), Image.BICUBIC).split()
    picture = Image.open(art).convert("RGB").resize((side, side), Image.LANCZOS).convert("RGBA")
    # The matte is a hair wider than what is painted.
    picture.putalpha(ImageChops.lighter(red, blue).filter(ImageFilter.MinFilter(9)))
    box = tuple(cut[edge] / 100 * side for edge in ("left", "top", "right", "foot"))
    film = picture.resize((FINE, FINE), Image.BOX, box=box).load()
    rows = []
    for y in range(FINE):
        solid = [x for x in range(FINE) if film[x, y][3] > 70]
        rows.append((solid[0], solid[-1] + 1) if solid else None)
    foot = [row for row in rows[-4:] if row]
    left, right = min(row[0] for row in foot) / FINE, max(row[1] for row in foot) / FINE
    axis = (left + right) / 2
    # The loudest colour counts most; ice, foam and shine say little about a drink. The same rows as iOS (`CurtainCup`).
    body = body_of(cut, glass)
    total, sums = 0.0, [0.0, 0.0, 0.0]
    for y in range(int((1 - body * 0.85) * FINE), int((1 - body * 0.2) * FINE)):
        for x in range(max(0, int((axis - 0.14) * FINE)), min(FINE, int((axis + 0.14) * FINE))):
            *color, alpha = film[x, y]
            loud = max(color) - min(color)
            weight = (loud * loud / 40 + 4) * alpha
            total += weight
            sums = [value + channel * weight for value, channel in zip(sums, color)]
    color = [round(value / total) if total else 184 for value in sums]
    return {
        "axis": round(axis, 3), "stance": round(right - left, 3), "color": "#%02X%02X%02X" % tuple(color),
        "grip": grip_of(picture, box, axis),
        "rows": "".join("--" if row is None else ALPHABET[row[0]] + ALPHABET[row[1]] for row in rows),
    }


def main() -> None:
    cuts = json.loads((COAST / "pour.json").read_text())
    glasses = {}
    for path in (ROOT / "Kit/Sources/Catalog/Resources").glob("recipes-*.json"):
        listed = json.loads(path.read_text())
        glasses |= {recipe["id"]: recipe["glass"] for recipe in (listed if isinstance(listed, list) else listed.get("recipes", []))}
    found = {name: measure(name, cuts[name], glasses[name]) for name in sorted(cuts)}
    OUT.write_text("{\n" + ",\n".join(f"{json.dumps(name)}:{json.dumps(cup, separators=(',', ':'))}" for name, cup in found.items()) + "\n}\n")
    print(f"{len(found)} glasses, {OUT.stat().st_size // 1024} KB")


if __name__ == "__main__":
    main()
