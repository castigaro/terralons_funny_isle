extends "res://tests/support/entity_scene_case.gd"
## The crab pinches a castaway who touches it while it is free: one castaway_pinched per cooldown, a short walk
## slowdown, the hop, a PINCH popup and the pinch sound; never while it is carried, flying or on the grab frame, and
## never while the castaway dashes. Grab, carry, throw and drop work like any animal.


func _crab_free(pos: Vector2) -> Animal:
	var crab := animal("crab")
	place(crab, pos, true)
	return crab


func _hold_still(crab: Animal) -> void:
	# The crab stays where it is so contact is deterministic (the brain still runs its timers).
	crab.brain.pause_left = 999.0


func test_touching_a_free_crab_pinches_once_per_cooldown() -> void:
	await build(["crab"], [])
	Audio.reset_for_tests()
	await place_castaway(Vector2(300, 600), 0.0)
	var crab := _crab_free(Vector2(340, 600))
	_hold_still(crab)
	await physics_frames(2)
	check_eq(events("castaway_pinched"), [["castaway_pinched", ["crab"]]], "one pinch with the crab as cause")
	check_true(castaway.get_logic().is_slowed(), "castaway slowed")
	check_true(castaway.visual.is_hopping(), "castaway hops")
	check_eq(director.last_popup_text(), tr("fx.pinch"), "PINCH popup")
	check_has(Audio.sfx_requests(), "pinch", "pinch sound requested")
	var slow: float = crab.def["pinch"]["slow_seconds"]
	check(castaway.get_logic().slow_left <= minf(slow, castaway.cfg.pinch_max_seconds), "slowdown within 1.5 s")
	var cooldown: float = crab.def["pinch"]["cooldown_s"]
	await physics_frames(ticks_for(cooldown) - 10)
	check_eq(events("castaway_pinched").size(), 1, "no second pinch within the cooldown")
	await physics_frames(20)
	check_eq(events("castaway_pinched").size(), 2, "pinches again after the cooldown while still in contact")


func test_no_pinch_while_carried_flying_or_dashing() -> void:
	await build(["crab"], [])
	await place_castaway(Vector2(300, 600), 0.0)
	var crab := _crab_free(Vector2(380, 600))
	_hold_still(crab)
	press_interact()
	await physics_frames(1)
	check_eq(castaway.get_carried(), crab, "grabbed on the first frame in reach")
	await physics_frames(ticks_for(0.5))
	check_eq(events("castaway_pinched"), [], "no pinch on the grab frame or while carried")
	check_eq(crab.get_state_name(), "carried", "carried")
	press_interact()
	await physics_frames(3)
	check_true(crab.is_flying(), "in throw flight")
	check_eq(events("castaway_pinched"), [], "no pinch in flight")
	await wait_until(func() -> bool: return not crab.is_flying(), ticks_for(castaway.cfg.throw_flight_time) + 5)
	var dasher := animal("crab")
	await place_castaway(Vector2(300, 900), 0.0)
	# Beside the dash path: inside pinch reach only while the castaway dashes by, far away once the dash ends.
	place(dasher, Vector2(420, 958), true)
	_hold_still(dasher)
	recorder.clear()
	move = Vector2.RIGHT
	press_dash()
	await physics_frames(ticks_for(castaway.cfg.dash_duration))
	move = Vector2.ZERO
	await physics_frames(5)
	check_eq(events("castaway_pinched"), [], "dashing past does not get pinched")


func test_grab_carry_throw_round_trip() -> void:
	await build(["crab"], [])
	var crab := animal("crab")
	var ccfg := castaway.cfg
	var weight := clampf(float(crab.def["carry_weight"]), ccfg.carry_weight_min, ccfg.carry_weight_max)
	await place_castaway(Vector2(200, 600), 0.0)
	place(crab, Vector2(280, 600), true)
	_hold_still(crab)
	press_interact()
	await physics_frames(2)
	check_eq(castaway.get_carried(), crab, "carried")
	check_eq(events("animal_caught"), [["animal_caught", ["crab"]]], "animal_caught")
	move = Vector2.RIGHT
	await physics_frames(ticks_for(0.6))
	var expected := ccfg.move_speed * ccfg.carry_speed_factor / weight
	check(absf(castaway.get_logic().velocity.length() - expected) < 0.5, "carry speed follows the carry weight")
	move = Vector2.ZERO
	await physics_frames(ticks_for(0.3))
	press_interact()
	await physics_frames(1)
	var waited := await wait_until(func() -> bool: return not events("object_landed").is_empty(),
			ticks_for(ccfg.throw_flight_time) + 5)
	check(waited >= 0, "landed")
	await physics_frames(1)
	check_eq(crab.get_state_name(), "wander", "wanders after landing")
	check(cfg.pinch_contact_px < ccfg.grab_radius, "a careful grab from the front stays out of pinch reach")
