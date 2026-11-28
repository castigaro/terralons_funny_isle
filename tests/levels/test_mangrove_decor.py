"""The L6 mangrove decor scene is the committed output of tools/place_mangrove_decor.py (deterministic), uses only
the derived mangrove art and carries no physics or placeholder node; props keep off zones and points."""
import re
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
import common  # noqa: E402
import place_mangrove_decor as decor  # noqa: E402

FORBIDDEN = ("StaticBody2D", "RigidBody2D", "CharacterBody2D", "Area2D", "CollisionShape2D", "CollisionPolygon2D",
             "ColorRect", "Polygon2D", "Line2D")


class MangroveDecorTest(unittest.TestCase):
    def test_committed_scene_is_up_to_date(self):
        out = common.TESTDATA / "test_mangrove_decor" / "l6_mangrove_decor.tscn"
        out.parent.mkdir(parents=True, exist_ok=True)
        self.assertEqual(decor.main(["--out", str(out)]), 0)
        self.assertEqual(out.read_bytes(), (common.REPO / decor.OUT).read_bytes(),
                         "rerun python tools/place_mangrove_decor.py")
        self.assertEqual(decor.main(["--check"]), 0)

    def test_generator_is_deterministic(self):
        self.assertEqual(decor.generate(), decor.generate())

    def test_resources_are_the_derived_art(self):
        text = (common.REPO / decor.OUT).read_text(encoding="utf-8")
        paths = re.findall(r'path="res://([^"]+)"', text)
        self.assertGreaterEqual(len(paths), 4)
        for rel in paths:
            self.assertTrue((common.REPO / rel).is_file(), rel)
            if rel.startswith("assets/"):
                self.assertTrue(rel.startswith("assets/graphics/mangrove-derived/"), rel)
        for kind in FORBIDDEN:
            self.assertNotIn('type="%s"' % kind, text)

    def test_props_keep_off_zones_and_points(self):
        rows = decor.read_layout()
        level = decor.read_level()
        for zone in ("tide_pool", "lily_pads", "boardwalk", "mud_lane"):
            self.assertIn(zone, level["zones"])
        self.assertIn("Markers/Spawn", level["points"])
        self.assertTrue(any(name.startswith("Actors/TidePoolGate/Slot") for name in level["points"]))
        layout = decor.place(rows, level)
        for layer, props in layout.items():
            self.assertGreater(len(props), 5, layer)
            for name, base, scale, _flip in props:
                self.assertTrue(decor._free(base, decor.sprite_rect(base, layer, scale), level), name)


if __name__ == "__main__":
    unittest.main()
