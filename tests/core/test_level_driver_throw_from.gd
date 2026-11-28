extends TestCase
## LevelDriver throw_from (BI-31) on the real Crystal Caves scene through ActionInput: the castaway turns from facing
## away to the throw direction with input above the InputMap deadzone and throws in every one of the 8 directions
## without leaving its stand point; every driver move magnitude stays above the action deadzone; a use target at the
## stand point never makes the driver idle unnoticed.

const LevelDriver := preload("res://tests/support/level_driver.gd")
const ActionInput := preload("res://tests/support/action_input.gd")
const BotPlans := preload("res://tests/support/bot_plans.gd")
const AcceptAllTarget := preload("res://tests/fixtures/bot/accept_all_target.gd")
const LEVEL_ID := "l9_crystal_caves"
const MOVE_ACTIONS := ["move_left", "move_right", "move_up", "move_down"]
const DIRS := 8
const TURN_LIMIT_TICKS := 30
const OPEN_CELLS := 5
## The castaway stands this far from the peel along the throw direction, facing it, when it grabs.
const GRAB_GAP_PX := 50.0
const STALL_LIMIT := 45

var level: LevelBase
var castaway: Castaway
var driver: RefCounted
var input: Node
var goal := {}
var peel: Node2D


func after_each() -> void:
	if input != null:
		input.source = Callable()
	driver = null
	goal = {}


func _open() -> void:
	level = (load(BotPlans.plan(LEVEL_ID)["scene"]) as PackedScene).instantiate() as LevelBase
	add_node(level)
	castaway = level.castaway() as Castaway
	await physics_frames(2)
	driver = LevelDriver.new(level, func() -> Dictionary: return goal)
	input = ActionInput.new()
	input.source = driver.decide
	add_node(input)
	for e in level.entity_registry().items():
		if String(e.get("kind")) == "banana_peel":
			peel = e
			break


## A reachable cell centre whose OPEN_CELLS neighbourhood is all reachable floor, nearest to the spawn.
func _open_spot() -> Vector2:
	var cells: Dictionary = driver.reachable_cells()
	for cell in driver.cells_by_distance(level.cell_of(level.spawn_position())):
		var ok := true
		for dy in range(-OPEN_CELLS, OPEN_CELLS + 1):
			for dx in range(-OPEN_CELLS, OPEN_CELLS + 1):
				if not cells.has(Vector2i(cell) + Vector2i(dx, dy)):
					ok = false
		if ok:
			return level.cell_center(cell)
	return level.spawn_position()


## Puts the peel at spot and the castaway GRAB_GAP_PX further along dir facing back at it, then grabs by one press.
func _carry_facing_away(spot: Vector2, dir: Vector2) -> void:
	goal = {}
	await physics_frames(1)
	castaway.reset_to(spot + dir * GRAB_GAP_PX, (-dir).angle())
	peel.call("relocate_to", spot)
	await physics_frames(2)
	goal = {"action": "grab", "node": peel}
	var ticks := 0
	while castaway.get_carried() != peel and ticks < 20:
		await physics_frames(1)
		ticks += 1
	goal = {}
	await physics_frames(1)


func test_turns_and_throws_in_every_direction() -> void:
	await _open()
	check(peel != null, "level has a banana peel")
	var spot := _open_spot()
	var limit: float = LevelDriver.ARRIVE_PX + LevelDriver.SLIP_TURN_DRIFT_PX
	for i in DIRS:
		var dir := Vector2.from_angle(TAU * i / DIRS)
		await _carry_facing_away(spot, dir)
		check(castaway.get_carried() == peel, "dir %d: castaway carries the peel" % i)
		var stand := castaway.global_position
		var facing := castaway.get_logic().facing_vector()
		check(absf(rad_to_deg(facing.angle_to(dir))) > 150.0, "dir %d: starts facing away" % i)
		goal = {"action": "throw_from", "pos": stand, "dir": dir}
		var thrown := false
		var max_off := 0.0
		for t in TURN_LIMIT_TICKS:
			await physics_frames(1)
			max_off = maxf(max_off, castaway.global_position.distance_to(stand))
			if castaway.get_carried() == null:
				thrown = true
				break
		goal = {}
		check(thrown, "dir %d: thrown within %d ticks" % [i, TURN_LIMIT_TICKS])
		check(max_off <= limit, "dir %d: stayed within %.0f px of the stand point (%.1f)" % [i, limit, max_off])
		if thrown:
			var aim := castaway.get_logic().facing_vector()
			check(absf(rad_to_deg(aim.angle_to(dir))) <= LevelDriver.SLIP_FACE_TOLERANCE_DEG + 1.0,
					"dir %d: faces the throw direction" % i)
		driver.reset_throw_from()
		await physics_frames(70)


func test_driver_moves_exceed_the_action_deadzone() -> void:
	var sum := 0.0
	for action in MOVE_ACTIONS:
		sum += InputMap.action_get_deadzone(action)
	var deadzone := sum / MOVE_ACTIONS.size()
	check(LevelDriver.SLIP_TURN_MOVE >= deadzone + 0.3, "turn move %.2f clearly above deadzone %.2f"
			% [LevelDriver.SLIP_TURN_MOVE, deadzone])
	var old_turn := 0.2
	for i in DIRS:
		var v := Vector2.from_angle(TAU * i / DIRS) * old_turn
		Input.action_press("move_right" if v.x > 0.0 else "move_left", absf(v.x))
		Input.action_press("move_down" if v.y > 0.0 else "move_up", absf(v.y))
		var got := Input.get_vector("move_left", "move_right", "move_up", "move_down")
		check(got.length() < 0.01, "dir %d: a 0.2 move reads as (almost) no input: %s" % [i, str(got)])
		for action in MOVE_ACTIONS:
			Input.action_release(action)


func test_use_target_at_the_stand_point_never_idles_unnoticed() -> void:
	await _open()
	var spot := _open_spot()
	var dir := Vector2.RIGHT
	await _carry_facing_away(spot, -dir)
	check(castaway.get_carried() == peel, "castaway carries the peel, facing the throw direction")
	var stand := castaway.global_position
	var target := AcceptAllTarget.new()
	target.global_position = stand + dir * 20.0
	level.add_child(target)
	await physics_frames(1)
	check_eq(castaway.get_interact_verb(), CastawayLogic.VERB_USE, "use target offered at the stand point")
	goal = {"action": "throw_from", "pos": stand, "dir": dir}
	var resolved := false
	for t in STALL_LIMIT * 3:
		await physics_frames(1)
		if castaway.get_carried() == null or driver.throw_from_stalled(STALL_LIMIT):
			resolved = true
			break
	goal = {}
	check(resolved, "the castaway stepped out and threw, or the driver reported a stall")
	check_eq(target.used, 0, "the driver never used the target instead of throwing")
