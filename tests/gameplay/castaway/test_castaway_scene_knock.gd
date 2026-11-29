extends "res://tests/support/castaway_scene_case.gd"
## Castaway knock (BI-29, barrel barrage): drops the carried thing at the feet, starts the recoil hop, makes the
## castaway neither dizzy nor slow, keeps the input working and returns null with empty hands.


func test_knock_drops_the_load_and_hops() -> void:
	await place_castaway(Arena.SPAWN, 0.0)
	var coconut: Node2D = arena.grabbables[0]
	await grab(coconut)
	check(castaway.get_carried() == coconut, "carrying")
	recorder.clear()
	var dropped := castaway.knock(Balance.get_float("events", "barrage_hop_seconds"))
	check(dropped == coconut, "returns the dropped thing")
	check(castaway.get_carried() == null, "hands empty")
	check(coconut.release_calls >= 1, "on_released called")
	check(coconut.global_position.distance_to(castaway.global_position) < 1.0, "dropped at the feet")
	check_true(castaway.visual.is_hopping(), "recoil hop")
	check_false(castaway.is_dizzy(), "not dizzy")
	check_false(castaway.get_logic().is_slowed(), "not slowed")
	check_eq(events("castaway_dizzy_started"), [], "no dizzy signal")
	check_eq(events("object_bonked"), [], "no bonk")


func test_input_still_moves_the_castaway_after_a_knock() -> void:
	await place_castaway(Arena.SPAWN, 0.0)
	check(castaway.knock(Balance.get_float("events", "barrage_hop_seconds")) == null, "null with empty hands")
	var start := castaway.global_position
	move = Vector2.RIGHT
	await physics_frames(20)
	move = Vector2.ZERO
	var walked := castaway.global_position.x - start.x
	var expected := castaway.cfg.move_speed * 20.0 / 60.0
	check(walked > expected * 0.5, "walks on right after the knock (%.0f px)" % walked)
