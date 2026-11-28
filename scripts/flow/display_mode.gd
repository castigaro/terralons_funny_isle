class_name DisplayMode
extends RefCounted
## Display mode decisions (fullscreen or window) and the one call that changes the real window. Headless runs and
## windowed probes started with -- --display=keep never touch the window.

const CLI_KEY := "display"
const CLI_KEEP := "keep"
const HEADLESS := "headless"


static func window_mode_for(value: String) -> int:
	if value == SettingsModel.DISPLAY_WINDOW:
		return DisplayServer.WINDOW_MODE_WINDOWED
	return DisplayServer.WINDOW_MODE_FULLSCREEN


## False for the headless display server and for -- --display=keep (probes that size their own window).
static func should_apply(display_name: String, cli: Dictionary) -> bool:
	if display_name.to_lower() == HEADLESS:
		return false
	return String(cli.get(CLI_KEY, "")) != CLI_KEEP


## The window rect for window mode: wanted, shrunk to margin of the usable screen if needed, centred on it.
static func windowed_rect(screen_rect: Rect2i, wanted: Vector2i, margin: float) -> Rect2i:
	var room := Vector2(screen_rect.size) * clampf(margin, 0.0, 1.0)
	var scale := minf(1.0, minf(room.x / maxf(float(wanted.x), 1.0), room.y / maxf(float(wanted.y), 1.0)))
	var size := Vector2i(roundi(float(wanted.x) * scale), roundi(float(wanted.y) * scale))
	var pos := screen_rect.position + (screen_rect.size - size) / 2
	return Rect2i(pos, size)


static func toggled(value: String) -> String:
	return SettingsModel.DISPLAY_FULLSCREEN if value == SettingsModel.DISPLAY_WINDOW else SettingsModel.DISPLAY_WINDOW


## Switches the real window: borderless fullscreen, or a decorated, centred window of the balance size.
static func apply_to_window(value: String, wanted: Vector2i, margin: float) -> void:
	var mode := window_mode_for(value)
	DisplayServer.window_set_mode(mode)
	if mode == DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
		var screen := DisplayServer.window_get_current_screen()
		var rect := windowed_rect(DisplayServer.screen_get_usable_rect(screen), wanted, margin)
		DisplayServer.window_set_size(rect.size)
		DisplayServer.window_set_position(rect.position)
