extends "res://tests/support/flow_case.gd"
## Reset progress in the settings panel: offered from the title only, a confirmation dialog with Cancel focused, Esc,
## Cancel and a click outside change nothing, focus stays inside the dialog, confirming clears the progress (the level
## select looks like a first launch) and shows a short note.


func _bytes() -> PackedByteArray:
	return FileAccess.get_file_as_bytes(Progress.file_path())


func _open_settings(sub: String) -> MenuScreen:
	await open_flow(sub)
	Progress.record_win(SAMPLE, 3, 42.0)
	var panel: MenuScreen = flow.call("show_screen", FlowRules.Screen.SETTINGS, FlowRules.Screen.TITLE)
	await frames(1)
	return panel


func _click_at(pos: Vector2) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = pos
		ev.global_position = pos
		ev.pressed = pressed
		root().push_input(ev, true)
	await frames(1)


func test_reset_button_opens_the_dialog_with_cancel_focused() -> void:
	var panel := await _open_settings("reset_panel_open")
	var reset: Button = panel.get("reset_button")
	check_true(reset.is_visible_in_tree(), "Reset progress offered from the title")
	await click(reset)
	check_true(panel.call("is_confirm_open"), "dialog open")
	check_eq(focused(), panel.get("confirm_cancel"), "Cancel is the default button")
	check_false((panel.get("music_slider") as Control).is_visible_in_tree(), "the panel waits behind the dialog")


func test_escape_cancel_and_click_outside_change_nothing() -> void:
	var panel := await _open_settings("reset_panel_cancel")
	var before := _bytes()
	check(before.size() > 0, "progress saved before")
	panel.call("open_confirm")
	await frames(1)
	await key(KEY_ESCAPE)
	check_false(panel.call("is_confirm_open"), "Esc closes the dialog")
	check_eq(screen(), FlowRules.Screen.SETTINGS, "Esc closes only the dialog")
	check_eq(focused(), panel.get("reset_button"), "focus back on Reset progress")
	panel.call("open_confirm")
	await frames(1)
	await key(KEY_ENTER)
	check_false(panel.call("is_confirm_open"), "Enter on Cancel closes the dialog")
	panel.call("open_confirm")
	await frames(1)
	await click(panel.get("confirm_cancel"))
	check_false(panel.call("is_confirm_open"), "Cancel click closes the dialog")
	panel.call("open_confirm")
	await frames(1)
	await _click_at(Vector2(4, 4))
	check_false(panel.call("is_confirm_open"), "a click outside closes the dialog")
	check_eq(screen(), FlowRules.Screen.SETTINGS, "still in settings")
	check_eq(_bytes(), before, "progress.json byte-identical")
	check_true(Progress.model().is_won(SAMPLE), "win kept")


func test_focus_stays_inside_the_dialog() -> void:
	var panel := await _open_settings("reset_panel_focus")
	panel.call("open_confirm")
	await frames(1)
	var allowed := [panel.get("confirm_cancel"), panel.get("confirm_reset")]
	var seen := {}
	for code in [KEY_TAB, KEY_TAB, KEY_TAB, KEY_RIGHT, KEY_RIGHT, KEY_LEFT, KEY_DOWN, KEY_UP, KEY_UP, KEY_DOWN]:
		await key(code)
		check_has(allowed, focused(), "focus after key %d stays in the dialog" % code)
		seen[focused()] = true
	check_eq(seen.size(), 2, "both dialog buttons reachable by keyboard")


func test_confirm_clears_progress_and_shows_a_note() -> void:
	var panel := await _open_settings("reset_panel_confirm")
	Settings.set_value(SettingsModel.KEY_MUSIC, 0.4)
	var settings_before := FileAccess.get_file_as_bytes(Settings.file_path())
	panel.call("open_confirm")
	await frames(1)
	await key(KEY_RIGHT)
	check_eq(focused(), panel.get("confirm_reset"), "Right reaches Reset")
	await key(KEY_ENTER)
	check_false(panel.call("is_confirm_open"), "dialog closed")
	check_false(Progress.model().is_won(SAMPLE), "win cleared")
	check_eq(Progress.model().unlocked_ids(), [SAMPLE], "only the first level open")
	check_true(panel.call("is_toast_visible"), "note shown")
	check_eq((panel.get("toast") as Label).text, I18n.t("menu.reset.done"), "Progress reset note")
	panel.advance_time(Balance.get_float("flow", "toast_s") + 0.1)
	check_false(panel.call("is_toast_visible"), "note hides after toast_s")
	check_eq(FileAccess.get_file_as_bytes(Settings.file_path()), settings_before, "settings.json untouched")
	await key(KEY_ESCAPE)
	var select: MenuScreen = flow.call("show_screen", FlowRules.Screen.LEVEL_SELECT, FlowRules.Screen.TITLE)
	await frames(1)
	check_eq(select.call("tile_state", SMALL), "locked", "level select looks like a first launch")


func test_reset_is_not_offered_from_pause() -> void:
	await open_flow("reset_panel_pause")
	check_true(flow.call("start_level_flow", SAMPLE, false), "level starts")
	await frames(1)
	flow.call("pause_game")
	await frames(1)
	await click(screen_node().get("settings_button"))
	check_eq(screen(), FlowRules.Screen.SETTINGS, "settings from pause")
	var panel := screen_node()
	check_eq(panel.call("opened_from"), FlowRules.Screen.PAUSE, "opened from pause")
	check_false((panel.get("reset_button") as Control).is_visible_in_tree(), "no Reset progress from pause")
	panel.call("open_confirm")
	await frames(1)
	check_false(panel.call("is_confirm_open"), "no dialog from pause")
	check_true(tree().paused, "level stays paused")
