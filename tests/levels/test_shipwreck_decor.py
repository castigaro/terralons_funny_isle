"""The L7 shipwreck decor scene is the committed output of tools/place_shipwreck_decor.py (deterministic), uses only
the derived shipwreck art and the theme driftwood, carries no physics or placeholder node; standing props keep off
zones and points, deck patches keep off the pens."""
import re
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
import common  # noqa: E402
import place_shipwreck_decor as decor  # noqa: E402

FORBIDDEN = ("StaticBody2D", "RigidBody2D", "CharacterBody2D", "Area2D", "CollisionShape2D", "CollisionPolygon2D",
             "ColorRect", "Polygon2D", "Line2D")


class ShipwreckDecorTest(unittest.TestCase):
    def test_committed_scene_is_up_to_date(self):
        out = common.TESTDATA / "test_shipwreck_decor" / "l7_shipwreck_decor.tscn"
        out.parent.mkdir(parents=True, exist_ok=True)
        self.assertEqual(decor.main(["--out", str(out)]), 0)
        self.assertEqual(out.read_bytes(), (common.REPO / decor.OUT).read_bytes(),
                         "rerun python tools/place_shipwreck_decor.py")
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
                self.assertTrue(rel.startswith("assets/graphics/shipwreck-derived/")
                                or rel.startswith("assets/graphics/theme-derived/driftwood_"), rel)
        for kind in FORBIDDEN:
            self.assertNotIn('type="%s"' % kind, text)

    def test_props_keep_off_zones_and_points(self):
        rows = decor.read_layout()
        level = decor.read_level()
        for zone in decor.PENS + ("spill_deck", "wet_shore"):
            self.assertIn(zone, level["zones"])
        self.assertIn("Markers/Spawn", level["points"])
        self.assertTrue(any(name.startswith("Actors/RockPoolGate/Slot") for name in level["points"]))
        layout = decor.place(rows, level)
        self.assertEqual(len([p for p in layout["Wreck"] if p[1] == "wreck_hull"]), 1)
        self.assertGreaterEqual(len(layout["Barrels"]) + len(layout["Crates"]), 10)
        self.assertGreaterEqual(len(layout["Rigging"]), 1)
        self.assertGreaterEqual(len(layout["Deck"]), 8)
        for layer, props in layout.items():
            for name, tex, base, scale, _flip in props:
                rect = decor.sprite_rect(base, tex, scale)
                if layer == "Deck":
                    self.assertTrue(decor._deck_free(rect, level), name)
                elif layer != "Wreck":
                    self.assertTrue(decor._free(base, rect, level), name)

    def test_wreck_lies_in_the_water(self):
        rows = decor.read_layout()
        for _tex, x, y, _scale, _flip in decor.WRECK:
            cx, cy = int(x // decor.CELL), int((y - 64) // decor.CELL)
            self.assertFalse(decor.is_land(rows, cx, cy), "wreck base at %d,%d on land" % (x, y))


if __name__ == "__main__":
    unittest.main()
