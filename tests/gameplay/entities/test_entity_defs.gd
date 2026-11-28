extends TestCase
## EntityDefs and EntityConfig: real data loads, verdict parity with tools/validate_entities.py, balance keys.

const I18nScript := preload("res://scripts/autoload/i18n.gd")
const FIXTURES := "res://tests/fixtures/entities"
## Fixtures only the Python validator rejects (deny list and on-screen size need the PNG files and the deny list).
const PYTHON_ONLY := ["invalid_denied_sprite.json", "invalid_small_sprite.json"]
const REQUIRED_ANIMALS := ["chicken", "duck", "goat", "pig", "monkey", "parrot", "penguin", "frog", "crab"]
const REQUIRED_ITEMS := ["coconut", "hat", "bucket", "sand_pail"]


func _balance() -> Node:
	return root().get_node("Balance")


func _ctx() -> Dictionary:
	return EntityDefs.make_context(I18nScript.parse_dir("res://i18n")["messages"],
			_balance().get_section("castaway"), _balance().get_section(EntityConfig.NAMESPACE))


func test_default_data_loads() -> void:
	var res := EntityDefs.load_default()
	check_eq(res["errors"], [], "errors")
	for kind in REQUIRED_ANIMALS:
		check(res["animals"].has(kind), "animal %s" % kind)
	for kind in REQUIRED_ITEMS:
		check(res["items"].has(kind), "item %s" % kind)
	check_eq(EntityDefs.cache_errors(), [], "cache errors")
	check(EntityDefs.kinds().has("chicken") and EntityDefs.kinds().has("coconut"), "kinds")
	check_eq(EntityDefs.get_animal("dragon"), {}, "unknown kind")


func test_fixture_parity_with_python() -> void:
	var files := DirAccess.get_files_at(FIXTURES)
	var count := 0
	for name in files:
		if name.get_extension() != "json" or PYTHON_ONLY.has(name):
			continue
		count += 1
		var data: Variant = EntityDefs.read_json(FIXTURES.path_join(name))["data"]
		var res := EntityDefs.parse(data["animals"], data["items"], _ctx())
		var expect_ok := name.begins_with("valid_")
		check_eq(res["errors"].is_empty(), expect_ok, "%s verdict %s" % [name, str(res["errors"])])
	check(count >= 9, "fixtures checked: %d" % count)


func test_messages_match_python_wording() -> void:
	var data: Variant = EntityDefs.read_json(FIXTURES.path_join("invalid_unknown_lure.json"))["data"]
	var errors: Array = EntityDefs.parse(data["animals"], data["items"], _ctx())["errors"]
	check(str(errors).contains("animals.monkey.lure_item: unknown lure item banana"), str(errors))


func test_config_keys_exist_and_are_positive() -> void:
	var section: Dictionary = _balance().get_section(EntityConfig.NAMESPACE)
	for key in EntityConfig.KEYS:
		check(section.has(key), "missing key %s" % key)
		check(float(section.get(key, 0.0)) > 0.0, "%s must be > 0" % key)
	for key in section:
		check(EntityConfig.KEYS.has(key), "unknown key %s" % key)
	var cfg := EntityConfig.from_balance()
	check_eq(cfg.missing, [], "missing")
	check_eq(cfg.respawn_delay, 2.0, "respawn delay default")
	check_eq(cfg.reaction_max_seconds, 3.0, "reaction max default")
	check(cfg.bonk_seconds < cfg.reaction_max_seconds, "bonk shorter than the reaction limit")
	check(EntityConfig.from_dict({}).missing.has("bonk_radius"), "missing reported")


func test_every_reaction_fits_the_limit() -> void:
	var cfg := EntityConfig.from_balance()
	for kind in EntityDefs.animal_kinds():
		var d := EntityDefs.get_animal(kind)
		check(cfg.bonk_seconds + float(d["panic_duration"]) <= cfg.reaction_max_seconds, kind)


func test_castaway_carry_limits() -> void:
	var cfg := CastawayConfig.from_balance()
	check_eq(cfg.carry_weight_min, 0.5, "min")
	check_eq(cfg.carry_weight_max, 2.0, "max")


func _crab_errors(changes: Dictionary) -> Array:
	var animals: Dictionary = EntityDefs.read_json(EntityDefs.ANIMALS_PATH)["data"]
	var items: Dictionary = EntityDefs.read_json(EntityDefs.ITEMS_PATH)["data"]
	var crab: Dictionary = animals["animals"]["crab"]
	for key in changes:
		if key == "gait":
			crab["gait"] = changes[key]
		else:
			crab["pinch"][key] = changes[key]
	return EntityDefs.parse(animals, items, _ctx())["errors"]


func test_crab_gait_and_pinch_are_validated() -> void:
	check_eq(_crab_errors({}), [], "real crab valid")
	var cases := {"gait": ["hopping", "crab.gait"], "slow_seconds": [1.6, "crab.pinch.slow_seconds"],
			"slow_factor": [1.0, "crab.pinch.slow_factor"], "hop_s": [0.5, "crab.pinch.hop_s"]}
	for key in cases:
		var errors := _crab_errors({key: cases[key][0]})
		check(str(errors).contains(cases[key][1]), "%s rejected: %s" % [key, str(errors)])
	check(str(_crab_errors({"hop_s": 0.1})).contains("crab.pinch.hop_s"), "hop_s below 0.2 rejected")


func _peel_errors(mutate: Callable) -> Array:
	var animals: Dictionary = EntityDefs.read_json(EntityDefs.ANIMALS_PATH)["data"]
	var items: Dictionary = EntityDefs.read_json(EntityDefs.ITEMS_PATH)["data"]
	mutate.call(animals["animals"], items["items"])
	return EntityDefs.parse(animals, items, _ctx())["errors"]


func test_banana_peel_slip_block_is_validated() -> void:
	check_eq(_peel_errors(func(_a: Dictionary, _i: Dictionary) -> void: pass), [], "real peel valid")
	var peel: Dictionary = EntityDefs.get_item("banana_peel")
	check(float(peel["slip"]["slide_seconds"]) <= 1.0, "slide at most 1 s")
	var cases := {"slide_seconds": [1.2, "slip.slide_seconds"], "spin_turns": [5, "slip.spin_turns"],
			"slide_speed": [0, "slip.slide_speed"], "respawn_seconds": ["x", "slip.respawn_seconds: must be a number"]}
	for key in cases:
		var value: Variant = cases[key][0]
		var errors := _peel_errors(func(_a: Dictionary, i: Dictionary) -> void: i["banana_peel"]["slip"][key] = value)
		check(str(errors).contains(cases[key][1]), "%s rejected: %s" % [key, str(errors)])
	var zero := _peel_errors(func(_a: Dictionary, i: Dictionary) -> void: i["banana_peel"]["slip"]["slide_seconds"] = 0)
	check(str(zero).contains("slip.slide_seconds"), "slide_seconds 0 rejected")
	var missing := _peel_errors(func(_a: Dictionary, i: Dictionary) -> void: i["banana_peel"]["slip"].erase("spin_turns"))
	check(str(missing).contains("slip.spin_turns: must be a number"), "missing key rejected")
	var unknown := _peel_errors(func(_a: Dictionary, i: Dictionary) -> void: i["banana_peel"]["slip"]["grease"] = 1)
	check(str(unknown).contains("slip.grease: unknown field"), "unknown key rejected")
	var on_animal := _peel_errors(func(a: Dictionary, _i: Dictionary) -> void: a["goat"]["slip"] = peel["slip"])
	check(str(on_animal).contains("animals.goat.slip: unknown field"), "slip on an animal is unknown")
	var pinch_item := _peel_errors(func(_a: Dictionary, i: Dictionary) -> void: i["hat"]["pinch"] = {})
	check(str(pinch_item).contains("items.hat.pinch: unknown field"), "pinch on an item is unknown")
