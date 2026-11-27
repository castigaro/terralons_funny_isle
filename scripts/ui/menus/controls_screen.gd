extends MenuScreen
## Controls (from the title and from the pause menu): every key in use, one row per action group with its label and
## key caps, then Back. Key names come from InputMap at build time and after a language switch (ControlsModel), so
## the list always matches the real bindings. Esc or Back returns.

signal back_pressed

const ICON_BACK := "res://assets/ui/ui-pack/PNG/Yellow/Default/arrow_basic_w.png"

var grid: GridContainer
var back_button: Button
## label key -> HBoxContainer with the key caps of that row
var _rows := {}


func _build() -> void:
	var box := make_panel()
	box.add_child(make_label("menu.controls.title", {}, MenuTheme.VARIATION_HEADING))
	grid = GridContainer.new()
	grid.name = "Rows"
	grid.columns = 2
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var gap := int(cfg.get("controls_row_separation", 0))
	grid.add_theme_constant_override("v_separation", gap)
	grid.add_theme_constant_override("h_separation", int(cfg.get("separation", 0)) * 2)
	box.add_child(grid)
	for row in ControlsModel.ROWS:
		var label := make_label(String(row[0]))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		label.custom_minimum_size.y = float(cfg.get("controls_row_height", 0))
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		grid.add_child(label)
		var caps := HBoxContainer.new()
		caps.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caps.add_theme_constant_override("separation", int(cfg.get("controls_cap_separation", 0)))
		caps.alignment = BoxContainer.ALIGNMENT_BEGIN
		grid.add_child(caps)
		_rows[String(row[0])] = caps
	back_button = make_button("menu.back", ICON_BACK)
	back_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back_button.pressed.connect(back_pressed.emit)
	box.add_child(back_button)
	_first_focus = back_button
	rebuild()


## Re-reads every row's keys from InputMap (also after a language switch).
func rebuild() -> void:
	for row in ControlsModel.ROWS:
		var caps: HBoxContainer = _rows.get(String(row[0]))
		if caps == null:
			continue
		for child in caps.get_children():
			caps.remove_child(child)
			child.queue_free()
		for text in ControlsModel.caps(row[1]):
			caps.add_child(_make_cap(text))


func _make_cap(text: String) -> PanelContainer:
	var cap := PanelContainer.new()
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var style := StyleBoxTexture.new()
	style.texture = load(KeyCap.TEXTURE_PATH)
	style.set_texture_margin_all(KeyCap.PATCH_MARGIN)
	style.content_margin_left = KeyCap.PATCH_MARGIN
	style.content_margin_right = KeyCap.PATCH_MARGIN
	style.content_margin_top = float(KeyCap.PATCH_MARGIN) / 2.0
	style.content_margin_bottom = float(KeyCap.PATCH_MARGIN) / 2.0
	cap.add_theme_stylebox_override("panel", style)
	cap.custom_minimum_size.x = Balance.get_float("hud", "key_min_width_px")
	var label := Label.new()
	label.name = "KeyLabel"
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", ArtPalette.color("ui_panel"))
	label.add_theme_font_size_override("font_size", int(cfg.get("font_size_min", 0)))
	label.text = text
	cap.add_child(label)
	return cap


## label key -> the row's key caps joined with " | " (tests).
func row_texts() -> Dictionary:
	var out := {}
	for key in _rows:
		var parts := PackedStringArray()
		for cap in (_rows[key] as HBoxContainer).get_children():
			if cap.is_queued_for_deletion():
				continue
			var label := cap.get_node_or_null("KeyLabel") as Label
			if label != null:
				parts.append(label.text)
		out[key] = " | ".join(parts)
	return out


func _refresh() -> void:
	if grid != null:
		rebuild()


func handle_input(event: InputEvent) -> bool:
	if is_back(event):
		back_pressed.emit()
		return true
	return false
