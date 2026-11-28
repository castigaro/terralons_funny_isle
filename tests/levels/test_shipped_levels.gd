extends "res://tests/support/level_case.gd"
## Shipped levels (data/levels + scenes/levels): load cleanly, carry their own theme and the music of D-2, have the
## event anchors, the feedback director and the event effects, and every use target is reachable on foot.

## Built levels in campaign order (all ten since FX-1 merged L9 and L10).
const LEVELS := ["l1_beach_camp", "l2_farm_meadow", "l3_jungle", "l4_lagoon", "l5_volcano_cliffs",
		"l6_mangrove_marsh", "l7_shipwreck_cove", "l8_bamboo_hot_springs", "l9_crystal_caves", "l10_sky_temple_ruins"]
## Listed in the campaign but not built yet: none.
const UNBUILT := []
const CAMPAIGN_ORDER := LEVELS
## D-2: levels 1–3 use "Level 1–3", level 4 reuses "Level 2", level 5 reuses "Level 3", level 6 reuses "Level 2", level 7 reuses "Level 1", level 8 reuses "Level 3", levels 9 and 10 reuse "Level 2".
const MUSIC := {"l1_beach_camp": "level_1", "l2_farm_meadow": "level_2", "l3_jungle": "level_3",
		"l4_lagoon": "level_2", "l5_volcano_cliffs": "level_3", "l6_mangrove_marsh": "level_2",
		"l7_shipwreck_cove": "level_1", "l8_bamboo_hot_springs": "level_3", "l9_crystal_caves": "level_2",
		"l10_sky_temple_ruins": "level_2"}
const CAMPAIGN := "res://data/campaign.json"


func _campaign() -> Campaign:
	return Campaign.load_file(CAMPAIGN)["campaign"]


func _scene(id: String) -> String:
	return String(_campaign().entry(id)["scene"])


func test_campaign_lists_the_shipped_levels() -> void:
	var c := _campaign()
	check_eq(c.ids(), CAMPAIGN_ORDER, "campaign order unchanged")
	check_eq(c.first_id(), "l1_beach_camp", "first level")
	for id in LEVELS:
		var e := c.entry(id)
		check_true(e["available"], "%s available" % id)
		check(ResourceLoader.exists(String(e["scene"])), "%s scene exists" % id)
		check(FileAccess.file_exists(String(e["json"])), "%s json exists" % id)
	for id in c.ids():
		check_eq(bool(c.entry(id)["available"]), LEVELS.has(id), "%s available exactly when built" % id)
	for id in UNBUILT:
		check_false(c.entry(id)["available"], "%s not available yet" % id)


func test_smoke_content_skips_unbuilt_levels() -> void:
	var host := add_node(Node2D.new())
	check_eq(await SmokeContent.problem(host), "", "smoke content passes with listed but unbuilt levels")


func test_every_shipped_level_is_complete_and_reachable() -> void:
	var themes := {}
	for id in LEVELS:
		await open_level(_scene(id))
		check_false(level.is_failed(), "%s loads: %s" % [id, str(level.load_errors())])
		if level.is_failed():
			continue
		check_eq(level.prompt_problems(), [], "%s prompts placed" % id)
		check_eq(level.level_json_path, String(_campaign().entry(id)["json"]), "%s json path" % id)
		var def := level.level_def()
		themes[def.theme] = true
		check_eq(def.music, MUSIC[id], "%s music per D-2" % id)
		check(level.feedback_director() != null, "%s has a FeedbackDirector" % id)
		check(level.event_effects() != null, "%s has EventEffects" % id)
		for ev in def.events:
			var anchor := level.get_node_or_null("EventAnchors/%s" % ev["id"]) as EventAnchor
			check(anchor != null and anchor.event_id == ev["id"], "%s: anchor for event %s" % [id, ev["id"]])
			for key in ["zone", "flee_zone", "thrower_zone", "lane"]:
				if ev["params"].has(key):
					check(level.zone(String(ev["params"][key])) != null, "%s: zone %s of %s" % [id, ev["params"][key], ev["id"]])
		var reach := level.reachable_from(level.cell_of(level.spawn_position()))
		var targets := tree().get_nodes_in_group(UseTarget.GROUP).filter(func(n: Node) -> bool: return level.is_ancestor_of(n))
		check(targets.size() >= 2, "%s has use targets" % id)
		for target in targets:
			check(reach.has(level.cell_of(target.global_position)), "%s: use target %s reachable" % [id, target.name])
			if target is PenTarget:
				check_false((target as PenTarget).slots().is_empty(), "%s: %s has slots" % [id, target.name])
		for task in def.tasks:
			for cond in task["conditions"]:
				if cond["type"] == "delivered_to":
					var kind := String(cond["target"])
					var found := targets.any(func(t: Node) -> bool: return String(t.get("target_kind")) == kind)
					check(found, "%s: a use target of kind %s exists" % [id, kind])
		level.queue_free()
		await frames(1)
	check_eq(themes.size(), LEVELS.size(), "every level has its own theme")


func test_pen_slots_lie_inside_their_zone() -> void:
	var pens := {"l1_beach_camp": {"CageGate": "cage"}, "l2_farm_meadow": {"PondJetty": "pond", "PenGate": "pig_pen"},
			"l3_jungle": {"PondJetty": "pond", "PerchGate": "perch", "PenGate": "goat_pen"},
			"l4_lagoon": {"BeachFlag": "beach", "LagoonJetty": "lagoon"},
			"l5_volcano_cliffs": {"ShelterGate": "shelter", "MudGate": "mud_pool"},
			"l6_mangrove_marsh": {"TidePoolGate": "tide_pool", "LilyPadJetty": "lily_pads", "BoardwalkGate": "boardwalk"},
			"l7_shipwreck_cove": {"RockPoolGate": "rock_pool", "HenCrateGate": "hen_crate", "GalleyGate": "galley",
					"LifeboatGate": "lifeboat"},
			"l8_bamboo_hot_springs": {"BathHouseGate": "bath_house", "MossGardenGate": "moss_garden",
					"BambooPenGate": "bamboo_pen", "CoolGrottoGate": "cool_grotto"},
			"l9_crystal_caves": {"CrystalPoolGate": "crystal_pool", "GlowPoolJetty": "glow_pool",
					"LanternNookGate": "lantern_nook", "MineCartGate": "mine_cart", "FrostHollowGate": "frost_hollow"}}
	for id in pens:
		await open_level(_scene(id))
		for gate_name in pens[id]:
			var gate := level.get_node("Actors/%s" % gate_name) as PenTarget
			var area := level.zone(String(pens[id][gate_name]))
			check(area.contains, "%s: %s is a pen" % [id, area.zone_id])
			for slot in gate.slots():
				check(area.contains_point((slot as Node2D).global_position), "%s: %s in %s" % [id, slot.name, area.zone_id])
		level.queue_free()
		await frames(1)
