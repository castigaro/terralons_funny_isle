extends MenuScreen
## Settings (from the title and from the pause menu): language buttons named in their own language, music and
## effects sliders (0-100 %, 0 mutes the bus), the "reduce screen shake and flashes" toggle, the display mode
## (fullscreen or window, F11 does the same everywhere), Reset progress (title only) and Back. Every change goes
## through the Settings autoload; slider saves are debounced and flushed on drag end and when closing. Reset opens a
## confirmation dialog in place of the panel whose default button is Cancel; Esc, Cancel and a click outside close
## it without changes.

signal back_pressed

const ICON_BACK := "res://assets/ui/ui-pack/PNG/Yellow/Default/arrow_basic_w.png"
const ICON_RESET := "res://assets/ui/ui-pack/PNG/Extra/Default/icon_repeat_light.png"

var english_button: Button
var german_button: Button
var music_slider: HSlider
var effects_slider: HSlider
var music_value: Label
var effects_value: Label
var reduce_toggle: CheckBox
var display_button: Button
var reset_button: Button
var back_button: Button
var confirm: Control
var confirm_cancel: Button
var confirm_reset: Button
var toast: Label
var _panel_center: Control
var _toast_left := 0.0
var _opened_from: int = FlowRules.Screen.NONE


func _build() -> void:
	var box := make_panel()
	_panel_center = box.get_parent().get_parent() as Control
	box.add_child(make_label("menu.settings.title", {}, MenuTheme.VARIATION_HEADING))
	var langs := _row(box, "menu.settings.language")
	var group := ButtonGroup.new()
	english_button = make_button("menu.lang.en")
	german_button = make_button("menu.lang.de")
	for pair in [[english_button, "en"], [german_button, "de"]]:
		var button: Button = pair[0]
		button.toggle_mode = true
		button.button_group = group
		button.pressed.connect(_on_language.bind(String(pair[1])))
		langs.add_child(button)
	var music := _slider_row(box, "menu.settings.music", SettingsModel.KEY_MUSIC)
	music_slider = music[0]
	music_value = music[1]
	var effects := _slider_row(box, "menu.settings.effects", SettingsModel.KEY_EFFECTS)
	effects_slider = effects[0]
	effects_value = effects[1]
	reduce_toggle = CheckBox.new()
	reduce_toggle.focus_mode = Control.FOCUS_ALL
	reduce_toggle.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	reduce_toggle.custom_minimum_size.y = float(cfg.get("button_min_height", 0))
	reduce_toggle.button_pressed = bool(Settings.get_value(SettingsModel.KEY_REDUCE))
	bind_text(reduce_toggle, "menu.settings.reduce_shake")
	wire_button(reduce_toggle)
	reduce_toggle.toggled.connect(_on_reduce)
	box.add_child(reduce_toggle)
	var display := _row(box, "menu.settings.display")
	display_button = make_button("")
	display_button.pressed.connect(_on_display)
	display.add_child(display_button)
	_sync_display()
	EventBus.settings_changed.connect(_on_settings_changed)
	var bottom := HBoxContainer.new()
	bottom.name = "BottomRow"
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", int(cfg.get("separation", 0)))
	box.add_child(bottom)
	reset_button = make_button("menu.settings.reset")
	reset_button.pressed.connect(open_confirm)
	bottom.add_child(reset_button)
	back_button = make_button("menu.back", ICON_BACK)
	back_button.pressed.connect(_on_back)
	bottom.add_child(back_button)
	toast = make_label("")
	toast.name = "Toast"
	toast.theme_type_variation = MenuTheme.VARIATION_ACCENT
	toast.modulate.a = 0.0
	box.add_child(toast)
	for button in [reset_button, back_button]:
		button.focus_neighbor_top = button.get_path_to(display_button)
	_link_display_down()
	_build_confirm()
	_sync_language()
	_first_focus = english_button if I18n.get_locale() == "en" else german_button


## A row with a right-aligned label (same width as the slider labels); returns the row for its controls.
## Down from the display toggle leads to the first visible bottom button (Reset progress, or Back from pause).
func _link_display_down() -> void:
	var below := reset_button if reset_button.visible else back_button
	display_button.focus_neighbor_bottom = display_button.get_path_to(below)


func _row(box: Control, key: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var label := make_label(key)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.custom_minimum_size.x = float(cfg.get("value_label_width", 0)) * 2.0
	row.add_child(label)
	box.add_child(row)
	return row


func _slider_row(box: Control, key: String, setting: String) -> Array:
	var row := _row(box, key)
	var slider := HSlider.new()
	slider.focus_mode = Control.FOCUS_ALL
	slider.min_value = 0.0
	slider.max_value = float(cfg.get("percent_scale", 0))
	slider.step = float(cfg.get("slider_step_percent", 0))
	slider.custom_minimum_size = Vector2(float(cfg.get("slider_width", 0)), float(cfg.get("slider_height", 0)))
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value = _percent(float(Settings.get_value(setting)))
	slider.mouse_entered.connect(_on_hover.bind(slider))
	add_focus_ring(slider)
	row.add_child(slider)
	var value := make_label("menu.percent", {"value": int(slider.value)})
	value.custom_minimum_size.x = float(cfg.get("value_label_width", 0))
	row.add_child(value)
	slider.value_changed.connect(_on_slider.bind(setting, value))
	slider.drag_ended.connect(func(_changed: bool) -> void: Settings.flush())
	return [slider, value]


## The confirmation dialog of Reset progress: shown in place of the panel over a dim layer that closes it on click.
func _build_confirm() -> void:
	confirm = Control.new()
	confirm.name = "Confirm"
	confirm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	confirm.mouse_filter = Control.MOUSE_FILTER_STOP
	confirm.gui_input.connect(_on_confirm_gui_input)
	add_child(confirm)
	var dim := Panel.new()
	dim.name = "Dim"
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim_style := StyleBoxFlat.new()
	dim_style.bg_color = Color(ArtPalette.color("ui_panel"), float(cfg.get("dim_alpha", 0.0)))
	dim.add_theme_stylebox_override("panel", dim_style)
	confirm.add_child(dim)
	var box := make_panel(confirm)
	(box.get_parent() as Control).mouse_filter = Control.MOUSE_FILTER_STOP
	box.add_child(make_label("menu.reset.title", {}, MenuTheme.VARIATION_HEADING))
	box.add_child(make_wrapping_label("menu.reset.body"))
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", int(cfg.get("separation", 0)))
	box.add_child(buttons)
	confirm_cancel = make_button("menu.reset.cancel")
	confirm_reset = make_button("menu.reset.confirm", ICON_RESET)
	var min_w := float(cfg.get("confirm_button_min_width", 0))
	for button in [confirm_cancel, confirm_reset]:
		button.custom_minimum_size.x = min_w
		buttons.add_child(button)
	confirm_cancel.pressed.connect(close_confirm)
	confirm_reset.pressed.connect(_on_confirm_reset)
	for pair in [[confirm_cancel, confirm_reset], [confirm_reset, confirm_cancel]]:
		var button: Button = pair[0]
		var path := button.get_path_to(pair[1])
		button.focus_neighbor_left = path
		button.focus_neighbor_right = path
		button.focus_neighbor_top = path
		button.focus_neighbor_bottom = path
		button.focus_next = path
		button.focus_previous = path
	confirm.visible = false


func is_confirm_open() -> bool:
	return confirm != null and confirm.visible


## Opens the reset confirmation with Cancel focused.
func open_confirm() -> void:
	if reset_button == null or not reset_button.visible:
		return
	_panel_center.visible = false
	confirm.visible = true
	confirm_cancel.grab_focus()


## Closes the confirmation without changes and focuses Reset progress again.
func close_confirm() -> void:
	if not is_confirm_open():
		return
	confirm.visible = false
	_panel_center.visible = true
	reset_button.grab_focus()


func _on_confirm_reset() -> void:
	var err := Progress.reset_progress()
	close_confirm()
	show_toast("menu.reset.done" if err == OK else "menu.reset.failed")


func _on_confirm_gui_input(event: InputEvent) -> void:
	if is_click(event):
		close_confirm()
		accept_event()


## Shows a short note below the buttons for toast_s real seconds.
func show_toast(key: String) -> void:
	bind_text(toast, key)
	toast.modulate.a = 1.0
	_toast_left = float(cfg.get("toast_s", 0))


func is_toast_visible() -> bool:
	return toast != null and toast.modulate.a > 0.0


func _tick(delta: float) -> void:
	if _toast_left <= 0.0:
		return
	_toast_left -= delta
	if _toast_left <= 0.0:
		toast.modulate.a = 0.0


## Where the panel was opened from (FlowRules.Screen); Reset progress is only offered outside a level.
func set_opened_from(screen: int) -> void:
	_opened_from = screen
	if reset_button != null:
		reset_button.visible = screen != FlowRules.Screen.PAUSE
		_link_display_down()


func opened_from() -> int:
	return _opened_from


func _percent(linear: float) -> float:
	return roundf(linear * float(cfg.get("percent_scale", 0)))


func _on_slider(value: float, setting: String, label: Label) -> void:
	bind_text(label, "menu.percent", {"value": int(value)})
	var scale := float(cfg.get("percent_scale", 0))
	Settings.set_value(setting, value / scale if scale > 0.0 else 0.0, false)


func _on_reduce(on: bool) -> void:
	Settings.set_value(SettingsModel.KEY_REDUCE, on)


func _on_display() -> void:
	Settings.toggle_display()


func _on_settings_changed(key: String) -> void:
	if key == SettingsModel.KEY_DISPLAY:
		_sync_display()


func _sync_display() -> void:
	var window := String(Settings.get_value(SettingsModel.KEY_DISPLAY)) == SettingsModel.DISPLAY_WINDOW
	bind_text(display_button, "menu.display.window" if window else "menu.display.fullscreen")


func display_text() -> String:
	return display_button.text if display_button != null else ""


func _on_language(code: String) -> void:
	Settings.set_value(SettingsModel.KEY_LOCALE, code)
	_sync_language()


func _sync_language() -> void:
	english_button.set_pressed_no_signal(I18n.get_locale() == "en")
	german_button.set_pressed_no_signal(I18n.get_locale() == "de")


func _on_back() -> void:
	Settings.flush()
	back_pressed.emit()


func _refresh() -> void:
	if english_button != null:
		_sync_language()


func handle_input(event: InputEvent) -> bool:
	if is_confirm_open():
		if is_back(event):
			close_confirm()
			return true
		return false
	if is_back(event):
		_on_back()
		return true
	return false


## The clip check sample: a visible toast with the longer of its two texts.
func overflow_sample() -> void:
	show_toast("menu.reset.failed")


func _exit_tree() -> void:
	Settings.flush()
