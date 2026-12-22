from unittest import TestCase, main

from PIL import Image

from building_scale import PERSON_PX, check_scale


class BuildingScaleTests(TestCase):
    def setUp(self):
        self.sheet = Image.new("RGBA", (2048, 512))
        for x in range(0, 2048, 512):
            self.sheet.paste("white", (x + 220, 50, x + 274, 458))
        self.render = dict(footprint={"mask": ["#"]}, ground_width_px=56.2, scale=.67)

    def test_lamp_regression_and_automatic_scale(self):
        lamp = {"name": "lamp"}
        result = check_scale(lamp, self.render, self.sheet, [{"instance_id": "street"}])
        self.assertEqual(len(result["failures"]), 4)
        self.assertAlmostEqual(result["measured"][0] * PERSON_PX, 156, delta=1)
        self.assertEqual(self.render["scale"], .67)
        self.render["scale"] = .235
        self.assertFalse(check_scale(lamp, self.render, self.sheet, [])["failures"])
        lamp["scale"] = "auto"
        fixed = check_scale(lamp, self.render, self.sheet, [])
        self.assertEqual(fixed["measured"], [1.55, 1.55])
        self.assertEqual(self.render["scale"], result["suggested_scale"])

    def test_door_uses_visible_frames_and_rounded_footprints(self):
        house = {"name": "house", "scale_check": {"door_px": [40, None, 48, None]}}
        render = dict(footprint={"w": 2, "h": 3}, ground_width_px=80, scale=1)
        entries = [dict(instance_id="small"), dict(instance_id="big", scale=1.01, rotation=1)]
        report = check_scale(house, render, self.sheet, entries, person_px=40)
        # 1.01 rounds 2x3 up to 3x4. At 1.1 only the taller doorway is too big.
        self.assertEqual(report["measured"], [1, 1.697])
        self.assertFalse(report["failures"])
        entries[1]["scale"] = 1.1
        report = check_scale(house, render, self.sheet, entries, person_px=40)
        self.assertEqual(report["failures"], [{"instance": "big", "frame": 2, "people": 1.848}])
        self.assertIsNone(report["suggested_scale"])
        with self.assertRaisesRegex(ValueError, "共同"):
            check_scale(dict(house, scale="auto"), render, self.sheet, entries, person_px=40)

    def test_no_inferred_door_from_roof_and_no_silent_auto(self):
        house = {"name": "house"}
        self.assertIsNone(check_scale(house, self.render, self.sheet, []))
        with self.assertRaises(ValueError):
            check_scale(dict(house, scale="auto"), self.render, self.sheet, [])
        for rule in ({"door_px": [None]*4}, {"door_px": [513, 1, 1, 1]},
                     {"people": [2, 1]}, {"people": [0, 2]}, {"door": 35}):
            with self.subTest(rule=rule), self.assertRaises(ValueError):
                check_scale(dict(house, scale_check=rule), self.render, self.sheet, [])

    def test_four_directions_ignore_transparent_padding(self):
        self.sheet.paste("white", (1570, 2, 1580, 10))
        self.sheet.putpixel((1, 0), (255, 255, 255, 5))
        self.render["scale"] = .235
        lamp = {"name": "lamp", "scale_check": {"people": [1.4, 1.6]}}
        result = check_scale(lamp, self.render, self.sheet, [])
        self.assertEqual([v["frame"] for v in result["failures"]], [3])


if __name__ == "__main__":
    main()
