"""Add a "Compact" face to the bundled 霞鹜文楷 fonts: the same glyphs, with punctuation half wide.

At accessibility text sizes a full-width "，" leaves a hole of most of a character in a short line. The font's own
`halt` feature (alternate half widths) says how to set its punctuation half wide; this bakes those widths into a second
face, named "<PostScript name>Compact", and writes both faces into one TrueType collection that shares every table it
can, so the second face costs a few kilobytes. Punctuation drawn in the right half of its square (opening brackets)
is moved left by a one-component composite glyph rather than a copy of its outline. The compact face is for
horizontal text only: it drops the vertical half-width features, and the moved marks lose their `vert` forms.

Usage: python -I scripts/compact-punctuation.py <font.ttf> [...]
Each input is replaced by <name>.ttc next to it. scripts/subset-fonts.py runs this on the fonts it writes.
"""
import copy
import sys
from pathlib import Path

from fontTools.ttLib import TTCollection, TTFont
from fontTools.ttLib.tables._g_l_y_f import Glyph, GlyphComponent

ARGS_ARE_XY_VALUES, ROUND_XY_TO_GRID = 0x0002, 0x0004


def half_widths(font):
    """glyph name -> (x placement, x advance) from the font's `halt` lookups."""
    gpos = font["GPOS"].table
    values = {}
    for record in gpos.FeatureList.FeatureRecord:
        if record.FeatureTag != "halt":
            continue
        for index in record.Feature.LookupListIndex:
            for table in gpos.LookupList.Lookup[index].SubTable:
                glyphs = table.Coverage.glyphs
                records = [table.Value] * len(glyphs) if table.Format == 1 else table.Value
                for glyph, value in zip(glyphs, records):
                    values[glyph] = (getattr(value, "XPlacement", 0) or 0, getattr(value, "XAdvance", 0) or 0)
    return values


def rename(font, suffix_family, suffix_ps):
    for record in font["name"].names:
        text = record.toUnicode()
        if record.nameID in (1, 3, 4, 16):
            record.string = text + suffix_family
        elif record.nameID == 6:
            record.string = text + suffix_ps


def build(path):
    source = TTFont(str(path), recalcTimestamp=False)
    order = source.getGlyphOrder()
    values = half_widths(source)
    shifted = {glyph: f"{glyph}.halt" for glyph, (placement, _) in values.items() if placement}

    glyf, hmtx = source["glyf"], source["hmtx"]
    vmtx = source["vmtx"] if "vmtx" in source else None
    for glyph, name in shifted.items():
        component = GlyphComponent()
        component.glyphName, component.x, component.y = glyph, values[glyph][0], 0
        component.flags = ARGS_ARE_XY_VALUES | ROUND_XY_TO_GRID
        composite = Glyph()
        composite.numberOfContours, composite.components = -1, [component]
        glyf.glyphs[name] = composite
        advance, lsb = hmtx[glyph]
        hmtx[name] = (advance, lsb + values[glyph][0])
        if vmtx is not None:
            vmtx[name] = vmtx[glyph]
    source.setGlyphOrder(order + sorted(shifted.values()))
    glyf.glyphOrder = source.getGlyphOrder()
    for name in shifted.values():
        glyf[name].recalcBounds(glyf)

    compact = copy.deepcopy(source)
    for glyph, (placement, advance) in values.items():
        target = shifted.get(glyph, glyph)
        width, lsb = compact["hmtx"][target]
        compact["hmtx"][target] = (width + advance, lsb)
    for table in compact["cmap"].tables:
        table.cmap = {code: shifted.get(glyph, glyph) for code, glyph in table.cmap.items()}
    # The widths are built in; nothing should halve them again.
    del compact["GPOS"]
    rename(compact, " Compact", "Compact")

    collection = TTCollection()
    collection.fonts = [source, compact]
    target = path.with_suffix(".ttc")
    collection.save(str(target), shareTables=True)
    path.unlink()
    ps = [record.toUnicode() for record in compact["name"].names if record.nameID == 6][0]
    print(f"{target.name}: {len(values)} half-width marks, {len(shifted)} moved, compact face {ps}, {target.stat().st_size} bytes")


if __name__ == "__main__":
    for argument in sys.argv[1:]:
        build(Path(argument))
