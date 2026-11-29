"""The L9 crystal decor scene is the committed output of tools/place_crystal_decor.py (deterministic), uses only the
derived crystal art, carries no physics, light or placeholder node; props keep off the pens, points (banana peel homes
included) and the walking paths, the crystal halos pulse with a period of two seconds or more, and every derived
file name is free of the asset deny tokens."""
import re
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
import common  # noqa: E402
import place_crystal_decor as decor  # noqa: E402

FORBIDDEN = ("StaticBody2D", "RigidBody2D", "CharacterBody2D", "Area2D", "CollisionShape2D", "CollisionPolygon2D",
             "ColorRect", "Polygon2D", "Line2D", "PointLight2D", "DirectionalLight2D", "LightOccluder2D",
             "CanvasModulate")
DENY = ("war", "cannon", "bomb", "blood", "skull", "explosion", "fire", "gun", "kill")
PENS = decor.PENS


class CrystalDecorTest(unittest.TestCase):
    def test_committed_scene_is_up_to_date(self):
        out = common.TESTDATA / "test_crystal_decor" / "l9_crystal_decor.tscn"
        out.parent.mkdir(parents=True, exist_ok=True)
        self.assertEqual(decor.main(["--out", str(out)]), 0)
        self.assertEqual(out.read_bytes(), (common.REPO / decor.OUT).read_bytes(),
                         "rerun python tools/place_crystal_decor.py")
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
                self.assertTrue(rel.startswith("assets/graphics/crystal-derived/"), rel)
        for kind in FORBIDDEN:
            self.assertNotIn('type="%s"' % kind, text)

    def test_props_keep_off_zones_points_and_paths(self):
        rows = decor.read_layout()
        level = decor.read_level()
        for zone in PENS + ("crystal_lane", "cave_slick"):
            self.assertIn(zone, level["zones"])
        self.assertIn("Markers/Spawn", level["points"])
        for n in (1, 2, 3):
            self.assertIn("HomePoints/banana_peel_%d" % n, level["points"])
        self.assertEqual(len(decor.paths(level)), 5)
        layout = decor.place(rows, level)
        self.assertGreaterEqual(len(layout["Walls"]), 12)
        self.assertGreaterEqual(len(layout["Crystals"]), 10)
        self.assertGreaterEqual(len(layout["Rocks"]), 4)
        self.assertEqual({p[1] for p in layout["Crystals"]}, set(decor.CRYSTALS), "all three crystal colours")
        for _layer, props in layout.items():
            for name, tex, base, scale, _flip in props:
                rect = decor.sprite_rect(base, tex, scale)
                self.assertTrue(decor._free(base, rect, level), name)
                for a, b in decor.paths(level):
                    self.assertGreaterEqual(decor._seg_dist(base, a, b), decor.PATH_CLEARANCE, name)

    def test_props_stand_on_land_and_walls_line_the_edge(self):
        rows = decor.read_layout()
        layout = decor.place(rows, decor.read_level())
        for _layer, props in layout.items():
            for name, _tex, (x, y), _scale, _flip in props:
                self.assertTrue(decor.is_land(rows, int(x // decor.CELL), int((y - 1) // decor.CELL)), name)
        edge = set(decor.candidates(rows, "edge"))
        for name, _tex, (x, y), _scale, _flip in layout["Walls"]:
            self.assertIn((int(x // decor.CELL), int((y - 1) // decor.CELL)), edge, name)

    def test_glows_pulse_slowly(self):
        layout = decor.place(decor.read_layout(), decor.read_level())
        for prop in layout["Crystals"]:
            glow = decor.glow_for(prop)
            self.assertLessEqual(glow["hz"], 0.5, "period of at least 2 s")
            self.assertGreater(glow["hz"], 0.0)
        glows = decor.pool_glows(decor.read_layout())
        self.assertEqual(len(glows), len(decor.pools(decor.read_layout())))
        self.assertGreaterEqual(len(glows), 3, "a glow over every inland pool")
        text = (common.REPO / decor.OUT).read_text(encoding="utf-8")
        self.assertEqual(text.count('script = ExtResource("3_glow")'), len(layout["Crystals"]) + len(glows))

    def test_derived_file_names_are_clean(self):
        folder = common.REPO / "assets" / "graphics" / "crystal-derived"
        names = sorted(p.name for p in folder.glob("*.png"))
        self.assertEqual(names, ["banana_peel.png", "cave_floor_detail@2.png", "cave_rock_small.png",
                                 "cave_rock_wall.png", "crystal_cluster_a.png", "crystal_cluster_b.png",
                                 "crystal_cluster_c.png", "crystal_glow.png"])
        for name in names:
            for token in DENY:
                self.assertNotIn(token, re.split(r"[^a-z0-9]+", name.lower()), name)


if __name__ == "__main__":
    unittest.main()
