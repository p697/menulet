import importlib.util
from pathlib import Path
import unittest
from PIL import Image, ImageDraw

spec = importlib.util.spec_from_file_location('bottle_art', Path(__file__).parents[1] / 'prepare-bottle-art.py')
bottle_art = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bottle_art)


class BottleSheetTests(unittest.TestCase):
    def sheet(self):
        image = Image.new('RGBA', (400, 400))
        draw = ImageDraw.Draw(image)
        # The first row drifts below y=200; a short bottle must stay in that row.
        draw.rectangle((60, 20, 110, 210), fill='red')
        draw.rectangle((260, 130, 310, 210), fill='green')
        draw.rectangle((60, 240, 110, 380), fill='blue')
        draw.rectangle((260, 260, 310, 380), fill='yellow')
        return image

    def test_drifted_rows_and_squat_bottles_keep_row_major_identity(self):
        outputs = bottle_art.prepare(self.sheet(), ['red', 'green', 'blue', 'yellow'], 2, 2)
        self.assertEqual([x[0] for x in outputs], ['red', 'green', 'blue', 'yellow'])
        self.assertEqual([x[1].getpixel((x[1].width // 2, 128))[:3] for x in outputs],
                         [(255, 0, 0), (0, 128, 0), (0, 0, 255), (255, 255, 0)])
        for _, image, _ in outputs:
            self.assertEqual(image.height, 256)
            self.assertEqual(image.getpixel((0, 0))[3], 0)
        with self.assertRaisesRegex(ValueError, 'fixed cell'):
            bottle_art.prepare(self.sheet(), ['red', 'green', 'blue', 'yellow'], 2, 2, layout='grid')

    def test_missing_or_touching_bottles_are_rejected(self):
        image = self.sheet()
        ImageDraw.Draw(image).rectangle((50, 235, 120, 390), fill=(0, 0, 0, 0))
        with self.assertRaisesRegex(ValueError, 'found 3'):
            bottle_art.prepare(image, ['a', 'b', 'c', 'd'], 2, 2)
        image = self.sheet()
        ImageDraw.Draw(image).rectangle((80, 205, 90, 245), fill='red')
        with self.assertRaisesRegex(ValueError, 'found 3'):
            bottle_art.prepare(image, ['a', 'b', 'c', 'd'], 2, 2)

    def test_opaque_sheet_and_unsafe_ids_fail_before_output(self):
        with self.assertRaisesRegex(ValueError, 'transparent'):
            bottle_art.prepare(Image.new('RGB', (400, 400), 'white'), ['a'], 1, 1)
        for ids in [[], ['../escape'], ['a', 'a'], [{'id': 'a'}]]:
            with self.assertRaises(ValueError):
                bottle_art.prepare(self.sheet(), ids, 2, 2)

    def test_tiny_alpha_noise_is_not_an_extra_bottle(self):
        image = self.sheet()
        ImageDraw.Draw(image).rectangle((10, 10, 12, 12), fill='white')
        self.assertEqual(len(bottle_art.prepare(image, ['a', 'b', 'c', 'd'], 2, 2)), 4)

    def test_narrow_transparent_gutter_keeps_both_bottles_whole(self):
        image = Image.new('RGBA', (200, 400))
        draw = ImageDraw.Draw(image)
        draw.rectangle((70, 15, 130, 196), fill='red')
        draw.rectangle((70, 200, 130, 380), fill='blue')
        outputs = bottle_art.prepare(image, ['red', 'blue'], 1, 2)
        first, second = outputs[0][2]['sourceBounds'], outputs[1][2]['sourceBounds']
        self.assertGreaterEqual(first[3], 197)
        self.assertLessEqual(second[1], 200)
        self.assertLessEqual(first[3], second[1])
        for (_, asset, _), forbidden in zip(outputs, [2, 0]):
            pixels = asset.tobytes()
            self.assertTrue(all(pixels[i + forbidden] == 0 for i in range(0, len(pixels), 4) if pixels[i + 3] > 128))


if __name__ == '__main__':
    unittest.main()
