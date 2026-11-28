extends "res://tests/support/level_case.gd"
## Geyser burst (BI-30) in Bamboo Hot Springs: every eruption is telegraphed by a double ring and bubbles on its vent
## for at least geyser_warning_seconds, then the vent erupts with event_impact and a steam column; free animals and
## items within geyser_radius_px fly off in an arc to a seeded landing spot (free land, outside every zone, clear of
## the vents) and show again on landing, the castaway in reach drops his load and hops, protected and outside things
## stay put; the vents are seeded GeyserVents of the zone; restart, event end and leaving the level clear every queued
## impact, flight and node and leave every entity visible; reduced effects shrink the steam and the bubbles.

const LEVEL := "res://scenes/levels/l8_bamboo_hot_springs.tscn"
const EVENT_ID := "vent_burst_west"
const EAST_ID := "vent_burst_east"
const ZONE := "west_vents"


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


func _entry(event_id: String = EVENT_ID) -> Dictionary:
	for e in level.level_session().schedule():
		if String(e["id"]) == event_id:
			return e
	return {}


func _hold(e: Node2D) -> void:
	if e is Animal:
		(e as Animal).brain.pause_left = 999.0


func _vent_points() -> Array:
	return _effects().vents().map(func(v: Node2D) -> Vector2: return v.global_position)


func _is_free_cell_centre(pos: Vector2) -> bool:
	for cell in _effects().free_cells():
		if level.cell_center(cell).distance_to(pos) < 0.5:
			return true
	return false


func _in_any_zone(pos: Vector2) -> bool:
	for z in level.get_node("Zones").get_children():
		if z is Zone and (z as Zone).contains_point(pos):
			return true
	return false


## Checks the landing rules for one relocated position seen from the vent point.
func _check_landing(pos: Vector2, point: Vector2, label: String) -> void:
	var d := pos.distance_to(point)
	check(d >= _cfg("geyser_land_min_px") - 0.5 and d <= _cfg("geyser_land_max_px") + 0.5,
			"%s lands %.0f px from the vent" % [label, d])
	check(_is_free_cell_centre(pos), "%s lands on reachable free land (no water, no pen)" % label)
	check_false(_in_any_zone(pos), "%s lands outside every zone" % label)
	for v in _vent_points():
		check(pos.distance_to(v) >= _cfg("geyser_vent_clear_px"), "%s keeps clear of the vent at %s" % [label, str(v)])


func test_level_has_vents_in_both_event_zones() -> void:
	await open_level(LEVEL, {"autostart": false})
	var vents := _effects().vents()
	check(vents.size() >= 6, "vents in the level (%d)" % vents.size())
	for v in vents:
		check_true(v is GeyserVent, "%s is a GeyserVent" % v.name)
	for zone_id in ["west_vents", "east_vents"]:
		var inside := vents.filter(func(v: Node2D) -> bool: return level.zone(zone_id).contains_point(v.global_position))
		check(inside.size() >= 3, "%s holds %d vents" % [zone_id, inside.size()])
	for zone_id in ["bath_house", "moss_garden", "bamboo_pen", "cool_grotto"]:
		for v in vents:
			check_false(level.zone(zone_id).contains_point(v.global_position), "%s not in %s" % [v.name, zone_id])


func test_each_vent_warns_before_it_erupts() -> void:
	await open_level(LEVEL, {"autostart": false})
	var warning := _cfg("geyser_warning_seconds")
	check(warning >= 1.0, "warning of at least 1 s (%.2f)" % warning)
	var points := _effects().geyser_points_for(_entry())
	var frog := level.entity_registry().find_uid("frog_1")
	_hold(frog)
	frog.call("relocate_to", points[0] + Vector2(20, 0))
	await physics_frames(1)
	var frog_start := frog.global_position
	EventBus.event_triggered.emit(EVENT_ID)
	check_eq(_effects().ring_nodes(EVENT_ID).size(), 1, "the first ring shows at the trigger")
	check_eq(_effects().bubble_nodes(EVENT_ID).size(), 1, "the first vent bubbles at the trigger")
	var count := int(_entry()["params"].get("bursts", _cfg("geyser_burst_count")))
	check_eq(_effects().geyser_points(EVENT_ID).size(), count, "one vent per burst")
	var first_seen := {}
	var erupted_at := {}
	var tick := 0
	var limit := int(ceil((warning + _cfg("geyser_gap_seconds") * count) * 60.0)) + 10
	var moved_early := false
	while tick < limit and erupted_at.size() < count:
		for ring in _effects().ring_nodes(EVENT_ID):
			if not first_seen.has(String(ring.name)):
				first_seen[String(ring.name)] = tick
		var impacts := events("event_impact")
		if impacts.is_empty() and frog.global_position != frog_start:
			moved_early = true
		for i in range(erupted_at.size(), impacts.size()):
			erupted_at["Ring%d_%s" % [i, EVENT_ID]] = tick
		await physics_frames(1)
		tick += 1
	check_false(moved_early, "nothing flies before the first eruption")
	var impacts := events("event_impact")
	check_eq(impacts.size(), count, "one event_impact per burst")
	var drawn := _effects().geyser_points(EVENT_ID)
	for i in impacts.size():
		check_eq(impacts[i][1][0], EVENT_ID, "impact %d names the event" % i)
		check_eq(impacts[i][1][1], "geyser_burst", "impact %d names the type" % i)
		if i < drawn.size():
			check(impacts[i][1][2].distance_to(drawn[i]) < 0.5, "impact %d erupts on its vent" % i)
	for ring_name in erupted_at:
		check(first_seen.has(ring_name), "%s was shown" % ring_name)
		var shown := (int(erupted_at[ring_name]) - int(first_seen.get(ring_name, 0))) / 60.0
		check(shown >= warning - 1.0 / 60.0, "%s visible %.2f s before its eruption" % [ring_name, shown])
	check(frog.global_position.distance_to(frog_start) > _cfg("geyser_radius_px"), "the frog on the vent flew off")
	check_false(_effects().steam_nodes(EVENT_ID).is_empty(), "a steam column rises")
	await physics_frames(2)
	check_eq(_effects().ring_nodes(EVENT_ID), [], "no ring after the last eruption")
	check_eq(_effects().bubble_nodes(EVENT_ID), [], "no bubbles after the last eruption")
	check_eq(_effects().pending_impacts(), 0, "nothing queued")


func test_launch_moves_only_free_things_in_reach() -> void:
	await open_level(LEVEL, {"autostart": false})
	var reg := level.entity_registry()
	var radius := _cfg("geyser_radius_px")
	var point: Vector2 = _effects().geyser_points_for(_entry())[0]
	var frog := reg.find_uid("frog_1")
	var hat := reg.find_uid("hat_1")
	var goat := reg.find_uid("goat_1")
	for e in [frog, hat, goat]:
		_hold(e)
	frog.call("relocate_to", point + Vector2(radius * 0.5, 0))
	hat.call("relocate_to", point + Vector2(0, -radius * 0.4))
	goat.call("relocate_to", point + Vector2(-(radius + 40.0), 0))
	await physics_frames(1)
	var goat_before := goat.global_position
	_effects().erupt_at(_entry(), point)
	var spots := {}
	for e in [frog, hat]:
		var uid := String(e.get("uid"))
		check(_effects().last_relocations().has(uid), "%s relocation recorded" % uid)
		_check_landing(e.global_position, point, uid)
		spots[e.global_position] = true
		check_false((e as Node2D).visible, "%s hidden while it flies" % uid)
	check_eq(spots.size(), 2, "two different landing spots")
	check_eq(_effects().flight_nodes(EVENT_ID).size(), 2, "one flying proxy per launched thing")
	check_eq(_effects().pending_landings().size(), 2, "two landings pending")
	check_eq(goat.global_position, goat_before, "the goat just outside the radius stays put")
	check_false(_effects().last_relocations().has("goat_1"), "no relocation for the goat")
	await physics_frames(int(ceil(_cfg("geyser_flight_seconds") * 60.0)) + 2)
	for e in [frog, hat]:
		check_true((e as Node2D).visible, "%s visible again after landing" % e.get("uid"))
		check_eq((e as Node2D).process_mode, Node.PROCESS_MODE_INHERIT, "%s processes again" % e.get("uid"))
		check_true((e as Node2D).is_in_group(Grabbable.GROUP), "%s grabbable again" % e.get("uid"))
	check_eq(_effects().pending_landings(), [], "every flight landed")
	check_eq(_effects().flight_nodes(EVENT_ID), [], "proxies gone after landing")


func test_a_thing_of_a_done_task_stays_put() -> void:
	await open_level(LEVEL)
	var reg := level.entity_registry()
	var penguin := reg.find_uid("penguin_1")
	var other := reg.find_uid("penguin_2")
	for e in [penguin, other]:
		_hold(e)
	penguin.call("relocate_to", level.zone("cool_grotto").global_position + Vector2(-60, 0))
	other.call("relocate_to", level.zone("cool_grotto").global_position + Vector2(60, 0))
	await physics_frames(3)
	var done := level.level_session().task_progress().filter(func(e: Dictionary) -> bool: return e["done"])
	check_eq(done.size(), 1, "penguin task done")
	check_true(reg.is_protected(penguin), "the penguin is protected")
	var before := penguin.global_position
	_effects().erupt_at(_entry(), before + Vector2(10, 0))
	check_eq(penguin.global_position, before, "protected penguin not launched")
	check_true(penguin.visible, "protected penguin stays visible")
	check_false(_effects().last_relocations().has("penguin_1"), "no relocation recorded")


func test_castaway_in_reach_drops_his_load_and_hops() -> void:
	await open_level(LEVEL, {"autostart": false})
	var radius := _cfg("geyser_radius_px")
	var hat := level.entity_registry().find_uid("hat_1")
	var at: Vector2 = _effects().geyser_points_for(_entry())[0]
	hat.call("relocate_to", at + Vector2(50, 0))
	await place_castaway(at, 0.0)
	press_interact()
	await physics_frames(2)
	check(castaway.get_carried() == hat, "carrying the hat")
	var point := castaway.global_position + Vector2(30, 0)
	var stand := castaway.global_position
	_effects().erupt_at(_entry(), point)
	check(castaway.get_carried() == null, "the hat is dropped")
	check_false(castaway.is_dizzy(), "not dizzy")
	check_false(castaway.get_logic().is_slowed(), "not slowed")
	check_true(castaway.visual.is_hopping(), "bounced: recoil hop")
	check(castaway.global_position.distance_to(stand) < 1.0, "the castaway stays on his land spot")
	check(hat.global_position.distance_to(point) >= _cfg("geyser_land_min_px") - 0.5, "the dropped hat is launched too")
	check(_effects().last_relocations().has("hat_1"), "hat relocation recorded")
	await physics_frames(int(ceil(_cfg("geyser_flight_seconds") * 60.0)) + 2)
	await place_castaway(hat.global_position + Vector2(-50, 0), 0.0)
	press_interact()
	await physics_frames(2)
	check(castaway.get_carried() == hat, "hat picked up again after it landed")
	_effects().erupt_at(_entry(), castaway.global_position + Vector2(radius + 60.0, 0))
	check(castaway.get_carried() == hat, "an eruption out of reach leaves the load in the hands")


func test_vents_and_landings_are_seeded() -> void:
	await open_level(LEVEL, {"autostart": false})
	var entry := _entry()
	var first := _effects().geyser_points_for(entry)
	check_eq(_effects().geyser_points_for(entry), first, "same seed, same vents")
	var count := int(entry["params"].get("bursts", _cfg("geyser_burst_count")))
	check_eq(first.size(), count, "%d vents" % count)
	var vents := _vent_points()
	for i in first.size():
		check(level.zone(ZONE).contains_point(first[i]), "vent %d inside %s" % [i, ZONE])
		check(vents.any(func(v: Vector2) -> bool: return v.distance_to(first[i]) < 0.5), "point %d is a GeyserVent" % i)
		for j in range(i + 1, first.size()):
			check_ne(first[i], first[j], "vents %d and %d differ" % [i, j])
	var east := _effects().geyser_points_for(_entry(EAST_ID))
	check_eq(east.size(), int(_entry(EAST_ID)["params"].get("bursts", _cfg("geyser_burst_count"))), "east bursts")
	for p in east:
		check(level.zone("east_vents").contains_point(p), "east vent inside east_vents")
	var rng_a := SeededRng.new(4242)
	var rng_b := SeededRng.new(4242)
	check_eq(_effects().landing_point(first[0], rng_a), _effects().landing_point(first[0], rng_b),
			"same seed, same landing spot")
	var frog := level.entity_registry().find_uid("frog_1")
	_hold(frog)
	var start: Vector2 = first[0] + Vector2(30, 10)
	frog.call("relocate_to", start)
	_effects().erupt_at(entry, first[0])
	var once := _effects().last_relocations()
	_effects().stop_all()
	frog.call("relocate_to", start)
	_effects().erupt_at(entry, first[0])
	check_eq(_effects().last_relocations(), once, "same input, same landing")
	_check_landing(once["frog_1"], first[0], "frog_1")


func _nodes_of_geyser(event_id: String) -> Array:
	var out: Array = []
	out.append_array(_effects().ring_nodes(event_id))
	out.append_array(_effects().bubble_nodes(event_id))
	out.append_array(_effects().steam_nodes(event_id))
	out.append_array(_effects().flight_nodes(event_id))
	return out


## Triggers the west burst with the frog on its first vent and waits until the frog is in flight.
func _launch_frog() -> Node2D:
	var frog := level.entity_registry().find_uid("frog_1")
	_hold(frog)
	var point: Vector2 = _effects().geyser_points_for(_entry())[0]
	frog.call("relocate_to", point)
	EventBus.event_triggered.emit(EVENT_ID)
	await physics_frames(int(ceil(_cfg("geyser_warning_seconds") * 60.0)) + 2)
	return frog


func test_restart_end_and_exit_clear_the_geyser() -> void:
	await open_level(LEVEL)
	var frog := await _launch_frog()
	check_false(frog.visible, "the frog is in flight")
	check(_effects().pending_landings().size() > 0, "a landing pending")
	level.restart_level()
	await physics_frames(2)
	check_eq(_effects().pending_impacts(), 0, "restart clears the queue")
	check_eq(_effects().pending_landings(), [], "restart lands every flight")
	check_true(frog.visible, "restart leaves the frog visible")
	check_true(frog.is_in_group(Grabbable.GROUP), "restart leaves the frog grabbable")
	check_eq(_nodes_of_geyser(EVENT_ID), [], "restart frees rings, bubbles, steam and proxies")
	frog = await _launch_frog()
	check_false(frog.visible, "the frog flies again")
	EventBus.event_ended.emit(EVENT_ID)
	await physics_frames(2)
	check_eq(_effects().pending_impacts(), 0, "event end clears the queue")
	check_eq(_effects().pending_landings(), [], "event end lands every flight")
	check_true(frog.visible, "event end leaves the frog visible")
	check_eq(_effects().geyser_points(EVENT_ID), [], "event end forgets the vents")
	check_eq(_nodes_of_geyser(EVENT_ID), [], "event end frees every geyser node")
	frog = await _launch_frog()
	var nodes := _nodes_of_geyser(EVENT_ID)
	check_false(nodes.is_empty(), "geyser nodes while the burst runs")
	var impacts_before := events("event_impact").size()
	_effects().stop_all()
	check_true(frog.visible, "leaving the level lands every flight first")
	EventBus.event_triggered.emit(EVENT_ID)
	await physics_frames(5)
	nodes = _nodes_of_geyser(EVENT_ID)
	level.queue_free()
	await physics_frames(int(ceil(_cfg("geyser_warning_seconds") * 60.0)) + 5)
	for node in nodes:
		check_false(is_instance_valid(node), "%s freed with the level" % str(node))
	check_eq(events("event_impact").size(), impacts_before, "no eruption after the level is gone")


func test_reduced_effects_shrink_steam_and_bubbles() -> void:
	_write_reduce(true)
	await open_level(LEVEL, {"autostart": false})
	var point: Vector2 = _effects().geyser_points_for(_entry())[0]
	_effects().erupt_at(_entry(), point)
	var steam := _effects().steam_nodes(EVENT_ID)
	check_eq(steam.size(), 1, "one steam column")
	if not steam.is_empty():
		check_eq((steam[0] as CPUParticles2D).amount, int(_cfg("geyser_steam_reduced_amount")), "reduced steam amount")
		check_true((steam[0] as CPUParticles2D).one_shot, "one-shot column")
	EventBus.event_triggered.emit(EVENT_ID)
	var bubbles := _effects().bubble_nodes(EVENT_ID)
	check(not bubbles.is_empty() and (bubbles[0] as CPUParticles2D).amount == int(_cfg("geyser_bubble_reduced_amount")),
			"reduced bubble amount")
	var warning := _cfg("geyser_warning_seconds")
	var pulse := _cfg("geyser_ring_pulse_seconds")
	var lo := _cfg("geyser_ring_alpha_min")
	var hi := _cfg("geyser_ring_alpha_max")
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
	for vent in _effects().vents():
		check_eq((vent.get_node("Wisps") as CPUParticles2D).amount, int(_cfg("geyser_wisp_reduced_amount")),
				"%s idles with fewer wisps" % vent.name)
	_write_reduce(false)
	EventBus.event_ended.emit(EVENT_ID)
	await physics_frames(1)
	_effects().erupt_at(_entry(), point)
	steam = _effects().steam_nodes(EVENT_ID)
	check(not steam.is_empty() and (steam[-1] as CPUParticles2D).amount == int(_cfg("geyser_steam_amount")),
			"full steam amount without reduced effects")


func test_ring_is_outline_only_with_light_and_dark_bands() -> void:
	await open_level(LEVEL, {"autostart": false})
	EventBus.event_triggered.emit(EVENT_ID)
	var rings := _effects().ring_nodes(EVENT_ID)
	check_eq(rings.size(), 1, "a ring")
	if rings.is_empty():
		return
	var img := ((rings[0] as Sprite2D).texture as Texture2D).get_image()
	var c := img.get_width() / 2
	check(img.get_pixel(c, c).a < 0.05, "transparent centre (not a filled pool)")
	var light := 0.0
	var dark := 1.0
	for x in range(c, img.get_width()):
		var px := img.get_pixel(x, c)
		if px.a > 0.9:
			light = maxf(light, px.get_luminance())
			dark = minf(dark, px.get_luminance())
	check(light > 0.85, "a light inner band (%.2f)" % light)
	check(dark < 0.25, "a dark outer band (%.2f)" % dark)
