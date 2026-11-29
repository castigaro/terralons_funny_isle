extends "res://tests/support/entity_scene_case.gd"
## Banana peel (BI-31): an animal or the castaway running onto a free peel slips (spin, WHOOPS popup, slip sound, a
## slide of at most 1 s), the peel is used up and comes back home after respawn_seconds; standing, held, flying and
## hopping peels and busy bodies never trigger; the castaway drops his load and a dash jumps over the peel.

const PEEL := "banana_peel"


func _peel_def() -> Dictionary:
	return EntityDefs.get_item(PEEL)


func _setup(animals: Array, extra_items: Array = []) -> Item:
	await build(animals, [PEEL] + extra_items)
	await place_castaway(Vector2(100, 100), 0.0)
	var peel := item(PEEL)
	place(peel, Vector2(640, 400), true)
	await physics_frames(2)
	return peel


func _still(a: Animal) -> void:
	a.brain.pause_left = 999.0


## Starts the goat running right from x (flee along +x), so it reaches the peel at 640 with full speed.
func _run_goat_right(x: float) -> Animal:
	var goat := animal("goat")
	place(goat, Vector2(x, 400), true)
	_still(goat)
	goat.brain.scare(Vector2.RIGHT, false)
	return goat


func test_running_animal_slips_and_spends_the_peel() -> void:
	var peel := await _setup(["goat"])
	Audio.reset_for_tests()
	recorder.clear()
	var goat := _run_goat_right(480.0)
	var waited := await wait_until(func() -> bool: return not events("entity_slipped").is_empty(), 90)
	check(waited >= 0, "the goat slipped")
	var ev := events("entity_slipped")
	check_eq(ev.size(), 1, "exactly one slip")
	check_eq(ev[0][1][0], "goat", "slipper kind")
	check_eq(goat.get_state_name(), "slipping", "goat slides")
	check_true(goat.visual.is_spinning(), "goat spins")
	check_true(peel.is_spent(), "peel used up")
	check_false(peel.is_free(), "a spent peel is not free")
	check_false(peel.can_grab(), "a spent peel cannot be grabbed")
	check_false(peel.visual.visible, "a spent peel is hidden")
	check_eq(peel.get_state_name(), "spent", "state spent")
	check_eq(director.last_popup_text(), tr("fx.whoops"), "WHOOPS popup")
	check_has(Audio.sfx_requests(), "slip", "slip sound requested")


func test_slide_lasts_at_most_one_second_and_only_the_visual_spins() -> void:
	await _setup(["goat"])
	var goat := _run_goat_right(480.0)
	await wait_until(func() -> bool: return goat.get_state_name() == "slipping", 90)
	var seconds: float = _peel_def()["slip"]["slide_seconds"]
	var ticks := 0
	var spun := false
	while goat.get_state_name() == "slipping" and ticks < 120:
		await physics_frames(1)
		ticks += 1
		check_eq(goat.collision.rotation, 0.0, "the collision shape never rotates")
		if absf(goat.visual.body.rotation) > 1.0:
			spun = true
	check(absi(ticks - ticks_for(seconds)) <= 2, "slide of slide_seconds: %d ticks" % ticks)
	check(ticks <= 61, "never more than 1 s")
	check_true(spun, "the body sprite spins")


func test_standing_held_flying_and_hopping_peels_do_not_trigger() -> void:
	var peel := await _setup(["goat"])
	var goat := animal("goat")
	place(goat, Vector2(650, 400), true)
	_still(goat)
	await physics_frames(10)
	check_eq(events("entity_slipped"), [], "a standing animal on the peel does not slip")
	place(goat, Vector2(300, 700), true)
	_still(goat)
	peel.on_grabbed(castaway)
	await physics_frames(1)
	var runner := _run_goat_right(560.0)
	await physics_frames(30)
	check_eq(events("entity_slipped"), [], "a held peel never triggers")
	peel.on_released()
	place(runner, Vector2(300, 600), true)
	_still(runner)
	throw_at(peel, Vector2(900, 400), Vector2(640, 400))
	var flier := _run_goat_right(560.0)
	await physics_frames(8)
	check_true(peel.is_flying(), "peel in flight")
	check_eq(events("entity_slipped"), [], "a flying peel never triggers")
	await wait_until(func() -> bool: return not peel.is_flying(), 90)
	place(flier, Vector2(300, 600), true)
	_still(flier)
	peel.nudge(Vector2.LEFT)
	check_true(peel.is_hopping(), "peel hops")
	place(flier, Vector2(peel.global_position.x - 120.0, peel.global_position.y), true)
	_still(flier)
	flier.brain.scare(Vector2.RIGHT, false)
	await physics_frames(3)
	check_eq(events("entity_slipped"), [], "a hopping peel never triggers")


func test_bonked_animal_refuses_and_the_peel_stays() -> void:
	var peel := await _setup(["goat"])
	var goat := animal("goat")
	place(goat, Vector2(560, 400), true)
	_still(goat)
	check_true(goat.bonk(Vector2.RIGHT, "coconut"), "goat bonked")
	await physics_frames(20)
	check_eq(events("entity_slipped"), [], "a dizzy animal does not slip")
	check_false(peel.is_spent(), "the peel stays")


func test_spent_peel_ignores_others_and_respawns_home() -> void:
	var peel := await _setup(["goat", "chicken"])
	var goat := _run_goat_right(480.0)
	await wait_until(func() -> bool: return peel.is_spent(), 90)
	recorder.clear()
	var chicken := animal("chicken")
	place(chicken, Vector2(560, 400), true)
	_still(chicken)
	chicken.brain.scare(Vector2.RIGHT, false)
	await physics_frames(55)
	check_eq(events("entity_slipped"), [], "nobody slips on a spent peel")
	check_eq(goat.brain.slip_left, 0.0, "slide over")
	var respawn: float = _peel_def()["slip"]["respawn_seconds"]
	var waited := await wait_until(func() -> bool: return not peel.is_spent(), ticks_for(respawn) + 5)
	check(waited >= 0, "peel back after respawn_seconds")
	check_eq(peel.global_position, Vector2(640, 400), "back at home")
	check_true(peel.visual.visible, "visible again")
	check_true(peel.is_free(), "free again")
	var respawned := events("entity_respawned").filter(func(e: Array) -> bool: return e[1][0] == PEEL)
	check_eq(respawned.size(), 1, "one entity_respawned for the peel")
	check_eq(events("entity_lost"), [], "no entity_lost cue")


func test_slipper_is_not_retriggered_during_its_slide() -> void:
	var peel := await _setup(["goat"])
	var second: Item = arena.ITEM_SCENE.instantiate()
	second.kind = PEEL
	second.position = Vector2(740, 400)
	arena.add_child(second)
	registry.refresh()
	await physics_frames(2)
	_run_goat_right(480.0)
	await wait_until(func() -> bool: return peel.is_spent(), 90)
	await physics_frames(ticks_for(1.0))
	check_eq(events("entity_slipped").size(), 1, "one slip only")
	check_false(second.is_spent(), "the second peel stays while the goat slides over it")


func test_castaway_slips_drops_his_load_and_ignores_input() -> void:
	var peel := await _setup([], ["hat"])
	var hat := item("hat")
	await place_castaway(Vector2(400, 400), 0.0)
	place(hat, Vector2(460, 400), true)
	press_interact()
	await physics_frames(2)
	check_eq(castaway.get_carried(), hat, "carries the hat")
	recorder.clear()
	move = Vector2.RIGHT
	var waited := await wait_until(func() -> bool: return castaway.is_sliding(), 60)
	check(waited >= 0, "castaway slipped")
	check_eq(events("entity_slipped")[0][1][0], "castaway", "slipper is the castaway")
	check_eq(castaway.get_carried(), null, "load dropped")
	check_true(hat.is_free(), "the hat lies on the ground")
	check_true(peel.is_spent(), "peel used up")
	check_eq(castaway.get_pose(), CastawayLogic.POSE_SLIP, "slip pose")
	move = Vector2.DOWN
	await physics_frames(5)
	check(absf(castaway.velocity.y) < 0.01, "input ignored during the slide")
	await wait_until(func() -> bool: return not castaway.is_sliding(), 70)
	move = Vector2.ZERO


func test_dash_jumps_over_the_peel() -> void:
	var peel := await _setup([])
	await place_castaway(Vector2(560, 400), 0.0)
	move = Vector2.RIGHT
	press_dash()
	await physics_frames(ticks_for(castaway.cfg.dash_duration))
	move = Vector2.ZERO
	await physics_frames(2)
	check_eq(events("entity_slipped"), [], "no slip while dashing")
	check_false(peel.is_spent(), "peel stays")
