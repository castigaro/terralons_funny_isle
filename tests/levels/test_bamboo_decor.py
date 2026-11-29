"""The L8 bamboo decor scene is the committed output of tools/place_bamboo_decor.py (deterministic), uses only the
derived bamboo art and the white puff of the smoke pack, carries no physics or placeholder node; props keep off zones,
points, vents and the walking paths, and every derived file name is free of the asset deny tokens."""
import re
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
import common  # noqa: E402
import place_bamboo_decor as decor  # noqa: E402

FORBIDDEN = ("StaticBody2D", "RigidBody2D", "CharacterBody2D", "Area2D", "CollisionShape2D", "CollisionPolygon2D",
             "ColorRect", "Polygon2D", "Line2D")
DENY = ("war", "cannon", "bomb", "blood", "skull", "explosion", "fire", "gun", "kill")


class BambooDecorTest(unittest.TestCase):
    def test_committed_scene_is_up_to_date(self):
        out = common.TESTDATA / "test_bamboo_decor" / "l8_bamboo_decor.tscn"
        out.parent.mkdir(parents=True, exist_ok=True)
        self.assertEqual(decor.main(["--out", str(out)]), 0)
        self.assertEqual(out.read_bytes(), (common.REPO / decor.OUT).read_bytes(),
                         "rerun python tools/place_bamboo_decor.py")
        self.assertEqual(decor.main(["--check"]), 0)

    def test_generator_is_deterministic(self):
        self.assertEqual(decor.generate(), decor.generate())

    def test_resources_are_the_derived_art(self):
        text = (common.REPO / decor.OUT).read_text(encoding="utf-8")
        paths = re.findall(r'path="res://([^"]+)"', text)
        self.assertGreaterEqual(len(paths), 5)
        for rel in paths:
            self.assertTrue((common.REPO / rel).is_file(), rel)
            if rel.startswith("assets/"):
                self.assertTrue(rel.startswith("assets/graphics/bamboo-derived/")
                                or rel == "assets/graphics/smoke/PNG/White puff/whitePuff05.png", rel)
        for kind in FORBIDDEN:
            self.assertNotIn('type="%s"' % kind, text)

    def test_props_keep_off_zones_points_vents_and_paths(self):
        rows = decor.read_layout()
        level = decor.read_level()
        for zone in decor.PENS + ("west_vents", "east_vents"):
            self.assertIn(zone, level["zones"])
        self.assertIn("Markers/Spawn", level["points"])
        self.assertGreaterEqual(len(level["vents"]), 6)
        self.assertEqual(len(decor.paths(level)), 4)
        layout = decor.place(rows, level)
        self.assertGreaterEqual(len(layout["Bamboo"]), 8)
        self.assertGreaterEqual(len(layout["Clumps"]), 8)
        self.assertGreaterEqual(len(layout["Rims"]), 6)
        for _layer, props in layout.items():
            for name, tex, base, scale, _flip in props:
                rect = decor.sprite_rect(base, tex, scale)
                self.assertTrue(decor._free(base, rect, level), name)
                for vx, vy in level["vents"].values():
                    self.assertGreaterEqual(((base[0] - vx) ** 2 + (base[1] - vy) ** 2) ** 0.5, decor.VENT_CLEARANCE)
                for a, b in decor.paths(level):
                    self.assertGreaterEqual(decor._seg_dist(base, a, b), decor.PATH_CLEARANCE, name)

    def test_props_stand_on_land_and_steam_over_pools(self):
        rows = decor.read_layout()
        layout = decor.place(rows, decor.read_level())
        for _layer, props in layout.items():
            for name, _tex, (x, y), _scale, _flip in props:
                self.assertTrue(decor.is_land(rows, int(x // decor.CELL), int((y - 1) // decor.CELL)), name)
        pools = decor.pools(rows)
        self.assertGreaterEqual(len(pools), 3, "inland steam pools")
        spots = decor.steam_spots(rows)
        self.assertEqual(len(spots), len(pools))
        for _name, (x, y), _ext in spots:
            self.assertFalse(decor.is_land(rows, int(x // decor.CELL), int(y // decor.CELL)))

    def test_derived_file_names_are_clean(self):
        folder = common.REPO / "assets" / "graphics" / "bamboo-derived"
        names = sorted(p.name for p in folder.glob("*.png"))
        self.assertEqual(names, ["bamboo_clump.png", "bamboo_stalks.png", "pool_rim.png", "stone_moss_detail@2.png",
                                 "stone_vent.png"])
        for name in names:
            for token in DENY:
                self.assertNotIn(token, re.split(r"[^a-z0-9]+", name.lower()), name)


if __name__ == "__main__":
    unittest.main()
