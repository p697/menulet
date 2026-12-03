#!/usr/bin/env python3
"""Split a transparent bottle sheet into small app assets (Pillow only).

IDs are row-major. Auto layout follows opaque silhouettes when generated rows drift.
The entire sheet is validated before any files are written.
"""
import argparse
from collections import deque
import json
from pathlib import Path

from PIL import Image


def silhouette_boxes(sheet, minimum_area):
    width, height = sheet.size
    mask = bytearray(a > 128 for a in sheet.getchannel("A").tobytes())
    boxes = []
    for start in range(len(mask)):
        if not mask[start]:
            continue
        mask[start] = 0
        queue = deque([start])
        area = 0
        left = right = start % width
        top = bottom = start // width
        while queue:
            point = queue.popleft()
            x, y = point % width, point // width
            area += 1
            left, right = min(left, x), max(right, x)
            top, bottom = min(top, y), max(bottom, y)
            neighbors = (point - 1 if x else -1, point + 1 if x + 1 < width else -1,
                         point - width, point + width)
            for neighbor in neighbors:
                if 0 <= neighbor < len(mask) and mask[neighbor]:
                    mask[neighbor] = 0
                    queue.append(neighbor)
        if area >= minimum_area:
            boxes.append((left, top, right + 1, bottom + 1))
    return boxes


def ordered_boxes(sheet, columns, rows, count):
    cell_width, cell_height = sheet.width / columns, sheet.height / rows
    boxes = silhouette_boxes(sheet, max(32, int(cell_width * cell_height * 0.005)))
    if len(boxes) != count:
        raise ValueError(f"Expected {count} bottle silhouettes, found {len(boxes)}; review missing/merged/extra objects")
    # Bottles share shelf baselines; sorting by their tops would misplace squat bottles.
    boxes.sort(key=lambda box: box[3])
    ordered = []
    for start in range(0, count, columns):
        row = boxes[start:start + columns]
        if max(b[3] for b in row) - min(b[3] for b in row) > cell_height * 0.25:
            raise ValueError("Bottle baselines do not form clear rows")
        row.sort(key=lambda box: (box[0] + box[2]) / 2)
        for column, box in enumerate(row):
            x0, y0, x1, y1 = box
            if x0 <= 0 or y0 <= 0 or x1 >= sheet.width or y1 >= sheet.height:
                raise ValueError("A bottle touches the sheet edge")
            if abs((x0 + x1) / 2 - (column + 0.5) * cell_width) > cell_width * 0.35:
                raise ValueError("Bottle columns are ambiguous; review order before assigning IDs")
            if abs(y1 - (start // columns + 1) * cell_height) > cell_height * 0.35:
                raise ValueError("Bottle row is too far from the expected grid")
            ordered.append(box)
    for i, a in enumerate(ordered):
        for b in ordered[i + 1:]:
            if min(a[2], b[2]) > max(a[0], b[0]) and min(a[3], b[3]) > max(a[1], b[1]):
                raise ValueError("Bottle crops overlap; leave more transparent space")
    return ordered


def prepare(sheet, ids, columns, rows, height=256, layout="auto"):
    if columns < 1 or rows < 1 or height < 16:
        raise ValueError("Grid dimensions must be positive; output height must be at least 16")
    if not isinstance(ids, list) or not ids or any(not isinstance(name, str) or not name or
            any(c not in "abcdefghijklmnopqrstuvwxyz0123456789_" for c in name) for name in ids):
        raise ValueError("IDs must be a non-empty array of lowercase product IDs")
    if len(ids) > columns * rows or len(set(ids)) != len(ids):
        raise ValueError("IDs must be unique and fit in the grid")
    sheet = sheet.convert("RGBA")
    if sheet.getchannel("A").getextrema()[0] == 255:
        raise ValueError("Use a transparent sheet, not an opaque poster")
    boxes = ordered_boxes(sheet, columns, rows, len(ids))
    if layout == "grid":
        for index, (x0, y0, x1, y1) in enumerate(boxes):
            col, row = index % columns, index // columns
            if not (col * sheet.width / columns < x0 < x1 < (col + 1) * sheet.width / columns and
                    row * sheet.height / rows < y0 < y1 < (row + 1) * sheet.height / rows):
                raise ValueError(f"{ids[index]} crosses a fixed cell boundary; try --layout auto")
    alpha = sheet.getchannel("A").point(lambda a: 0 if a < 8 else 255 if a > 248 else a)
    sheet.putalpha(alpha)
    outputs = []
    for name, (x0, y0, x1, y1) in zip(ids, boxes):
        left, top, right, bottom = max(0, x0 - 2), max(0, y0 - 2), min(sheet.width, x1 + 2), min(sheet.height, y1 + 2)
        # Split narrow transparent gutters instead of borrowing pixels from a neighboring bottle.
        # Only the optional padding shrinks; every opaque silhouette remains whole.
        for bx0, by0, bx1, by1 in boxes:
            if min(x1 + 2, bx1) > max(x0 - 2, bx0):
                if by0 >= y1: bottom = min(bottom, (y1 + by0) // 2)
                if by1 <= y0: top = max(top, (by1 + y0 + 1) // 2)
            if min(y1 + 2, by1) > max(y0 - 2, by0):
                if bx0 >= x1: right = min(right, (x1 + bx0) // 2)
                if bx1 <= x0: left = max(left, (bx1 + x0 + 1) // 2)
        crop = (left, top, right, bottom)
        bottle = sheet.crop(crop)
        inner_height = height - 4
        width = max(1, round(bottle.width * inner_height / bottle.height))
        bottle = bottle.resize((width, inner_height), Image.Resampling.LANCZOS)
        image = Image.new("RGBA", (width + 4, height))
        image.alpha_composite(bottle, (2, 2))
        outputs.append((name, image, {"sourceBounds": list(crop), "relativeHeight": round((y1 - y0) / (sheet.height / rows), 3)}))
    return outputs


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("sheet", type=Path)
    parser.add_argument("ids", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--columns", type=int, required=True)
    parser.add_argument("--rows", type=int, required=True)
    parser.add_argument("--height", type=int, default=256)
    parser.add_argument("--layout", choices=["auto", "grid"], default="auto")
    parser.add_argument("--overwrite", action="store_true")
    args = parser.parse_args()
    try:
        prepared = prepare(Image.open(args.sheet), json.loads(args.ids.read_text()), args.columns, args.rows, args.height, args.layout)
        if not args.overwrite and any((args.output / f"{name}.png").exists() for name, _, _ in prepared):
            raise ValueError("Output already exists; choose a new folder or explicitly pass --overwrite")
    except ValueError as error:
        parser.error(str(error))
    args.output.mkdir(parents=True, exist_ok=True)
    manifest = []
    for name, image, metadata in prepared:
        target = args.output / f"{name}.png"
        image.save(target, optimize=True)
        manifest.append({"id": name, "width": image.width, "height": image.height, "bytes": target.stat().st_size, **metadata})
    print(json.dumps({"layout": args.layout, "bottles": manifest, "totalBytes": sum(x["bytes"] for x in manifest)}, indent=2))


if __name__ == "__main__":
    main()
