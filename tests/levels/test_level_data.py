"""The shipped levels 1–10 follow the default allocation, the timer, workload and escalation rules and have no tutorial
or level ids in code."""
import csv
import json
import re
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
import common  # noqa: E402

REPO = common.REPO
LEVELS = REPO / "data" / "levels"
IDENT_RE = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")
CAMPAIGN_ID_RE = re.compile(r"^l([1-9]|10)_[a-z0-9_]+$")


def load(name):
    return json.loads((LEVELS / ("%s.json" % name)).read_text(encoding="utf-8"))


def rules():
    return json.loads((REPO / "data" / "balance" / "rules.json").read_text(encoding="utf-8"))


# Shipped levels in campaign order; all ten are built since FX-1 merged L9 (BI-31) and L10 (BI-32).
LEVEL_IDS = ["l1_beach_camp", "l2_farm_meadow", "l3_jungle", "l4_lagoon", "l5_volcano_cliffs", "l6_mangrove_marsh",
             "l7_shipwreck_cove", "l8_bamboo_hot_springs", "l9_crystal_caves", "l10_sky_temple_ruins"]
CAMPAIGN_IDS = LEVEL_IDS


def _has(task, cond_type, **fields):
    return any(c["type"] == cond_type and all(c.get(k) == v for k, v in fields.items()) for c in task["conditions"])


def _event_type(level, event_id):
    for event in level["events"]:
        if event["id"] == event_id:
            return event["type"]
    return None


def _wave_sandcastle(task, level):
    return _has(task, "delivered_to", entity="sand_pail") and any(
        m["type"] == "before_event" and _event_type(level, m["event"]) == "wave_wash" for m in task.get("modifiers", []))


# The seven example tasks of R-17 as predicates over a task and its level.
EXAMPLES = {
    "chickens in the cage": lambda t, lv: _has(t, "in_zone", entity="chicken"),
    "ducks into the pond": lambda t, lv: _has(t, "in_zone", entity="duck"),
    "hat on the goat": lambda t, lv: _has(t, "worn", item="hat", wearer="goat"),
    "coconuts to the monkey": lambda t, lv: _has(t, "delivered_to", entity="coconut", target="monkey"),
    "catch the runaway pig": lambda t, lv: _has(t, "in_zone", entity="pig"),
    "lost penguin to the beach": lambda t, lv: _has(t, "in_zone", entity="penguin"),
    "sandcastle before the wave": _wave_sandcastle,
}


def signature(task):
    """Normalised task signature: sorted (type, subject, place, count) tuples of conditions and modifiers."""
    parts = []
    for c in task["conditions"] + task.get("modifiers", []):
        subject = c.get("entity", c.get("item", c.get("counter", "")))
        place = c.get("zone", c.get("target", c.get("wearer", c.get("event", ""))))
        parts.append((c["type"], subject, place, int(c.get("count", 1))))
    return tuple(sorted(parts))


def balance(name):
    return json.loads((REPO / "data" / "balance" / ("%s.json" % name)).read_text(encoding="utf-8"))


def required(level):
    return sum(1 for t in level["tasks"] if t["required"])


def density(level):
    return len(level["events"]) / level["timer_seconds"]


def starts(level):
    return sorted(e["window"][0] for e in level["events"])


def mean_gap(level):
    s = starts(level)
    return (s[-1] - s[0]) / (len(s) - 1)


def min_gap(level):
    s = starts(level)
    return min(b - a for a, b in zip(s, s[1:]))


def workload(level):
    """Work units of a level: the sum of the count targets of its conditions (count defaults to 1)."""
    total = 0
    for task in level["tasks"]:
        for cond in task["conditions"]:
            if cond["type"] in ("in_zone", "delivered_to", "worn", "held", "count_reached"):
                total += int(cond.get("count", 1))
    return total


def first_start(level):
    return starts(level)[0]


def per_unit(level):
    """Seconds of the timer per work unit."""
    return level["timer_seconds"] / workload(level)


class LevelDataTest(unittest.TestCase):
    def setUp(self):
        self.l1 = load("l1_beach_camp")
        self.l2 = load("l2_farm_meadow")

    def conds(self, level):
        return {t["id"]: (t["required"], t["conditions"], t.get("modifiers", [])) for t in level["tasks"]}

    def test_beach_camp_allocation(self):
        tasks = self.conds(self.l1)
        self.assertEqual(sorted(tasks), ["chickens_in_cage", "coconuts_to_monkey", "hat_on_goat"])
        self.assertEqual(tasks["chickens_in_cage"][:2],
                         (True, [{"type": "in_zone", "entity": "chicken", "zone": "cage", "count": 2}]))
        self.assertEqual(tasks["coconuts_to_monkey"][:2],
                         (True, [{"type": "delivered_to", "entity": "coconut", "target": "monkey", "count": 2}]))
        self.assertEqual(tasks["hat_on_goat"][:2], (False, [{"type": "worn", "item": "hat", "wearer": "goat"}]))
        self.assertEqual(sorted(e["type"] for e in self.l1["events"]), ["coconut_throw", "parrot_steal_hat"])
        self.assertEqual((self.l1["theme"], self.l1["music"]), ("beach_camp", "level_1"))

    def test_farm_meadow_allocation(self):
        tasks = self.conds(self.l2)
        self.assertEqual(tasks["ducks_in_pond"][:2],
                         (True, [{"type": "in_zone", "entity": "duck", "zone": "pond", "count": 3}]))
        self.assertEqual(tasks["catch_pig"][:2], (True, [{"type": "in_zone", "entity": "pig", "zone": "pig_pen"}]))
        optional = [tid for tid, t in tasks.items() if not t[0]]
        self.assertEqual(len(optional), 1)
        self.assertNotIn(optional[0], self.conds(self.l1))
        events = {e["type"]: e for e in self.l2["events"]}
        self.assertEqual(sorted(events), ["mud_trail", "rain_panic"])
        self.assertEqual(events["rain_panic"]["params"], {"kind": "chicken"})
        self.assertIn("zone", events["mud_trail"]["params"])
        for tid, (required, _conds, mods) in tasks.items():
            if mods:
                self.assertFalse(required, tid)
                self.assertEqual(mods[0]["type"], "before_event")
        self.assertEqual((self.l2["theme"], self.l2["music"]), ("farm_meadow", "level_2"))

    def test_timers_and_workload(self):
        r = rules()
        for level in (self.l1, self.l2):
            self.assertGreaterEqual(level["timer_seconds"], r["timer_min_seconds"])
            self.assertLessEqual(level["timer_seconds"], r["timer_max_seconds"])
            self.assertGreaterEqual(len(level["events"]), 2)
            self.assertIsInstance(level["notes"], str)
            self.assertIn("allocation", level["notes"].lower())
        per_unit_1 = self.l1["timer_seconds"] / workload(self.l1)
        per_unit_2 = self.l2["timer_seconds"] / workload(self.l2)
        self.assertLess(per_unit_2, per_unit_1, "level 2 is tighter relative to its workload")

    def test_jungle_allocation(self):
        l3 = load("l3_jungle")
        tasks = self.conds(l3)
        self.assertEqual(tasks["frogs_to_pond"][:2],
                         (True, [{"type": "in_zone", "entity": "frog", "zone": "pond", "count": 3}]))
        self.assertEqual(tasks["parrot_to_perch"][:2], (True, [{"type": "in_zone", "entity": "parrot", "zone": "perch"}]))
        required, conds, mods = tasks["goat_before_stampede"]
        self.assertFalse(required)
        self.assertEqual(conds, [{"type": "in_zone", "entity": "goat", "zone": "goat_pen"}])
        self.assertEqual(mods, [{"type": "before_event", "event": "goat_rush"}])
        events = {e["type"]: e for e in l3["events"]}
        self.assertEqual(sorted(events), ["coconut_throw", "goat_stampede"])
        self.assertIn("lane", events["goat_stampede"]["params"])
        self.assertEqual((l3["theme"], l3["music"]), ("jungle", "level_3"))

    def test_lagoon_allocation(self):
        l4 = load("l4_lagoon")
        tasks = self.conds(l4)
        self.assertEqual(tasks["penguin_to_beach"][:2], (True, [{"type": "in_zone", "entity": "penguin", "zone": "beach"}]))
        required, conds, mods = tasks["sandcastle_before_wave"]
        self.assertFalse(required)
        self.assertEqual(conds, [{"type": "delivered_to", "entity": "sand_pail", "target": "sandcastle", "count": 3}])
        self.assertEqual(len(mods), 1)
        self.assertEqual(mods[0]["type"], "before_event")
        self.assertEqual(_event_type(l4, mods[0]["event"]), "wave_wash")
        events = {e["type"]: e for e in l4["events"]}
        self.assertEqual(sorted(events), ["parrot_steal_hat", "wave_wash"])
        self.assertIn("zone", events["wave_wash"]["params"])
        self.assertEqual((l4["theme"], l4["music"]), ("lagoon", "level_2"))

    def test_volcano_allocation(self):
        l5 = load("l5_volcano_cliffs")
        self.assertTrue(4 <= len(l5["tasks"]) <= 5)
        self.assertGreaterEqual(len(l5["events"]), 3)
        self.assertEqual((l5["theme"], l5["music"]), ("volcano_cliffs", "level_3"))
        # A pair overlaps for every draw when the latest start of each lies before the earliest end of the other.
        events = l5["events"]
        overlapping = []
        for i, a in enumerate(events):
            for b in events[i + 1:]:
                if a["window"][1] < b["window"][0] + b["duration_s"] and b["window"][1] < a["window"][0] + a["duration_s"]:
                    overlapping.append((a["id"], b["id"]))
        self.assertTrue(overlapping, "no event pair overlaps for every draw")

    def test_mangrove_allocation(self):
        l6 = load("l6_mangrove_marsh")
        tasks = l6["tasks"]
        self.assertEqual(len(tasks), 5)
        self.assertGreaterEqual(sum(1 for t in tasks if t["required"]), 3)
        self.assertGreaterEqual(sum(1 for t in tasks if not t["required"]), 1)
        self.assertTrue(any(t["required"] and _has(t, "in_zone", entity="crab") for t in tasks), "a required crab task")
        known = {e["type"] for lv in LEVEL_IDS[:5] for e in load(lv)["events"]}
        self.assertGreaterEqual(len(l6["events"]), 3)
        for event in l6["events"]:
            self.assertIn(event["type"], known, event["id"])
        self.assertTrue(180 <= l6["timer_seconds"] <= 300)
        self.assertEqual(l6["theme"], "mangrove_marsh")

    def test_l6_ramps_over_l5(self):
        l5, l6 = load("l5_volcano_cliffs"), load("l6_mangrove_marsh")
        required = lambda lv: sum(1 for t in lv["tasks"] if t["required"])  # noqa: E731
        density = lambda lv: len(lv["events"]) / lv["timer_seconds"]  # noqa: E731
        self.assertTrue(len(l6["tasks"]) > len(l5["tasks"]) or required(l6) > required(l5)
                        or density(l6) > density(l5))
        self.assertGreater(workload(l6), workload(l5))

    def test_shipwreck_allocation(self):
        l7 = load("l7_shipwreck_cove")
        tasks = self.conds(l7)
        self.assertEqual(sorted(tasks), ["chickens_to_hen_crate", "crabs_to_rock_pool", "hat_on_chicken",
                                         "penguin_to_lifeboat", "pigs_to_galley"])
        self.assertEqual(tasks["crabs_to_rock_pool"][:2],
                         (True, [{"type": "in_zone", "entity": "crab", "zone": "rock_pool", "count": 3}]))
        self.assertEqual(tasks["hat_on_chicken"][:2], (False, [{"type": "worn", "item": "hat", "wearer": "chicken"}]))
        barrages = [e for e in l7["events"] if e["type"] == "barrel_barrage"]
        self.assertEqual(len(barrages), 1, "exactly one barrel barrage")
        self.assertIn("zone", barrages[0]["params"])
        known = {e["type"] for lv in LEVEL_IDS[:6] for e in load(lv)["events"]}
        for event in l7["events"]:
            if event["type"] != "barrel_barrage":
                self.assertIn(event["type"], known, event["id"])
        self.assertEqual((l7["theme"], l7["music"]), ("shipwreck_cove", "level_1"))
        self.assertNotIn(l7["theme"], {load(lv)["theme"] for lv in LEVEL_IDS[:6]})
        self.assertIn("barrel barrage", l7["notes"])

    def test_l7_ramps_over_l6(self):
        l6, l7 = load("l6_mangrove_marsh"), load("l7_shipwreck_cove")
        required = lambda lv: sum(1 for t in lv["tasks"] if t["required"])  # noqa: E731
        density = lambda lv: len(lv["events"]) / lv["timer_seconds"]  # noqa: E731
        first = lambda lv: min(e["window"][0] for e in lv["events"])  # noqa: E731
        self.assertEqual(len(l7["tasks"]), 5)
        self.assertGreaterEqual(required(l7), 4)
        self.assertGreater(required(l7), required(l6))
        self.assertGreaterEqual(sum(1 for t in l7["tasks"] if not t["required"]), 1)
        self.assertGreater(workload(l7), workload(l6))
        self.assertLessEqual(l7["timer_seconds"] / workload(l7), l6["timer_seconds"] / workload(l6))
        self.assertGreaterEqual(len(l7["events"]), 4)
        self.assertGreater(density(l7), density(l6))
        self.assertLessEqual(first(l7), 18)
        self.assertLessEqual(first(l7), first(l6))
        self.assertTrue(180 <= l7["timer_seconds"] <= 300)

    def test_bamboo_allocation(self):
        l8 = load("l8_bamboo_hot_springs")
        tasks = self.conds(l8)
        self.assertEqual(sorted(tasks), ["ducks_to_bath_house", "frogs_to_moss_garden", "goats_to_bamboo_pen",
                                         "hat_on_duck", "penguins_to_cool_grotto"])
        self.assertEqual(tasks["ducks_to_bath_house"][:2],
                         (True, [{"type": "in_zone", "entity": "duck", "zone": "bath_house", "count": 3}]))
        self.assertEqual(tasks["frogs_to_moss_garden"][:2],
                         (True, [{"type": "in_zone", "entity": "frog", "zone": "moss_garden", "count": 3}]))
        self.assertEqual(tasks["goats_to_bamboo_pen"][:2],
                         (True, [{"type": "in_zone", "entity": "goat", "zone": "bamboo_pen", "count": 2}]))
        self.assertEqual(tasks["penguins_to_cool_grotto"][:2],
                         (True, [{"type": "in_zone", "entity": "penguin", "zone": "cool_grotto", "count": 2}]))
        self.assertEqual(tasks["hat_on_duck"][:2], (False, [{"type": "worn", "item": "hat", "wearer": "duck"}]))
        geysers = [e for e in l8["events"] if e["type"] == "geyser_burst"]
        self.assertEqual(len(geysers), 2, "two geyser bursts (one gag, two vent zones)")
        for event in geysers:
            self.assertIn("zone", event["params"])
        known = {e["type"] for lv in LEVEL_IDS[:7] for e in load(lv)["events"]}
        self.assertNotIn("geyser_burst", known, "the geyser burst is new in L8")
        for event in l8["events"]:
            if event["type"] != "geyser_burst":
                self.assertIn(event["type"], known, event["id"])
        self.assertEqual((l8["theme"], l8["music"]), ("bamboo_hot_springs", "level_3"))
        self.assertNotIn(l8["theme"], {load(lv)["theme"] for lv in LEVEL_IDS[:7]})
        self.assertIn("geyser", l8["notes"])

    def test_l8_ramps_over_l7(self):
        l7, l8 = load("l7_shipwreck_cove"), load("l8_bamboo_hot_springs")
        required = lambda lv: sum(1 for t in lv["tasks"] if t["required"])  # noqa: E731
        density = lambda lv: len(lv["events"]) / lv["timer_seconds"]  # noqa: E731
        first = lambda lv: min(e["window"][0] for e in lv["events"])  # noqa: E731
        starts = lambda lv: sorted(e["window"][0] for e in lv["events"])  # noqa: E731
        gap = lambda lv: (starts(lv)[-1] - starts(lv)[0]) / (len(lv["events"]) - 1)  # noqa: E731
        self.assertEqual(len(l8["tasks"]), 5)
        self.assertGreaterEqual(required(l7), 4)
        self.assertGreaterEqual(required(l8), required(l7))
        self.assertGreaterEqual(sum(1 for t in l8["tasks"] if not t["required"]), 1)
        self.assertGreater(workload(l8), workload(l7))
        self.assertLess(l8["timer_seconds"] / workload(l8), l7["timer_seconds"] / workload(l7))
        self.assertGreaterEqual(len(l8["events"]), 5)
        self.assertGreaterEqual(len(l8["events"]), len(l7["events"]))
        self.assertGreater(density(l8), density(l7))
        self.assertLessEqual(first(l8), first(l7))
        self.assertLess(gap(l8), gap(l7))
        self.assertTrue(180 <= l8["timer_seconds"] <= 300)

    def test_crystal_allocation(self):
        l9 = load("l9_crystal_caves")
        tasks = self.conds(l9)
        self.assertEqual(sorted(tasks), ["chickens_to_lantern_nook", "crabs_to_crystal_pool", "ducks_to_glow_pool",
                                         "goats_to_mine_cart", "hat_on_frog", "penguins_to_frost_hollow",
                                         "slip_two_animals"])
        self.assertEqual(required(l9), 6, "exactly 6 required tasks (brief)")
        self.assertEqual(sum(1 for t in l9["tasks"] if not t["required"]), 1)
        self.assertEqual(tasks["slip_two_animals"][:2],
                         (True, [{"type": "count_reached", "counter": "animal_slips", "count": 2}]))
        self.assertEqual(tasks["hat_on_frog"][:2], (False, [{"type": "worn", "item": "hat", "wearer": "frog"}]))
        self.assertEqual(len(l9["events"]), 5, "exactly 5 events (brief)")
        known = {e["type"] for lv in LEVEL_IDS[:8] for e in load(lv)["events"]}
        for event in l9["events"]:
            self.assertIn(event["type"], known, event["id"])
        tracks = {load(lv)["music"] for lv in LEVEL_IDS[:8]}
        self.assertIn(l9["music"], tracks, "an existing music track")
        self.assertEqual(l9["theme"], "crystal_caves")
        self.assertNotIn(l9["theme"], {load(lv)["theme"] for lv in LEVEL_IDS[:8]})
        self.assertIn("allocation", l9["notes"].lower())
        self.assertIn("banana peel", l9["notes"])

    def test_l9_ramps_over_l8(self):
        """L9 is harder than L8; reads only L8 and L9, so it holds whether L10 exists or not."""
        l8, l9 = load("l8_bamboo_hot_springs"), load("l9_crystal_caves")
        self.assertEqual(required(l8), 4)
        self.assertGreater(required(l9), required(l8))
        self.assertGreater(workload(l9), workload(l8))
        self.assertLess(per_unit(l9), per_unit(l8))
        self.assertGreaterEqual(min_gap(l9), min_gap(l8), "no L9 event interval shorter than the shortest of L8")
        self.assertLessEqual(first_start(l9), first_start(l8))
        self.assertTrue(180 <= l9["timer_seconds"] <= 300)
    def test_sky_temple_allocation(self):
        l10 = load("l10_sky_temple_ruins")
        tasks = self.conds(l10)
        expected = {
            "ducks_to_reflecting_pool": ("duck", "reflecting_pool", 2),
            "chickens_to_bell_shrine": ("chicken", "bell_shrine", 2),
            "goats_to_column_hall": ("goat", "column_hall", 2),
            "pig_to_old_kitchen": ("pig", "old_kitchen", 1),
            "penguins_to_sky_well": ("penguin", "sky_well", 2),
            "frogs_to_lotus_basin": ("frog", "lotus_basin", 2),
            "parrot_to_bell_tower": ("parrot", "bell_tower", 1),
        }
        self.assertEqual(sorted(tasks), sorted(list(expected) + ["hat_on_frog"]))
        for task_id, (entity, zone, count) in expected.items():
            self.assertEqual(tasks[task_id][:2],
                             (True, [{"type": "in_zone", "entity": entity, "zone": zone, "count": count}]), task_id)
        self.assertEqual(tasks["hat_on_frog"][:2], (False, [{"type": "worn", "item": "hat", "wearer": "frog"}]))
        hat = next(t for t in l10["tasks"] if t["id"] == "hat_on_frog")
        self.assertEqual(hat["modifiers"], [{"type": "before_event", "event": "storm_shower"}],
                         "the deadline keeps the L10 hat task apart from the plain L9 hat on the frog")
        winds = [e for e in l10["events"] if e["type"] == "wind_gust"]
        self.assertGreaterEqual(len(winds), 2, "the wind gust comes more than once (one gag)")
        others = [lv for lv in LEVEL_IDS if lv != "l10_sky_temple_ruins"]
        known = {e["type"] for lv in others for e in load(lv)["events"]}
        self.assertNotIn("wind_gust", known, "the wind gust is new in L10")
        for event in l10["events"]:
            if event["type"] != "wind_gust":
                self.assertIn(event["type"], known, event["id"])
        self.assertEqual((l10["theme"], l10["music"]), ("sky_temple_ruins", "level_2"))
        self.assertNotIn(l10["theme"], {load(lv)["theme"] for lv in others})
        self.assertIn("wind gust", l10["notes"])
        self.assertEqual(workload(l10), 13)

    def test_l9_below_l10(self):
        """L9 < L10 by task count and event density, and the campaign leads from L9 straight to L10 (FX-1)."""
        l9, l10 = load("l9_crystal_caves"), load("l10_sky_temple_ruins")
        self.assertLess(len(l9["tasks"]), len(l10["tasks"]))
        self.assertLess(required(l9), required(l10))
        self.assertLess(len(l9["events"]), len(l10["events"]))
        self.assertLess(density(l9), density(l10))
        self.assertLess(mean_gap(l10), mean_gap(l9))
        self.assertLess(min_gap(l10), min_gap(l9))
        self.assertLessEqual(first_start(l10), first_start(l9))
        self.assertLessEqual(per_unit(l10), per_unit(l9))
        campaign = json.loads((REPO / "data" / "campaign.json").read_text(encoding="utf-8"))
        ids = [entry["id"] for entry in campaign["levels"]]
        self.assertEqual(ids[ids.index("l9_crystal_caves") + 1], "l10_sky_temple_ruins", "L9 unlocks L10")
        self.assertEqual(ids[-1], "l10_sky_temple_ruins", "L10 is the last level")

    def test_l10_is_hardest(self):
        """L10 ramps over every other level file present; test_l9_below_l10 adds the explicit L9 < L10 checks."""
        l10 = load("l10_sky_temple_ruins")
        self.assertGreaterEqual(required(l10), 7)
        self.assertGreaterEqual(sum(1 for t in l10["tasks"] if not t["required"]), 1)
        self.assertGreaterEqual(len(l10["events"]), 6)
        self.assertGreaterEqual(sum(1 for e in l10["events"] if e["type"] == "wind_gust"), 2)
        self.assertTrue(180 <= l10["timer_seconds"] <= 300)
        self.assertGreaterEqual(density(l10), 0.025)
        self.assertLess(min_gap(l10), 3)
        others = [p.stem for p in sorted(LEVELS.glob("*.json")) if p.stem != "l10_sky_temple_ruins"]
        self.assertGreaterEqual(len(others), 9)
        for other_id in others:
            other = load(other_id)
            with self.subTest(level=other_id):
                self.assertGreaterEqual(required(l10), required(other))
                self.assertGreaterEqual(len(l10["tasks"]), len(other["tasks"]))
                self.assertGreaterEqual(workload(l10), workload(other))
                self.assertGreater(density(l10), density(other))
                self.assertLess(mean_gap(l10), mean_gap(other))
                if len(other["events"]) >= 2:
                    self.assertLess(min_gap(l10), min_gap(other))
                self.assertLessEqual(l10["timer_seconds"] / workload(l10), other["timer_seconds"] / workload(other))

    def test_wind_sounds(self):
        audio = json.loads((REPO / "data" / "audio.json").read_text(encoding="utf-8"))
        self.assertEqual(audio["signals"]["event_triggered"]["wind_gust"], "event_warning")
        self.assertEqual(audio["signals"]["event_impact"]["wind_gust"], "event_whoosh")
        for sfx in ("event_warning", "event_whoosh"):
            for rel in audio["sfx"][sfx]["files"]:
                self.assertTrue((REPO / rel).is_file(), rel)

    def test_geyser_sounds(self):
        audio = json.loads((REPO / "data" / "audio.json").read_text(encoding="utf-8"))
        self.assertEqual(audio["signals"]["event_triggered"]["geyser_burst"], "event_bubble")
        self.assertEqual(audio["signals"]["event_impact"]["geyser_burst"], "event_whoosh")
        for sfx in ("event_bubble", "event_whoosh"):
            for rel in audio["sfx"][sfx]["files"]:
                self.assertTrue((REPO / rel).is_file(), rel)

    def test_every_level_rules(self):
        r = rules()
        for level_id in LEVEL_IDS:
            level = load(level_id)
            with self.subTest(level=level_id):
                self.assertTrue(r["tasks_min"] <= len(level["tasks"]) <= r["tasks_max"])
                self.assertTrue(any(t["required"] for t in level["tasks"]))
                self.assertTrue(any(not t["required"] for t in level["tasks"]))
                self.assertGreaterEqual(len(level["events"]), r["events_min"])
                self.assertTrue(r["timer_min_seconds"] <= level["timer_seconds"] <= r["timer_max_seconds"])
                self.assertIn("allocation", level["notes"].lower())
                for task in level["tasks"]:
                    if any(m["type"] == "before_event" for m in task.get("modifiers", [])):
                        self.assertFalse(task["required"], task["id"])

    def test_example_task_coverage(self):
        found = set()
        for level_id in LEVEL_IDS:
            level = load(level_id)
            for task in level["tasks"]:
                found.update(name for name, match in EXAMPLES.items() if match(task, level))
        self.assertGreaterEqual(len(found), 5, sorted(found))
        self.assertEqual(len(found), 7, sorted(set(EXAMPLES) - found))

    def test_task_signatures_unique(self):
        seen = {}
        for level_id in LEVEL_IDS:
            for task in load(level_id)["tasks"]:
                sig = signature(task)
                with self.subTest(task="%s.%s" % (level_id, task["id"])):
                    self.assertNotIn(sig, seen, "same as %s" % seen.get(sig))
                seen[sig] = "%s.%s" % (level_id, task["id"])

    def test_escalation(self):
        levels = [load(level_id) for level_id in LEVEL_IDS]
        self.assertGreater(len(levels[4]["tasks"]), len(levels[0]["tasks"]))
        self.assertGreater(len(levels[4]["events"]), len(levels[0]["events"]))
        per_unit = [lv["timer_seconds"] / workload(lv) for lv in levels]
        for i in range(2, len(levels)):
            self.assertLessEqual(per_unit[i], per_unit[i - 1] + 1e-9, LEVEL_IDS[i])
            self.assertLessEqual(per_unit[i], 42.0, LEVEL_IDS[i])
        first = [min(e["window"][0] for e in lv["events"]) for lv in levels]
        for i in range(3, len(levels)):
            self.assertLessEqual(first[i], first[0], LEVEL_IDS[i])

    def test_impact_fits_duration(self):
        cfg = balance("events")
        impact = {
            "goat_stampede": cfg["stampede_lead_seconds"] + cfg["stampede_run_seconds"] / 2.0,
            "wave_wash": cfg["wave_sweep_seconds"] / 2.0,
        }
        barrage = lambda e: cfg["barrage_warning_seconds"] + cfg["barrage_gap_seconds"] * (  # noqa: E731
            e["params"].get("barrels", cfg["barrage_barrel_count"]) - 1)
        self.assertGreaterEqual(cfg["barrage_warning_seconds"], 1.0, "at least 1 s warning before a barrel lands")
        geyser = lambda e: cfg["geyser_warning_seconds"] + cfg["geyser_gap_seconds"] * (  # noqa: E731
            e["params"].get("bursts", cfg["geyser_burst_count"]) - 1) + cfg["geyser_flight_seconds"]
        self.assertGreaterEqual(cfg["geyser_warning_seconds"], 1.0, "at least 1 s of bubbling before a vent erupts")
        # Mirror of WindGust.impact_seconds: gusts * (warning + push) + (gusts - 1) * gap.
        wind = lambda e: (lambda n: n * (cfg["wind_warning_seconds"] + cfg["wind_push_seconds"])  # noqa: E731
                          + (n - 1) * cfg["wind_gap_seconds"])(e.get("params", {}).get("gusts", cfg["wind_gust_count"]))
        self.assertGreaterEqual(cfg["wind_warning_seconds"], 1.0, "at least 1 s of warning before a gust pushes")
        for level_id in LEVEL_IDS:
            for event in load(level_id)["events"]:
                if event["type"] in impact:
                    with self.subTest(event="%s.%s" % (level_id, event["id"])):
                        self.assertGreater(event["duration_s"], impact[event["type"]])
                if event["type"] == "barrel_barrage":
                    with self.subTest(event="%s.%s" % (level_id, event["id"])):
                        self.assertGreater(event["duration_s"], barrage(event))
                if event["type"] == "geyser_burst":
                    with self.subTest(event="%s.%s" % (level_id, event["id"])):
                        self.assertGreater(event["duration_s"], geyser(event))
                if event["type"] == "wind_gust":
                    with self.subTest(event="%s.%s" % (level_id, event["id"])):
                        self.assertGreater(event["duration_s"], wind(event))

    def test_playtest_doc(self):
        path = REPO / "docs" / "playtest.md"
        self.assertTrue(path.exists())
        text = path.read_text(encoding="utf-8")
        rows = [line for line in text.splitlines() if line.startswith("|")]
        for level_id in LEVEL_IDS:
            self.assertTrue(any("`%s`" % level_id in row for row in rows), level_id)
        self.assertTrue(any("Total" in row for row in rows))
        self.assertIn("estimate", text.lower())

    def test_prompts(self):
        actions = sorted(p["action"] for p in self.l1["prompts"])
        self.assertEqual(actions, ["grab", "move", "throw", "use"])
        anchors = {p["action"]: p["anchor"] for p in self.l1["prompts"]}
        self.assertEqual(anchors["move"], "player")
        self.assertTrue(anchors["grab"].startswith("entity:"))
        self.assertTrue(anchors["throw"].startswith("entity:"))
        self.assertEqual(anchors["use"], "target:cage")
        for level_id in LEVEL_IDS[1:]:
            self.assertFalse(load(level_id).get("prompts"), level_id)

    def test_hints_use_en_dashes(self):
        with (REPO / "i18n" / "level.csv").open(encoding="utf-8", newline="") as handle:
            rows = [row for row in csv.DictReader(handle) if row["key"].endswith(".hint")]
        self.assertTrue(rows)
        for row in rows:
            for lang in ("en", "de"):
                with self.subTest(key=row["key"], lang=lang):
                    self.assertNotIn(" - ", row[lang])
                    self.assertNotIn("—", row[lang])

    def test_no_tutorial_anywhere(self):
        for top in ("data", "scenes", "scripts", "i18n"):
            for path in (REPO / top).rglob("*"):
                self.assertNotIn("tutorial", path.name.lower(), str(path))

    def test_no_level_or_task_ids_in_scripts(self):
        ids = set()
        for path in LEVELS.glob("*.json"):
            level = json.loads(path.read_text(encoding="utf-8"))
            ids.add(level["id"])
            ids.update(t["id"] for t in level["tasks"])
        self.assertGreaterEqual(len(ids), 8)
        for path in sorted((REPO / "scripts").rglob("*.gd")):
            _nc, bare, strings = common.gd_strip(path.read_text(encoding="utf-8"))
            words = set(IDENT_RE.findall(bare))
            for literal, _offset in strings:
                words.update(IDENT_RE.findall(literal))
            for found in sorted(ids & words):
                self.fail("%s names the level or task id %s" % (path.relative_to(REPO).as_posix(), found))



class CampaignDataTest(unittest.TestCase):
    """data/campaign.json and data/levels agree: lN_ ids in position order, a scene for every built level."""

    def setUp(self):
        data = json.loads((REPO / "data" / "campaign.json").read_text(encoding="utf-8"))
        self.ids = [entry["id"] for entry in data["levels"]]

    def test_every_level_json_is_in_the_campaign(self):
        for path in sorted(LEVELS.glob("*.json")):
            with self.subTest(level=path.stem):
                self.assertIn(path.stem, self.ids)

    def test_ten_levels_in_order(self):
        self.assertEqual(self.ids, CAMPAIGN_IDS)

    def test_ids_carry_their_position(self):
        self.assertEqual(len(self.ids), 10)
        for position, level_id in enumerate(self.ids, start=1):
            with self.subTest(id=level_id):
                match = CAMPAIGN_ID_RE.match(level_id)
                self.assertIsNotNone(match)
                self.assertEqual(int(match.group(1)), position)

    def test_built_levels_have_a_scene(self):
        for level_id in self.ids:
            if (LEVELS / ("%s.json" % level_id)).exists():
                with self.subTest(id=level_id):
                    self.assertTrue((REPO / "scenes" / "levels" / ("%s.tscn" % level_id)).exists())

    def test_no_level_catalogue_left(self):
        needle = re.compile(r"LevelCatalogue|level_catalogue")
        for top in ("scripts", "tests", "tools", "docs"):
            for path in sorted((REPO / top).rglob("*")):
                if path.suffix not in (".gd", ".py", ".md", ".tscn", ".json") or "process" in path.relative_to(REPO).parts:
                    continue
                if path.resolve() == Path(__file__).resolve():
                    continue
                with self.subTest(path=path.relative_to(REPO).as_posix()):
                    self.assertIsNone(needle.search(path.read_text(encoding="utf-8")))


if __name__ == "__main__":
    unittest.main()
