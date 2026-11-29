extends "res://tests/support/flow_case.gd"
## Settings and Progress files: siblings in the redirected data folder, values survive a reload (a "restart"),
## missing and corrupt files fall back to defaults without errors.

const SettingsScript := preload("res://scripts/autoload/settings.gd")
const ProgressScript := preload("res://scripts/autoload/progress.gd")


func test_files_are_siblings_below_the_testdata_root() -> void:
	var dir := use_data_dir("persist_paths")
	check_eq(Settings.file_path(), dir.path_join("settings.json"), "settings path")
	check_eq(Progress.file_path(), dir.path_join("progress.json"), "progress path")
	check_eq(Settings.file_path().get_base_dir(), Progress.file_path().get_base_dir(), "same folder")
	check_false(DataDir.path().begins_with("user://"), "not user://")
	check(DataDir.path().replace("\\", "/").to_lower().contains(".testdata"), "below testdata: %s" % DataDir.path())


func test_values_survive_a_restart() -> void:
	use_data_dir("persist_roundtrip")
	Progress.use_campaign(FIXTURE_CAMPAIGN)
	Settings.reload()
	Settings.set_value(SettingsModel.KEY_LOCALE, "de")
	Settings.set_value(SettingsModel.KEY_MUSIC, 0.25)
	Settings.set_value(SettingsModel.KEY_EFFECTS, 0.0)
	Settings.set_value(SettingsModel.KEY_REDUCE, true)
	Progress.record_win(SAMPLE, 2, 83.4)
	# Fresh autoload instances read the files like a new game start.
	var settings: Node = SettingsScript.new()
	add_node(settings)
	check_eq(settings.call("get_value", SettingsModel.KEY_LOCALE), "de", "locale")
	check_eq(settings.call("get_value", SettingsModel.KEY_MUSIC), 0.25, "music")
	check_eq(settings.call("get_value", SettingsModel.KEY_EFFECTS), 0.0, "effects")
	check_eq(settings.call("get_value", SettingsModel.KEY_REDUCE), true, "reduce")
	check_eq(I18n.get_locale(), "de", "locale applied at start")
	check_true(AudioServer.is_bus_mute(AudioServer.get_bus_index("Effects")), "effects muted at start")
	var progress: Node = ProgressScript.new()
	progress.set("_campaign_path", FIXTURE_CAMPAIGN)
	add_node(progress)
	var model: ProgressModel = progress.call("model")
	check_true(model.is_won(SAMPLE), "win kept")
	check_true(model.is_unlocked(SMALL), "unlock kept")
	check_eq(model.best_stars(SAMPLE), 2, "stars kept")
	check_eq(model.best_time(SAMPLE), 83.4, "time kept")
	var raw: Dictionary = read_json(Progress.file_path())
	check_eq(raw["schema_version"], 1.0, "schema version written")
	check_eq(raw["unlocked"], [SAMPLE, SMALL], "unlocked written")


func test_missing_files_give_defaults() -> void:
	use_data_dir("persist_missing")
	Settings.reload()
	Progress.use_campaign(FIXTURE_CAMPAIGN)
	check_eq(Settings.last_status(), "missing", "settings missing")
	check_eq(Progress.last_status(), "missing", "progress missing")
	check_eq(I18n.get_locale(), "en", "English on first start")
	check_eq(Settings.get_value(SettingsModel.KEY_REDUCE), false, "reduce off by default")
	check_eq(Progress.model().unlocked_ids(), [SAMPLE], "only the first level")
	check_false(FileAccess.file_exists(Settings.file_path()), "nothing written by reading")


func test_corrupt_files_give_defaults() -> void:
	var dir := use_data_dir("persist_corrupt")
	write_file(dir.path_join("settings.json"), "{\"locale\": \"de\", ")
	write_file(dir.path_join("progress.json"), "[1, 2")
	Settings.reload()
	Progress.use_campaign(FIXTURE_CAMPAIGN)
	check_eq(Settings.last_status(), "corrupt", "settings corrupt")
	check_eq(Progress.last_status(), "corrupt", "progress corrupt")
	check_eq(I18n.get_locale(), "en", "defaults")
	check_eq(Progress.model().unlocked_ids(), [SAMPLE], "defaults")
	Progress.record_win(SAMPLE, 1, 50.0)
	check_eq(JsonStore.read(Progress.file_path())["status"], "ok", "corrupt file replaced by a valid one")
	write_file(dir.path_join("settings.json"), "{\"locale\": 5, \"music_volume\": \"x\"}")
	Settings.reload()
	check_eq(Settings.get_value(SettingsModel.KEY_LOCALE), "en", "wrong type locale")
	check_eq(Settings.get_value(SettingsModel.KEY_MUSIC), Balance.get_float("audio", "default_volume"), "volume")


func test_slider_save_is_debounced_and_flushed() -> void:
	use_data_dir("persist_debounce")
	Settings.reload()
	Settings.set_value(SettingsModel.KEY_MUSIC, 0.4, false)
	check_true(Settings.has_pending_save(), "pending")
	check_false(FileAccess.file_exists(Settings.file_path()), "not written yet")
	Settings.flush()
	check_false(Settings.has_pending_save(), "flushed")
	check_eq(read_json(Settings.file_path())["music_volume"], 0.4, "written on flush")
	Settings.set_value(SettingsModel.KEY_MUSIC, 0.6, false)
	await frames(int(ceilf(Balance.get_float("flow", "settings_save_debounce_s") * 60.0)) + 5)
	check_eq(read_json(Settings.file_path())["music_volume"], 0.6, "written after the debounce")


const REAL_CAMPAIGN := "res://data/campaign.json"
const OLD_IDS := ["l1_beach_camp", "l2_farm_meadow", "l3_jungle", "l4_lagoon", "l5_volcano_cliffs"]
const L6 := "l6_mangrove_marsh"
const L7 := "l7_shipwreck_cove"


## Copies a 1.2.x progress.json fixture into a fresh data folder and loads it through the Progress autoload.
func _load_old_save(sub: String, fixture: String) -> Dictionary:
	var dir := use_data_dir(sub)
	var original: Dictionary = read_json(fixture)
	write_file(dir.path_join("progress.json"), FileAccess.get_file_as_string(fixture))
	Progress.use_campaign(REAL_CAMPAIGN)
	check_eq(Progress.last_status(), "ok", "%s loads" % fixture)
	return original


func _check_old_values(original: Dictionary, label: String) -> void:
	var model := Progress.model()
	for level_id in OLD_IDS:
		var raw: Variant = (original["levels"] as Dictionary).get(level_id)
		if raw == null:
			check_false(model.is_won(level_id), "%s: %s not won" % [label, level_id])
			continue
		check_true(model.is_won(level_id), "%s: %s won" % [label, level_id])
		check_eq(model.best_stars(level_id), int(raw["best_stars"]), "%s: %s stars" % [label, level_id])
		check_eq(model.best_time(level_id), float(raw["best_time_s"]), "%s: %s best time" % [label, level_id])


func test_1_2_x_save_with_l5_won_unlocks_l6() -> void:
	var original := _load_old_save("persist_old_l5_won", "res://tests/fixtures/flow/progress_1_2_x_l5_won.json")
	check_eq(Progress.campaign().size(), 10, "ten-level campaign")
	_check_old_values(original, "loaded")
	check_true(Progress.model().is_unlocked(L6), "L6 unlocked because L5 was won")
	check_false(Progress.model().is_unlocked(L7), "L7 locked until L6 is won")
	check_eq(Progress.model().first_open_id(), L6, "focus goes to L6")
	Progress.save()
	var saved: Dictionary = read_json(Progress.file_path())
	check_eq(saved["schema_version"], 1.0, "schema version stays 1")
	Progress.reload()
	_check_old_values(original, "re-saved")
	Progress.record_win(L6, 3, 170.0)
	check_true(Progress.model().is_unlocked(L7), "L7 unlocks after winning L6")
	Progress.reset_for_tests()


func test_1_2_x_save_with_l5_open_keeps_l6_locked() -> void:
	var original := _load_old_save("persist_old_l5_open", "res://tests/fixtures/flow/progress_1_2_x_l5_open.json")
	_check_old_values(original, "loaded")
	check_true(Progress.model().is_unlocked("l5_volcano_cliffs"), "L5 open")
	check_false(Progress.model().is_unlocked(L6), "L6 locked while L5 is not won")
	check_eq(Progress.model().first_open_id(), "l5_volcano_cliffs", "focus stays on L5")
	Progress.reset_for_tests()
