class_name SlipTrigger
extends RefCounted
## Pure contact check of an item with a "slip" block (BI-31): returns the first body that runs onto the free item.
## A body that already touches the item when it becomes free (it landed on or was dropped under the body) is blocked
## until it leaves the contact area, so a peel never fires at once under someone's feet.

## Instance ids of the bodies that were in contact when the item last became free.
var blocked := {}
var was_free := false


## bodies: Node2D-like objects with velocity and body_radius(), in a deterministic order (castaway first, then the
## animals in tree order). Returns the first unblocked body in contact (distance <= trigger_px + its radius) that
## moves faster than min_speed, or null.
func check(peel_pos: Vector2, free_now: bool, bodies: Array, trigger_px: float, min_speed: float) -> Object:
	if not free_now:
		was_free = false
		blocked.clear()
		return null
	var became_free := not was_free
	was_free = true
	var hit: Object = null
	for body: Object in bodies:
		if body == null or not is_instance_valid(body):
			continue
		var id := body.get_instance_id()
		var touching := _touching(body, peel_pos, trigger_px)
		if became_free:
			if touching:
				blocked[id] = true
			continue
		if blocked.has(id):
			if not touching:
				blocked.erase(id)
			continue
		if hit == null and touching and _speed(body) > min_speed:
			hit = body
	return hit


func reset() -> void:
	blocked.clear()
	was_free = false


static func _touching(body: Object, peel_pos: Vector2, trigger_px: float) -> bool:
	var pos: Vector2 = body.get("global_position")
	return pos.distance_to(peel_pos) <= trigger_px + float(body.call("body_radius"))


static func _speed(body: Object) -> float:
	var v: Variant = body.get("velocity")
	return (v as Vector2).length() if v is Vector2 else 0.0
