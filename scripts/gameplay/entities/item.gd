class_name Item
extends Node2D
## Scene shell of every item kind (coconut, hat, bucket, sand pail …): an item-pack sprite with an idle bob and a
## drop shadow. Implements the Grabbable contract, can be worn (wearable items), hops away when a throw lands next
## to it, hits animals when thrown and respawns home when it became unreachable (A5). A kind with a "slip" block
## (BI-31) makes the first body that runs onto it slip; the item is then spent (hidden) and respawns home after
## respawn_seconds.

const GROUP := "level_entity"
const REGISTRY_GROUP := "entity_registry"
## Art groups shared with the castaway and level props (drop shadow and sprite size rules, docs/art_treatment.md).
const ACTOR_GROUP := "actor"
const KIND_GROUP := "item"
## Kind reported by entity_slipped when the castaway slipped.
const SLIPPER_CASTAWAY := "castaway"

## Item kind from data/items.json.
@export var kind := ""
## Optional Node2D that marks the home point; default: the start position.
@export var home_marker: NodePath
## Optional stable id for snapshots; default: "<kind>_<n>" in tree order (given by the registry).
@export var uid := ""

## Kind of the entity wearing this item ("player" for the castaway), "" when not worn.
var worn_by := ""
var wearer: Node2D = null
var def: Dictionary = {}
var cfg: EntityConfig
var home := Vector2.ZERO
var held := false
var _guard: RespawnGuard
var _watch: FlightWatch
var _registry: Node = null
var _bob_time := 0.0
var _hop: Tween
var _hop_height := 0.0
var _shadow_base := Vector2.ONE
var _body_scale := Vector2.ONE
var _fx_squash := Vector2.ONE
var _fx_squash_left := 0.0
var _fx_squash_total := 0.0
var _fx_recoil := Vector2.ZERO
var _fx_recoil_left := 0.0
var _fx_recoil_total := 0.0
var _slip: SlipTrigger = null
var _slip_cfg: Dictionary = {}
## Seconds until a spent slip item respawns home; 0 while it is not spent.
var _spent_left := 0.0

@onready var shadow: Sprite2D = $Shadow
@onready var visual: Node2D = $Visual
@onready var body: Sprite2D = $Visual/Body


func _ready() -> void:
	add_to_group(Grabbable.GROUP)
	add_to_group(GROUP)
	add_to_group(ACTOR_GROUP)
	add_to_group(KIND_GROUP)
	_shadow_base = shadow.scale
	_watch = FlightWatch.new(self, _on_flight_start)
	if kind != "":
		setup(kind)


func setup(new_kind: String, config: EntityConfig = null) -> void:
	kind = new_kind
	cfg = config if config != null else EntityConfig.from_balance()
	def = EntityDefs.get_item(kind)
	if def.is_empty():
		push_warning("Item: unknown kind %s" % kind)
	var path := String(def.get("sprite", ""))
	if path != "" and ResourceLoader.exists(path):
		body.texture = load(path)
	_body_scale = Vector2.ONE * float(def.get("sprite_scale", 1.0))
	body.scale = _body_scale
	ArtPalette.apply_outline(body)
	var marker := get_node_or_null(home_marker) as Node2D if not home_marker.is_empty() else null
	home = marker.global_position if marker != null else global_position
	_guard = RespawnGuard.new(cfg.respawn_delay)
	var slip_block: Variant = def.get("slip")
	_slip = SlipTrigger.new() if slip_block is Dictionary else null
	_slip_cfg = slip_block if slip_block is Dictionary else {}
	_spent_left = 0.0
	_reset_shadow()


func _reset_shadow() -> void:
	var size := body.texture.get_size() * body.scale if body.texture != null else Vector2.ONE
	shadow.scale = _shadow_base * cfg.shadow_scale * size.x / float(shadow.texture.get_width())
	shadow.position = Vector2(0.0, size.y / 2.0) + ArtPalette.shadow()["offset"]


func _physics_process(delta: float) -> void:
	if _guard == null:
		return
	_fx_step(delta)
	if _spent_left > 0.0:
		_spent_left = AnimalBrain._dec(_spent_left, delta)
		if _spent_left == 0.0:
			reset_to_home()
			EventBus.entity_respawned.emit(kind, home)
		return
	var reg := registry()
	if _watch.active():
		if reg != null and _watch.skimming(cfg.skim_min_progress, cfg.skim_height):
			reg.call("impact", self, _watch.sample()["ground"], kind, _watch.hits)
		return
	if held:
		return
	if wearer != null:
		if is_instance_valid(wearer) and wearer.is_inside_tree():
			global_position = wearer.global_position + Vector2(0.0, -cfg.star_height / 2.0)
			return
		take_off()
	_bob_time += delta
	if _hop == null or not _hop.is_running():
		body.position = Vector2(0.0, -absf(sin(_bob_time * cfg.item_bob_frequency)) * cfg.item_bob_amplitude) 				+ _fx_recoil_offset()
	if _slip != null and reg != null:
		var hit: Object = _slip.check(global_position, is_free() and not is_hopping(), _slip_bodies(reg),
				cfg.slip_trigger_px, float(_slip_cfg.get("min_trigger_speed", 0.0)))
		if hit != null and _trigger_slip(hit as Node2D):
			return
	var reason: String = reg.call("unreachable_reason", self) if reg != null else ""
	var protected: bool = reg.call("is_protected", self) if reg != null else false
	var guard := _guard.tick(delta, reason, is_free(), protected)
	if guard["commit"]:
		_respawn(guard["reason"])


## Bodies that can slip on this item: the castaway first, then the free animals in tree order.
func _slip_bodies(reg: Node) -> Array:
	var out: Array = []
	var castaway: Node2D = reg.call("get_castaway")
	if castaway != null and castaway.has_method("slip"):
		out.append(castaway)
	for animal: Node2D in reg.call("animals"):
		if animal.call("is_free"):
			out.append(animal)
	return out


## Lets body slip along its movement; an accepted slip spends the item. Returns true when it was accepted.
func _trigger_slip(body: Node2D) -> bool:
	var v: Vector2 = body.get("velocity")
	var dir := v.normalized() if v.length() > 1.0 else (body.global_position - global_position).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.RIGHT
	if not body.call("slip", dir, _slip_cfg):
		return false
	var is_animal: bool = body.has_method("is_animal") and body.call("is_animal")
	var slipper := String(body.get("kind")) if is_animal else SLIPPER_CASTAWAY
	EventBus.fx_anchor_node.emit(slipper, body)
	EventBus.entity_slipped.emit(slipper, body.global_position)
	_spend()
	return true


## Hides the item until it respawns home after respawn_seconds (no entity_lost: nothing went wrong).
func _spend() -> void:
	_stop_hop()
	_spent_left = float(_slip_cfg.get("respawn_seconds", 1.0))
	visual.visible = false
	shadow.visible = false
	_slip.reset()
	_guard.reset()


func is_spent() -> bool:
	return _spent_left > 0.0


func _respawn(reason: String) -> void:
	EventBus.fx_anchor.emit(kind, global_position)
	EventBus.entity_lost.emit(kind, reason)
	reset_to_home()
	EventBus.entity_respawned.emit(kind, home)


func _on_flight_start() -> void:
	_stop_hop()
	_guard.reset()


func registry() -> Node:
	if _registry == null or not is_instance_valid(_registry) or not _registry.is_inside_tree():
		_registry = get_tree().get_first_node_in_group(REGISTRY_GROUP) if is_inside_tree() else null
	return _registry


# --- Grabbable contract and entity API -------------------------------------------------------

func can_grab() -> bool:
	return not held and not _watch.active() and _spent_left == 0.0


func on_grabbed(_by: Node2D) -> void:
	if wearer != null or worn_by != "":
		take_off()
	_stop_hop()
	held = true
	_guard.reset()


func on_released() -> void:
	var landed := _watch.active()
	held = false
	body.position = Vector2.ZERO
	if landed:
		var reg := registry()
		if reg != null:
			reg.call("impact", self, global_position, kind, _watch.hits)
		_watch.finish()


func get_throw_visual() -> Node2D:
	return visual


func get_carry_weight() -> float:
	return float(def.get("carry_weight", 1.0))


func is_wearable() -> bool:
	return bool(def.get("wearable", false))


## Puts the item on wearer (it follows the wearer each tick and is not free while worn).
func wear_on(wearer_node: Node2D, wearer_kind: String) -> void:
	_stop_hop()
	held = false
	wearer = wearer_node
	worn_by = wearer_kind
	z_index = wearer_node.z_index + 1 if wearer_node != null else z_index


func take_off() -> void:
	wearer = null
	worn_by = ""
	z_index = 0


## A throw landed next to the item: it hops away in dir by item_knockback_distance, stopping before walls.
func nudge(dir: Vector2) -> void:
	if not is_free() or dir == Vector2.ZERO:
		return
	var pad := float(Balance.get_float("castaway", "throw_wall_pad"))
	var from := global_position
	var target := ThrowFlight.landing_point(self, from, from + dir.normalized() * cfg.item_knockback_distance, pad)
	_stop_hop()
	_hop = create_tween()
	_hop.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_hop.tween_method(_hop_step.bind(from, target), 0.0, 1.0, cfg.item_hop_seconds)


func _hop_step(share: float, from: Vector2, target: Vector2) -> void:
	global_position = from.lerp(target, share)
	body.position = Vector2(0.0, -sin(PI * share) * cfg.item_hop_height)


func _stop_hop() -> void:
	if _hop != null:
		_hop.kill()
		_hop = null
	body.position = Vector2.ZERO


func is_hopping() -> bool:
	return _hop != null and _hop.is_running()


## A wind gust (BI-32) slides the loose item by offset; EventEffects checked the target cell. Returns the applied
## offset (zero while held, worn, flying or hopping). No reset_physics_interpolation: the slide is continuous per
## tick and stays smoothed, resets are for teleports (relocate_to).
func wind_push(offset: Vector2) -> Vector2:
	if not is_free() or is_hopping() or offset == Vector2.ZERO:
		return Vector2.ZERO
	global_position += offset
	return offset


func relocate_to(pos: Vector2) -> void:
	_stop_hop()
	global_position = pos
	reset_physics_interpolation()


func reset_to_home() -> void:
	for child in get_children():
		if child is ThrowFlight:
			child.set_physics_process(false)
			child.queue_free()
	_watch.finish()
	take_off()
	held = false
	relocate_to(home)
	visual.position = Vector2.ZERO
	visual.scale = Vector2.ONE
	_fx_squash_left = 0.0
	_fx_recoil_left = 0.0
	body.scale = _body_scale
	_reset_shadow()
	_guard.reset()
	_spent_left = 0.0
	visual.visible = true
	shadow.visible = true
	if _slip != null:
		_slip.reset()


## True while the item lies on the ground (not carried, flying or worn).
func is_free() -> bool:
	return not held and not _watch.active() and wearer == null and worn_by == "" and _spent_left == 0.0


func is_flying() -> bool:
	return _watch.active()


func held_by() -> String:
	return "player" if held else ""


func get_state_name() -> String:
	if held:
		return "carried"
	if _watch.active():
		return "flight"
	if worn_by != "":
		return "worn"
	if _spent_left > 0.0:
		return "spent"
	return "idle"


func is_swimmer() -> bool:
	return bool(def.get("swims", false))


func is_animal() -> bool:
	return false


## Feedback hook (duck-typed FeedbackDirector contract): a short squash and stretch of the item sprite.
func fx_squash(sx: float, sy: float, seconds: float) -> void:
	if seconds > 0.0:
		_fx_squash = Vector2(sx, sy)
		_fx_squash_total = seconds
		_fx_squash_left = seconds


## Feedback hook: a short visual recoil of the item sprite while it lies on the ground.
func fx_recoil(offset: Vector2, seconds: float) -> void:
	if seconds > 0.0:
		_fx_recoil = offset
		_fx_recoil_total = seconds
		_fx_recoil_left = seconds


func _fx_step(delta: float) -> void:
	_fx_recoil_left = maxf(0.0, _fx_recoil_left - delta)
	if _fx_squash_left <= 0.0:
		return
	_fx_squash_left = maxf(0.0, _fx_squash_left - delta)
	var share := _fx_squash_left / _fx_squash_total
	body.scale = _body_scale * Vector2.ONE.lerp(_fx_squash, share * share)


func _fx_recoil_offset() -> Vector2:
	if _fx_recoil_left <= 0.0:
		return Vector2.ZERO
	var share := _fx_recoil_left / _fx_recoil_total
	return _fx_recoil * share * share


func get_guard() -> RespawnGuard:
	return _guard
