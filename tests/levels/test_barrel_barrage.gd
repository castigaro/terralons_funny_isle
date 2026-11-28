extends "res://tests/support/level_case.gd"
## Barrel barrage (BI-29) in Shipwreck Cove: every landing is telegraphed by a ring for at least
## barrage_warning_seconds, then the barrel lands with event_impact; animals and items within barrage_radius_px are
## knocked onto reachable free land outside the radius, the castaway in reach drops his load without getting dizzy,
## protected and outside things stay put; the landing points are seeded inside the spill zone; restart, event end and
## leaving the level clear every queued impact and node; reduced effects shrink the dust and stop the ring pulse.

const LEVEL := "res://scenes/levels/l7_shipwreck_cove.tscn"
const EVENT_ID := "deck_spill"
const ZONE := "spill_deck"


func after_each() -> void:
	super()
	_write_reduce(false)


func _write_reduce(on: bool) -> void:
	DataDir.ensure_dir()
	var f := FileAccess.open(DataDir.file(FxSettings.FILE), FileAccess.WRITE)
	f.store_string(JSON.stringify({FxSettings.KEY: on}))
	f.close()


func _cfg(key: String) -> float:
	return Balance.get_float("events", key)


func _effects() -> EventEffects:
	return level.event_effects()


func _entry() -> Dictionary:
	for e in level.level_session().schedule():
		if String(e["id"]) == EVENT_ID:
			return e
	return {}


func _hold(e: Node2D) -> void:
	if e is Animal:
		(e as Animal).brain.pause_left = 999.0


## A land point well inside the spill zone, away from every pen.
func _spot() -> Vector2:
	return level.zone(ZONE).global_position


func _is_free_cell_centre(pos: Vector2) -> bool:
	for cell in _effects().free_cells():
		if level.cell_center(cell).distance_to(pos) < 0.5:
			return true
	return false


func test_each_ring_warns_before_its_barrel_lands() -> void:
	await open_level(LEVEL, {"autostart": false})
	var warning := _cfg("barrage_warning_seconds")
	check(warning >= 1.0, "warning of at least 1 s (%.2f)" % warning)
	EventBus.event_triggered.emit(EVENT_ID)
	check_eq(_effects().ring_nodes(EVENT_ID).size(), 1, "the first ring shows at the trigger")
	check_false(_effects().actor_nodes().is_empty(), "the first barrel rolls at the trigger")
	var count := int(_entry()["params"].get("barrels", _cfg("barrage_barrel_count")))
	check_eq(_effects().barrage_points(EVENT_ID).size(), count, "one landing point per barrel")
	var first_seen := {}
	var landed_at := {}
	var tick := 0
	var limit := int(ceil((warning + _cfg("barrage_gap_seconds") * count) * 60.0)) + 10
	while tick < limit and landed_at.size() < count:
		for ring in _effects().ring_nodes(EVENT_ID):
			if not first_seen.has(String(ring.name)):
				first_seen[String(ring.name)] = tick
		var impacts := events("event_impact")
		for i in range(landed_at.size(), impacts.size()):
			landed_at["Ring%d_%s" % [i, EVENT_ID]] = tick
		await physics_frames(1)
		tick += 1
	var impacts := events("event_impact")
	check_eq(impacts.size(), count, "one event_impact per barrel")
	var points := _effects().barrage_points(EVENT_ID)
	for i in impacts.size():
		check_eq(impacts[i][1][0], EVENT_ID, "impact %d names the event" % i)
		check_eq(impacts[i][1][1], "barrel_barrage", "impact %d names the type" % i)
		if i < points.size():
			check(impacts[i][1][2].distance_to(points[i]) < 0.5, "impact %d lands on its point" % i)
	for ring_name in landed_at:
		check(first_seen.has(ring_name), "%s was shown" % ring_name)
		var shown := (int(landed_at[ring_name]) - int(first_seen.get(ring_name, 0))) / 60.0
		check(shown >= warning - 1.0 / 60.0, "%s visible %.2f s before its landing" % [ring_name, shown])
	await physics_frames(2)
	check_eq(_effects().ring_nodes(EVENT_ID), [], "no ring after the last landing")
	check_eq(_effects().pending_impacts(), 0, "nothing queued")


func test_knockback_moves_things_in_reach_onto_free_land() -> void:
	await open_level(LEVEL, {"autostart": false})
	var reg := level.entity_registry()
	var radius := _cfg("barrage_radius_px")
	var point := _spot()
	var crab := reg.find_uid("crab_1")
	var hat := reg.find_uid("hat_1")
	var pig := reg.find_uid("pig_1")
	for e in [crab, hat, pig]:
		_hold(e)
	crab.call("relocate_to", point + Vector2(radius * 0.5, 0))
	hat.call("relocate_to", point + Vector2(0, -radius * 0.4))
	pig.call("relocate_to", point + Vector2(-(radius + 40.0), 0))
	await physics_frames(1)
	var pig_before := pig.global_position
	_effects().impact_at(_entry(), point)
	for e in [crab, hat]:
		var d: float = (e as Node2D).global_position.distance_to(point)
		check(d > radius, "%s knocked out of the radius (%.0f px)" % [e.get("uid"), d])
		check(_is_free_cell_centre(e.global_position), "%s lands on reachable free land" % e.get("uid"))
		check(_effects().last_relocations().has(String(e.get("uid"))), "%s relocation recorded" % e.get("uid"))
	check(crab.global_position.x > point.x, "the crab flies away from the landing point")
	check_eq(pig.global_position, pig_before, "the pig just outside the radius stays put")
	check_false(_effects().last_relocations().has("pig_1"), "no relocation for the pig")


func test_a_thing_of_a_done_task_stays_put() -> void:
	await open_level(LEVEL)
	var reg := level.entity_registry()
	var penguin := reg.find_uid("penguin_1")
	_hold(penguin)
	penguin.call("relocate_to", level.zone("lifeboat").global_position)
	await physics_frames(3)
	var done := level.level_session().task_progress().filter(func(e: Dictionary) -> bool: return e["done"])
	check_eq(done.size(), 1, "penguin task done")
	check_true(reg.is_protected(penguin), "the penguin is protected")
	var before := penguin.global_position
	_effects().impact_at(_entry(), before + Vector2(10, 0))
	check_eq(penguin.global_position, before, "protected penguin not knocked")
	check_false(_effects().last_relocations().has("penguin_1"), "no relocation recorded")


func test_castaway_in_reach_drops_his_load_without_dizziness() -> void:
	await open_level(LEVEL, {"autostart": false})
	var radius := _cfg("barrage_radius_px")
	var hat := level.entity_registry().find_uid("hat_1")
	var at := _spot()
	hat.call("relocate_to", at + Vector2(50, 0))
	await place_castaway(at, 0.0)
	press_interact()
	await physics_frames(2)
	check(castaway.get_carried() == hat, "carrying the hat")
	var point := castaway.global_position + Vector2(30, 0)
	_effects().impact_at(_entry(), point)
	check(castaway.get_carried() == null, "the hat is dropped")
	check_false(castaway.is_dizzy(), "not dizzy")
	check_false(castaway.get_logic().is_slowed(), "not slowed")
	check_true(castaway.visual.is_hopping(), "recoil hop")
	check(hat.global_position.distance_to(point) > radius, "the dropped hat is knocked away too")
	await physics_frames(2)
	await place_castaway(hat.global_position + Vector2(-50, 0), 0.0)
	press_interact()
	await physics_frames(2)
	check(castaway.get_carried() == hat, "hat picked up again")
	_effects().impact_at(_entry(), castaway.global_position + Vector2(radius + 60.0, 0))
	check(castaway.get_carried() == hat, "a landing out of reach leaves the load in the hands")


func test_landing_points_are_seeded_inside_the_zone() -> void:
	await open_level(LEVEL, {"autostart": false})
	var entry := _entry()
	var first := _effects().barrage_points_for(entry)
	check_eq(_effects().barrage_points_for(entry), first, "same seed, same points")
	var count := int(entry["params"].get("barrels", _cfg("barrage_barrel_count")))
	check_eq(first.size(), count, "%d points" % count)
	var area := level.zone(ZONE)
	var spacing := _cfg("barrage_min_spacing_px")
	for i in first.size():
		check(area.contains_point(first[i]), "point %d inside %s" % [i, ZONE])
		check(_is_free_cell_centre(first[i]), "point %d on free land" % i)
		for j in range(i + 1, first.size()):
			check(first[i].distance_to(first[j]) >= spacing, "points %d and %d spaced" % [i, j])
	var other := entry.duplicate(true)
	other["index"] = int(entry.get("index", 0)) + 1
	check_ne(_effects().barrage_points_for(other), first, "another event index draws other points")
	var crab := level.entity_registry().find_uid("crab_1")
	_hold(crab)
	var start: Vector2 = first[0] + Vector2(40, 20)
	crab.call("relocate_to", start)
	_effects().impact_at(entry, first[0])
	var once := _effects().last_relocations()
	crab.call("relocate_to", start)
	_effects().impact_at(entry, first[0])
	check_eq(_effects().last_relocations(), once, "same input, same knock target")


func _nodes_of_barrage() -> Array:
	var out: Array = []
	out.append_array(_effects().ring_nodes(EVENT_ID))
	out.append_array(_effects().actor_nodes())
	out.append_array(_effects().overlay_nodes())
	return out


func test_restart_end_and_exit_clear_the_barrage() -> void:
	await open_level(LEVEL)
	EventBus.event_triggered.emit(EVENT_ID)
	await physics_frames(10)
	check(_effects().pending_impacts() > 0, "impacts queued")
	level.restart_level()
	await physics_frames(2)
	check_eq(_effects().pending_impacts(), 0, "restart clears the queue")
	check_eq(_nodes_of_barrage(), [], "restart frees rings and barrels")
	EventBus.event_triggered.emit(EVENT_ID)
	await physics_frames(10)
	EventBus.event_ended.emit(EVENT_ID)
	await physics_frames(2)
	check_eq(_effects().pending_impacts(), 0, "event end clears the queue")
	check_eq(_effects().barrage_points(EVENT_ID), [], "event end forgets the points")
	check_eq(_nodes_of_barrage(), [], "event end frees rings and barrels")
	EventBus.event_triggered.emit(EVENT_ID)
	await physics_frames(10)
	var nodes := _nodes_of_barrage()
	check_false(nodes.is_empty(), "rings and barrels while the barrage runs")
	var impacts_before := events("event_impact").size()
	level.queue_free()
	await physics_frames(int(ceil(_cfg("barrage_warning_seconds") * 60.0)) + 5)
	for node in nodes:
		check_false(is_instance_valid(node), "%s freed with the level" % str(node))
	check_eq(events("event_impact").size(), impacts_before, "no landing after the level is gone")


func test_reduced_effects_shrink_the_dust_and_stop_the_pulse() -> void:
	_write_reduce(true)
	await open_level(LEVEL, {"autostart": false})
	_effects().impact_at(_entry(), _spot())
	var dust := _effects().overlay_nodes().filter(func(n: Node) -> bool: return n is CPUParticles2D)
	check_eq(dust.size(), 1, "one dust burst")
	if not dust.is_empty():
		check_eq((dust[0] as CPUParticles2D).amount, int(_cfg("barrage_puff_reduced_amount")), "reduced dust amount")
		check_true((dust[0] as CPUParticles2D).one_shot, "one-shot burst")
	EventBus.event_triggered.emit(EVENT_ID)
	var warning := _cfg("barrage_warning_seconds")
	var pulse := _cfg("barrage_ring_pulse_seconds")
	var lo := _cfg("barrage_ring_alpha_min")
	var hi := _cfg("barrage_ring_alpha_max")
	var smooth := true
	for i in int(warning * 60.0) - 1:
		await physics_frames(1)
		var left: Array = _effects().impact_left(EVENT_ID)
		var rings := _effects().ring_nodes(EVENT_ID)
		if left.is_empty() or rings.is_empty():
			break
		var want := lerpf(lo, hi, clampf(1.0 - float(left[0]) / warning, 0.0, 1.0))
		if float(left[0]) < pulse and absf((rings[0] as Sprite2D).modulate.a - want) > 0.01:
			smooth = false
	check_true(smooth, "the ring fades in without pulsing")
	_write_reduce(false)
	EventBus.event_ended.emit(EVENT_ID)
	await physics_frames(1)
	_effects().impact_at(_entry(), _spot())
	dust = _effects().overlay_nodes().filter(func(n: Node) -> bool: return n is CPUParticles2D)
	check(not dust.is_empty() and (dust[-1] as CPUParticles2D).amount == int(_cfg("barrage_puff_amount")),
			"full dust amount without reduced effects")
