extends TestCase
## BotSlip recovery (BI-31) on the real Crystal Caves scene: a stand point blocked by a solid body fails the line
## check; a throw blocked at the locked stand point is rejected for that (victim, direction) and re-planned until a
## throw happens; when every victim is rejected both reject maps are cleared and a victim is picked again.

const LevelDriver := preload("res://tests/support/level_driver.gd")
const ActionInput := preload("res://tests/support/action_input.gd")
const BotPlans := preload("res://tests/support/bot_plans.gd")
const BotSlip := preload("res://tests/support/bot_slip.gd")
const AcceptAllTarget := preload("res://tests/fixtures/bot/accept_all_target.gd")
const LEVEL_ID := "l9_crystal_caves"
const THROW_LIMIT_TICKS := 60 * 10
const GRAB_LIMIT_TICKS := 60 * 15

var level: LevelBase
var castaway: Castaway
var driver: RefCounted
var slip: RefCounted
var step: Dictionary
var input: Node
var _held: Node2D = null
var thrown: Node2D = null


func after_each() -> void:
	if input != null:
		input.source = Callable()
	driver = null
	slip = null


func _open() -> void:
	level = (load(BotPlans.plan(LEVEL_ID)["scene"]) as PackedScene).instantiate() as LevelBase
	level.session_options = {"seed_override": BotPlans.level_seed(LEVEL_ID), "schedule_mode": EventScheduler.MODE_LATEST}
	add_node(level)
	castaway = level.castaway() as Castaway
	await physics_frames(2)
	var plan: Dictionary = BotPlans.plan(LEVEL_ID)
	for s in plan["steps"]:
		if String(s.get("mode", "")) == "slip":
			step = s
			break
	driver = LevelDriver.new(level, _goal)
	slip = BotSlip.new(driver, plan)
	input = ActionInput.new()
	input.source = driver.decide
	add_node(input)


## Planner stand-in: the slip goal, with the throw reported to BotSlip like BotPlanner does.
func _goal() -> Dictionary:
	var held: Node2D = castaway.get_carried()
	if _held != null and held == null and bool(_held.call("is_flying")):
		thrown = _held
		slip.on_thrown(_held)
	_held = held
	if thrown != null:
		return {}
	return slip.goal(step)


func _blocker(at: Vector2, radius: float) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = PhysicsLayers.WORLD_SOLID
	body.collision_mask = 0
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = radius
	shape.shape = circle
	body.add_child(shape)
	body.global_position = at
	level.add_child(body)
	return body


func test_line_check_rejects_a_blocked_stand_point() -> void:
	await _open()
	input.source = Callable()
	var victim: Node2D = slip._pick_victim(step)
	check(victim != null, "a victim is available")
	var reach: float = castaway.get_logic().throw_reach()
	var a := victim.global_position
	var dir: Vector2 = slip._pick_dir(a, reach)
	check(dir != Vector2.ZERO, "a clear direction exists")
	check_true(slip._line_ok(a, dir, reach), "the line is clear before the blocker")
	var stand: Vector2 = a + dir * BotSlip.SLIP_LEAD - dir * reach
	_blocker(stand + dir.orthogonal() * 20.0, 16.0)
	await physics_frames(2)
	check_false(slip._line_ok(a, dir, reach), "a solid body at the stand point fails the line check")


func test_blocked_throw_is_rejected_and_replanned() -> void:
	await _open()
	var ticks := 0
	while not (slip._lock as Dictionary).has("pos") and ticks < GRAB_LIMIT_TICKS:
		await physics_frames(1)
		ticks += 1
	check((slip._lock as Dictionary).has("pos"), "the slip step locked a stand point")
	if not (slip._lock as Dictionary).has("pos"):
		return
	var target := AcceptAllTarget.new()
	target.follow = castaway
	level.add_child(target)
	ticks = 0
	while (slip._rejected_dirs as Dictionary).is_empty() and thrown == null and ticks < THROW_LIMIT_TICKS:
		await physics_frames(1)
		ticks += 1
	check(thrown == null, "no throw while every throw is blocked")
	check_false((slip._rejected_dirs as Dictionary).is_empty(), "a blocked (victim, direction) was rejected after %d ticks"
			% ticks)
	check_eq(target.used, 0, "the bot never used the blocking target")
	target.queue_free()
	ticks = 0
	while thrown == null and ticks < THROW_LIMIT_TICKS:
		await physics_frames(1)
		ticks += 1
	check(thrown != null, "after the block a re-planned throw happened within 10 s (%d ticks)" % ticks)


func test_all_rejected_clears_both_maps_and_picks_again() -> void:
	await _open()
	input.source = Callable()
	var peel: Node2D = null
	for e in level.entity_registry().items():
		if String(e.get("kind")) == "banana_peel":
			peel = e
			break
	for e in level.entity_registry().animals():
		var dirs := {}
		for i in BotSlip.DIRS:
			dirs[i] = true
		slip._rejected_dirs[e.get_instance_id()] = dirs
		slip._rejected[e.get_instance_id()] = true
	var first: Dictionary = slip._throw_goal(step, peel)
	check_eq(String(first.get("action", "")), "idle", "nothing left to pick idles once")
	check_true((slip._rejected as Dictionary).is_empty(), "victim rejects cleared")
	check_true((slip._rejected_dirs as Dictionary).is_empty(), "direction rejects cleared")
	slip._throw_goal(step, peel)
	check(slip._victim != null, "the next tick picks a victim again")
