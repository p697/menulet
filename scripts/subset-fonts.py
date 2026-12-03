"""Subset bundled CJK fonts to GB2312 + extras so the app ships small fonts.

Usage: python -I scripts/subset-fonts.py <source-dir> <output-dir> [extra-chars-file ...]
霞鹜文楷 then gains its compact-punctuation faces (scripts/compact-punctuation.py) and ships as .ttc.
"""
import importlib.util
import sys
from pathlib import Path
from fontTools import subset

SOURCES = {
    "LXGWWenKaiGB-Regular.ttf": "LXGWWenKaiGB-Regular.ttf",
    "LXGWWenKaiGB-Medium.ttf": "LXGWWenKaiGB-Medium.ttf",
    "LXGWMarkerGothic-Regular.ttf": "LXGWMarkerGothic-Regular.ttf",
}


def gb2312_chars():
    chars = set()
    for hi in range(0xA1, 0xF8):
        for lo in range(0xA1, 0xFF):
            try:
                chars.add(bytes([hi, lo]).decode("gb2312"))
            except UnicodeDecodeError:
                pass
    return chars


def main():
    src, out = Path(sys.argv[1]), Path(sys.argv[2])
    chars = gb2312_chars()
    chars |= {chr(c) for c in range(0x20, 0x7F)}
    chars |= set("·、。，！？；：“”‘’（）《》〈〉【】「」『』—…～￥%°℃×÷±·•’‘¼½¾óéñ")
    for extra in sys.argv[3:]:
        chars |= set(Path(extra).read_text(encoding="utf-8"))
    text = "".join(sorted(c for c in chars if not c.isspace() or c == " "))
    out.mkdir(parents=True, exist_ok=True)
    for name, target in SOURCES.items():
        matches = list(src.rglob(name))
        if not matches:
            print(f"skip {name}: not found")
            continue
        options = subset.Options()
        options.layout_features = ["*"]
        options.name_IDs = ["*"]
        options.name_languages = ["*"]
        options.notdef_outline = True
        options.hinting = False
        font = subset.load_font(str(matches[0]), options)
        subsetter = subset.Subsetter(options)
        subsetter.populate(text=text)
        subsetter.subset(font)
        subset.save_font(font, str(out / target), options)
        print(f"{target}: {(out / target).stat().st_size / 1e6:.1f} MB")
        if target.startswith("LXGWWenKai"):
            compact.build(out / target)


spec = importlib.util.spec_from_file_location("compact", Path(__file__).with_name("compact-punctuation.py"))
compact = importlib.util.module_from_spec(spec)
spec.loader.exec_module(compact)


if __name__ == "__main__":
    main()
