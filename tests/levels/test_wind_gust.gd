extends "res://tests/support/level_case.gd"
## Wind gust (BI-32) in Sky Temple Ruins: each gust first warns for at least 1 s (banners lean to the seeded
## direction, leaves drift, the HUD chip names the compass direction) without moving anything, then pushes the
## castaway, a loose animal and a loose item by wind_drift_speed along that direction for wind_push_seconds with one
## event_impact per gust; walking against the wind still advances and a dash beats it; nothing is pushed into water,
## off the plateau or into or out of a goal zone; worn things stay put; event end, restart and reset clear the drift,
## calm the banners and hide the chip; the same seed gives the same directions.

const LEVEL := "res://scenes/levels/l10_sky_temple_ruins.tscn"
const EVENT_ID := "gust_west_steps"
const OPEN_SPOT := Vector2(2240, 1728)
const DUCK_SPOT := Vector2(1984, 1600)
const HAT_SPOT := Vector2(2496, 1600)


func _cfg(key: String) -> float:
	return Balance.get_float("events", key)


func _effects() -> EventEffects:
	return level.event_effects()


func _hold(e: Node2D) -> void:
	if e is Animal:
		(e as Animal).brain.pause_left = 999.0


func _entity(uid: String) -> Node2D:
	return level.entity_registry().find_uid(uid)


## Opens the level without the timer, puts the castaway, duck_2 and hat_1 on open flagstones and holds the duck.
func _setup() -> Array:
	await open_level(LEVEL, {"autostart": false})
	await place_castaway(OPEN_SPOT)
	var duck := _entity("duck_2")
	var hat := _entity("hat_1")
	_hold(duck)
	duck.call("relocate_to", DUCK_SPOT)
	hat.call("relocate_to", HAT_SPOT)
	await physics_frames(2)
	return [duck, hat]


func _run_until_phase(event_id: String, phase: String, limit: int) -> int:
	var ticks := 0
	while ticks < limit and _effects().wind_phase(event_id) != phase:
		await physics_frames(1)
		ticks += 1
	return ticks


func test_level_has_wind_banners() -> void:
	await open_level(LEVEL, {"autostart": false})
	var banners := _effects().banners()
	check(banners.size() >= 6, "wind banners in the level (%d)" % banners.size())
	for b in banners:
		check_true(b is WindBanner, "%s is a WindBanner" % b.name)
		check_eq((b as WindBanner).lean_direction(), Vector2.ZERO, "%s calm at the start" % b.name)


func test_warning_shows_the_direction_without_moving_anything() -> void:
	var things := await _setup()
	var duck: Node2D = things[0]
	var hat: Node2D = things[1]
	check(_cfg("wind_warning_seconds") >= 1.0, "warning of at least 1 s")
	var starts := [castaway.global_position, duck.global_position, hat.global_position]
	EventBus.event_triggered.emit(EVENT_ID)
	await physics_frames(1)
	check_eq(_effects().wind_phase(EVENT_ID), "warning", "the gust starts with its warning")
	var dir_name := _effects().wind_direction(EVENT_ID)
	check_has(WindGust.DIRECTIONS, dir_name, "a compass direction")
	var dir := WindGust.vector(dir_name)
	var warn_ticks := int(floor(_cfg("wind_warning_seconds") * 60.0)) - 3
	await physics_frames(warn_ticks)
	check_eq(_effects().wind_phase(EVENT_ID), "warning", "still warning after %d ticks" % warn_ticks)
	check(castaway.global_position.distance_to(starts[0]) < 0.5, "the castaway stays during the warning")
	check(duck.global_position.distance_to(starts[1]) < 0.5, "the duck stays during the warning")
	check(hat.global_position.distance_to(starts[2]) < 0.5, "the hat stays during the warning")
	for b in _effects().banners():
		check((b as WindBanner).lean_direction().distance_to(dir) < 0.001, "%s leans %s" % [b.name, dir_name])
	check_false(_effects().leaf_nodes(EVENT_ID).is_empty(), "leaf emitters exist")
	var hud := level.hud()
	check_eq(hud.current_cue_key(), "hud.cue.wind.warning", "the HUD chip warns")
	check_eq(hud.current_cue_args(), {"dir": {"key": "hud.wind.dir.%s" % dir_name}}, "the chip names the direction")
	check(absf(angle_difference(hud.current_cue_icon_rotation(), dir.angle())) < 0.001, "the arrow points along the wind")
	check_eq(events("event_impact").size(), 0, "no push yet")


func test_push_moves_castaway_animal_and_item_along_the_wind() -> void:
	var things := await _setup()
	var duck: Node2D = things[0]
	var hat: Node2D = things[1]
	EventBus.event_triggered.emit(EVENT_ID)
	await _run_until_phase(EVENT_ID, "push", 200)
	var dir := WindGust.vector(_effects().wind_direction(EVENT_ID))
	var starts := [castaway.global_position, duck.global_position, hat.global_position]
	var ticks := await _run_until_phase(EVENT_ID, "gap", 400)
	var expected := dir * _cfg("wind_drift_speed") * ticks / 60.0
	check(absf(ticks / 60.0 - _cfg("wind_push_seconds")) < 0.05, "push lasts wind_push_seconds (%.2f s)" % (ticks / 60.0))
	var names := ["castaway", "duck", "hat"]
	var nodes := [castaway, duck, hat]
	for i in nodes.size():
		var moved: Vector2 = (nodes[i] as Node2D).global_position - starts[i]
		check(moved.distance_to(expected) < 12.0, "%s pushed %s (expected %s)" % [names[i], str(moved), str(expected)])
	var impacts := events("event_impact").filter(func(e: Array) -> bool: return e[1][0] == EVENT_ID)
	check_eq(impacts.size(), 1, "one event_impact for the first gust")
	if not impacts.is_empty():
		check_eq(impacts[0][1][1], "wind_gust", "impact type")
	check_eq(castaway.wind_drift(), Vector2.ZERO, "no drift in the gap")
	await _run_until_phase(EVENT_ID, "done", 800)
	impacts = events("event_impact").filter(func(e: Array) -> bool: return e[1][0] == EVENT_ID)
	check_eq(impacts.size(), 2, "one event_impact per gust")


func test_walking_against_the_wind_still_advances() -> void:
	await _setup()
	var calm_start := castaway.global_position
	move = Vector2.RIGHT
	await physics_frames(60)
	var calm := castaway.global_position.x - calm_start.x
	move = Vector2.ZERO
	await place_castaway(OPEN_SPOT)
	castaway.set_wind("probe", Vector2.LEFT * _cfg("wind_drift_speed"))
	var start := castaway.global_position
	move = Vector2.RIGHT
	await physics_frames(60)
	var against := castaway.global_position.x - start.x
	check(against > 0.0, "walking against the wind advances (%.0f px)" % against)
	check(against < calm, "but less than in calm air (%.0f < %.0f)" % [against, calm])
	check(castaway.get_logic().locomotion != CastawayLogic.Locomotion.KNOCKBACK, "input stays live in the wind")
	move = Vector2.ZERO
	await place_castaway(OPEN_SPOT)
	castaway.set_wind("probe", Vector2.LEFT * _cfg("wind_drift_speed"))
	start = castaway.global_position
	move = Vector2.RIGHT
	press_dash()
	await physics_frames(int(ceil(castaway.cfg.dash_duration * 60.0)) + 1)
	var dashed := castaway.global_position.x - start.x
	check(dashed > castaway.cfg.dash_distance * 0.7, "a dash beats the wind (%.0f px)" % dashed)
	move = Vector2.ZERO
	castaway.clear_wind("probe")


func test_wind_against_water_never_runs_away() -> void:
	await _setup()
	# Two cells below the north shore of the plateau, wind straight into the sea.
	await place_castaway(Vector2(4.5 * 128.0, 1.5 * 128.0 + 40.0))
	castaway.set_wind("probe", Vector2.UP * _cfg("wind_drift_speed") * 4.0)
	await physics_frames(90)
	var settled := castaway.global_position
	await physics_frames(30)
	check(castaway.global_position.distance_to(settled) < 2.0, "no jitter against the shore")
	check(castaway.get_logic().velocity.length() <= castaway.cfg.move_speed + 0.01, "no velocity runaway")
	check(level.is_land_cell(level.cell_of(castaway.global_position)), "the castaway stays on land")
	check_false(overlaps(castaway.global_position, PhysicsLayers.WATER), "the castaway is not in the water")
	castaway.clear_wind("probe")


func test_push_stops_at_water_and_goal_zones() -> void:
	var things := await _setup()
	var duck: Node2D = things[0]
	var hat: Node2D = things[1]
	var fx := _effects()
	# The north edge of the plateau: push up into the sea for a long time.
	duck.call("relocate_to", Vector2(9.5 * 128.0, 2.5 * 128.0))
	hat.call("relocate_to", Vector2(25.5 * 128.0, 2.5 * 128.0))
	await physics_frames(1)
	for i in 240:
		fx.push_entities(Vector2.UP * 4.0)
		await physics_frames(1)
	for e in [duck, hat]:
		check(level.is_land_cell(level.cell_of(e.global_position)), "%s stays on the plateau" % e.name)
		check(fx.wind_point_ok(e.global_position), "%s stops before the water" % e.name)
	# Just outside the reflecting pool (pen 384..768): pushing north never carries the duck in.
	var pen := level.zone("reflecting_pool")
	duck.call("relocate_to", Vector2(576, 800))
	await physics_frames(1)
	for i in 60:
		fx.push_entities(Vector2.UP * 4.0)
	check_false(pen.contains_point(duck.global_position), "the duck is not blown into the pen")
	# Inside the pen near its south edge: pushing south never carries it out.
	duck.call("relocate_to", Vector2(576, 740))
	await physics_frames(1)
	for i in 60:
		fx.push_entities(Vector2.DOWN * 4.0)
	check_true(pen.contains_point(duck.global_position), "the duck is not blown out of the pen")


func test_worn_items_stay_on_their_wearer() -> void:
	var things := await _setup()
	var hat: Node2D = things[1]
	var frog := _entity("frog_1")
	_hold(frog)
	hat.call("wear_on", frog, "frog")
	await physics_frames(1)
	check_eq(hat.call("wind_push", Vector2.RIGHT * 10.0), Vector2.ZERO, "a worn hat ignores the wind")
	check_eq(frog.call("wind_push", Vector2.ZERO), Vector2.ZERO, "a zero push does nothing")


func test_event_end_restart_and_reset_clear_the_wind() -> void:
	await _setup()
	EventBus.event_triggered.emit(EVENT_ID)
	await _run_until_phase(EVENT_ID, "push", 200)
	check(castaway.wind_drift() != Vector2.ZERO, "the castaway drifts during the push")
	EventBus.event_ended.emit(EVENT_ID)
	await physics_frames(1)
	check_eq(castaway.wind_drift(), Vector2.ZERO, "event end clears the drift")
	check_eq(_effects().wind_entries(), [], "no wind left after the event end")
	for b in _effects().banners():
		check_eq((b as WindBanner).lean_direction(), Vector2.ZERO, "%s calm after the event end" % b.name)
	check_false(level.hud().current_cue_key().begins_with("hud.cue.wind."), "the wind chip is hidden")
	EventBus.event_triggered.emit(EVENT_ID)
	await _run_until_phase(EVENT_ID, "push", 200)
	level.restart_level()
	await physics_frames(2)
	check_eq(castaway.wind_drift(), Vector2.ZERO, "restart clears the drift")
	check_eq(_effects().wind_entries(), [], "no wind left after the restart")
	castaway.set_wind("probe", Vector2.LEFT)
	castaway.reset_to(OPEN_SPOT, 0.0)
	check_eq(castaway.wind_drift(), Vector2.ZERO, "reset_to clears the drift")


func test_same_seed_same_directions() -> void:
	await open_level(LEVEL, {"autostart": false})
	EventBus.event_triggered.emit("gust_final")
	await physics_frames(1)
	var first := _effects().wind_directions("gust_final")
	check_eq(first.size(), 3, "three gusts")
	level.queue_free()
	await frames(1)
	await open_level(LEVEL, {"autostart": false})
	EventBus.event_triggered.emit("gust_final")
	await physics_frames(1)
	check_eq(_effects().wind_directions("gust_final"), first, "the same seed gives the same directions")


func test_wind_arrow_has_a_shaft_and_a_single_tip() -> void:
	check_eq(EventEffects.WIND_ARROW, "res://assets/graphics/temple-derived/wind_arrow.png", "the derived arrow")
	var tex := load(EventEffects.WIND_ARROW) as Texture2D
	check(tex != null, "the arrow loads")
	if tex == null:
		return
	var img := tex.get_image()
	img.decompress()
	var box := _opaque_box(img)
	check(float(box.size.x) / float(box.size.y) >= 1.3, "wider than tall: %s" % str(box.size))
	var right := box.end.x - 1
	var tip_rows: Array = []
	for y in range(box.position.y, box.end.y):
		if img.get_pixel(right, y).a > 0.5:
			tip_rows.append(y)
	check_false(tip_rows.is_empty(), "an opaque tip column")
	if not tip_rows.is_empty():
		var tip_y := (float(tip_rows[0]) + float(tip_rows[-1])) * 0.5
		var mid_y := box.position.y + box.size.y * 0.5
		check(absf(tip_y - mid_y) <= 3.0, "the tip is centred: %.1f vs %.1f" % [tip_y, mid_y])
		check(tip_rows[-1] - tip_rows[0] + 1 <= box.size.y / 4, "a pointed tip: %d rows" % (tip_rows[-1] - tip_rows[0] + 1))
	var shaft_x := box.position.x + int(box.size.x * 0.25)
	var run := 0
	for y in range(box.position.y, box.end.y):
		if img.get_pixel(shaft_x, y).a > 0.5:
			run += 1
	check(run < box.size.y * 0.5, "the shaft is narrower than the head: %d of %d" % [run, box.size.y])


## Bounding box of the pixels with alpha above 0.5 (the soft outline fringe is left out).
func _opaque_box(img: Image) -> Rect2i:
	var lo := Vector2i(img.get_width(), img.get_height())
	var hi := Vector2i(-1, -1)
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a > 0.5:
				lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
				hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
	return Rect2i(lo, hi - lo + Vector2i.ONE) if hi.x >= 0 else Rect2i()
