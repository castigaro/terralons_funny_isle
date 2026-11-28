extends TestCase
## Pure castaway pinch: walk slowdown for the given seconds (clamped), no stacking, ignored while dashing, dizzy or
## immune, dash and grab/throw stay available while slowed, reset clears it.

const H := preload("res://tests/support/castaway_helpers.gd")


func _speed_after(l: CastawayLogic, ticks: int) -> float:
	return H.run(l, ticks, Vector2.RIGHT).velocity.length()


func test_slow_ends_after_exactly_its_seconds() -> void:
	var l := H.logic(0.0)
	check_true(l.apply_pinch(0.5, 1.2), "pinch accepted")
	check_true(l.is_slowed(), "slowed")
	var ticks := 0
	while l.is_slowed() and ticks < 1000:
		H.tick(l, Vector2.RIGHT)
		ticks += 1
	check(absi(ticks - H.ticks_for(1.2)) <= 1, "1.2 s at 60 Hz ends after %d ticks (expected %d)" % [ticks,
			H.ticks_for(1.2)])
	check_eq(l.speed_factor(), 1.0, "full speed afterwards")


func test_seconds_are_clamped_to_the_maximum() -> void:
	var l := H.logic(0.0)
	check_eq(l.cfg.pinch_max_seconds, 1.5, "balance maximum")
	l.apply_pinch(0.5, 9.0)
	check_eq(l.slow_left, 1.5, "clamped to 1.5 s")
	check_false(l.apply_pinch(0.5, 0.0), "zero seconds ignored on a fresh logic")


func test_walk_speed_follows_the_factor() -> void:
	var l := H.logic(0.0)
	var full := _speed_after(l, 60)
	check(absf(full - l.cfg.move_speed) < 1.0, "full walk speed reached")
	l.apply_pinch(0.5, 1.2)
	var slowed := _speed_after(l, 30)
	check(absf(slowed / full - 0.5) < 0.02, "walk at half speed while slowed (%.2f)" % [slowed / full])
	check_eq(l.speed_factor(), 0.5, "speed factor while slowed")
	_speed_after(l, 60)
	var after := _speed_after(l, 30)
	check(absf(after - full) < 1.0, "full speed again after the slowdown")


func test_no_stacking_and_ignored_states() -> void:
	var l := H.logic(0.0)
	check_true(l.apply_pinch(0.5, 1.2), "first pinch")
	var left := l.slow_left
	check_false(l.apply_pinch(0.3, 1.5), "second pinch while slowed rejected")
	check_eq(l.slow_left, left, "timer unchanged")
	check_eq(l.slow_factor, 0.5, "factor unchanged")
	var dashing := H.logic(0.0)
	H.tick(dashing, Vector2.RIGHT, true)
	check_true(dashing.is_dashing(), "dashing")
	check_false(dashing.apply_pinch(0.5, 1.0), "ignored while dashing")
	var dizzy := H.logic(0.0)
	dizzy.bonk(Vector2.LEFT)
	check_false(dizzy.apply_pinch(0.5, 1.0), "ignored while dizzy")
	dizzy.dizzy_left = 0.0
	dizzy.immunity_left = 0.5
	check_false(dizzy.apply_pinch(0.5, 1.0), "ignored while immune")


func test_dash_and_grab_throw_while_slowed() -> void:
	var l := H.logic(0.0)
	l.apply_pinch(0.5, 1.2)
	var step := H.tick(l, Vector2.RIGHT, true)
	check_true(step.dash_started, "dash starts while slowed")
	check(absf(step.velocity.length() - l.cfg.dash_speed()) < 1.0, "dash speed not slowed")
	H.run(l, H.ticks_for(l.cfg.dash_duration) + 1, Vector2.ZERO)
	var w = H.world()
	var thing = H.StubThing.item("crab", Vector2(60, 0))
	w.items = [thing]
	var grab := H.tick(l, Vector2.ZERO, false, true, w)
	check_eq(grab.intent, CastawayLogic.VERB_GRAB, "grab while slowed")
	H.run(l, 2, Vector2.ZERO, w)
	var throw := H.tick(l, Vector2.ZERO, false, true, w)
	check_eq(throw.intent, CastawayLogic.VERB_THROW, "throw while slowed")


func test_reset_clears_the_slowdown() -> void:
	var l := H.logic(0.0)
	l.apply_pinch(0.5, 1.2)
	l.reset_to(0.0)
	check_false(l.is_slowed(), "reset clears")
	check_eq(l.speed_factor(), 1.0, "factor back to 1")
