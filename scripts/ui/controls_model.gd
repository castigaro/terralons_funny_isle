class_name ControlsModel
extends RefCounted
## Rows of the Controls screen: one label key per row and the input actions whose keys it shows. Key names are read
## from InputMap at call time (KeyCap.key_names), so the screen follows the real bindings and cannot drift.

const ARROWS_KEY := "menu.controls.arrows"
const ARROW_CODES := [KEY_UP, KEY_LEFT, KEY_DOWN, KEY_RIGHT]
const ROWS := [
	["menu.controls.move", ["move_up", "move_left", "move_down", "move_right"]],
	["menu.controls.dash", ["dash"]],
	["menu.controls.grab", ["interact"]],
	["menu.controls.use", ["interact"]],
	["menu.controls.pause", ["pause"]],
	["menu.controls.restart", ["restart"]],
	["menu.controls.hint", ["hint"]],
	["menu.controls.finish", ["finish"]],
	["menu.controls.fullscreen", ["toggle_fullscreen"]],
]


## One localized string per key cap of a row. One action lists its distinct keys; the four move actions are grouped
## by binding slot (slot 0 gives "WASD"; a slot that is exactly the four arrow keys gives the arrow-keys label).
static func caps(actions: Array) -> PackedStringArray:
	var out := PackedStringArray()
	if actions.size() == 1:
		return KeyCap.key_names(StringName(actions[0]))
	var events: Array = []
	var slots := 0
	for action in actions:
		var list := KeyCap.key_events(StringName(action))
		events.append(list)
		slots = maxi(slots, list.size())
	for slot in slots:
		var names := PackedStringArray()
		var codes: Array = []
		for list in events:
			if slot < (list as Array).size():
				var event: InputEventKey = list[slot]
				names.append(KeyCap.display_name(event))
				codes.append(KeyCap.code_of(event))
		var text := I18n.t(ARROWS_KEY) if codes == ARROW_CODES else "".join(names)
		if text != "" and not out.has(text):
			out.append(text)
	return out


## Every input action that some row shows (test: each project action is covered).
static func covered_actions() -> Array:
	var out: Array = []
	for row in ROWS:
		for action in row[1]:
			if not out.has(action):
				out.append(action)
	return out
