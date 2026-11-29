class_name EventEffects
extends Node2D
## Applies the declarative event effects of data/events.json to the level world. It listens to the EventBus:
## event_triggered starts the event presentation (actor animation, overlays) and, actor_impact_seconds later, the
## effects on animals, items, the castaway and the ground; event_ended and restarts stop everything again. Effects
## only move or nudge things: they never touch the session, the timer or a task, and they spare protected entities
## (counting for a done task) as well as carried, flying and worn ones – except the thief effects, which take an
## unprotected worn or carried thing. No level, task or event id appears here:
## everything comes from the level JSON (params) and the scene (Zones, EventAnchors).

const EVENTS_SECTION := "events"
const FEEDBACK_PATH := "res://data/feedback.json"
const MUD_MATERIAL := "mud"
const SPLAT_FRAMES := "res://assets/graphics/splats/PNG/Default (256px)/splat%02d.png"
const SPLAT_FRAME_COUNT := 8  # balance-exempt: frames of the splat set in the asset pack
## Folder of the particle pack, whose textures are white on an opaque black background and always draw additive.
const PARTICLE_PACK_DIR := "res://assets/graphics/particles/"
const RAIN_TEXTURE :="res://assets/graphics/particles/PNG/circle_01.png"
const DUST_TEXTURE := "res://assets/graphics/particles/PNG/dirt_01.png"
const FOAM_TEXTURE := "res://assets/graphics/particles/PNG/circle_02.png"
const COCONUT_KIND := "coconut"
const STUN_CAUSE := "event"
## Where a thief looks for a wearable, most tempting first.
const STEAL_ORDER := ["worn", "carried", "loose"]
## Effect name of data/events.json -> handler method.
const EFFECT_HANDLERS := {
	"take_worn": "_effect_take_worn",
	"take_held": "_effect_take_held",
	"steal_wearable": "_effect_steal_wearable",
	"stun_player": "_effect_stun_player",
	"panic_animals": "_effect_panic_animals",
	"relocate_entities": "_effect_relocate_entities",
	"slippery_ground": "_effect_slippery_ground",
	"drop_held_radius": "_effect_drop_held_radius",
	"knockback_radius": "_effect_knockback_radius",
	"launch_radius": "_effect_launch_radius",
	"wind_push": "_effect_wind_push",
}
## Effects that need an impact point: they run once per impact of a multi-impact event (barrel barrage, geyser
## burst), never in the one-shot effect pass after impact_seconds.
const POINT_EFFECTS := ["drop_held_radius", "knockback_radius", "launch_radius"]
## Multi-impact event type -> prefix of its balance keys (<prefix>_radius_px, <prefix>_warning_seconds, ...).
const IMPACT_PREFIX := {"barrel_barrage": "barrage", "geyser_burst": "geyser"}
const GEYSER_TYPE := "geyser_burst"
const WIND_TYPE := "wind_gust"
const LEAF_TEXTURE := "res://assets/graphics/temple-derived/leaf.png"
const WIND_ARROW := "res://assets/graphics/temple-derived/wind_arrow.png"
const WIND_WARNING_KEY := "hud.cue.wind.warning"
const WIND_GUST_KEY := "hud.cue.wind.gust"
const WIND_DIR_KEY := "hud.wind.dir.%s"
const STEAM_TEXTURE := "res://assets/graphics/smoke/PNG/White puff/whitePuff05.png"
const BARREL_TEXTURE := "res://assets/graphics/shipwreck-derived/barrel.png"
const MIN_SECONDS := 0.001  # balance-exempt: guard against a zero duration in a division
## Event type -> presentation method (actor animation and overlays); types without one only show the feedback.
const PRESENTATIONS := {
	"parrot_steal_hat": "_present_flyover",
	"coconut_throw": "_present_volley",
	"mud_trail": "_present_trail",
	"rain_panic": "_present_rain",
	"goat_stampede": "_present_stampede",
	"wave_wash": "_present_wave",
	"barrel_barrage": "_present_barrage",
	"geyser_burst": "_present_geyser",
	"wind_gust": "_present_wind",
}
## Event type -> animal kind whose sprite plays the event actor.
const ACTOR_KINDS := {
	"parrot_steal_hat": "parrot",
	"coconut_throw": "monkey",
	"mud_trail": "pig",
	"goat_stampede": "goat",
}
## Event type -> [lead key, run key] of the events balance: the effects land lead + run / 2 after the trigger (when
## the stampede or the wave edge reaches the middle). Other types use actor_impact_seconds.
const IMPACT_KEYS := {
	"goat_stampede": ["stampede_lead_seconds", "stampede_run_seconds"],
	"wave_wash": ["", "wave_sweep_seconds"],
}

var _level: LevelBase
var _cfg := {}
var _types := {}
var _active := {}
var _nodes := {}
var _pending: Array = []
var _relocations := {}
var _cells: Array = []
var _cells_ready := false
var _warned := {}
## Queued impacts of multi-impact events: {event_id, type, index, point, spawn_left, impact_left, warning, spawned,
## ring, bubbles}.
var _impacts: Array = []
var _barrage_points := {}
## Entities in a geyser flight: {event_id, uid, entity, proxy, left, pos, process_mode, grabbable}.
var _landings: Array = []
## Index of the impact whose point effects run right now (seeds the geyser landing spots).
var _point_index := 0
## Running wind gusts: {event_id, plan, t, phase, index, leaves, swirl}.
var _winds: Array = []


func _ready() -> void:
	_cfg = Balance.get_section(EVENTS_SECTION)
	_level = get_parent() as LevelBase
	EventBus.event_triggered.connect(_on_event_triggered)
	EventBus.event_ended.connect(_on_event_ended)
	EventBus.level_restarted.connect(_on_level_restarted)


func _exit_tree() -> void:
	stop_all()
	for pair in [[EventBus.event_triggered, _on_event_triggered], [EventBus.event_ended, _on_event_ended],
			[EventBus.level_restarted, _on_level_restarted]]:
		var sig: Signal = pair[0]
		if sig.is_connected(pair[1]):
			sig.disconnect(pair[1])


func _physics_process(delta: float) -> void:
	if not _impacts.is_empty():
		_step_impacts(delta)
	if not _landings.is_empty():
		_step_landings(delta)
	if not _winds.is_empty():
		_step_wind(delta)
	if _pending.is_empty():
		return
	var due: Array = []
	for entry in _pending:
		entry["left"] = float(entry["left"]) - delta
		if entry["left"] <= 0.0:
			due.append(entry)
	for entry in due:
		_pending.erase(entry)
		if _active.has(entry["event_id"]):
			_apply_effects(_active[entry["event_id"]])


# --- Event lifecycle ---------------------------------------------------------------------------------

func _session_entry(event_id: String) -> Dictionary:
	if _level == null or _level.level_session() == null:
		return {}
	for entry in _level.level_session().schedule():
		if String(entry["id"]) == event_id:
			return entry
	return {}


func _on_event_triggered(event_id: String) -> void:
	var entry := _session_entry(event_id)
	if entry.is_empty():
		return
	stop_event(event_id)
	_active[event_id] = entry
	_nodes[event_id] = []
	var present := String(PRESENTATIONS.get(String(entry["type"]), ""))
	if present != "":
		call(present, entry)
	_pending.append({"event_id": event_id, "left": impact_seconds(entry)})


## Seconds from the trigger to the effects of an event entry.
func impact_seconds(entry: Dictionary) -> float:
	if String(entry.get("type", "")) == WIND_TYPE:
		return float(_cfg.get("wind_warning_seconds", 0.0))
	var keys: Array = IMPACT_KEYS.get(String(entry.get("type", "")), [])
	if keys.is_empty():
		return float(_cfg.get("actor_impact_seconds", 0.0))
	var lead := float(_cfg.get(String(keys[0]), 0.0)) if String(keys[0]) != "" else 0.0
	return lead + float(_cfg.get(String(keys[1]), 0.0)) * 0.5


func _on_event_ended(event_id: String) -> void:
	stop_event(event_id)


func _on_level_restarted(_level_id: String) -> void:
	stop_all()


## Stops one event: pending effects, actors, overlays and its surface override.
func stop_event(event_id: String) -> void:
	_active.erase(event_id)
	_pending = _pending.filter(func(e: Dictionary) -> bool: return e["event_id"] != event_id)
	_impacts = _impacts.filter(func(e: Dictionary) -> bool: return e["event_id"] != event_id)
	_barrage_points.erase(event_id)
	_flush_landings(event_id)
	_stop_wind(event_id)
	for node in _nodes.get(event_id, []):
		if is_instance_valid(node):
			node.queue_free()
	_nodes.erase(event_id)
	if _level != null:
		_level.clear_surface_override(event_id)


func stop_all() -> void:
	for event_id in _nodes.keys():
		stop_event(String(event_id))
	_active.clear()
	_pending.clear()
	_impacts.clear()
	_barrage_points.clear()
	_flush_landings("")
	_stop_wind("")


func _apply_effects(entry: Dictionary) -> void:
	_relocations.clear()
	var spec: Dictionary = _event_types().get(String(entry["type"]), {})
	for effect in spec.get("effects", []):
		if POINT_EFFECTS.has(String(effect)):
			continue
		var handler := String(EFFECT_HANDLERS.get(String(effect), ""))
		if handler == "":
			if not _warned.has(effect):
				_warned[effect] = true
				push_warning("EventEffects: unknown effect %s ignored" % effect)
			continue
		call(handler, entry)


func _event_types() -> Dictionary:
	if _types.is_empty():
		_types = LevelDef.load_event_types()["types"]
	return _types


func _rng(entry: Dictionary) -> SeededRng:
	var level_seed := _level.level_def().level_seed if _level.level_def() != null else 0
	return SeededRng.new(level_seed + int(entry.get("index", 0)))


func _track(event_id: String, node: Node) -> void:
	if not _nodes.has(event_id):
		_nodes[event_id] = []
	_nodes[event_id].append(node)


# --- Effects -------------------------------------------------------------------------------------------

func _registry() -> EntityRegistry:
	return _level.entity_registry() if _level != null else null


func _movable(e: Node2D) -> bool:
	var reg := _registry()
	return e.call("is_free") and (reg == null or not reg.is_protected(e))


func _effect_take_worn(entry: Dictionary) -> void:
	var reg := _registry()
	if reg == null:
		return
	var params: Dictionary = entry.get("params", {})
	var centre := _place_of(String(params.get("flee_zone", "")), String(entry["id"]))
	var rng := _rng(entry)
	for item in reg.items():
		if String(item.get("worn_by")) == "" or reg.is_protected(item):
			continue
		item.call("take_off")
		var pos := _free_point_near(centre, float(_cfg.get("flee_drop_radius_px", 0.0)), rng)
		item.call("relocate_to", pos)
		_relocations[String(item.get("uid"))] = pos
		EventBus.fx_anchor.emit(String(item.get("kind")), pos)


## The one wearable a thief grabs: a worn unprotected one, else the castaway's carried one, else one lying free;
## never a protected or flying item, ties broken by uid. Returns null when there is none.
func _steal_target() -> Node2D:
	var reg := _registry()
	if reg == null:
		return null
	var castaway := _level.castaway()
	var carried: Node2D = castaway.get_carried() if castaway != null and castaway.has_method("get_carried") else null
	var best: Node2D = null
	var best_rank := STEAL_ORDER.size()
	for item in reg.items():
		if not item.call("is_wearable") or item.call("is_flying") or reg.is_protected(item):
			continue
		var place := ""
		if String(item.get("worn_by")) != "":
			place = "worn"
		elif item == carried:
			place = "carried"
		elif item.call("is_free"):
			place = "loose"
		var rank := STEAL_ORDER.find(place)
		if rank < 0:
			continue
		if best == null or rank < best_rank or (rank == best_rank and String(item.get("uid")) < String(best.get("uid"))):
			best = item
			best_rank = rank
	return best


func _effect_steal_wearable(entry: Dictionary) -> void:
	var item := _steal_target()
	if item == null:
		return
	var castaway := _level.castaway()
	if String(item.get("worn_by")) != "":
		item.call("take_off")
	elif castaway != null and castaway.has_method("get_carried") and castaway.get_carried() == item:
		castaway.call("drop_carried")
	var params: Dictionary = entry.get("params", {})
	var centre := _place_of(String(params.get("flee_zone", "")), String(entry["id"]))
	var pos := _free_point_near(centre, float(_cfg.get("flee_drop_radius_px", 0.0)), _rng(entry))
	item.call("relocate_to", pos)
	_relocations[String(item.get("uid"))] = pos
	EventBus.fx_anchor.emit(String(item.get("kind")), pos)


func _effect_take_held(_entry: Dictionary) -> void:
	var castaway := _level.castaway() if _level != null else null
	if castaway != null and castaway.has_method("drop_carried"):
		castaway.call("drop_carried")


func _effect_stun_player(entry: Dictionary) -> void:
	var castaway := _level.castaway() if _level != null else null
	if castaway == null or not castaway.has_method("bonk"):
		return
	var params: Dictionary = entry.get("params", {})
	var area := _area_param(params)
	if area != null and not area.contains_point(castaway.global_position):
		return
	var from := _place_of(String(params.get("thrower_zone", params.get("lane", ""))), String(entry["id"]))
	var dir := castaway.global_position - from
	castaway.call("bonk", STUN_CAUSE, dir.normalized() if dir != Vector2.ZERO else Vector2.DOWN)


func _effect_panic_animals(entry: Dictionary) -> void:
	var reg := _registry()
	if reg == null:
		return
	var kind := String(entry.get("params", {}).get("kind", ""))
	var seconds := float(_cfg.get("panic_seconds", 1.0))
	for animal in reg.animals():
		if kind != "" and String(animal.get("kind")) != kind:
			continue
		if not _movable(animal) or animal.get("brain").unreachable:
			continue
		animal.call("panic", seconds)


func _effect_relocate_entities(entry: Dictionary) -> void:
	var reg := _registry()
	if reg == null:
		return
	var params: Dictionary = entry.get("params", {})
	var kind := String(params.get("kind", ""))
	var area := _area_param(params)
	var targets: Array = []
	for e in reg.entities():
		if kind != "":
			if String(e.get("kind")) != kind:
				continue
		elif area != null:
			if not area.contains_point(e.global_position):
				continue
		elif not e.call("is_animal"):
			continue
		if _movable(e):
			targets.append(e)
	targets.sort_custom(func(a: Node, b: Node) -> bool: return String(a.get("uid")) < String(b.get("uid")))
	var rng := _rng(entry)
	var radius := float(_cfg.get("scatter_radius_px", 0.0))
	var avoid: Zone = null
	if kind == "" and area != null:
		radius *= float(params.get("strength", 1.0))
		avoid = area
	for e in targets:
		var centre: Vector2 = e.get("home") if e.get("home") is Vector2 else e.global_position
		if avoid != null:
			centre = e.global_position
		var pos := _free_point_near(centre, radius, rng, avoid)
		e.call("relocate_to", pos)
		_relocations[String(e.get("uid"))] = pos
		EventBus.fx_anchor.emit(String(e.get("kind")), pos)


func _effect_slippery_ground(entry: Dictionary) -> void:
	var area := _level.zone(String(entry.get("params", {}).get("zone", "")))
	if area != null:
		_level.set_surface_override(String(entry["id"]), area, Grabbable.SURFACE_MUD)


## Point effects of one impact at point; relocations of an event's impacts accumulate from its first impact on.
func _apply_point_effects(entry: Dictionary, point: Vector2, index: int) -> void:
	if index == 0:
		_relocations.clear()
	_point_index = index
	var spec: Dictionary = _event_types().get(String(entry["type"]), {})
	for effect in spec.get("effects", []):
		if POINT_EFFECTS.has(String(effect)):
			call(String(EFFECT_HANDLERS[String(effect)]), entry, point)


## Balance value <prefix>_<suffix> of a multi-impact event type (barrage keys for unknown types).
func _ecfg(event_type: String, suffix: String, fallback: float = 0.0) -> float:
	return float(_cfg.get("%s_%s" % [String(IMPACT_PREFIX.get(event_type, "barrage")), suffix], fallback))


func _effect_drop_held_radius(entry: Dictionary, point: Vector2) -> void:
	var castaway := _level.castaway() if _level != null else null
	if castaway == null or not castaway.has_method("knock"):
		return
	var event_type := String(entry.get("type", ""))
	if castaway.global_position.distance_to(point) <= _ecfg(event_type, "radius_px"):
		castaway.call("knock", _ecfg(event_type, "hop_seconds"))


func _effect_knockback_radius(entry: Dictionary, point: Vector2) -> void:
	var reg := _registry()
	if reg == null:
		return
	var radius := _ecfg(String(entry.get("type", "")), "radius_px")
	var targets: Array = []
	for e in reg.entities():
		if (e as Node2D).global_position.distance_to(point) <= radius and _movable(e):
			targets.append(e)
	targets.sort_custom(func(a: Node, b: Node) -> bool: return String(a.get("uid")) < String(b.get("uid")))
	for e in targets:
		var offset: Vector2 = (e as Node2D).global_position - point
		var dir := offset.normalized() if offset != Vector2.ZERO else Vector2.DOWN
		var want := point + dir * (offset.length() + float(_cfg.get("barrage_knock_px", 0.0)))
		var pos := knock_point(want, point, radius)
		e.call("relocate_to", pos)
		_relocations[String(e.get("uid"))] = pos
		EventBus.fx_anchor.emit(String(e.get("kind")), pos)


## The free cell centre (reachable land outside every pen) nearest to want that lies farther than radius from point;
## want itself when there is none.
func knock_point(want: Vector2, point: Vector2, radius: float) -> Vector2:
	var best := want
	var best_d := INF
	for cell in free_cells():
		var c := _level.cell_center(cell)
		if c.distance_to(point) <= radius:
			continue
		var d := c.distance_to(want)
		if d < best_d:
			best_d = d
			best = c
	return best


## The zone named by the zone or lane param, or null.
func _area_param(params: Dictionary) -> Zone:
	var zone_id := String(params.get("zone", params.get("lane", "")))
	return _level.zone(zone_id) if zone_id != "" and _level != null else null


# --- Presentations -------------------------------------------------------------------------------------

func _actor(entry: Dictionary, sprite_scale: float) -> EventActor:
	var kind := String(ACTOR_KINDS.get(String(entry["type"]), ""))
	var actor := EventActor.make(String(EntityDefs.get_animal(kind).get("sprite", "")), sprite_scale)
	actor.name = "Actor_%s" % entry["id"]
	add_child(actor)
	_track(String(entry["id"]), actor)
	return actor


## Parrot: swoops in from the anchor over the wearable it will steal (or the castaway) and off to the flee zone.
func _present_flyover(entry: Dictionary) -> void:
	var event_id := String(entry["id"])
	var start := _anchor_pos(event_id)
	var over := _level.castaway().global_position if _level.castaway() != null else start
	var target := _steal_target()
	if target != null:
		over = target.global_position
	var flee := _place_of(String(entry.get("params", {}).get("flee_zone", "")), event_id)
	var actor := _actor(entry, float(_cfg.get("actor_scale", 1.0)))
	var fly := float(_cfg.get("actor_fly_seconds", 1.0))
	actor.fly_path([start, over, flee], fly * 2.0, float(_cfg.get("actor_height_px", 0.0)))


## Monkey: sits at the thrower zone and lobs coconuts at the castaway; the first one lands at the impact time.
func _present_volley(entry: Dictionary) -> void:
	var event_id := String(entry["id"])
	var params: Dictionary = entry.get("params", {})
	var from := _place_of(String(params.get("thrower_zone", "")), event_id)
	var monkey := _actor(entry, float(_cfg.get("actor_scale", 1.0)))
	monkey.global_position = from
	monkey.reset_physics_interpolation()
	var throws := maxi(1, int(params.get("throws", 1)))
	var coconut_path := String(EntityDefs.get_item(COCONUT_KIND).get("sprite", ""))
	var target := _level.castaway().global_position if _level.castaway() != null else from
	var gap := float(_cfg.get("coconut_throw_gap_seconds", 0.0))
	for i in throws:
		var nut := EventActor.make(coconut_path, float(_cfg.get("coconut_scale", 1.0)))
		nut.name = "Coconut%d_%s" % [i, event_id]
		nut.visible = false
		add_child(nut)
		_track(event_id, nut)
		var aim := target + Vector2((float(i) - float(throws - 1) / 2.0) * float(_cfg.get("coconut_spread_px", 0.0)), 0.0)
		var t := get_tree().create_timer(gap * i, true, true)
		t.timeout.connect(_launch_nut.bind(nut.get_instance_id(), from, aim))


func _launch_nut(nut_id: int, from: Vector2, aim: Vector2) -> void:
	var nut := _live_actor(nut_id)
	if nut == null:
		return
	nut.visible = true
	nut.fly_path([from, aim], float(_cfg.get("actor_impact_seconds", 1.0)), float(_cfg.get("coconut_arc_height", 0.0)))


## Muddy piglet: trots along the mud zone and back while splats cover the slippery ground.
func _present_trail(entry: Dictionary) -> void:
	var event_id := String(entry["id"])
	var area := _level.zone(String(entry.get("params", {}).get("zone", "")))
	var rect := _zone_rect(area) if area != null else Rect2(_anchor_pos(event_id), Vector2.ZERO)
	var mud := _material_color(MUD_MATERIAL)
	mud.a = float(_cfg.get("mud_splat_alpha", 1.0))
	var spacing := maxf(1.0, float(_cfg.get("mud_splat_spacing_px", 1.0)))
	var rng := _rng(entry)
	var y := rect.position.y + spacing / 2.0
	var index := 0
	while y < rect.end.y:
		var x := rect.position.x + spacing / 2.0
		while x < rect.end.x:
			var splat := Sprite2D.new()
			splat.name = "Mud%d_%s" % [index, event_id]
			splat.texture = load(SPLAT_FRAMES % (index % SPLAT_FRAME_COUNT))
			splat.modulate = mud
			splat.scale = Vector2.ONE * float(_cfg.get("mud_splat_scale", 1.0))
			splat.rotation = rng.randf() * TAU
			splat.z_index = -1
			add_child(splat)
			splat.global_position = Vector2(x, y) + Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * spacing / 2.0
			_track(event_id, splat)
			index += 1
			x += spacing
		y += spacing
	var piglet := _actor(entry, float(_cfg.get("piglet_scale", 1.0)))
	piglet.body.modulate = mud.lerp(Color.WHITE, 0.5)
	var left := Vector2(rect.position.x, rect.get_center().y)
	var right := Vector2(rect.end.x, rect.get_center().y)
	if rect.size.y > rect.size.x:
		left = Vector2(rect.get_center().x, rect.position.y)
		right = Vector2(rect.get_center().x, rect.end.y)
	var duration := float(entry["end"]) - float(entry["start"])
	piglet.fly_path([left, right, left], maxf(float(_cfg.get("actor_fly_seconds", 1.0)), duration), 0.0, false)


## Rain: a light blue tint and falling drops over the screen, blended additively (fewer drops with reduced effects).
func _present_rain(entry: Dictionary) -> void:
	var event_id := String(entry["id"])
	var layer := CanvasLayer.new()
	layer.name = "Rain_%s" % event_id
	layer.layer = int(_cfg.get("rain_layer", 1))
	add_child(layer)
	_track(event_id, layer)
	var view := get_viewport_rect().size
	var gradient := Gradient.new()
	var top := ArtPalette.color("water_deep")
	top.a = float(_cfg.get("rain_tint_alpha", 0.0))
	var bottom := ArtPalette.color("water")
	bottom.a = top.a / 2.0
	gradient.colors = PackedColorArray([top, bottom])
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill_from = Vector2(0.5, 0.0)
	tex.fill_to = Vector2(0.5, 1.0)
	var tint := TextureRect.new()
	tint.name = "Tint"
	tint.texture = tex
	tint.stretch_mode = TextureRect.STRETCH_SCALE
	tint.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tint.size = view
	layer.add_child(tint)
	var drops := CPUParticles2D.new()
	drops.name = "Drops"
	drops.texture = load(RAIN_TEXTURE)
	var reduced := FxSettings.read_reduce(_settings_path())
	drops.amount = int(_cfg.get("rain_reduced_amount" if reduced else "rain_particle_amount", 1))
	drops.lifetime = view.y / maxf(1.0, float(_cfg.get("rain_drop_speed", 1.0)))
	drops.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	drops.emission_rect_extents = Vector2(view.x / 2.0, 1.0)
	drops.position = Vector2(view.x / 2.0, 0.0)
	drops.direction = Vector2.DOWN
	drops.spread = 0.0
	drops.gravity = Vector2.ZERO
	drops.initial_velocity_min = float(_cfg.get("rain_drop_speed", 1.0))
	drops.initial_velocity_max = drops.initial_velocity_min
	drops.scale_amount_min = float(_cfg.get("rain_drop_scale", 1.0))
	drops.scale_amount_max = drops.scale_amount_min
	drops.color = ArtPalette.color("water")
	drops.material = _additive_material()
	drops.preprocess = drops.lifetime
	layer.add_child(drops)
	drops.emitting = true


## Goat stampede: a striped warning tint over the lane, then goats charge from the lane end nearest to the event
## anchor to the other end, staggered and spread across the lane, with a dust trail (less dust with reduced effects).
func _present_stampede(entry: Dictionary) -> void:
	var event_id := String(entry["id"])
	var params: Dictionary = entry.get("params", {})
	var area := _area_param(params)
	var rect := _zone_rect(area) if area != null else Rect2(_anchor_pos(event_id), Vector2.ZERO)
	var horizontal := rect.size.x >= rect.size.y
	var length := rect.size.x if horizontal else rect.size.y
	var width := rect.size.y if horizontal else rect.size.x
	var along := Vector2.RIGHT if horizontal else Vector2.DOWN
	var across := Vector2.DOWN if horizontal else Vector2.RIGHT
	var tint := ArtPalette.color("ui_warning")
	tint.a = float(_cfg.get("stampede_tint_alpha", 0.0))
	var clear := tint
	clear.a = 0.0
	var stripe := maxi(1, int(_cfg.get("stampede_stripe_px", 1)))
	var telegraph := Sprite2D.new()
	telegraph.name = "Telegraph_%s" % event_id
	telegraph.texture = _gradient_texture([tint, clear], Vector2i(stripe * 2, stripe), Vector2.RIGHT, true)
	telegraph.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	telegraph.region_enabled = true
	telegraph.region_rect = Rect2(Vector2.ZERO, Vector2(length, width))
	telegraph.rotation = 0.0 if horizontal else PI * 0.5
	telegraph.z_index = -1
	add_child(telegraph)
	telegraph.global_position = rect.get_center()
	_track(event_id, telegraph)
	var start := rect.position + across * width * 0.5
	var finish := start + along * length
	var anchor := _anchor_pos(event_id)
	if finish.distance_to(anchor) < start.distance_to(anchor):
		var swap := start
		start = finish
		finish = swap
	var goats := maxi(1, int(params.get("goats", _cfg.get("stampede_goat_count", 1))))
	var lead := float(_cfg.get("stampede_lead_seconds", 0.0))
	var gap := float(_cfg.get("stampede_goat_gap_seconds", 0.0))
	var spread := float(_cfg.get("stampede_spread_px", 0.0))
	for i in goats:
		var goat := _actor(entry, float(_cfg.get("actor_scale", 1.0)))
		goat.name = "Goat%d_%s" % [i, event_id]
		var shift := across * (float(i) - float(goats - 1) * 0.5) * spread
		goat.global_position = start + shift
		goat.reset_physics_interpolation()
		var t := get_tree().create_timer(lead + gap * i, true, true)
		t.timeout.connect(_launch_goat.bind(goat.get_instance_id(), start + shift, finish + shift))
	var dust := _particles("Dust_%s" % event_id, DUST_TEXTURE, "stampede_dust_amount", "stampede_dust_reduced_amount")
	dust.lifetime = float(_cfg.get("stampede_run_seconds", 1.0)) * 0.5
	dust.emission_rect_extents = rect.size * 0.5
	dust.position = rect.get_center()
	dust.color = ArtPalette.color("sand")
	dust.scale_amount_min = float(_cfg.get("stampede_dust_scale", 1.0))
	dust.scale_amount_max = dust.scale_amount_min
	add_child(dust)
	_track(event_id, dust)
	dust.emitting = true


func _launch_goat(goat_id: int, from: Vector2, to: Vector2) -> void:
	var goat := _live_actor(goat_id)
	if goat == null:
		return
	goat.fly_path([from, to], float(_cfg.get("stampede_run_seconds", 1.0)), 0.0)


## Barrel barrage: barrels roll off the wreck (the event anchor) one after another; a ring grows on the ground where
## each one will land and the barrel lands on it barrage_warning_seconds later. Impacts run on the physics clock.
func _present_barrage(entry: Dictionary) -> void:
	var event_id := String(entry["id"])
	var points := barrage_points_for(entry)
	_barrage_points[event_id] = points
	var gap := float(_cfg.get("barrage_gap_seconds", 0.0))
	var warning := float(_cfg.get("barrage_warning_seconds", 0.0))
	for i in points.size():
		_impacts.append({"event_id": event_id, "type": String(entry["type"]), "index": i, "point": points[i],
				"spawn_left": gap * i, "impact_left": gap * i + warning, "warning": warning, "spawned": false,
				"ring": null, "bubbles": null})
	_step_impacts(0.0)


## Seeded landing points of a barrage entry: centres of free cells inside the zone param, drawn without replacement
## and at least barrage_min_spacing_px apart while the candidates allow it; the count is the barrels param or
## barrage_barrel_count.
func barrage_points_for(entry: Dictionary) -> Array:
	var params: Dictionary = entry.get("params", {})
	var count := maxi(1, int(params.get("barrels", _cfg.get("barrage_barrel_count", 1))))
	return _seeded_zone_points(entry, count, float(_cfg.get("barrage_min_spacing_px", 0.0)))


## Seeded free cell centres inside the zone param of entry, drawn without replacement and at least spacing apart
## while the candidates allow it ([] with a warning when the zone has no free cell).
func _seeded_zone_points(entry: Dictionary, count: int, spacing: float) -> Array:
	var params: Dictionary = entry.get("params", {})
	var area := _level.zone(String(params.get("zone", ""))) if _level != null else null
	var pool: Array = []
	if area != null:
		for cell in free_cells():
			var c := _level.cell_center(cell)
			if area.contains_point(c):
				pool.append(c)
	if pool.is_empty():
		push_warning("EventEffects: %s %s has no landing cells" % [entry.get("type", ""), entry.get("id", "")])
		return []
	var rng := _rng(entry)
	var chosen: Array = []
	var rejected: Array = []
	while chosen.size() < count and not pool.is_empty():
		var c: Vector2 = pool[rng.randi_range(0, pool.size() - 1)]
		pool.erase(c)
		if chosen.any(func(p: Vector2) -> bool: return p.distance_to(c) < spacing):
			rejected.append(c)
		else:
			chosen.append(c)
	while chosen.size() < count and not rejected.is_empty():
		chosen.append(rejected.pop_front())
	return chosen


func _step_impacts(delta: float) -> void:
	var due: Array = []
	for imp in _impacts:
		var geyser := String(imp.get("type", "")) == GEYSER_TYPE
		var warning := maxf(float(imp.get("warning", _cfg.get("barrage_warning_seconds", 1.0))), MIN_SECONDS)
		imp["spawn_left"] = float(imp["spawn_left"]) - delta
		imp["impact_left"] = float(imp["impact_left"]) - delta
		if not imp["spawned"] and float(imp["spawn_left"]) <= 0.0:
			imp["spawned"] = true
			if geyser:
				_spawn_vent_telegraph(imp)
			else:
				_spawn_barrel(imp)
		if imp["spawned"]:
			_update_ring(imp, warning)
		if float(imp["impact_left"]) <= 0.0:
			due.append(imp)
	for imp in due:
		_impacts.erase(imp)
		if String(imp.get("type", "")) == GEYSER_TYPE:
			_erupt(imp)
		else:
			_impact(imp)


func _spawn_barrel(imp: Dictionary) -> void:
	var event_id := String(imp["event_id"])
	var index := int(imp["index"])
	var point: Vector2 = imp["point"]
	var radius := float(_cfg.get("barrage_radius_px", 0.0))
	var shadow := ArtPalette.color("shadow")
	shadow.a = 0.5
	var band := ArtPalette.color("ui_warning")
	var rim := ArtPalette.outline_color()
	var gradient := Gradient.new()
	# A dark rim outside the warning band keeps the ring readable on light sand (contrast above 3:1).
	gradient.offsets = PackedFloat32Array([0.0, 0.58, 0.72, 0.82, 0.86, 0.95, 1.0])  # balance-exempt: ring gradient stops
	gradient.colors = PackedColorArray([Color(shadow, 0.0), shadow, band, band, rim, rim, Color(rim, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = maxi(2, int(radius * 2.0))
	tex.height = tex.width
	var ring := Sprite2D.new()
	ring.name = "Ring%d_%s" % [index, event_id]
	ring.texture = tex
	ring.z_index = -1
	add_child(ring)
	ring.global_position = point
	_track(event_id, ring)
	imp["ring"] = ring
	var barrel := EventActor.make(BARREL_TEXTURE, float(_cfg.get("barrage_barrel_scale", 1.0)))
	barrel.name = "Barrel%d_%s" % [index, event_id]
	add_child(barrel)
	_track(event_id, barrel)
	var start := _anchor_pos(event_id)
	barrel.global_position = start
	barrel.reset_physics_interpolation()
	barrel.fly_path([start, point], maxf(float(imp["impact_left"]), 0.0), float(_cfg.get("barrage_arc_height", 0.0)))


## Grows the ring from barrage_ring_start_share to the full radius over the warning and fades it in; it pulses in
## the last barrage_ring_pulse_seconds unless effects are reduced.
func _update_ring(imp: Dictionary, warning: float) -> void:
	var ring := imp["ring"] as Sprite2D
	if ring == null or not is_instance_valid(ring):
		return
	var event_type := String(imp.get("type", ""))
	var share := clampf(1.0 - float(imp["impact_left"]) / warning, 0.0, 1.0)
	var start := _ecfg(event_type, "ring_start_share")
	ring.scale = Vector2.ONE * lerpf(start, 1.0, share)
	var alpha := lerpf(_ecfg(event_type, "ring_alpha_min", 1.0), _ecfg(event_type, "ring_alpha_max", 1.0), share)
	var pulse := _ecfg(event_type, "ring_pulse_seconds")
	if float(imp["impact_left"]) < pulse and not FxSettings.read_reduce(_settings_path()):
		alpha *= 0.5 + 0.5 * absf(cos(PI * 2.0 * float(imp["impact_left"]) / maxf(pulse, MIN_SECONDS)))
	ring.modulate.a = alpha


## One landing: the ring goes, the castaway in reach drops his load, things in reach are knocked away, then the
## impact signal (KLONK sound and popup) and a one-shot dust burst.
func _impact(imp: Dictionary) -> void:
	var event_id := String(imp["event_id"])
	var ring := imp["ring"] as Node
	if ring != null and is_instance_valid(ring):
		ring.queue_free()
	if not _active.has(event_id):
		return
	impact_at(_active[event_id], imp["point"], int(imp["index"]))


## Runs the point effects of entry at point, emits event_impact and bursts dust (the impact half; public for tests).
func impact_at(entry: Dictionary, point: Vector2, index: int = 0) -> void:
	var event_id := String(entry["id"])
	_apply_point_effects(entry, point, index)
	EventBus.event_impact.emit(event_id, String(entry["type"]), point)
	var dust := _particles("Dust%d_%s" % [index, event_id], DUST_TEXTURE, "barrage_puff_amount",
			"barrage_puff_reduced_amount")
	dust.one_shot = true
	dust.explosiveness = 1.0
	dust.lifetime = float(_cfg.get("barrage_puff_lifetime", 1.0))
	dust.emission_rect_extents = Vector2.ONE * float(_cfg.get("barrage_radius_px", 0.0)) * 0.5
	dust.direction = Vector2.UP
	dust.spread = 180.0  # balance-exempt: all directions
	dust.initial_velocity_min = float(_cfg.get("barrage_radius_px", 0.0))
	dust.initial_velocity_max = dust.initial_velocity_min * 2.0
	dust.color = ArtPalette.color("sand")
	add_child(dust)
	dust.global_position = point
	_track(event_id, dust)
	dust.emitting = true


# --- Geyser burst ----------------------------------------------------------------------------------

## Geyser burst: the vents drawn for the event bubble one after another; a double ring marks each vent and it
## erupts geyser_warning_seconds later. Impacts and landings run on the physics clock.
func _present_geyser(entry: Dictionary) -> void:
	var event_id := String(entry["id"])
	var points := geyser_points_for(entry)
	_barrage_points[event_id] = points
	var gap := float(_cfg.get("geyser_gap_seconds", 0.0))
	var warning := float(_cfg.get("geyser_warning_seconds", 0.0))
	for i in points.size():
		_impacts.append({"event_id": event_id, "type": GEYSER_TYPE, "index": i, "point": points[i],
				"spawn_left": gap * i, "impact_left": gap * i + warning, "warning": warning, "spawned": false,
				"ring": null, "bubbles": null})
	_step_impacts(0.0)


## GeyserVent nodes of the level, sorted by node path.
func vents() -> Array:
	var out: Array = []
	if _level == null or not is_inside_tree():
		return out
	for node in get_tree().get_nodes_in_group(GeyserVent.GROUP):
		if node is Node2D and _level.is_ancestor_of(node):
			out.append(node)
	out.sort_custom(func(a: Node, b: Node) -> bool: return String(a.get_path()) < String(b.get_path()))
	return out


## Seeded vent points of a geyser entry: the GeyserVents inside the zone param, drawn without replacement; the
## count is the bursts param or geyser_burst_count (at most the vent count). Without a vent in the zone it falls
## back to seeded free cells of the zone.
func geyser_points_for(entry: Dictionary) -> Array:
	var params: Dictionary = entry.get("params", {})
	var count := maxi(1, int(params.get("bursts", _cfg.get("geyser_burst_count", 1))))
	var area := _level.zone(String(params.get("zone", ""))) if _level != null else null
	var pool: Array = []
	if area != null:
		for vent in vents():
			if area.contains_point((vent as Node2D).global_position):
				pool.append((vent as Node2D).global_position)
	if pool.is_empty():
		return _seeded_zone_points(entry, count, float(_cfg.get("geyser_vent_clear_px", 0.0)))
	var rng := _rng(entry)
	var chosen: Array = []
	while chosen.size() < count and not pool.is_empty():
		chosen.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return chosen


## Outline-only ring texture: transparent centre, a light inner band and a dark outer band (readable on moss and
## stone alike).
func _geyser_ring_texture(radius: float) -> GradientTexture2D:
	var inner := ArtPalette.color("geyser_ring_inner")
	var outer := ArtPalette.color("geyser_ring_outer")
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.66, 0.72, 0.82, 0.86, 0.95, 1.0])  # balance-exempt: ring gradient stops
	gradient.colors = PackedColorArray([Color(inner, 0.0), Color(inner, 0.0), inner, inner, outer, outer,
			Color(outer, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = maxi(2, int(radius * 2.0))
	tex.height = tex.width
	return tex


## The warning on one vent: a growing double ring and rising bubbles (fewer with reduced effects).
func _spawn_vent_telegraph(imp: Dictionary) -> void:
	var event_id := String(imp["event_id"])
	var index := int(imp["index"])
	var point: Vector2 = imp["point"]
	var radius := float(_cfg.get("geyser_radius_px", 0.0))
	var ring := Sprite2D.new()
	ring.name = "Ring%d_%s" % [index, event_id]
	ring.texture = _geyser_ring_texture(radius)
	ring.z_index = -1
	add_child(ring)
	ring.global_position = point
	_track(event_id, ring)
	imp["ring"] = ring
	var bubbles := _particles("Bubbles%d_%s" % [index, event_id], RAIN_TEXTURE, "geyser_bubble_amount",
			"geyser_bubble_reduced_amount")
	bubbles.lifetime = float(_cfg.get("geyser_bubble_lifetime", 1.0))
	bubbles.emission_rect_extents = Vector2.ONE * radius * float(_cfg.get("geyser_bubble_spread_share", 0.5))
	bubbles.direction = Vector2.UP
	bubbles.spread = 25.0  # balance-exempt: bubble cone
	bubbles.initial_velocity_min = radius * 0.5
	bubbles.initial_velocity_max = radius
	bubbles.scale_amount_min = float(_cfg.get("geyser_bubble_scale", 0.5)) * 0.5
	bubbles.scale_amount_max = float(_cfg.get("geyser_bubble_scale", 0.5))
	bubbles.color = ArtPalette.color("spring_steam")
	bubbles.material = _additive_material()
	add_child(bubbles)
	bubbles.global_position = point
	_track(event_id, bubbles)
	bubbles.emitting = true
	imp["bubbles"] = bubbles


## One eruption: ring and bubbles go, the castaway in reach drops his load and hops, things on the vent fly off,
## then the impact signal (whoosh sound, puff and popup) and a one-shot steam column.
func _erupt(imp: Dictionary) -> void:
	var event_id := String(imp["event_id"])
	for key in ["ring", "bubbles"]:
		var node: Variant = imp[key]
		if node != null and is_instance_valid(node):
			(node as Node).queue_free()
	if not _active.has(event_id):
		return
	erupt_at(_active[event_id], imp["point"], int(imp["index"]))


## Runs the point effects of a geyser entry at point, emits event_impact and blows the steam column (public for tests).
func erupt_at(entry: Dictionary, point: Vector2, index: int = 0) -> void:
	var event_id := String(entry["id"])
	_apply_point_effects(entry, point, index)
	EventBus.event_impact.emit(event_id, String(entry["type"]), point)
	var steam := _particles("Steam%d_%s" % [index, event_id], STEAM_TEXTURE, "geyser_steam_amount",
			"geyser_steam_reduced_amount")
	var lifetime := maxf(float(_cfg.get("geyser_steam_lifetime", 1.0)), MIN_SECONDS)
	steam.one_shot = true
	steam.explosiveness = float(_cfg.get("geyser_steam_explosiveness", 1.0))
	steam.lifetime = lifetime
	steam.emission_rect_extents = Vector2(float(_cfg.get("geyser_radius_px", 0.0)) * float(_cfg.get("geyser_steam_width_share", 0.5)),
			float(_cfg.get("geyser_steam_depth_px", 1.0)))
	steam.direction = Vector2.UP
	steam.spread = 10.0  # balance-exempt: narrow column
	steam.initial_velocity_min = float(_cfg.get("geyser_steam_height_px", 0.0)) / lifetime
	steam.initial_velocity_max = steam.initial_velocity_min * float(_cfg.get("geyser_steam_speed_spread", 1.0))
	steam.scale_amount_min = float(_cfg.get("geyser_steam_scale", 0.5)) * 0.5
	steam.scale_amount_max = float(_cfg.get("geyser_steam_scale", 0.5))
	var ramp := Gradient.new()
	var white := ArtPalette.color("spring_steam")
	ramp.colors = PackedColorArray([Color(white, float(_cfg.get("geyser_steam_alpha", 1.0))), Color(white, 0.0)])
	steam.color_ramp = ramp
	steam.z_index = 1
	add_child(steam)
	steam.global_position = point
	_track(event_id, steam)
	steam.emitting = true


## Launches the free, unprotected entities within geyser_radius_px of point: each gets a seeded landing spot at once
## (logic state), its own sprite hides and a proxy flies the arc; it shows again on landing. Seed: level seed +
## event index * 100 + impact index.
func _effect_launch_radius(entry: Dictionary, point: Vector2) -> void:
	var reg := _registry()
	if reg == null:
		return
	var radius := float(_cfg.get("geyser_radius_px", 0.0))
	var flying := {}
	for landing in _landings:
		flying[String(landing["uid"])] = true
	var targets: Array = []
	for e in reg.entities():
		if flying.has(String(e.get("uid"))):
			continue
		if (e as Node2D).global_position.distance_to(point) <= radius and _movable(e):
			targets.append(e)
	targets.sort_custom(func(a: Node, b: Node) -> bool: return String(a.get("uid")) < String(b.get("uid")))
	var level_seed := _level.level_def().level_seed if _level.level_def() != null else 0
	var rng := SeededRng.new(level_seed + int(entry.get("index", 0)) * 100 + _point_index)  # balance-exempt: seed stride per event
	var taken: Array = []
	for e in targets:
		var pos := landing_point(point, rng, taken)
		taken.append(pos)
		e.call("relocate_to", pos)
		_relocations[String(e.get("uid"))] = pos
		_start_flight(String(entry["id"]), e, point, pos)


## A seeded free cell centre (reachable land outside every pen) between geyser_land_min_px and geyser_land_max_px from
## point, outside every zone, at least geyser_vent_clear_px from every vent and not in taken; the nearest such cell
## at any distance when the ring has none; point itself when no cell qualifies.
func landing_point(point: Vector2, rng: SeededRng, taken: Array = []) -> Vector2:
	var lo := float(_cfg.get("geyser_land_min_px", 0.0))
	var hi := float(_cfg.get("geyser_land_max_px", 0.0))
	var clear := float(_cfg.get("geyser_vent_clear_px", 0.0))
	var vent_points: Array = vents().map(func(v: Node2D) -> Vector2: return v.global_position)
	var zones: Array = _level.get_node("Zones").get_children().filter(func(z: Node) -> bool: return z is Zone)
	var ring: Array = []
	var best := point
	var best_d := INF
	for cell in free_cells():
		var c := _level.cell_center(cell)
		if vent_points.any(func(v: Vector2) -> bool: return v.distance_to(c) < clear):
			continue
		if zones.any(func(z: Zone) -> bool: return z.contains_point(c)):
			continue
		if taken.any(func(t: Vector2) -> bool: return t.distance_to(c) < 1.0):
			continue
		var d := c.distance_to(point)
		if d >= lo and d <= hi:
			ring.append(c)
		if d < best_d:
			best_d = d
			best = c
	if ring.is_empty():
		return best
	return ring[rng.randi_range(0, ring.size() - 1)]


## Hides e (sprite, physics, grab) for the flight and sends a proxy with its sprite along the arc.
func _start_flight(event_id: String, e: Node2D, from: Vector2, to: Vector2) -> void:
	var kind := String(e.get("kind"))
	var def: Dictionary = EntityDefs.get_animal(kind) if e.call("is_animal") else EntityDefs.get_item(kind)
	var flight := float(_cfg.get("geyser_flight_seconds", 1.0))
	var proxy := EventActor.make(String(def.get("sprite", "")), float(def.get("sprite_scale", 1.0)))
	proxy.name = "Fly%s_%s" % [e.get("uid"), event_id]
	add_child(proxy)
	_track(event_id, proxy)
	proxy.fly_path([from, to], flight, float(_cfg.get("geyser_arc_height", 0.0)))
	var grabbable := e.is_in_group(Grabbable.GROUP)
	_landings.append({"event_id": event_id, "uid": String(e.get("uid")), "entity": e, "proxy": proxy,
			"left": flight, "pos": to, "process_mode": e.process_mode, "grabbable": grabbable})
	e.visible = false
	e.process_mode = Node.PROCESS_MODE_DISABLED
	if grabbable:
		e.remove_from_group(Grabbable.GROUP)


func _step_landings(delta: float) -> void:
	var due: Array = []
	for landing in _landings:
		landing["left"] = float(landing["left"]) - delta
		if float(landing["left"]) <= 0.0:
			due.append(landing)
	for landing in due:
		_landings.erase(landing)
		var e := _restore(landing)
		if e == null:
			continue
		if e.has_method("fx_squash"):
			e.call("fx_squash", float(_cfg.get("geyser_land_squash_x", 1.0)), float(_cfg.get("geyser_land_squash_y", 1.0)),
					float(_cfg.get("geyser_land_squash_seconds", 0.0)))
		EventBus.fx_anchor.emit(String(e.get("kind")), e.global_position)


## Shows a flying entity again and gives back its physics and grab; returns it, or null once it is gone.
func _restore(landing: Dictionary) -> Node2D:
	var proxy: Variant = landing["proxy"]
	if proxy != null and is_instance_valid(proxy):
		(proxy as Node).queue_free()
	var e: Variant = landing["entity"]
	if e == null or not is_instance_valid(e):
		return null
	var node := e as Node2D
	node.visible = true
	node.process_mode = int(landing["process_mode"])
	if bool(landing["grabbable"]) and not node.is_in_group(Grabbable.GROUP):
		node.add_to_group(Grabbable.GROUP)
	return node


## Lands every flight of event_id ("" = all) at once (event end, restart, leaving the level).
func _flush_landings(event_id: String) -> void:
	var keep: Array = []
	for landing in _landings:
		if event_id == "" or landing["event_id"] == event_id:
			_restore(landing)
		else:
			keep.append(landing)
	_landings = keep

# --- Wind gust -------------------------------------------------------------------------------------

## Wind gust: every gust of the seeded plan (WindGust) first shows its direction (banners lean, leaves drift, HUD
## chip with the compass word) for wind_warning_seconds, then pushes the castaway, loose animals and loose items along
## it for wind_push_seconds with a whoosh and swirling leaves. Runs on the physics clock.
func _present_wind(entry: Dictionary) -> void:
	var event_id := String(entry["id"])
	var plan := WindGust.plan(entry.get("params", {}), _cfg, _rng(entry))
	var layer := CanvasLayer.new()
	layer.name = "Wind_%s" % event_id
	layer.layer = int(_cfg.get("wind_layer", 1))
	add_child(layer)
	_track(event_id, layer)
	var view := get_viewport_rect().size
	var leaves := _particles("Leaves", LEAF_TEXTURE, "wind_leaf_amount", "wind_leaf_reduced_amount")
	leaves.lifetime = float(_cfg.get("wind_leaf_lifetime", 1.0))
	leaves.emission_rect_extents = view * 0.5
	leaves.position = view * 0.5
	leaves.spread = 12.0  # balance-exempt: leaf cone
	leaves.angle_min = -180.0  # balance-exempt: any start angle
	leaves.angle_max = 180.0  # balance-exempt: any start angle
	leaves.angular_velocity_min = -240.0  # balance-exempt: tumbling leaves
	leaves.angular_velocity_max = 240.0  # balance-exempt: tumbling leaves
	leaves.scale_amount_min = float(_cfg.get("wind_leaf_scale", 1.0)) * 0.5
	leaves.scale_amount_max = float(_cfg.get("wind_leaf_scale", 1.0))
	layer.add_child(leaves)
	var swirl := _particles("Swirl", STEAM_TEXTURE, "wind_swirl_amount", "wind_swirl_reduced_amount")
	swirl.lifetime = float(_cfg.get("wind_leaf_lifetime", 1.0)) * 0.5
	swirl.emission_rect_extents = view * 0.5
	swirl.position = view * 0.5
	swirl.spread = 20.0  # balance-exempt: swirl cone
	swirl.angular_velocity_min = -180.0  # balance-exempt: swirling puffs
	swirl.angular_velocity_max = 180.0  # balance-exempt: swirling puffs
	swirl.scale_amount_min = float(_cfg.get("wind_swirl_scale", 1.0)) * 0.5
	swirl.scale_amount_max = float(_cfg.get("wind_swirl_scale", 1.0))
	swirl.color = Color(1.0, 1.0, 1.0, float(_cfg.get("wind_swirl_alpha", 1.0)))
	swirl.emitting = false
	layer.add_child(swirl)
	_winds.append({"event_id": event_id, "plan": plan, "t": 0.0, "phase": "", "index": -1, "leaves": leaves,
			"swirl": swirl})
	_step_wind(0.0)


func _step_wind(delta: float) -> void:
	for w in _winds.duplicate():
		w["t"] = float(w["t"]) + delta
		var ph := WindGust.phase_at(w["plan"], float(w["t"]))
		if String(ph["phase"]) != String(w["phase"]) or int(ph["index"]) != int(w["index"]):
			_enter_wind_phase(w, String(ph["phase"]), int(ph["index"]))
		if String(w["phase"]) == WindGust.PHASE_PUSH and delta > 0.0:
			var gust: Dictionary = w["plan"][int(w["index"])]
			push_entities((gust["dir"] as Vector2) * float(_cfg.get("wind_drift_speed", 0.0)) * delta)
		_keep_wind_cue(w)


func _enter_wind_phase(w: Dictionary, phase: String, index: int) -> void:
	var event_id := String(w["event_id"])
	var was_push := String(w["phase"]) == WindGust.PHASE_PUSH
	w["phase"] = phase
	w["index"] = index
	var castaway := _level.castaway() if _level != null else null
	if was_push and castaway != null and castaway.has_method("clear_wind"):
		castaway.call("clear_wind", event_id)
	var leaves := w["leaves"] as CPUParticles2D
	var swirl := w["swirl"] as CPUParticles2D
	if phase == WindGust.PHASE_WARNING or phase == WindGust.PHASE_PUSH:
		var gust: Dictionary = w["plan"][index]
		var dir: Vector2 = gust["dir"]
		var push := phase == WindGust.PHASE_PUSH
		for banner in banners():
			banner.call("lean", dir, 1.0 if push else float(_cfg.get("wind_banner_warning_share", 0.5)))
		_aim_particles(leaves, dir, float(_cfg.get("wind_leaf_speed" if push else "wind_leaf_warning_speed", 0.0)), true)
		_aim_particles(swirl, dir, float(_cfg.get("wind_swirl_speed", 0.0)), push)
		var hud := _level.hud() if _level != null else null
		var args := {"dir": {"key": WIND_DIR_KEY % String(gust["dir_name"])}}
		if hud != null:
			hud.show_event_cue(WIND_GUST_KEY if push else WIND_WARNING_KEY, args, WIND_ARROW, dir.angle(), false)
		if push:
			var at := castaway.global_position if castaway != null else _anchor_pos(event_id)
			EventBus.event_impact.emit(event_id, WIND_TYPE, at)
			if castaway != null and castaway.has_method("set_wind"):
				castaway.call("set_wind", event_id, dir * float(_cfg.get("wind_drift_speed", 0.0)))
		return
	_aim_particles(leaves, Vector2.ZERO, 0.0, false)
	_aim_particles(swirl, Vector2.ZERO, 0.0, false)
	_calm_if_still()


## Shows the wind chip again once a cue that blocked it (another event's warning) has gone.
func _keep_wind_cue(w: Dictionary) -> void:
	var phase := String(w["phase"])
	if phase != WindGust.PHASE_WARNING and phase != WindGust.PHASE_PUSH:
		return
	var hud := _level.hud() if _level != null else null
	if hud == null or hud.current_cue_key() != "":
		return
	var gust: Dictionary = w["plan"][int(w["index"])]
	var args := {"dir": {"key": WIND_DIR_KEY % String(gust["dir_name"])}}
	hud.show_event_cue(WIND_GUST_KEY if phase == WindGust.PHASE_PUSH else WIND_WARNING_KEY, args, WIND_ARROW,
			(gust["dir"] as Vector2).angle(), false)


func _aim_particles(p: CPUParticles2D, dir: Vector2, speed: float, on: bool) -> void:
	if p == null or not is_instance_valid(p):
		return
	if on:
		p.direction = dir
		p.initial_velocity_min = speed * 0.5
		p.initial_velocity_max = speed
	p.emitting = on


## Calms the banners and hides the wind chip when no gust warns or pushes any more.
func _calm_if_still() -> void:
	for w in _winds:
		if String(w["phase"]) == WindGust.PHASE_WARNING or String(w["phase"]) == WindGust.PHASE_PUSH:
			return
	for banner in banners():
		banner.call("calm")
	var hud := _level.hud() if _level != null else null
	if hud != null:
		hud.hide_event_cue()


## Ends the gusts of event_id ("" = all): drift off, banners calm, chip hidden (the nodes go with the event).
func _stop_wind(event_id: String) -> void:
	var castaway := _level.castaway() if _level != null else null
	var keep: Array = []
	for w in _winds:
		if event_id == "" or w["event_id"] == event_id:
			if castaway != null and castaway.has_method("clear_wind"):
				castaway.call("clear_wind", String(w["event_id"]))
		else:
			keep.append(w)
	var had := keep.size() != _winds.size()
	_winds = keep
	if event_id == "" and castaway != null and castaway.has_method("clear_all_wind"):
		castaway.call("clear_all_wind")
	if had or event_id == "":
		_calm_if_still()


## The push is continuous and runs from the wind timeline; the one-shot effect pass has nothing left to do.
func _effect_wind_push(_entry: Dictionary) -> void:
	pass


## Moves every free, unprotected, grounded entity by step (uid order) unless the target point is blocked (water,
## rock, prop, bound) or the move would change which goal zones hold it; a blocked entity stays put (public for tests).
func push_entities(step: Vector2) -> void:
	var reg := _registry()
	if reg == null or step == Vector2.ZERO:
		return
	var targets: Array = []
	for e in reg.entities():
		if not _movable(e) or e.call("is_flying"):
			continue
		if e.has_method("is_hopping") and e.call("is_hopping"):
			continue
		targets.append(e)
	targets.sort_custom(func(a: Node, b: Node) -> bool: return String(a.get("uid")) < String(b.get("uid")))
	var goal := goal_zones()
	for e in targets:
		var pos := (e as Node2D).global_position
		var to := pos + step
		if not wind_point_ok(to):
			continue
		if _zones_holding(goal, to) != _zones_holding(goal, pos):
			continue
		e.call("wind_push", step)


## True when a pushed entity may stand at pos: a land cell and no water, rock, prop or bound within
## wind_clearance_px.
func wind_point_ok(pos: Vector2) -> bool:
	if _level == null or not _level.is_land_cell(_level.cell_of(pos)):
		return false
	var circle := CircleShape2D.new()
	circle.radius = float(_cfg.get("wind_clearance_px", 1.0))
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.transform = Transform2D(0.0, pos)
	query.collision_mask = PhysicsLayers.WORLD_SOLID | PhysicsLayers.WATER | PhysicsLayers.BOUNDS
	return get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()


## Goal zones of the level: pens (contains) and every zone named by an in_zone condition of its tasks.
func goal_zones() -> Array:
	var out: Array = []
	if _level == null:
		return out
	var ids := {}
	if _level.level_def() != null:
		for task in _level.level_def().tasks:
			for cond in task.get("conditions", []):
				if String(cond.get("type", "")) == "in_zone":
					ids[String(cond.get("zone", ""))] = true
	for z in _level.get_node("Zones").get_children():
		if z is Zone and ((z as Zone).contains or ids.has(String((z as Zone).zone_id))):
			out.append(z)
	return out


static func _zones_holding(zones: Array, pos: Vector2) -> Array:
	var out: Array = []
	for z in zones:
		if (z as Zone).contains_point(pos):
			out.append(z)
	return out


## WindBanner nodes of the level, sorted by node path.
func banners() -> Array:
	var out: Array = []
	if _level == null or not is_inside_tree():
		return out
	for node in get_tree().get_nodes_in_group(WindBanner.GROUP):
		if node is Node2D and _level.is_ancestor_of(node):
			out.append(node)
	out.sort_custom(func(a: Node, b: Node) -> bool: return String(a.get_path()) < String(b.get_path()))
	return out

## The actor behind an instance id, or null once it is freed or queued for deletion (timers outlive actors).
func _live_actor(id: int) -> EventActor:
	var obj := instance_from_id(id)
	if obj == null or not is_instance_valid(obj) or obj.is_queued_for_deletion():
		return null
	return obj as EventActor


## Rectangle-emitting particles with the full or the reduced amount of the balance (reduce effects toggle).
func _particles(node_name: String, texture_path: String, full_key: String, reduced_key: String) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.name = node_name
	p.texture = load(texture_path)
	if texture_path.begins_with(PARTICLE_PACK_DIR):
		p.material = _additive_material()
	var reduced := FxSettings.read_reduce(_settings_path())
	p.amount = maxi(1, int(_cfg.get(reduced_key if reduced else full_key, 1)))
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.gravity = Vector2.ZERO
	return p


## Additive blending for the particle pack textures, which are white on an opaque black background: the black adds
## nothing, so only the tinted shape shows (without it every particle is a black square with a ring, QA-5).
static func _additive_material() -> CanvasItemMaterial:
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return additive


## A gradient texture of size along dir; hard switches the colours without blending (stripes).
static func _gradient_texture(colors: Array, size: Vector2i, dir: Vector2, hard: bool) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray(colors)
	if hard:
		gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.width = maxi(1, size.x)
	tex.height = maxi(1, size.y)
	tex.fill_from = Vector2(0.5, 0.5) - dir * 0.5
	tex.fill_to = Vector2(0.5, 0.5) + dir * 0.5
	return tex


## Big wave: a water band with a foam edge sweeps over the zone from its sea side (the side nearest to the level
## bounds) and retreats again; foam particles ride the edge (fewer with reduced effects).
func _present_wave(entry: Dictionary) -> void:
	var event_id := String(entry["id"])
	var area := _area_param(entry.get("params", {}))
	var rect := _zone_rect(area) if area != null else Rect2(_anchor_pos(event_id), Vector2.ZERO)
	var into := _sea_side(rect)
	var wave := Node2D.new()
	wave.name = "Wave_%s" % event_id
	add_child(wave)
	_track(event_id, wave)
	var deep := ArtPalette.color("water_deep")
	deep.a = float(_cfg.get("wave_tint_alpha", 0.0))
	var light := ArtPalette.color("water")
	light.a = deep.a
	var band := Sprite2D.new()
	band.name = "Band"
	band.centered = false
	band.texture = _gradient_texture([deep, light], Vector2i(2, 2), into, false)
	wave.add_child(band)
	var foam_px := float(_cfg.get("wave_foam_width_px", 1.0))
	var edge := Sprite2D.new()
	edge.name = "Foam"
	var white := Color.WHITE
	var fade := Color(1.0, 1.0, 1.0, 0.0)
	edge.texture = _gradient_texture([fade, white, fade], Vector2i(2, 2), Vector2.RIGHT, false)
	wave.add_child(edge)
	var foam := _particles("FoamParticles", FOAM_TEXTURE, "wave_foam_amount", "wave_foam_reduced_amount")
	foam.lifetime = float(_cfg.get("wave_retreat_seconds", 1.0))
	foam.color = Color.WHITE
	foam.scale_amount_min = float(_cfg.get("wave_foam_scale", 1.0))
	foam.scale_amount_max = foam.scale_amount_min
	wave.add_child(foam)
	foam.emitting = true
	var step := _wave_step.bind(rect, into, foam_px, band, edge, foam)
	step.call(0.0)
	var tween := wave.create_tween()
	tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_method(step, 0.0, 1.0, float(_cfg.get("wave_sweep_seconds", 1.0)))
	tween.tween_method(step, 1.0, 0.0, float(_cfg.get("wave_retreat_seconds", 1.0)))


## Unit vector pointing from the sea into the zone: the zone side nearest to the level bounds faces the sea.
func _sea_side(rect: Rect2) -> Vector2:
	var bounds := _level.get_bounds_rect()
	var gaps := {Vector2.DOWN: rect.position.y - bounds.position.y, Vector2.UP: bounds.end.y - rect.end.y,
			Vector2.RIGHT: rect.position.x - bounds.position.x, Vector2.LEFT: bounds.end.x - rect.end.x}
	var best := Vector2.DOWN
	for dir in gaps:
		if float(gaps[dir]) < float(gaps[best]):
			best = dir
	return best


## Places the wave band, its foam edge and the foam emitter for a sweep share (0 = at the sea edge, 1 = across).
func _wave_step(share: float, rect: Rect2, into: Vector2, foam_px: float, band: Sprite2D, edge: Sprite2D,
		foam: CPUParticles2D) -> void:
	if not is_instance_valid(band):
		return
	var vertical := into.x == 0.0
	var depth := (rect.size.y if vertical else rect.size.x) * share
	var span := rect.size.x if vertical else rect.size.y
	var sea := rect.position
	if into == Vector2.UP:
		sea = Vector2(rect.position.x, rect.end.y)
	elif into == Vector2.LEFT:
		sea = Vector2(rect.end.x, rect.position.y)
	var front := sea + into * depth
	var band_rect := Rect2(sea, Vector2.ZERO).expand(front + (Vector2(span, 0.0) if vertical else Vector2(0.0, span)))
	band.global_position = band_rect.position
	band.scale = band_rect.size / 2.0
	var mid := front + (Vector2(span * 0.5, 0.0) if vertical else Vector2(0.0, span * 0.5))
	edge.global_position = mid
	edge.rotation = into.angle()
	edge.scale = Vector2(foam_px, span) / 2.0
	foam.global_position = mid
	foam.emission_rect_extents = (Vector2(span, foam_px) if vertical else Vector2(foam_px, span)) * 0.5


## Foam edge centre of an active wave event (test API), or null without one.
func wave_front(event_id: String) -> Variant:
	for node in _nodes.get(event_id, []):
		if is_instance_valid(node) and String(node.name).begins_with("Wave_"):
			return (node.get_node("Foam") as Node2D).global_position
	return null


func _settings_path() -> String:
	var data_dir := get_node_or_null("/root/DataDir")
	return String(data_dir.call("file", FxSettings.FILE)) if data_dir != null else ""


# --- Places --------------------------------------------------------------------------------------------

func _anchor_pos(event_id: String) -> Vector2:
	for marker in get_tree().get_nodes_in_group(FeedbackDirector.EVENT_ANCHOR_GROUP):
		if marker is Node2D and _level.is_ancestor_of(marker) and String(marker.get("event_id")) == event_id:
			return (marker as Node2D).global_position
	return _level.spawn_position()


## Centre of the named zone, else the event anchor.
func _place_of(zone_id: String, event_id: String) -> Vector2:
	var area := _level.zone(zone_id) if zone_id != "" else null
	return area.global_position if area != null else _anchor_pos(event_id)


## Global rectangle of a zone's first rectangle shape (a square around a circle).
static func _zone_rect(area: Zone) -> Rect2:
	for child in area.get_children():
		var cs := child as CollisionShape2D
		if cs == null or cs.shape == null:
			continue
		var size := Vector2.ZERO
		if cs.shape is RectangleShape2D:
			size = (cs.shape as RectangleShape2D).size
		elif cs.shape is CircleShape2D:
			size = Vector2.ONE * (cs.shape as CircleShape2D).radius * 2.0
		return Rect2(cs.global_position - size / 2.0, size)
	return Rect2(area.global_position, Vector2.ZERO)


## Walkable cells reachable from the spawn and outside every pen (computed once per level).
func free_cells() -> Array:
	if _cells_ready or _level == null:
		return _cells
	_cells_ready = true
	var pens: Array = []
	for z in _level.get_node("Zones").get_children():
		if z is Zone and (z as Zone).contains:
			pens.append(z)
	var reach := _level.reachable_from(_level.cell_of(_level.spawn_position()))
	for cell in reach.keys():
		var centre := _level.cell_center(cell)
		if pens.any(func(z: Zone) -> bool: return z.contains_point(centre)):
			continue
		_cells.append(cell)
	_cells.sort()
	return _cells


## A seeded free cell centre within radius of pos, else the free cell nearest to pos; cells inside avoid are skipped.
func _free_point_near(pos: Vector2, radius: float, rng: SeededRng, avoid: Zone = null) -> Vector2:
	var near: Array = []
	var best := pos
	var best_d := INF
	for cell in free_cells():
		var c := _level.cell_center(cell)
		if avoid != null and avoid.contains_point(c):
			continue
		var d := c.distance_to(pos)
		if d <= radius:
			near.append(c)
		if d < best_d:
			best_d = d
			best = c
	if near.is_empty():
		return best
	return near[rng.randi_range(0, near.size() - 1)]


static func _material_color(material_name: String) -> Color:
	var data: Variant = EntityDefs.read_json(FEEDBACK_PATH)["data"]
	var materials: Dictionary = data.get("materials", {}) if data is Dictionary else {}
	return Color.html(String(materials.get(material_name, "#ffffff")))


# --- Test API ------------------------------------------------------------------------------------------

func active_event_ids() -> Array:
	var ids := _active.keys()
	ids.sort()
	return ids


func actor_nodes() -> Array:
	return get_children().filter(func(n: Node) -> bool: return n is EventActor and not n.is_queued_for_deletion())


func overlay_nodes() -> Array:
	var out: Array = []
	for event_id in _nodes:
		for node in _nodes[event_id]:
			if is_instance_valid(node) and not node.is_queued_for_deletion() and not node is EventActor:
				out.append(node)
	return out


func pending_effects() -> int:
	return _pending.size()


## Impacts still queued (barrel barrage).
func pending_impacts() -> int:
	return _impacts.size()


## Landing points of a barrage event as drawn at its trigger ([] when none is active).
func barrage_points(event_id: String) -> Array:
	return (_barrage_points.get(event_id, []) as Array).duplicate()


## Seconds until each queued impact of an event, in impact order.
func impact_left(event_id: String) -> Array:
	var out: Array = []
	for imp in _impacts:
		if imp["event_id"] == event_id:
			out.append(float(imp["impact_left"]))
	return out


## Live ring sprites of an event.
func ring_nodes(event_id: String) -> Array:
	var out: Array = []
	for node in _nodes.get(event_id, []):
		if is_instance_valid(node) and not node.is_queued_for_deletion() and String(node.name).begins_with("Ring"):
			out.append(node)
	return out


## uid -> position of every entity moved by the last effects.
func last_relocations() -> Dictionary:
	return _relocations.duplicate()


## Vent points of a geyser event as drawn at its trigger ([] when none is active).
func geyser_points(event_id: String) -> Array:
	return barrage_points(event_id)


## Entities still in a geyser flight, as [{uid, left, pos}].
func pending_landings() -> Array:
	return _landings.map(func(l: Dictionary) -> Dictionary: return {"uid": l["uid"], "left": l["left"], "pos": l["pos"]})


func _live_named(event_id: String, prefix: String) -> Array:
	var out: Array = []
	for node in _nodes.get(event_id, []):
		if is_instance_valid(node) and not node.is_queued_for_deletion() and String(node.name).begins_with(prefix):
			out.append(node)
	return out


## Live steam columns of a geyser event.
func steam_nodes(event_id: String) -> Array:
	return _live_named(event_id, "Steam")


## Live bubble emitters of a geyser event.
func bubble_nodes(event_id: String) -> Array:
	return _live_named(event_id, "Bubbles")


## Live flight proxies of a geyser event.
func flight_nodes(event_id: String) -> Array:
	return _live_named(event_id, "Fly")

# --- Wind test API ---------------------------------------------------------------------------------

## Running wind gusts as [{event_id, phase, index, t}].
func wind_entries() -> Array:
	return _winds.map(func(w: Dictionary) -> Dictionary:
		return {"event_id": w["event_id"], "phase": w["phase"], "index": w["index"], "t": w["t"]})


## Phase of a running wind gust ("" when none runs).
func wind_phase(event_id: String) -> String:
	for w in _winds:
		if w["event_id"] == event_id:
			return String(w["phase"])
	return ""


## Compass names of the gusts of a running wind event, in gust order ([] when none runs).
func wind_directions(event_id: String) -> Array:
	for w in _winds:
		if w["event_id"] == event_id:
			return (w["plan"] as Array).map(func(g: Dictionary) -> String: return String(g["dir_name"]))
	return []


## Compass name of the current or next gust of a running wind event ("" when none runs).
func wind_direction(event_id: String) -> String:
	for w in _winds:
		if w["event_id"] == event_id and int(w["index"]) >= 0:
			return String(w["plan"][int(w["index"])]["dir_name"])
	return ""


## Live leaf and swirl emitters of a wind event.
func leaf_nodes(event_id: String) -> Array:
	var out: Array = []
	for layer in _live_named(event_id, "Wind_"):
		for child in (layer as Node).get_children():
			if child is CPUParticles2D and not child.is_queued_for_deletion():
				out.append(child)
	return out
