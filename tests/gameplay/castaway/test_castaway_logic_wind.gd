extends TestCase
## Pure castaway wind drift (BI-32): sources sum, drift is added to the step velocity in walk, dash and knockback
## without entering the logic velocity, input stays live and reset_to clears it.

const H := preload("res://tests/support/castaway_helpers.gd")
const WEST := Vector2(-120, 0)


func test_sources_sum_and_clear() -> void:
	var l := H.logic()
	check_eq(l.drift(), Vector2.ZERO, "no drift at start")
	l.set_wind("a", WEST)
	l.set_wind("b", Vector2(0, 50))
	check_eq(l.drift(), Vector2(-120, 50), "two sources sum")
	l.set_wind("a", Vector2(-60, 0))
	check_eq(l.drift(), Vector2(-60, 50), "a source is replaced, not added")
	l.clear_wind("b")
	check_eq(l.drift(), Vector2(-60, 0), "clear one source")
	l.set_wind("a", Vector2.ZERO)
	check_eq(l.drift(), Vector2.ZERO, "a zero vector removes the source")
	l.set_wind("a", WEST)
	l.set_wind("b", WEST)
	l.clear_all_wind()
	check_eq(l.drift(), Vector2.ZERO, "clear all")


func test_drift_adds_to_walk_without_entering_velocity() -> void:
	var l := H.logic()
	l.set_wind("gust", WEST)
	var step := H.run(l, 30)
	check_eq(step.velocity, WEST, "standing still drifts with the wind")
	check_eq(l.velocity, Vector2.ZERO, "logic velocity stays clean")
	check_eq(step.mode, CastawayStep.MODE_WALK, "walk mode")
	check_eq(l.get_pose(), CastawayLogic.POSE_IDLE, "pose stays idle")
	step = H.run(l, 60, Vector2.RIGHT)
	check(absf(step.velocity.x - (l.cfg.move_speed + WEST.x)) < 0.01, "walking against the wind: %s" % str(step.velocity))
	check(absf(l.velocity.x - l.cfg.move_speed) < 0.01, "logic velocity is the plain walk")


func test_drift_adds_to_dash_and_knockback() -> void:
	var l := H.logic()
	l.set_wind("gust", WEST)
	var step := H.tick(l, Vector2.RIGHT, true)
	check_eq(step.mode, CastawayStep.MODE_BURST, "dash bursts")
	check(absf(step.velocity.x - (l.cfg.dash_speed() + WEST.x)) < 0.01, "dash minus drift: %s" % str(step.velocity))
	check(step.velocity.x > 0.0, "the dash still beats the wind")
	var k := H.logic()
	k.set_wind("gust", WEST)
	k.bonk(Vector2.DOWN)
	step = H.tick(k)
	check_eq(step.mode, CastawayStep.MODE_BURST, "knockback bursts")
	check(absf(step.velocity.x - WEST.x) < 0.01, "knockback carries the drift")


func test_input_stays_live_while_drifting() -> void:
	var l := H.logic()
	l.set_wind("gust", WEST)
	H.run(l, 10)
	check(l.locomotion != CastawayLogic.Locomotion.KNOCKBACK, "drift is no knockback")
	check(H.tick(l, Vector2.UP, true).dash_started, "dash accepted in the wind")


func test_reset_clears_drift() -> void:
	var l := H.logic()
	l.set_wind("gust", WEST)
	l.reset_to(0.0)
	check_eq(l.drift(), Vector2.ZERO, "reset_to clears drift")
	check_eq(H.tick(l).velocity, Vector2.ZERO, "no velocity after reset")
