extends "res://tests/support/bot_case.gd"
## watchdog: 2100
## Bot playthrough of Crystal Caves: three seeded runs and the earliest and latest worst-case schedules end with
## every task done and 3 stars; the failure injection throws every task entity into the water once and still wins;
## two runs with the level seed give the same entry (time and progress).

const LEVEL_ID := "l9_crystal_caves"


func test_seeded_level_seed() -> void:
	await play_seeded(LEVEL_ID, 0)


func test_seeded_extra_a() -> void:
	await play_seeded(LEVEL_ID, 1)


func test_seeded_extra_b() -> void:
	await play_seeded(LEVEL_ID, 2)


func test_worst_earliest() -> void:
	await play_worst(LEVEL_ID, EventScheduler.MODE_EARLIEST)


func test_worst_latest() -> void:
	await play_worst(LEVEL_ID, EventScheduler.MODE_LATEST)


func test_failure_injection() -> void:
	await play_injection(LEVEL_ID)


func test_determinism() -> void:
	var run_seed: int = BotPlans.level_seed(LEVEL_ID)
	var first: Dictionary = await play(LEVEL_ID, "determinism", EventScheduler.MODE_SEEDED, run_seed)
	var second: Dictionary = await play(LEVEL_ID, "determinism", EventScheduler.MODE_SEEDED, run_seed)
	expect_pass(first)
	first.erase("wall_seconds")
	second.erase("wall_seconds")
	check_eq(second, first, "two runs with the same seed give the same entry")
