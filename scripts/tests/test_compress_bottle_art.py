import importlib.util
from pathlib import Path
import shutil
import tempfile
import unittest

from PIL import Image

spec = importlib.util.spec_from_file_location("compress_bottle_art", Path(__file__).parents[1] / "compress-bottle-art.py")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class CompressionTests(unittest.TestCase):
    @unittest.skipUnless(shutil.which("cwebp"), "cwebp is not installed")
    def test_roundtrip_preserves_transparent_rgb_and_partial_alpha(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            source = root / "source"
            source.mkdir()
            image = Image.new("RGBA", (4, 1))
            image.putdata([(42, 71, 128, 0), (239, 23, 51, 1), (11, 191, 78, 127), (255, 254, 253, 255)])
            image.save(source / "sample.png")
            report = module.compress(source, root / "output", shutil.which("cwebp"))
            self.assertEqual(report["count"], 1)
            self.assertEqual(Image.open(root / "output/sample.webp").convert("RGBA").tobytes(), image.tobytes())

    def test_alpha_or_hidden_rgb_changes_are_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            original = Image.new("RGBA", (2, 1), (30, 60, 90, 0))
            original.save(root / "original.png")
            for pixel in [(31, 60, 90, 0), (30, 60, 90, 1)]:
                changed = original.copy()
                changed.putpixel((0, 0), pixel)
                changed.save(root / "changed.png")
                with self.assertRaisesRegex(ValueError, "Decoded pixels differ"):
                    module.validate_pixels(root / "original.png", root / "changed.png")


if __name__ == "__main__":
    unittest.main()
