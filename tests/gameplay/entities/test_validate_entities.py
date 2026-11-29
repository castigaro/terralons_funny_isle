"""Tests for tools/validate_entities.py: the real data passes and every invalid fixture fails with its message."""
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

TOOLS = Path(__file__).resolve().parents[3] / "tools"
sys.path.insert(0, str(TOOLS))
import common  # noqa: E402
import validate_entities  # noqa: E402

REPO = common.REPO
VALIDATOR = TOOLS / "validate_entities.py"
FIXTURES = REPO / "tests" / "fixtures" / "entities"

EXPECTED = {
    "invalid_missing_key": "animals.chicken.speed: missing",
    "invalid_unknown_key": "animals.chicken.hitpoints: unknown field",
    "invalid_unknown_lure": "animals.monkey.lure_item: unknown lure item banana",
    "invalid_missing_sprite": "animals.chicken.sprite: sprite not found",
    "invalid_denied_sprite": "items.coconut.sprite: sprite name is deny-listed (muzzle)",
    "invalid_small_sprite": "animals.chicken.sprite: sprite too small at 720p",
    "invalid_reaction_too_long": "bonk_seconds + panic_duration exceeds reaction_max_seconds",
    "invalid_missing_name_key": "name_key entities.name_dragon not found",
    "invalid_item_swims": "items.hat.swims: items cannot swim",
    "invalid_kind_collision": "kind chicken is both an animal and an item",
    "invalid_carry_weight": "animals.chicken.carry_weight: outside the castaway",
}
REQUIRED_ANIMALS = {"chicken", "duck", "goat", "pig", "monkey", "parrot", "penguin", "frog", "crab"}
# Drawn in the round-outline style of the animal pack by tools/derive_mangrove_art.gd.
DERIVED_ANIMAL_SPRITES = {"crab": "assets/graphics/mangrove-derived/"}
REQUIRED_ITEMS = {"coconut", "hat", "bucket", "sand_pail", "banana_peel"}
# Drawn in the outlined style of the item pack by tools/derive_crystal_art.gd (the pack has no banana).
DERIVED_ITEM_SPRITES = {"banana_peel": "assets/graphics/crystal-derived/"}


def fixture(name: str) -> dict:
    return json.loads((FIXTURES / (name + ".json")).read_text(encoding="utf-8"))


def errors_of(name: str) -> list:
    data = fixture(name)
    return validate_entities.validate_data(data["animals"], data["items"], validate_entities.make_context(REPO))


class ValidateEntitiesTest(unittest.TestCase):
    def test_real_data_passes(self):
        self.assertEqual(validate_entities.validate(REPO), [])
        proc = subprocess.run([sys.executable, str(VALIDATOR)], capture_output=True, text=True, encoding="utf-8")
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)

    def test_required_kinds_and_keys(self):
        animals = json.loads((REPO / "data" / "animals.json").read_text(encoding="utf-8"))["animals"]
        items = json.loads((REPO / "data" / "items.json").read_text(encoding="utf-8"))["items"]
        self.assertTrue(REQUIRED_ANIMALS <= set(animals), set(animals))
        self.assertTrue(REQUIRED_ITEMS <= set(items), set(items))
        for kind, entry in animals.items():
            for key in ("speed", "flee_radius", "panic_duration", "lure_item", "herdable", "carry_weight"):
                self.assertIn(key, entry, kind)
            self.assertIn(DERIVED_ANIMAL_SPRITES.get(kind, "Round (outline)"), entry["sprite"], kind)
        for kind, entry in items.items():
            self.assertIn(DERIVED_ITEM_SPRITES.get(kind, "assets/graphics/items/"), entry["sprite"], kind)

    def test_every_invalid_fixture_is_listed(self):
        names = {p.stem for p in FIXTURES.glob("invalid_*.json")}
        self.assertEqual(names, set(EXPECTED))

    def test_valid_fixture_passes(self):
        self.assertEqual(errors_of("valid_minimal"), [])

    def test_invalid_fixtures_fail_with_message(self):
        for name, fragment in sorted(EXPECTED.items()):
            with self.subTest(name=name):
                errs = errors_of(name)
                self.assertTrue(any(fragment in e for e in errs), (name, errs))

    def _crab_errors(self, **changes) -> list:
        animals = json.loads((REPO / "data" / "animals.json").read_text(encoding="utf-8"))
        items = json.loads((REPO / "data" / "items.json").read_text(encoding="utf-8"))
        crab = animals["animals"]["crab"]
        for key, value in changes.items():
            if key == "gait":
                crab["gait"] = value
            else:
                crab["pinch"][key] = value
        return validate_entities.validate_data(animals, items, validate_entities.make_context(REPO))

    def test_crab_is_valid(self):
        self.assertEqual(self._crab_errors(), [])
        crab = json.loads((REPO / "data" / "animals.json").read_text(encoding="utf-8"))["animals"]["crab"]
        self.assertEqual(crab["gait"], "sideways")
        self.assertLessEqual(crab["pinch"]["slow_seconds"], 1.5)

    def test_crab_bounds_are_enforced(self):
        cases = {
            "gait": ("hopping", "crab.gait: must be one of"),
            "slow_seconds": (1.6, "crab.pinch.slow_seconds"),
            "slow_factor": (1.0, "crab.pinch.slow_factor"),
            "hop_s": (0.5, "crab.pinch.hop_s"),
            "cooldown_s": (0, "crab.pinch.cooldown_s"),
        }
        for key, (value, fragment) in cases.items():
            with self.subTest(key=key):
                errs = self._crab_errors(**{key: value})
                self.assertTrue(any(fragment in e for e in errs), errs)
        self.assertTrue(any("crab.pinch.hop_s" in e for e in self._crab_errors(hop_s=0.1)))
        self.assertTrue(any("crab.pinch.slow_factor" in e for e in self._crab_errors(slow_factor=0.0)))

    def _peel_errors(self, mutate) -> list:
        animals = json.loads((REPO / "data" / "animals.json").read_text(encoding="utf-8"))
        items = json.loads((REPO / "data" / "items.json").read_text(encoding="utf-8"))
        mutate(animals["animals"], items["items"])
        return validate_entities.validate_data(animals, items, validate_entities.make_context(REPO))

    def test_banana_peel_slip_block(self):
        self.assertEqual(self._peel_errors(lambda a, i: None), [])
        peel = json.loads((REPO / "data" / "items.json").read_text(encoding="utf-8"))["items"]["banana_peel"]
        self.assertLessEqual(peel["slip"]["slide_seconds"], validate_entities.SLIP_MAX_SECONDS)
        cases = {
            "slide_seconds": (1.01, "banana_peel.slip.slide_seconds"),
            "spin_turns": (0, "banana_peel.slip.spin_turns"),
            "min_trigger_speed": (-1, "banana_peel.slip.min_trigger_speed"),
            "respawn_seconds": ("6", "banana_peel.slip.respawn_seconds: must be a number"),
        }
        for key, (value, fragment) in cases.items():
            with self.subTest(key=key):
                errs = self._peel_errors(lambda a, i: i["banana_peel"]["slip"].__setitem__(key, value))
                self.assertTrue(any(fragment in e for e in errs), errs)
        errs = self._peel_errors(lambda a, i: i["banana_peel"]["slip"].pop("slide_speed"))
        self.assertTrue(any("slip.slide_speed: must be a number" in e for e in errs), errs)
        errs = self._peel_errors(lambda a, i: i["banana_peel"]["slip"].__setitem__("grease", 1))
        self.assertTrue(any("slip.grease: unknown field" in e for e in errs), errs)
        errs = self._peel_errors(lambda a, i: a["goat"].__setitem__("slip", dict(peel["slip"])))
        self.assertTrue(any("animals.goat.slip: unknown field" in e for e in errs), errs)
        errs = self._peel_errors(lambda a, i: i["hat"].__setitem__("gait", "normal"))
        self.assertTrue(any("items.hat.gait: unknown field" in e for e in errs), errs)

    def test_slip_trigger_is_inside_the_grab_radius(self):
        entities = json.loads((REPO / "data" / "balance" / "entities.json").read_text(encoding="utf-8"))
        castaway = json.loads((REPO / "data" / "balance" / "castaway.json").read_text(encoding="utf-8"))
        self.assertLess(entities["slip_trigger_px"], castaway["grab_radius"])

    def test_pinch_contact_is_inside_the_grab_radius(self):
        entities = json.loads((REPO / "data" / "balance" / "entities.json").read_text(encoding="utf-8"))
        castaway = json.loads((REPO / "data" / "balance" / "castaway.json").read_text(encoding="utf-8"))
        self.assertLess(entities["pinch_contact_px"], castaway["grab_radius"])
        self.assertLessEqual(castaway["pinch_max_seconds"], 1.5)

    def test_cli_with_fixture_files(self):
        base = common.TESTDATA / "run_tests" / "validators"
        base.mkdir(parents=True, exist_ok=True)
        folder = Path(tempfile.mkdtemp(prefix="entities_", dir=str(base)))
        data = fixture("invalid_unknown_lure")
        (folder / "animals.json").write_text(json.dumps(data["animals"]), encoding="utf-8")
        (folder / "items.json").write_text(json.dumps(data["items"]), encoding="utf-8")
        proc = subprocess.run([sys.executable, str(VALIDATOR), "--animals", str(folder / "animals.json"),
                               "--items", str(folder / "items.json")], capture_output=True, text=True,
                              encoding="utf-8")
        self.assertEqual(proc.returncode, 1, proc.stdout)
        self.assertIn("unknown lure item banana", proc.stdout)

    def test_balance_dir_option(self):
        base = common.TESTDATA / "run_tests" / "validators"
        base.mkdir(parents=True, exist_ok=True)
        folder = Path(tempfile.mkdtemp(prefix="balance_", dir=str(base)))
        entities = json.loads((REPO / "data" / "balance" / "entities.json").read_text(encoding="utf-8"))
        entities["reaction_max_seconds"] = 1.5
        (folder / "entities.json").write_text(json.dumps(entities), encoding="utf-8")
        (folder / "castaway.json").write_text((REPO / "data" / "balance" / "castaway.json").read_text(
            encoding="utf-8"), encoding="utf-8")
        proc = subprocess.run([sys.executable, str(VALIDATOR), "--balance-dir", str(folder)], capture_output=True,
                              text=True, encoding="utf-8")
        self.assertEqual(proc.returncode, 1, proc.stdout)
        self.assertIn("exceeds reaction_max_seconds", proc.stdout)


if __name__ == "__main__":
    unittest.main()
