extends RefCounted
## Bot helper for a slip step (BI-31): makes an animal slip on a thrown slip item, through player intent only.
## 1. Grab the nearest free slip item. 2. Pick a victim (a free animal of the step's victims, outside every goal zone,
## behaving normally) and a direction d so that the landing point L = A + d * SLIP_LEAD and the stand point
## S = L - d * throw reach lie on reachable floor. 3. Walk to S, face d and throw (the item lands just beyond the
## victim). 4. Walk at the victim from behind, so it flees along d over the item. Repeat until the counter task is done.
## A throw that does not happen in time (THROW_TIMEOUT_TICKS near the stand point, APPROACH_CAP_TICKS overall) or a
## stalled throw_from rejects that (victim, direction) and re-plans; stand points must be physically clear.

const SLIP_LEAD := 110.0
## The chase stops this far from the item, so the castaway does not run onto it himself.
const ITEM_KEEP_PX := 150.0
const CHASE_TIMEOUT_TICKS := 300
const DIRS := 8
## Close to the stand point the throw pose is frozen for at most LOCK_TICKS, so a wandering victim does not keep
## moving the stand point under the castaway's feet.
const LOCK_PX := 160.0
const LOCK_TICKS := 90
## Ticks a (victim, direction) may spend near its stand point (within LOCK_PX) without a throw.
const THROW_TIMEOUT_TICKS := 240
## Ticks a (victim, direction) may be pursued in total, the walk included, without a throw.
const APPROACH_CAP_TICKS := 600
## Stalled throw_from ticks (driver count) a (victim, direction) may collect before it is rejected.
const THROW_STALL_TICKS := 45
## Extra clearance around the castaway body for a stand point.
const STAND_CLEAR_EXTRA_PX := 8.0

var driver: RefCounted
var plan: Dictionary
var _victim: Node2D = null
var _dir := Vector2.ZERO
var _item: Node2D = null
var _chase_ticks := 0
var _rejected := {}
var _lock := {}
var _lock_ticks := 0
## "victim id|dir index" of the current throw goal, and per pair {near, all, stall} ticks since the last throw.
var _pair := ""
var _pair_ticks := {}
var _driver_stall := 0
## victim instance id -> {dir index: true} of directions that failed to produce a throw.
var _rejected_dirs := {}


func _init(level_driver: RefCounted, level_plan: Dictionary) -> void:
	driver = level_driver
	plan = level_plan


## The driver goal for the slip step; called each tick while the step is the first open one.
func goal(step: Dictionary) -> Dictionary:
	var castaway: Castaway = driver.castaway
	var held := castaway.get_carried()
	var item_kinds: Array = step["kinds"]
	if _item != null:
		var chase := _chase()
		if not chase.is_empty():
			return chase
	if held != null:
		if not item_kinds.has(String(held.get("kind"))):
			return {"action": "throw"}
		return _throw_goal(step, held)
	for kind in item_kinds:
		var next: Node2D = driver.nearest_free(kind)
		if next != null:
			return {"action": "grab", "node": next}
	return {}


## Called when the castaway threw: remembers the thrown item, so the chase can start.
func on_thrown(item: Node2D) -> void:
	_lock = {}
	_reset_throw_timer()
	if item != null and _victim != null:
		_item = item
		_chase_ticks = 0


func _chase() -> Dictionary:
	_chase_ticks += 1
	var spent: bool = _item.has_method("is_spent") and bool(_item.call("is_spent"))
	if spent or _chase_ticks > CHASE_TIMEOUT_TICKS or _victim == null or not is_instance_valid(_victim) \
			or not bool(_victim.call("is_free")):
		if not spent and _victim != null and is_instance_valid(_victim):
			_rejected[_victim.get_instance_id()] = true
		_item = null
		_victim = null
		return {}
	if bool(_item.call("is_flying")):
		return {"action": "idle"}
	var item_pos := _item.global_position
	var pos: Vector2 = driver.castaway.global_position
	if pos.distance_to(item_pos) < ITEM_KEEP_PX:
		return {"action": "idle"}
	var a := _victim.global_position
	var away := (a - item_pos).normalized() if a != item_pos else -_dir
	return {"action": "walk_to", "pos": a + away * 40.0}


func _throw_goal(step: Dictionary, held: Node2D) -> Dictionary:
	if _victim == null or not is_instance_valid(_victim) or not _usable(_victim):
		var before := _victim
		_victim = _pick_victim(step)
		_dir = Vector2.ZERO
		if _victim != before:
			_lock = {}
		if _victim == null:
			_rejected.clear()
			_rejected_dirs.clear()
			_reset_throw_timer()
			return {"action": "idle"}
	var pos: Vector2 = driver.castaway.global_position
	if not _lock.is_empty():
		if _timed_out(_lock):
			return _reject_dir(_lock["dir"])
		_lock_ticks += 1
		if _lock_ticks <= LOCK_TICKS and pos.distance_to(_lock["pos"]) <= LOCK_PX:
			return _lock
		_lock = {}
	var reach: float = driver.castaway.get_logic().throw_reach()
	if _dir == Vector2.ZERO or not _line_ok(_victim.global_position, _dir, reach):
		_dir = _pick_dir(_victim.global_position, reach)
		if _dir == Vector2.ZERO:
			_rejected[_victim.get_instance_id()] = true
			_victim = null
			return {"action": "idle"}
	var landing := _victim.global_position + _dir * SLIP_LEAD
	var out := {"action": "throw_from", "pos": landing - _dir * reach, "dir": _dir, "node": held}
	if _timed_out(out):
		return _reject_dir(_dir)
	if pos.distance_to(out["pos"]) <= LOCK_PX * 0.5:
		_lock = out
		_lock_ticks = 0
	return out


## Counts one throw_from tick of goal; true when its (victim, direction) took too long or the driver stalled there.
## The counters are kept per (victim, direction) until a throw, so switching between victims or lock renewals do not
## restart them.
func _timed_out(g: Dictionary) -> bool:
	var pair := "%d|%d" % [_victim.get_instance_id(), _dir_index(g["dir"])]
	if pair != _pair:
		_pair = pair
		driver.reset_throw_from()
		_driver_stall = 0
	var rec: Dictionary = _pair_ticks.get(pair, {"near": 0, "all": 0, "stall": 0})
	rec["all"] += 1
	if driver.castaway.global_position.distance_to(g["pos"]) <= LOCK_PX:
		rec["near"] += 1
	var stall: int = driver.throw_from_stall_ticks
	rec["stall"] += maxi(0, stall - _driver_stall)
	_driver_stall = stall
	_pair_ticks[pair] = rec
	return rec["near"] > THROW_TIMEOUT_TICKS or rec["all"] > APPROACH_CAP_TICKS or rec["stall"] > THROW_STALL_TICKS


## Rejects (victim, d), drops the lock and lets the next tick pick a new direction or victim.
func _reject_dir(d: Vector2) -> Dictionary:
	var vid := _victim.get_instance_id()
	var dirs: Dictionary = _rejected_dirs.get(vid, {})
	dirs[_dir_index(d)] = true
	_rejected_dirs[vid] = dirs
	if dirs.size() >= DIRS:
		_rejected[vid] = true
		_victim = null
	_lock = {}
	_dir = Vector2.ZERO
	_pair_ticks.erase(_pair)
	_pair = ""
	_driver_stall = 0
	driver.reset_throw_from()
	return {"action": "idle"}


func _reset_throw_timer() -> void:
	_pair = ""
	_pair_ticks.clear()
	_driver_stall = 0
	driver.reset_throw_from()


func _dir_index(d: Vector2) -> int:
	return posmod(roundi(d.angle() / TAU * DIRS), DIRS)


func _pick_victim(step: Dictionary) -> Node2D:
	var best: Node2D = null
	var best_d := INF
	var pos: Vector2 = driver.castaway.global_position
	for kind in step.get("victims", []):
		for e in driver.level.entity_registry().animals():
			if String(e.get("kind")) != kind or _rejected.has(e.get_instance_id()) or not _usable(e):
				continue
			var d: float = e.global_position.distance_to(pos)
			if d < best_d:
				best_d = d
				best = e
	return best


func _usable(e: Node2D) -> bool:
	if not bool(e.call("is_free")) or not driver.is_reachable_pos(e.global_position):
		return false
	var brain: AnimalBrain = e.get("brain")
	if brain == null or not brain.is_normal():
		return false
	for zone_id in driver.level.zones_at(e.global_position):
		if _goal_zones().has(zone_id):
			return false
	return true


func _goal_zones() -> Array:
	var out: Array = []
	for step in plan.get("steps", []):
		if String(step.get("skip_zone", "")) != "":
			out.append(String(step["skip_zone"]))
	return out


## The direction (of DIRS) whose stand point is nearest to the castaway among those with a clear line, or ZERO.
func _pick_dir(a: Vector2, reach: float) -> Vector2:
	var best := Vector2.ZERO
	var best_d := INF
	var pos: Vector2 = driver.castaway.global_position
	var skip: Dictionary = _rejected_dirs.get(_victim.get_instance_id(), {}) if _victim != null else {}
	for i in DIRS:
		var d := Vector2.from_angle(TAU * i / DIRS)
		if skip.has(i) or not _line_ok(a, d, reach):
			continue
		var stand := a + d * SLIP_LEAD - d * reach
		var dist := stand.distance_to(pos)
		if dist < best_d:
			best_d = dist
			best = d
	return best


## True when the stand point, the victim and the landing point (plus a margin) lie on reachable floor in one clear
## line, with the landing outside every goal zone, the stand point physically clear for the castaway body and the
## flight from the stand point to the landing not blocked.
func _line_ok(a: Vector2, d: Vector2, reach: float) -> bool:
	var landing := a + d * SLIP_LEAD
	var stand := landing - d * reach
	var cells: Dictionary = driver.reachable_cells()
	var lvl: LevelBase = driver.level
	var steps := int(reach / 32.0) + 4
	for i in steps + 1:
		var p := stand + d * (reach + 96.0) * float(i) / float(steps)
		if not cells.has(lvl.cell_of(p)):
			return false
	for p in [landing, landing + d * 64.0]:
		for zone_id in lvl.zones_at(p):
			if _goal_zones().has(zone_id):
				return false
	return _stand_clear(stand) and _flight_clear(stand, landing)


## True when a circle of the castaway body radius plus STAND_CLEAR_EXTRA_PX at stand hits no castaway blocker.
func _stand_clear(stand: Vector2) -> bool:
	var castaway: Castaway = driver.castaway
	var circle := CircleShape2D.new()
	circle.radius = (castaway.collision.shape as CircleShape2D).radius + STAND_CLEAR_EXTRA_PX
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.transform = Transform2D(0.0, stand)
	query.collision_mask = PhysicsLayers.CASTAWAY_MASK
	query.exclude = [castaway.get_rid()]
	var space := (driver.level as LevelBase).get_world_2d().direct_space_state
	return space.intersect_shape(query, 1).is_empty()


## True when a THROW_MASK ray from stand to landing hits nothing.
func _flight_clear(stand: Vector2, landing: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(stand, landing, PhysicsLayers.THROW_MASK, [driver.castaway.get_rid()])
	var space := (driver.level as LevelBase).get_world_2d().direct_space_state
	return space.intersect_ray(query).is_empty()
