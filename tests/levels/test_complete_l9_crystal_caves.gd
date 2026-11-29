extends "res://tests/support/level_case.gd"
## watchdog: 400
## Crystal Caves can be completed with scripted input only while its five events are active: the slip task is done by
## two real animal slips on thrown banana peels, the parrot raid and the coconut volley overlap, every task ends with
## 3 stars. The animal_slips counter counts animal slips only, and only while the level runs.

const LEVEL := "res://scenes/levels/l9_crystal_caves.tscn"
const LevelDriver := preload("res://tests/support/level_driver.gd")
const BotPlans := preload("res://tests/support/bot_plans.gd")
const BotPlanner := preload("res://tests/support/bot_planner.gd")
const LIMIT_TICKS := 60 * 300
const EVENT_IDS := ["cave_drip", "shard_shower", "crystal_stampede", "parrot_raid", "coconut_lob"]

## TFI_BOT_NO_HOLD=1 skips holding the last task (only for measuring the pure bot time for docs/playtest.md).
var hold := OS.get_environment("TFI_BOT_NO_HOLD") == ""
var driver: RefCounted
var planner: RefCounted


func _plan() -> Dictionary:
	if planner == null:
		var opts := {"hold": hold, "hold_style": BotPlanner.HOLD_IDLE}
		planner = BotPlanner.new(driver, BotPlans.plan("l9_crystal_caves"), opts)
	return planner.goal()


func _slip_progress(session: LevelSession) -> int:
	for entry in session.task_progress():
		if entry["id"] == "slip_two_animals":
			return int(entry["current"])
	return -1


func test_slip_counter_counts_animals_only_while_running() -> void:
	await open_level(LEVEL, {"autostart": false})
	check_false(level.is_failed(), "level loads: %s" % str(level.load_errors()))
	var session := level.level_session()
	var bus := root().get_node("EventBus")
	check_eq(session.get_state(), LevelSession.State.READY, "not started yet")
	bus.entity_slipped.emit("goat", Vector2.ZERO)
	await physics_frames(1)
	check_eq(_slip_progress(session), 0, "no counting before the level runs")
	level.start_level()
	await physics_frames(1)
	bus.entity_slipped.emit("goat", Vector2.ZERO)
	await physics_frames(1)
	check_eq(_slip_progress(session), 1, "an animal slip counts")
	bus.entity_slipped.emit("castaway", Vector2.ZERO)
	await physics_frames(1)
	check_eq(_slip_progress(session), 1, "a castaway slip does not count")
	bus.entity_slipped.emit("chicken", Vector2.ZERO)
	await physics_frames(1)
	check_eq(_slip_progress(session), 2, "a second animal slip completes the task")
	check_true(session.task_progress()[0]["done"], "slip task done")


func test_all_tasks_complete_with_real_slips_and_overlapping_events() -> void:
	await open_level(LEVEL)
	check_false(level.is_failed(), "level loads: %s" % str(level.load_errors()))
	driver = LevelDriver.new(level, _plan)
	driver.attach()
	var session := level.level_session()
	var ticks := 0
	var done_time := -1.0
	var max_active := 0
	while ticks < LIMIT_TICKS:
		var state := session.get_state()
		if state == LevelSession.State.WON or state == LevelSession.State.LOST:
			break
		await physics_frames(1)
		ticks += 1
		max_active = maxi(max_active, level.event_effects().active_event_ids().size())
		if done_time < 0.0 and driver.open_tasks() == 0:
			done_time = session.elapsed()
	print("crystal caves: state %d after %.1f s, completion %.1f s, max active events %d, progress %s"
			% [session.get_state(), ticks / 60.0, done_time, max_active, str(session.task_progress())])
	check_eq(session.get_state(), LevelSession.State.WON, "level won")
	for entry in session.task_progress():
		check(entry["done"], "task %s done" % entry["id"])
	var animal_slips := events("entity_slipped").filter(
			func(e: Array) -> bool: return not EntityDefs.get_animal(String(e[1][0])).is_empty())
	check(animal_slips.size() >= 2, "two real animal slips (%d)" % animal_slips.size())
	check(max_active >= 2, "two events active at once (%d)" % max_active)
	var triggered := events("event_triggered").map(func(e: Array) -> String: return e[1][0])
	var ended := events("event_ended").map(func(e: Array) -> String: return e[1][0])
	if hold:
		for event_id in EVENT_IDS:
			check_has(triggered, event_id, "%s triggered" % event_id)
			check_has(ended, event_id, "%s ended" % event_id)
	check_eq(int(session.result()["stars"]), 3, "3 stars")
