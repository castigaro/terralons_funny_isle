extends RefCounted
## Declarative level knowledge for the bot: per level the shipped scene and the task steps in play order.
## A step names its task, the entity kinds that serve it (tried in order), a zone whose members are already
## delivered (skip_zone) and the use target node the carried entity goes to. A step with "mode": "slip" serves a
## count task by slipping one of its "victims" kinds on a thrown item of its kinds (tests/support/bot_slip.gd).

const PLANS := {
	"l1_beach_camp": {
		"scene": "res://scenes/levels/l1_beach_camp.tscn",
		"json": "res://data/levels/l1_beach_camp.json",
		"hold_style": "staged",
		"steps": [
			{"task": "chickens_in_cage", "kinds": ["chicken"], "skip_zone": "cage", "target": "Actors/CageGate"},
			{"task": "coconuts_to_monkey", "kinds": ["coconut"], "skip_zone": "",
					"target": "Actors/Monkey1/DeliveryTarget"},
			{"task": "hat_on_goat", "kinds": ["hat"], "skip_zone": "", "target": "Actors/Goat1/WearTarget"},
		],
	},
	"l2_farm_meadow": {
		"scene": "res://scenes/levels/l2_farm_meadow.tscn",
		"json": "res://data/levels/l2_farm_meadow.json",
		"hold_style": "staged",
		"steps": [
			{"task": "feed_before_rain", "kinds": ["bucket"], "skip_zone": "", "target": "Actors/Trough"},
			{"task": "catch_pig", "kinds": ["pig"], "skip_zone": "pig_pen", "target": "Actors/PenGate"},
			{"task": "ducks_in_pond", "kinds": ["duck"], "skip_zone": "pond", "target": "Actors/PondJetty"},
		],
	},
	"l3_jungle": {
		"scene": "res://scenes/levels/l3_jungle.tscn",
		"json": "res://data/levels/l3_jungle.json",
		"hold_style": "staged",
		"steps": [
			{"task": "goat_before_stampede", "kinds": ["goat"], "skip_zone": "goat_pen", "target": "Actors/PenGate"},
			{"task": "parrot_to_perch", "kinds": ["parrot"], "skip_zone": "perch", "target": "Actors/PerchGate"},
			{"task": "frogs_to_pond", "kinds": ["frog"], "skip_zone": "pond", "target": "Actors/PondJetty"},
		],
	},
	"l4_lagoon": {
		"scene": "res://scenes/levels/l4_lagoon.tscn",
		"json": "res://data/levels/l4_lagoon.json",
		"hold_style": "staged",
		"steps": [
			{"task": "sandcastle_before_wave", "kinds": ["sand_pail"], "skip_zone": "", "target": "Actors/Sandcastle"},
			{"task": "hat_on_penguin", "kinds": ["hat"], "skip_zone": "", "target": "Actors/Penguin1/WearTarget"},
			{"task": "penguin_to_beach", "kinds": ["penguin"], "skip_zone": "beach", "target": "Actors/BeachFlag"},
			{"task": "ducks_in_lagoon", "kinds": ["duck"], "skip_zone": "lagoon", "target": "Actors/LagoonJetty"},
		],
	},
	"l5_volcano_cliffs": {
		"scene": "res://scenes/levels/l5_volcano_cliffs.tscn",
		"json": "res://data/levels/l5_volcano_cliffs.json",
		"hold_style": "staged",
		"steps": [
			{"task": "hat_on_pig", "kinds": ["hat"], "skip_zone": "", "target": "Actors/Pig1/WearTarget"},
			{"task": "feed_penguin", "kinds": ["bucket"], "skip_zone": "", "target": "Actors/Penguin1/DeliveryTarget"},
			{"task": "pig_to_mud_pool", "kinds": ["pig"], "skip_zone": "mud_pool", "target": "Actors/MudGate"},
			{"task": "shelter_flock", "kinds": ["chicken", "goat"], "skip_zone": "shelter",
					"target": "Actors/ShelterGate"},
		],
	},
	"l6_mangrove_marsh": {
		"scene": "res://scenes/levels/l6_mangrove_marsh.tscn",
		"json": "res://data/levels/l6_mangrove_marsh.json",
		"hold_style": "staged",
		"steps": [
			{"task": "hat_on_crab", "kinds": ["hat"], "skip_zone": "", "target": "Actors/Crab1/WearTarget"},
			{"task": "coconut_to_monkey", "kinds": ["coconut"], "skip_zone": "",
					"target": "Actors/Monkey1/DeliveryTarget"},
			{"task": "crabs_to_tide_pool", "kinds": ["crab"], "skip_zone": "tide_pool", "target": "Actors/TidePoolGate"},
			{"task": "frogs_to_lily_pads", "kinds": ["frog"], "skip_zone": "lily_pads", "target": "Actors/LilyPadJetty"},
			{"task": "goat_to_boardwalk", "kinds": ["goat"], "skip_zone": "boardwalk", "target": "Actors/BoardwalkGate"},
		],
	},
	"l7_shipwreck_cove": {
		"scene": "res://scenes/levels/l7_shipwreck_cove.tscn",
		"json": "res://data/levels/l7_shipwreck_cove.json",
		"hold_style": "staged",
		"steps": [
			{"task": "penguin_to_lifeboat", "kinds": ["penguin"], "skip_zone": "lifeboat", "target": "Actors/LifeboatGate"},
			{"task": "chickens_to_hen_crate", "kinds": ["chicken"], "skip_zone": "hen_crate", "target": "Actors/HenCrateGate"},
			{"task": "crabs_to_rock_pool", "kinds": ["crab"], "skip_zone": "rock_pool", "target": "Actors/RockPoolGate"},
			{"task": "pigs_to_galley", "kinds": ["pig"], "skip_zone": "galley", "target": "Actors/GalleyGate"},
			{"task": "hat_on_chicken", "kinds": ["hat"], "skip_zone": "", "target": "Actors/Chicken1/WearTarget"},
		],
	},
	"l8_bamboo_hot_springs": {
		"scene": "res://scenes/levels/l8_bamboo_hot_springs.tscn",
		"json": "res://data/levels/l8_bamboo_hot_springs.json",
		"hold_style": "staged",
		"steps": [
			{"task": "hat_on_duck", "kinds": ["hat"], "skip_zone": "", "target": "Actors/Duck1/WearTarget"},
			{"task": "goats_to_bamboo_pen", "kinds": ["goat"], "skip_zone": "bamboo_pen", "target": "Actors/BambooPenGate"},
			{"task": "ducks_to_bath_house", "kinds": ["duck"], "skip_zone": "bath_house", "target": "Actors/BathHouseGate"},
			{"task": "frogs_to_moss_garden", "kinds": ["frog"], "skip_zone": "moss_garden",
					"target": "Actors/MossGardenGate"},
			{"task": "penguins_to_cool_grotto", "kinds": ["penguin"], "skip_zone": "cool_grotto",
					"target": "Actors/CoolGrottoGate"},
		],
	},
	"l9_crystal_caves": {
		"scene": "res://scenes/levels/l9_crystal_caves.tscn",
		"json": "res://data/levels/l9_crystal_caves.json",
		"hold_style": "staged",
		"steps": [
			{"task": "slip_two_animals", "mode": "slip", "kinds": ["banana_peel"], "victims": ["goat", "chicken", "crab"],
					"skip_zone": "", "target": ""},
			{"task": "hat_on_frog", "kinds": ["hat"], "skip_zone": "", "target": "Actors/Frog1/WearTarget"},
			{"task": "goats_to_mine_cart", "kinds": ["goat"], "skip_zone": "mine_cart", "target": "Actors/MineCartGate"},
			{"task": "chickens_to_lantern_nook", "kinds": ["chicken"], "skip_zone": "lantern_nook",
					"target": "Actors/LanternNookGate"},
			{"task": "crabs_to_crystal_pool", "kinds": ["crab"], "skip_zone": "crystal_pool",
					"target": "Actors/CrystalPoolGate"},
			{"task": "ducks_to_glow_pool", "kinds": ["duck"], "skip_zone": "glow_pool", "target": "Actors/GlowPoolJetty"},
			{"task": "penguins_to_frost_hollow", "kinds": ["penguin"], "skip_zone": "frost_hollow",
					"target": "Actors/FrostHollowGate"},
		],
	},
	"l10_sky_temple_ruins": {
		"scene": "res://scenes/levels/l10_sky_temple_ruins.tscn",
		"json": "res://data/levels/l10_sky_temple_ruins.json",
		"hold_style": "staged",
		"steps": [
			{"task": "hat_on_frog", "kinds": ["hat"], "skip_zone": "", "target": "Actors/Frog1/WearTarget"},
			{"task": "parrot_to_bell_tower", "kinds": ["parrot"], "skip_zone": "bell_tower",
					"target": "Actors/BellTowerGate"},
			{"task": "goats_to_column_hall", "kinds": ["goat"], "skip_zone": "column_hall",
					"target": "Actors/ColumnHallGate"},
			{"task": "chickens_to_bell_shrine", "kinds": ["chicken"], "skip_zone": "bell_shrine",
					"target": "Actors/BellShrineGate"},
			{"task": "ducks_to_reflecting_pool", "kinds": ["duck"], "skip_zone": "reflecting_pool",
					"target": "Actors/ReflectingPoolGate"},
			{"task": "pig_to_old_kitchen", "kinds": ["pig"], "skip_zone": "old_kitchen", "target": "Actors/OldKitchenGate"},
			{"task": "frogs_to_lotus_basin", "kinds": ["frog"], "skip_zone": "lotus_basin",
					"target": "Actors/LotusBasinGate"},
			{"task": "penguins_to_sky_well", "kinds": ["penguin"], "skip_zone": "sky_well", "target": "Actors/SkyWellGate"},
		],
	},
}


static func plan(level_id: String) -> Dictionary:
	return PLANS.get(level_id, {})


static func level_ids() -> Array:
	var ids := PLANS.keys()
	ids.sort()
	return ids


static func step_of_task(level_id: String, task_id: String) -> Dictionary:
	for step in plan(level_id).get("steps", []):
		if step["task"] == task_id:
			return step
	return {}


## The level seed from the level JSON (0 when missing).
static func level_seed(level_id: String) -> int:
	var text := FileAccess.get_file_as_string(String(plan(level_id).get("json", "")))
	var data: Variant = JSON.parse_string(text)
	return int((data as Dictionary).get("seed", 0)) if data is Dictionary else 0
