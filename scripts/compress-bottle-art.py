#!/usr/bin/env python3
"""Encode prepared PNG portraits as pixel-exact WebP; requires cwebp and Pillow.

Keep the source PNGs outside the app as editable masters. Output is committed only
after the whole batch passes RGBA pixel equality, including invisible RGB values.
"""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import tempfile

from PIL import Image


def validate_pixels(source, encoded):
    with Image.open(source) as original, Image.open(encoded) as compressed:
        original = original.convert("RGBA")
        compressed = compressed.convert("RGBA")
        if original.size != compressed.size or original.tobytes() != compressed.tobytes():
            raise ValueError(f"Decoded pixels differ: {source.name}")
        return original.size


def compress(source, output, encoder, overwrite=False):
    source, output = source.resolve(), output.resolve()
    if source == output:
        raise ValueError("Keep source masters and compressed output in separate directories")
    inputs = sorted(source.glob("*.png"))
    if not inputs:
        raise ValueError("No source PNGs found")
    targets = [output / (path.stem + ".webp") for path in inputs]
    if not overwrite and any(path.exists() for path in targets):
        raise ValueError("Output exists; use a new directory or --overwrite")
    records = []
    with tempfile.TemporaryDirectory(prefix="bottle-webp-") as temporary:
        staging = Path(temporary)
        for path in inputs:
            encoded = staging / (path.stem + ".webp")
            subprocess.run([encoder, "-quiet", "-lossless", "-exact", "-q", "75", "-m", "4",
                            str(path), "-o", str(encoded)], check=True)
            width, height = validate_pixels(path, encoded)
            records.append({"id": path.stem, "width": width, "height": height,
                            "sourceBytes": path.stat().st_size, "bytes": encoded.stat().st_size,
                            "sourceSHA256": hashlib.sha256(path.read_bytes()).hexdigest(),
                            "sha256": hashlib.sha256(encoded.read_bytes()).hexdigest()})
        output.mkdir(parents=True, exist_ok=True)
        for target in targets:
            shutil.copy2(staging / target.name, target)
    return {"format": "webp", "mode": "lossless-exact", "effort": {"quality": 75, "method": 4}, "encoder": subprocess.check_output([encoder, "-version"], text=True).splitlines()[0],
            "count": len(records), "sourceBytes": sum(row["sourceBytes"] for row in records),
            "totalBytes": sum(row["bytes"] for row in records), "bottles": records}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--encoder", default=shutil.which("cwebp"))
    parser.add_argument("--overwrite", action="store_true")
    parser.add_argument("--widget-output-list", type=Path,
                        help="Update Xcode's sandbox allowlist for pruning the widget copy")
    args = parser.parse_args()
    if not args.encoder:
        parser.error("cwebp is required")
    try:
        manifest = compress(args.source, args.output, args.encoder, args.overwrite)
    except (ValueError, subprocess.CalledProcessError) as error:
        parser.error(str(error))
    if args.widget_output_list:
        prefix = "$(TARGET_BUILD_DIR)/$(UNLOCALIZED_RESOURCES_FOLDER_PATH)/Kit_Ink.bundle/Bottles"
        entries = [prefix] + [prefix + "/" + path.name for path in sorted(args.output.glob("*.webp"))]
        args.widget_output_list.write_text("\n".join(entries) + "\n")
    print(json.dumps(manifest, indent=2))


if __name__ == "__main__":
    main()
