extends "res://tests/support/flow_case.gd"
## Progress.reset_progress(): every unlock, star and best time is gone after a reload (first-launch state with only
## the first level open), the file is rewritten with schema_version 1 and empty levels, and settings.json stays
## byte-identical. Works for the five-level and a ten-level campaign.

const TEN := "res://tests/fixtures/flow/campaign_ten.json"
const FIVE := "res://tests/fixtures/flow/campaign_five.json"


func _reset_and_check(campaign: String, sub: String) -> void:
	use_data_dir(sub)
	Settings.reload()
	Settings.set_value(SettingsModel.KEY_LOCALE, "de")
	Settings.set_value(SettingsModel.KEY_MUSIC, 0.3)
	Settings.set_value(SettingsModel.KEY_DISPLAY, SettingsModel.DISPLAY_WINDOW)
	Progress.use_campaign(campaign)
	var ids: Array = Progress.campaign().ids()
	for i in 3:
		Progress.record_win(String(ids[i]), 3 - i, 60.0 + i)
	check_eq(Progress.model().unlocked_ids().size(), 4, "%s: three wins open four levels" % sub)
	var settings_before := FileAccess.get_file_as_bytes(Settings.file_path())
	check_eq(Progress.reset_progress(), OK, "%s: reset saves" % sub)
	Progress.reload()
	check_eq(Progress.model().unlocked_ids(), [ids[0]], "%s: only the first level open" % sub)
	for id in ids:
		check_false(Progress.model().is_won(String(id)), "%s: %s not won" % [sub, id])
		check_eq(Progress.model().best_stars(String(id)), 0, "%s: no stars on %s" % [sub, id])
		check(Progress.model().best_time(String(id)) <= 0.0, "%s: no best time on %s" % [sub, id])
	var raw: Variant = read_json(Progress.file_path())
	check_true(raw is Dictionary, "%s: progress.json rewritten" % sub)
	if raw is Dictionary:
		check_eq(raw.get("schema_version"), 1.0, "%s: schema version 1" % sub)
		check_eq(raw.get("levels"), {}, "%s: empty levels" % sub)
	check_eq(FileAccess.get_file_as_bytes(Settings.file_path()), settings_before, "%s: settings.json untouched" % sub)
	check_eq(Settings.get_value(SettingsModel.KEY_LOCALE), "de", "%s: language kept" % sub)
	check_eq(Settings.get_value(SettingsModel.KEY_MUSIC), 0.3, "%s: volume kept" % sub)
	check_eq(Settings.get_value(SettingsModel.KEY_DISPLAY), "window", "%s: display mode kept" % sub)


func test_reset_with_the_five_level_campaign() -> void:
	await _reset_and_check(FIVE, "reset_five")


func test_reset_with_a_ten_level_campaign() -> void:
	await _reset_and_check(TEN, "reset_ten")
	check_eq(Progress.campaign().ids().size(), 10, "ten fixture levels")


func test_reset_of_a_fresh_profile_is_harmless() -> void:
	use_data_dir("reset_fresh")
	Progress.use_campaign(FIXTURE_CAMPAIGN)
	check_eq(Progress.reset_progress(), OK, "reset saves")
	check_eq(Progress.model().unlocked_ids(), [SAMPLE], "first level open")
	check_eq(Progress.last_status(), "ok", "status ok")
