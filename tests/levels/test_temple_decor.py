"""The L10 temple decor scene is the committed output of tools/place_temple_decor.py (deterministic), uses only the
derived temple art and the wind banner prop, carries no physics or placeholder node; props keep off zones, points and the
walking paths and stand on land, and every derived file name is free of the asset deny tokens."""
import re
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
import common  # noqa: E402
import place_temple_decor as decor  # noqa: E402

FORBIDDEN = ("StaticBody2D", "RigidBody2D", "CharacterBody2D", "Area2D", "CollisionShape2D", "CollisionPolygon2D",
             "ColorRect", "Polygon2D", "Line2D")
DENY = ("war", "cannon", "bomb", "blood", "skull", "explosion", "fire", "gun", "kill")
PENS = ("reflecting_pool", "bell_shrine", "column_hall", "old_kitchen", "bell_tower", "lotus_basin", "sky_well")


class TempleDecorTest(unittest.TestCase):
    def test_committed_scene_is_up_to_date(self):
        out = common.TESTDATA / "test_temple_decor" / "l10_temple_decor.tscn"
        out.parent.mkdir(parents=True, exist_ok=True)
        self.assertEqual(decor.main(["--out", str(out)]), 0)
        self.assertEqual(out.read_bytes(), (common.REPO / decor.OUT).read_bytes(),
                         "rerun python tools/place_temple_decor.py")
        self.assertEqual(decor.main(["--check"]), 0)

    def test_generator_is_deterministic(self):
        self.assertEqual(decor.generate(), decor.generate())

    def test_resources_are_the_derived_art(self):
        text = (common.REPO / decor.OUT).read_text(encoding="utf-8")
        paths = re.findall(r'path="res://([^"]+)"', text)
        self.assertGreaterEqual(len(paths), 6)
        for rel in paths:
            self.assertTrue((common.REPO / rel).is_file(), rel)
            if rel.startswith("assets/"):
                self.assertTrue(rel.startswith("assets/graphics/temple-derived/"), rel)
        self.assertIn('path="res://scenes/levels/props/wind_banner.tscn"', text)
        for kind in FORBIDDEN:
            self.assertNotIn('type="%s"' % kind, text)

    def test_props_keep_off_zones_points_and_paths(self):
        rows = decor.read_layout()
        level = decor.read_level()
        for zone in PENS + ("parrot_flee", "monkey_ledge", "stair_lane", "wet_steps"):
            self.assertIn(zone, level["zones"])
        self.assertIn("Markers/Spawn", level["points"])
        self.assertEqual(len(decor.paths(level)), 7)
        layout = decor.place(rows, level)
        minimum = {"Banners": 6, "Columns": 8, "BrokenColumns": 6, "Stairs": 3, "Statues": 3}
        for layer, count in minimum.items():
            self.assertGreaterEqual(len(layout[layer]), count, layer)
        for _layer, props in layout.items():
            for name, tex, base, scale, _flip in props:
                rect = decor.sprite_rect(base, tex, scale)
                self.assertTrue(decor._free(base, rect, level), name)
                for a, b in decor.paths(level):
                    self.assertGreaterEqual(decor._seg_dist(base, a, b), decor.PATH_CLEARANCE, name)

    def test_props_stand_on_land(self):
        rows = decor.read_layout()
        layout = decor.place(rows, decor.read_level())
        for _layer, props in layout.items():
            for name, _tex, (x, y), _scale, _flip in props:
                self.assertTrue(decor.is_land(rows, int(x // decor.CELL), int((y - 1) // decor.CELL)), name)

    def test_derived_file_names_are_clean(self):
        folder = common.REPO / "assets" / "graphics" / "temple-derived"
        names = sorted(p.name for p in folder.glob("*.png"))
        self.assertEqual(names, ["banner.png", "column.png", "column_broken.png", "flagstone_detail@2.png", "leaf.png",
                                 "pole.png", "stairs.png", "statue.png", "wind_arrow.png"])
        for name in names:
            for token in DENY:
                self.assertNotIn(token, re.split(r"[^a-z0-9]+", name.lower()), name)


if __name__ == "__main__":
    unittest.main()
