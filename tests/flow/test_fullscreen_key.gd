extends "res://tests/support/flow_case.gd"
## Display mode: the injected window applier sees every change and the saved value at boot (a restart), a fresh profile
## is fullscreen, F11 (toggle_fullscreen) toggles on every screen, also while paused and during a running level
## without pausing or resetting it, echoes are ignored and an open settings panel relabels its display button.

const SettingsScript := preload("res://scripts/autoload/settings.gd")

var applied: Array = []


func _record(value: String, mode: int) -> void:
	applied.append([value, mode])


func before_each() -> void:
	applied.clear()


func _install_applier() -> void:
	Settings.display_applier = _record


func test_set_value_calls_the_applier_and_saves_at_once() -> void:
	use_data_dir("display_set")
	Settings.reload()
	_install_applier()
	Settings.set_value(SettingsModel.KEY_DISPLAY, SettingsModel.DISPLAY_WINDOW)
	check_eq(applied, [["window", DisplayServer.WINDOW_MODE_WINDOWED]], "applier got window")
	var raw: Variant = read_json(Settings.file_path())
	check_true(raw is Dictionary, "settings.json written")
	if raw is Dictionary:
		check_eq(raw.get("display_mode"), "window", "window saved at once")
	check_false(Settings.has_pending_save(), "nothing pending")


func test_saved_window_is_applied_at_boot() -> void:
	var dir := use_data_dir("display_boot")
	write_file(dir.path_join("settings.json"), JSON.stringify({"schema_version": 1, "display_mode": "window"}))
	_install_applier()
	Settings.reload()
	check_eq(applied.back(), ["window", DisplayServer.WINDOW_MODE_WINDOWED], "reload applies window")
	applied.clear()
	# A fresh autoload instance reads the file like a new game start.
	var fresh: Node = SettingsScript.new()
	fresh.set("display_applier", _record)
	add_node(fresh)
	check_eq(fresh.call("get_value", SettingsModel.KEY_DISPLAY), "window", "restart keeps window")
	check_has(applied, ["window", DisplayServer.WINDOW_MODE_WINDOWED], "restart applies window")


func test_fresh_profile_is_fullscreen() -> void:
	use_data_dir("display_fresh")
	_install_applier()
	Settings.reload()
	check_eq(Settings.get_value(SettingsModel.KEY_DISPLAY), "fullscreen", "fresh profile")
	check_eq(applied.back(), ["fullscreen", DisplayServer.WINDOW_MODE_FULLSCREEN], "boot applies fullscreen")


func test_headless_without_applier_touches_no_window() -> void:
	use_data_dir("display_headless")
	Settings.reload()
	Settings.display_applier = Callable()
	var before := DisplayServer.window_get_mode()
	Settings.set_value(SettingsModel.KEY_DISPLAY, SettingsModel.DISPLAY_WINDOW)
	Settings.set_value(SettingsModel.KEY_DISPLAY, SettingsModel.DISPLAY_FULLSCREEN)
	check_eq(DisplayServer.window_get_mode(), before, "window mode untouched headless")
	check_eq(DisplayServer.get_name(), "headless", "running headless")


func _f11_event(echo: bool = false) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = KEY_F11
	ev.physical_keycode = KEY_F11
	ev.pressed = true
	ev.echo = echo
	return ev


func test_handle_display_key_ignores_echo_and_other_keys() -> void:
	use_data_dir("display_echo")
	Settings.reload()
	_install_applier()
	check_false(Settings.handle_display_key(_f11_event(true)), "echo ignored")
	var other := _f11_event()
	other.physical_keycode = KEY_F10
	other.keycode = KEY_F10
	check_false(Settings.handle_display_key(other), "F10 ignored")
	var release := _f11_event()
	release.pressed = false
	check_false(Settings.handle_display_key(release), "release ignored")
	check_eq(applied, [], "nothing applied")
	check_true(Settings.handle_display_key(_f11_event()), "F11 used")
	check_eq(Settings.get_value(SettingsModel.KEY_DISPLAY), "window", "toggled to window")


func _press_f11_and_check(where: String) -> void:
	var before := String(Settings.get_value(SettingsModel.KEY_DISPLAY))
	await key(KEY_F11)
	check_eq(Settings.get_value(SettingsModel.KEY_DISPLAY), DisplayMode.toggled(before), "F11 toggles on %s" % where)


func test_f11_toggles_on_every_menu_screen() -> void:
	await open_flow("display_screens")
	_install_applier()
	await _press_f11_and_check("title")
	check_eq(screen(), FlowRules.Screen.TITLE, "title stays")
	for s in [FlowRules.Screen.LEVEL_SELECT, FlowRules.Screen.SETTINGS, FlowRules.Screen.CONTROLS,
			FlowRules.Screen.CREDITS]:
		flow.call("show_screen", s, FlowRules.Screen.TITLE)
		await frames(1)
		await _press_f11_and_check("screen %d" % s)
		check_eq(screen(), s, "screen %d stays" % s)
	check_eq(applied.size(), 5, "one apply per press")


func test_f11_in_a_running_level_and_in_pause() -> void:
	await open_flow("display_level")
	_install_applier()
	check_true(flow.call("start_level_flow", SAMPLE, false), "level starts")
	await frames(2)
	check_eq(screen(), FlowRules.Screen.PLAYING, "playing")
	var start := session().time_left()
	await frames(30)
	var mid := session().time_left()
	await _press_f11_and_check("playing")
	await frames(29)
	var after := session().time_left()
	check_eq(screen(), FlowRules.Screen.PLAYING, "still playing")
	check_false(tree().paused, "not paused")
	check_eq(session().get_state(), LevelSession.State.RUNNING, "session keeps running")
	check(after < mid, "timer keeps running across the press")
	check(absf((mid - after) - (start - mid)) < 0.1, "same pace with and without the press: %.3f vs %.3f"
			% [mid - after, start - mid])
	flow.call("pause_game")
	await frames(1)
	check_eq(screen(), FlowRules.Screen.PAUSE, "paused")
	var paused_left := session().time_left()
	await _press_f11_and_check("pause")
	check_true(tree().paused, "pause stays paused")
	check_eq(screen(), FlowRules.Screen.PAUSE, "pause menu stays")
	check_eq(session().time_left(), paused_left, "paused timer unchanged")


func test_open_settings_panel_follows_f11() -> void:
	await open_flow("display_panel")
	_install_applier()
	var panel: MenuScreen = flow.call("show_screen", FlowRules.Screen.SETTINGS, FlowRules.Screen.TITLE)
	await frames(1)
	check_eq(panel.call("display_text"), I18n.t("menu.display.fullscreen"), "fullscreen shown")
	await key(KEY_F11)
	check_eq(panel.call("display_text"), I18n.t("menu.display.window"), "window shown after F11")
	await click(panel.get("display_button"))
	check_eq(Settings.get_value(SettingsModel.KEY_DISPLAY), "fullscreen", "the button toggles back")
	check_eq(panel.call("display_text"), I18n.t("menu.display.fullscreen"), "fullscreen shown again")
	I18n.set_locale("de")
	await frames(1)
	check_eq(panel.call("display_text"), I18n.text_in("menu.display.fullscreen", "de"), "German label")
