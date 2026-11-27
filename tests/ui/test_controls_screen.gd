extends "res://tests/support/flow_case.gd"
## Controls screen: reachable from the title and the pause menu, Back and Esc return there (the level stays paused),
## every project input action is shown, key names come from InputMap at runtime (a rebinding changes the text) and
## follow the language live.

const INPUT_PREFIX := "input/"
## Engine UI actions (menu navigation, text editing) are not game keys.
const ENGINE_PREFIX := "ui_"


func _project_actions() -> Array:
	var out: Array = []
	for prop in ProjectSettings.get_property_list():
		var pname: String = prop["name"]
		if pname.begins_with(INPUT_PREFIX) and not pname.trim_prefix(INPUT_PREFIX).begins_with(ENGINE_PREFIX):
			out.append(pname.trim_prefix(INPUT_PREFIX))
	return out


func _rows() -> Dictionary:
	return screen_node().call("row_texts")


func test_reachable_from_title_and_back() -> void:
	await open_flow("controls_title")
	await click(screen_node().get("controls_button"))
	check_eq(screen(), FlowRules.Screen.CONTROLS, "Controls from the title")
	check_eq(focused(), screen_node().get("back_button"), "Back focused")
	await key(KEY_ESCAPE)
	check_eq(screen(), FlowRules.Screen.TITLE, "Esc back to the title")
	await click(screen_node().get("controls_button"))
	await click(screen_node().get("back_button"))
	check_eq(screen(), FlowRules.Screen.TITLE, "Back to the title")


func test_reachable_from_pause_and_back_keeps_the_level_paused() -> void:
	await open_flow("controls_pause")
	check_true(flow.call("start_level_flow", SAMPLE, false), "level starts")
	await frames(1)
	flow.call("pause_game")
	await frames(1)
	var left := session().time_left()
	await click(screen_node().get("controls_button"))
	check_eq(screen(), FlowRules.Screen.CONTROLS, "Controls from pause")
	check_true(tree().paused, "level paused under Controls")
	await key(KEY_ESCAPE)
	check_eq(screen(), FlowRules.Screen.PAUSE, "Esc back to pause")
	check_true(tree().paused, "still paused")
	await click(screen_node().get("controls_button"))
	await click(screen_node().get("back_button"))
	check_eq(screen(), FlowRules.Screen.PAUSE, "Back to pause")
	check_eq(session().time_left(), left, "timer did not run")
	check_ne(level(), null, "level kept")


func test_every_action_is_listed() -> void:
	var covered := ControlsModel.covered_actions()
	var actions := _project_actions()
	check_eq(actions.size(), 11, "eleven game actions in project.godot: %s" % str(actions))
	for action in actions:
		check_has(covered, action, "%s is on the Controls screen" % action)
	check_eq(ControlsModel.ROWS.size(), 9, "nine rows: move, dash, grab/throw, use, pause, restart, hint, finish, F11")


func test_key_names_in_english() -> void:
	await open_flow("controls_en")
	flow.call("show_screen", FlowRules.Screen.CONTROLS, FlowRules.Screen.TITLE)
	await frames(1)
	var rows := _rows()
	check_eq(rows["menu.controls.move"], "WASD | Arrow keys", "move")
	check_eq(rows["menu.controls.dash"], "Shift", "both Shift keys show once")
	check_eq(rows["menu.controls.grab"], "Space | E", "grab")
	check_eq(rows["menu.controls.use"], "Space | E", "use")
	check_eq(rows["menu.controls.pause"], "Esc", "pause")
	check_eq(rows["menu.controls.restart"], "R", "restart")
	check_eq(rows["menu.controls.hint"], "H", "hint")
	check_eq(rows["menu.controls.finish"], "Enter | F", "Enter once plus F")
	check_eq(rows["menu.controls.fullscreen"], "F11", "F11")


func test_key_names_follow_the_language_live() -> void:
	await open_flow("controls_de")
	var node: MenuScreen = flow.call("show_screen", FlowRules.Screen.CONTROLS, FlowRules.Screen.TITLE)
	await frames(1)
	Settings.set_value(SettingsModel.KEY_LOCALE, "de")
	await frames(1)
	var rows := _rows()
	check_eq(rows["menu.controls.move"], "WASD | Pfeiltasten", "move German")
	check_eq(rows["menu.controls.dash"], "Umschalt", "Shift German")
	check_eq(rows["menu.controls.grab"], "Leertaste | E", "Space German")
	check_eq(rows["menu.controls.finish"], "Eingabe | F", "Enter German")
	var texts: Array = []
	for child in (node.get("grid") as GridContainer).get_children():
		if child is Label:
			texts.append((child as Label).text)
	check_has(texts, I18n.text_in("menu.controls.hint", "de"), "German row label")
	Settings.set_value(SettingsModel.KEY_LOCALE, "en")
	await frames(1)
	check_eq(_rows()["menu.controls.dash"], "Shift", "back to English")


func test_rebinding_changes_the_screen_text() -> void:
	await open_flow("controls_rebind")
	var node: MenuScreen = flow.call("show_screen", FlowRules.Screen.CONTROLS, FlowRules.Screen.TITLE)
	await frames(1)
	check_eq(_rows()["menu.controls.hint"], "H", "H before")
	InputMap.action_erase_events("hint")
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_J
	InputMap.action_add_event("hint", ev)
	node.call("rebuild")
	await frames(1)
	check_eq(_rows()["menu.controls.hint"], "J", "J after the rebinding")
	var f12 := InputEventKey.new()
	f12.physical_keycode = KEY_F12
	InputMap.action_add_event("toggle_fullscreen", f12)
	node.call("rebuild")
	check_eq(_rows()["menu.controls.fullscreen"], "F11 | F12", "a second key shows up")
	InputMap.load_from_project_settings()
	node.call("rebuild")
	check_eq(_rows()["menu.controls.hint"], "H", "restored")


func test_move_row_without_arrows_joins_the_names() -> void:
	InputMap.action_erase_events("move_up")
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_I
	InputMap.action_add_event("move_up", ev)
	check_eq(ControlsModel.caps(ControlsModel.ROWS[0][1]), PackedStringArray(["IASD", "LeftDownRight"]), "slots without all four arrows are joined")
	InputMap.load_from_project_settings()
	check_eq(ControlsModel.caps(ControlsModel.ROWS[0][1]), PackedStringArray(["WASD", "Arrow keys"]), "restored")
