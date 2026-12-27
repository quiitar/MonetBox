#!/usr/bin/env python3
"""Regression checks for the branded Android status-bar notification glyph."""
import re
import unittest
from pathlib import Path

from PIL import Image, ImageChops

ROOT = Path(__file__).resolve().parents[2]
MAIN = ROOT / "app/android/app/src/main"
SIZES = {"mdpi": 24, "hdpi": 36, "xhdpi": 48, "xxhdpi": 72, "xxxhdpi": 96}


class NotificationIconTest(unittest.TestCase):
    def test_all_notification_builders_use_brand_small_icon(self):
        calls = []
        for path in (MAIN / "kotlin").rglob("*.kt"):
            text = path.read_text(encoding="utf-8")
            for call in re.finditer(r"\.setSmallIcon\(\s*([^)]*?)\s*\)", text, re.S):
                calls.append((path.relative_to(MAIN), call.group(1).strip()))
        self.assertGreaterEqual(len(calls), 10)
        for path, argument in calls:
            with self.subTest(path=path, argument=argument):
                self.assertEqual(argument, "R.drawable.ic_monetbox_notification")

    def test_each_density_is_white_alpha_and_matches_launcher_monogram(self):
        master = ROOT / "app/assets/icons/ic_launcher_monochrome.png"
        with Image.open(master) as image:
            alpha = image.convert("RGBA").getchannel("A")
        scale = alpha.width / 108
        crop = alpha.crop(tuple(round(v * scale) for v in (22, 22, 86, 86)))
        for density, size in SIZES.items():
            with self.subTest(density=density):
                path = MAIN / "res" / f"drawable-{density}" / "ic_monetbox_notification.png"
                self.assertTrue(path.is_file(), f"Missing {path.name} at {density}")
                with Image.open(path) as raw:
                    icon = raw.convert("RGBA")
                self.assertEqual(icon.size, (size, size))
                actual = icon.getchannel("A")
                self.assertEqual(actual.getextrema(), (0, 255))
                self.assertEqual(icon.convert("RGB").getextrema(), ((255, 255),) * 3)
                box = actual.getbbox()
                self.assertGreater(box[0], 0)
                self.assertGreater(box[1], 0)
                self.assertLess(box[2], size)
                self.assertLess(box[3], size)
                # Compare thresholded silhouettes to allow raster rounding.
                expected = crop.resize((size, size), Image.Resampling.LANCZOS)
                a = actual.point(lambda x: 255 if x >= 128 else 0)
                b = expected.point(lambda x: 255 if x >= 128 else 0)
                intersection = ImageChops.multiply(a, b).histogram()[255]
                union = ImageChops.lighter(a, b).histogram()[255]
                self.assertGreaterEqual(intersection / union, 0.92)


if __name__ == "__main__":
    unittest.main()
