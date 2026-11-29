extends TestCase
## DisplayMode: value to window mode, when the real window may be changed, the centred window rect and the toggle.


func test_window_mode_for() -> void:
	check_eq(DisplayMode.window_mode_for("fullscreen"), DisplayServer.WINDOW_MODE_FULLSCREEN, "fullscreen")
	check_eq(DisplayMode.window_mode_for("window"), DisplayServer.WINDOW_MODE_WINDOWED, "window")
	check_eq(DisplayMode.window_mode_for("tv"), DisplayServer.WINDOW_MODE_FULLSCREEN, "unknown is fullscreen")


func test_should_apply() -> void:
	check_false(DisplayMode.should_apply("headless", {}), "headless never")
	check_false(DisplayMode.should_apply("Windows", {"display": "keep"}), "--display=keep never")
	check_true(DisplayMode.should_apply("Windows", {}), "a real display")
	check_true(DisplayMode.should_apply("Windows", {"display": "other"}), "other values apply")


func test_windowed_rect_centres_and_clamps() -> void:
	var full := DisplayMode.windowed_rect(Rect2i(0, 0, 1920, 1080), Vector2i(1280, 720), 0.9)
	check_eq(full, Rect2i(320, 180, 1280, 720), "1280x720 centred on 1920x1080")
	var small := DisplayMode.windowed_rect(Rect2i(0, 0, 1024, 600), Vector2i(1280, 720), 0.9)
	check(small.size.x <= 1024 * 0.9 + 1 and small.size.y <= 600 * 0.9 + 1, "clamped by the margin: %s" % small)
	check_eq(small.size, Vector2i(922, 518), "aspect kept")
	check_eq(small.position, Vector2i(51, 41), "centred on the small screen")
	var offset := DisplayMode.windowed_rect(Rect2i(1920, 40, 1920, 1040), Vector2i(1280, 720), 0.9)
	check_eq(offset.position, Vector2i(2240, 200), "centred on a second screen with a task bar")


func test_toggled() -> void:
	check_eq(DisplayMode.toggled("fullscreen"), "window", "to window")
	check_eq(DisplayMode.toggled("window"), "fullscreen", "to fullscreen")
	check_eq(DisplayMode.toggled(""), "window", "an unknown value counts as fullscreen")
