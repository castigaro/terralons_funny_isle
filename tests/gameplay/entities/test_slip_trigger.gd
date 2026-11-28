extends TestCase
## SlipTrigger, AnimalBrain slide and CastawayLogic slide (pure, BI-31): contact, speed threshold, the blocked set,
## the deterministic order, the linear slide of at most 1 s and the ignore rules.

const H := preload("res://tests/support/entity_helpers.gd")
const TRIGGER := 18.0
const MIN_SPEED := 60.0


class Body:
	extends RefCounted
	var global_position := Vector2.ZERO
	var velocity := Vector2.ZERO
	var radius := 20.0

	func _init(pos: Vector2, vel: Vector2) -> void:
		global_position = pos
		velocity = vel

	func body_radius() -> float:
		return radius


func _free_once(t: SlipTrigger, bodies: Array) -> void:
	t.check(Vector2.ZERO, true, bodies, TRIGGER, MIN_SPEED)


func test_moving_body_in_contact_triggers() -> void:
	var t := SlipTrigger.new()
	var runner := Body.new(Vector2(200, 0), Vector2(-150, 0))
	_free_once(t, [runner])
	check_eq(t.check(Vector2.ZERO, true, [runner], TRIGGER, MIN_SPEED), null, "far away: nothing")
	runner.global_position = Vector2(30, 0)
	check_eq(t.check(Vector2.ZERO, true, [runner], TRIGGER, MIN_SPEED), runner, "in contact and fast: slips")


func test_slow_body_does_not_trigger() -> void:
	var t := SlipTrigger.new()
	var walker := Body.new(Vector2(200, 0), Vector2(-50, 0))
	_free_once(t, [walker])
	walker.global_position = Vector2(10, 0)
	check_eq(t.check(Vector2.ZERO, true, [walker], TRIGGER, MIN_SPEED), null, "slower than min_trigger_speed")
	walker.velocity = Vector2.ZERO
	check_eq(t.check(Vector2.ZERO, true, [walker], TRIGGER, MIN_SPEED), null, "standing still")


func test_body_on_the_item_when_it_became_free_is_blocked_until_it_leaves() -> void:
	var t := SlipTrigger.new()
	var under := Body.new(Vector2(5, 0), Vector2(200, 0))
	check_eq(t.check(Vector2.ZERO, false, [under], TRIGGER, MIN_SPEED), null, "held item never triggers")
	check_eq(t.check(Vector2.ZERO, true, [under], TRIGGER, MIN_SPEED), null, "became free under the body: blocked")
	check_eq(t.check(Vector2.ZERO, true, [under], TRIGGER, MIN_SPEED), null, "still in contact: still blocked")
	under.global_position = Vector2(100, 0)
	check_eq(t.check(Vector2.ZERO, true, [under], TRIGGER, MIN_SPEED), null, "left the contact area")
	under.global_position = Vector2(10, 0)
	under.velocity = Vector2(-200, 0)
	check_eq(t.check(Vector2.ZERO, true, [under], TRIGGER, MIN_SPEED), under, "re-entered: slips")


func test_first_body_in_order_wins() -> void:
	var t := SlipTrigger.new()
	var castaway := Body.new(Vector2(300, 0), Vector2(-300, 0))
	var animal := Body.new(Vector2(-300, 0), Vector2(300, 0))
	_free_once(t, [castaway, animal])
	castaway.global_position = Vector2(12, 0)
	animal.global_position = Vector2(-12, 0)
	check_eq(t.check(Vector2.ZERO, true, [castaway, animal], TRIGGER, MIN_SPEED), castaway, "castaway first")
	t.reset()
	_free_once(t, [])
	check_eq(t.check(Vector2.ZERO, true, [animal, castaway], TRIGGER, MIN_SPEED), animal, "list order decides")


func test_brain_slide_is_linear_and_at_most_one_second() -> void:
	var b := H.brain("goat")
	check_true(b.slip(Vector2.RIGHT, 360.0, 0.8), "slip accepted")
	check_eq(b.get_state_name(), "slipping", "state slipping")
	var speeds: Array = []
	var ticks := 0
	while b.is_slipping() and ticks < 200:
		var intent := b.tick(H.DT, H.perception(Vector2.ZERO, Vector2(-50, 0), Vector2(100, 0)))
		check_eq(intent["mode"], AnimalBrain.MODE_BURST, "slide moves as a burst")
		speeds.append((intent["velocity"] as Vector2).length())
		ticks += 1
	var expected := H.ticks_for(0.8)
	check(absi(ticks - expected) <= 1, "slide lasts ceil(0.8 * 60) +- 1 ticks: %d" % ticks)
	check(ticks <= 60, "never longer than 1 s")
	check(absf(float(speeds[0]) - 360.0) < 0.01, "starts at slide_speed")
	for i in range(1, speeds.size()):
		check(float(speeds[i]) < float(speeds[i - 1]), "speed falls every tick")
	var step := float(speeds[0]) - float(speeds[1])
	check(absf((float(speeds[10]) - float(speeds[11])) - step) < 0.01, "speed falls linearly")
	var long := H.brain("goat")
	long.slip(Vector2.RIGHT, 360.0, 5.0)
	check_eq(long.slip_total, AnimalBrain.SLIP_MAX_SECONDS, "clamped to 1 s")


func test_brain_ignores_slip_while_busy_and_wall_ends_it() -> void:
	var b := H.brain("goat")
	b.bonk(Vector2.RIGHT, "coconut")
	check_false(b.slip(Vector2.RIGHT, 360.0, 0.8), "bonked: ignored")
	var c := H.brain("goat")
	c.grab()
	check_false(c.slip(Vector2.RIGHT, 360.0, 0.8), "carried: ignored")
	var d := H.brain("goat")
	check_true(d.slip(Vector2.RIGHT, 360.0, 0.8), "first slip")
	check_false(d.slip(Vector2.LEFT, 360.0, 0.8), "already sliding: ignored")
	d.stop_burst()
	check_false(d.is_slipping(), "a wall hit ends the slide")
	check_true(d.slip(Vector2.LEFT, 360.0, 0.8), "can slip again")
	d.reset(Vector2.ZERO)
	check_false(d.is_slipping(), "reset clears the slide")


func test_brain_slide_is_deterministic() -> void:
	var ends: Array = []
	for run in 2:
		var b := H.brain("chicken", 5)
		b.slip(Vector2(1, 1), 360.0, 0.8)
		ends.append(H.run(b, 80, Vector2(100, 100), func(p: Vector2) -> Dictionary: return H.perception(p))["pos"])
	check_eq(ends[0], ends[1], "same end position for the same seed and velocity")


func test_castaway_logic_slide_ignores_input_and_ends() -> void:
	var l := CastawayLogic.new(CastawayConfig.from_balance())
	check_true(l.apply_slip(Vector2.RIGHT, 360.0, 0.8), "slip accepted")
	check_eq(l.get_pose(), CastawayLogic.POSE_SLIP, "slip pose")
	var input := CastawayInput.make(Vector2.UP, true, true)
	var ticks := 0
	while l.is_sliding() and ticks < 200:
		var step := l.step(input, H.DT, Vector2.ZERO, null)
		check_eq(step.mode, CastawayStep.MODE_BURST, "slide is a burst")
		check_false(step.dash_started, "no dash while sliding")
		check_eq(step.intent, CastawayLogic.VERB_NONE, "no interact while sliding")
		check(absf(step.velocity.y) < 0.001, "move input ignored")
		ticks += 1
	check(absi(ticks - H.ticks_for(0.8)) <= 1, "slide length %d ticks" % ticks)
	check_eq(l.velocity, Vector2.ZERO, "stops at the end")


func test_castaway_logic_slip_ignore_rules() -> void:
	var cfg := CastawayConfig.from_balance()
	var dashing := CastawayLogic.new(cfg)
	dashing.step(CastawayInput.make(Vector2.RIGHT, true, false), H.DT, Vector2.ZERO, null)
	check_false(dashing.apply_slip(Vector2.RIGHT, 360.0, 0.8), "a dash jumps over the peel")
	var dizzy := CastawayLogic.new(cfg)
	dizzy.bonk(Vector2.LEFT)
	check_false(dizzy.apply_slip(Vector2.RIGHT, 360.0, 0.8), "dizzy: ignored")
	var sliding := CastawayLogic.new(cfg)
	sliding.apply_slip(Vector2.RIGHT, 360.0, 0.8)
	check_false(sliding.apply_slip(Vector2.LEFT, 360.0, 0.8), "already sliding: ignored")
	sliding.stop_motion()
	check_false(sliding.is_sliding(), "an obstacle ends the slide")
	var long := CastawayLogic.new(cfg)
	long.apply_slip(Vector2.RIGHT, 360.0, 3.0)
	check_eq(long.slide_total, CastawayLogic.SLIP_MAX_SECONDS, "clamped to 1 s")
	long.reset_to(0.0)
	check_false(long.is_sliding(), "reset clears the slide")
