extends SceneTree
## Visual playtest: menus, then the bot plays every level through the real flow; screenshots, audio peaks, a summary.
## Started by tools/playtest.py; arguments after "--": --out=<dir> [--levels=l1,l3] [--every=<seconds>] [--locale=en|de]
## Shots carry the locale suffix; every level adds a pause menu shot, the first played level a lost result at the end.
## Result shots wait until the result screen accepts input and its star animation has finished.
## A level built ahead of an earlier unbuilt one is opened by recorded wins (logged "UNLOCK AHEAD <id>"); a level
## that cannot start or is not won fails the run with "FINISH FAILED <reasons>" and exit code 1.

const RESULT_WAIT_FRAMES := 1200

var bot_plans: Script
var bot_planner: Script
var level_driver: Script
var action_input: Script
var unlock_ahead: Script

var out := ""
var only: Array = []
var every_ms := 9000
var locale := "en"
var main: Node
var bus: Node
var shot_n := 0
var log_lines: PackedStringArray = []
var peaks := {"Music": -80.0, "Effects": -80.0}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
		elif arg.begins_with("--levels="):
			only = Array(arg.substr(9).split(","))
		elif arg.begins_with("--every="):
			every_ms = int(float(arg.substr(8)) * 1000.0)
		elif arg.begins_with("--locale="):
			locale = arg.substr(9)
	if out == "":
		push_error("playtest: --out=<dir> is required")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	create_timer(1500.0, true, false, true).timeout.connect(func(): _finish("WATCHDOG", 1))
	await process_frame
	# Runtime loads: the autoloads these scripts use are not registered when a -s script compiles.
	bot_plans = load("res://tests/support/bot_plans.gd")
	bot_planner = load("res://tests/support/bot_planner.gd")
	level_driver = load("res://tests/support/level_driver.gd")
	action_input = load("res://tests/support/action_input.gd")
	unlock_ahead = load("res://tests/support/unlock_ahead.gd")
	bus = root.get_node("EventBus")
	for s in ["event_triggered", "event_ended"]:
		bus.connect(s, func(a = null): _l("  BUS %s %s" % [s, str(a)]))
	for s in ["task_completed", "level_won", "level_lost", "entity_lost", "castaway_dizzy_started", "event_warning"]:
		bus.connect(s, func(a = null, b = null, c = null): _l("  BUS %s %s %s %s" % [s, str(a), str(b), str(c)]))
	bus.connect("announcer_line", func(a, b, _c): _l("  ANNOUNCER %s %s" % [a, b]))
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await _frames(30)
	await _run()


func _l(s: String) -> void:
	log_lines.append(s)
	print(s)


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		for b in peaks:
			var idx := AudioServer.get_bus_index(b)
			if idx >= 0:
				peaks[b] = max(peaks[b], AudioServer.get_bus_peak_volume_left_db(idx, 0))


func _shot(name: String) -> void:
	await _frames(3)
	await RenderingServer.frame_post_draw
	shot_n += 1
	var file := "%02d_%s_%s.png" % [shot_n, name, locale]
	root.get_texture().get_image().save_png(out.path_join(file))
	_l("SHOT %s" % file)


func _audio(where: String) -> void:
	var audio := root.get_node("Audio")
	_l("AUDIO %s music=%s peak_music=%.1f peak_effects=%.1f" % [where, str(audio.call("current_music")), peaks["Music"], peaks["Effects"]])
	peaks = {"Music": -80.0, "Effects": -80.0}


func _run() -> void:
	var i18n := root.get_node("I18n")
	for i in 2:
		if i18n.call("get_locale") != locale:
			main.call("toggle_language")
			await _frames(10)
	_l("LOCALE %s" % i18n.call("get_locale"))
	await _shot("title")
	_audio("title")
	main.call("show_screen", 2, 1)  # level select, coming from the title
	await _frames(10)
	await _shot("level_select")
	main.call("show_screen", 3, 1)  # settings
	await _frames(10)
	await _shot("settings")
	var progress := root.get_node("Progress")
	var campaign = progress.call("campaign")
	var levels: Array = campaign.call("ids")
	var played: Array = []
	var failures: Array = []
	for id in levels:
		if not campaign.call("entry", id)["available"]:
			continue
		if unlock_ahead.call("selected", id, only):
			for ahead in unlock_ahead.call("wins_needed", levels, id, Callable(progress, "is_unlocked")):
				progress.call("record_win", ahead, 3, 60.0)
				_l("UNLOCK AHEAD %s" % ahead)
			var reason: String = await _play(id)
			if reason != "":
				failures.append(reason)
			played.append(id)
	if not played.is_empty():
		await _lose(played[0])
	if main.call("level") != null:
		main.call("abandon_to_level_select")  # frees the level so no popups sit behind the credits
		await _frames(10)
	main.call("show_screen", 4, 2)  # credits
	await _frames(20)
	await _shot("credits")
	_audio("credits")
	if failures.is_empty():
		_finish("DONE", 0)
	else:
		_finish("FAILED " + ", ".join(failures), 1)


func _timer_seconds(id: String) -> float:
	var f := FileAccess.open("res://data/levels/" + id + ".json", FileAccess.READ)
	if f == null:
		return 0.0
	var data = JSON.parse_string(f.get_as_text())
	return float(data.get("timer_seconds", 0.0)) if data is Dictionary else 0.0


## Plays one level with the bot; returns "" for a win, otherwise the failure reason.
func _play(id: String) -> String:
	if not main.call("start_level_flow", id, true):
		_l("CANNOT START %s" % id)
		return "cannot start %s" % id
	await _frames(15)
	await _shot("%s_intro" % id)
	var card: Node = main.call("current_screen_node")
	if card != null:
		card.emit_signal("dismissed")
	await _frames(5)
	var driver = level_driver.new(main.call("level"), Callable())
	var planner = bot_planner.new(driver, bot_plans.call("plan", id), {"hold": false, "hold_style": "staged", "inject": false})
	driver.planner = planner.goal
	var input = action_input.new()
	input.source = driver.decide
	root.add_child(input)
	await _shot("%s_start" % id)
	_audio("%s start" % id)
	await _pause_shot(id)
	var t0 := Time.get_ticks_msec()
	var next_shot := every_ms / 2
	while main.call("current_screen") == 6 and Time.get_ticks_msec() - t0 < 320000:  # 6 = PLAYING
		await _frames(1)
		var elapsed := Time.get_ticks_msec() - t0
		if elapsed > next_shot:
			next_shot += every_ms
			await _shot("%s_t%03d" % [id, elapsed / 1000])
	var bot_s := (Time.get_ticks_msec() - t0) / 1000.0
	var timed_out: bool = main.call("current_screen") == 6
	input.source = Callable()
	input.call("release_all")
	input.queue_free()
	_audio("%s play" % id)
	await _wait_result()
	await _shot("%s_result" % id)
	var result: Dictionary = main.call("last_result")
	var timer := _timer_seconds(id)
	_l("PLAYTEST level=%s won=%s stars=%s bot_s=%.1f timer_s=%.0f time_left_s=%.1f used=%d%% campaign_complete=%s" % [
		id, str(result.get("won")), str(result.get("stars")), bot_s, timer, float(result.get("time_left", 0.0)),
		int(round(100.0 * bot_s / timer)) if timer > 0.0 else 0, str(bool(result.get("campaign_complete", false)))])
	if timed_out:
		return "timeout %s" % id
	return "" if bool(result.get("won", false)) else "not won %s" % id


## Waits until the result screen accepts input and its star animation has finished (real time, so a fast frame
## rate cannot shoot too early), at most RESULT_WAIT_FRAMES frames, then a few frames for the last draw.
func _wait_result() -> void:
	for i in RESULT_WAIT_FRAMES:
		var node: Node = main.call("current_screen_node")
		if node == null or not node.has_method("stars_animating"):
			break
		if not node.call("stars_animating") and node.call("accepts_input"):
			break
		await _frames(1)
	await _frames(5)


## Opens the pause menu through the real pause key, takes a shot and resumes.
func _pause_shot(id: String) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_ESCAPE
		key.keycode = KEY_ESCAPE
		key.pressed = pressed
		Input.parse_input_event(key)
		await _frames(2)
	await _frames(10)
	await _shot("%s_pause" % id)
	main.call("resume_game")
	await _frames(2)


## Replays a level without the bot and runs its whole timer down in one tick (as tests/support/flow_case.gd does).
func _lose(id: String) -> void:
	if not main.call("start_level_flow", id, false):
		_l("CANNOT START %s" % id)
		return
	await _frames(15)
	var lvl: Node = main.call("level")
	var def: Variant = lvl.call("level_def")
	lvl.call("level_session").call("tick", float(def.get("timer_seconds")) + 1.0, lvl.call("build_snapshot"))
	await _wait_result()
	await _shot("%s_result_loss" % id)
	var result: Dictionary = main.call("last_result")
	_l("PLAYTEST loss level=%s won=%s stars=%s" % [id, str(result.get("won")), str(result.get("stars"))])


func _finish(why: String, code: int) -> void:
	_l("FINISH %s" % why)
	var f := FileAccess.open(out.path_join("log.txt"), FileAccess.WRITE)
	f.store_string("\n".join(log_lines))
	f.close()
	quit(code)
