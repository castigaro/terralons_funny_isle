class_name ZoneMarker
extends Node2D
## Decoration that outlines a player-action zone (pen, pond, build site) with the derived double-stroke nine-patch.
## It sizes itself from the axis-aligned bounds of the zone's CollisionShape2D (rectangle, or circle as its square)
## when it enters the level; it has no collision, input or per-frame work and never changes the zone itself.

## Scale of the nine-patch texture in world pixels per texture pixel (line width and corner radius).
const LINE_SCALE := 2.0

## Share of the zone's shorter side that the longest side of the prop fills.
const PROP_SHARE := 0.3  # balance-exempt: art size, no gameplay
## Share of the zone's shorter side that the fence square leaves free on each side.
const FENCE_INSET := 0.12  # balance-exempt: art size, no gameplay
## World pixels per fence texture pixel (the fence textures are @2).
const FENCE_SCALE := 0.5
const FENCE_H := preload("res://assets/graphics/theme-derived/fence_h@2.png")
const FENCE_V := preload("res://assets/graphics/theme-derived/fence_v@2.png")

## Level scene name -> zone id -> prop texture path or "fence" (QA-7).
const PROPS_FILE := "res://data/art/zone_props.json"

## zone_id of the Zone (below the level's Zones node) this marker outlines.
@export var zone_id := ""
## Optional decoration in the middle of the zone that tells which zone it is (no collision).
@export var prop: Texture2D
## Draws a square fence inside the zone (goat pens).
@export var fence := false

var _zone: Zone


func _ready() -> void:
	var lvl := _level()
	var found: Zone = lvl.zone(zone_id) if lvl != null else null
	if found == null:
		push_warning("ZoneMarker %s: no zone '%s' in the level" % [name, zone_id])
		hide()
		return
	var entry := prop_entry(lvl.scene_file_path.get_file().get_basename(), zone_id)
	if entry == "fence":
		fence = true
	elif entry != "":
		prop = load(entry) as Texture2D
	apply_zone(found)


## The zone_props.json entry of a zone ("" when the zone has no prop).
static func prop_entry(level_name: String, zone: String) -> String:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PROPS_FILE))
	if not data is Dictionary:
		return ""
	var levels: Dictionary = (data as Dictionary).get("levels", {})
	return String((levels.get(level_name, {}) as Dictionary).get(zone, ""))


## Sizes and places the marker on the bounds of the zone.
func apply_zone(zone: Zone) -> void:
	_zone = zone
	var rect := zone_rect(zone)
	global_position = rect.position
	var frame := get_node("Frame") as NinePatchRect
	frame.position = Vector2.ZERO
	frame.scale = Vector2(LINE_SCALE, LINE_SCALE)
	frame.size = rect.size / LINE_SCALE
	_build_decor(rect.size)
	show()


## Adds the prop sprite and the fence sides as children, sized from the zone.
func _build_decor(size: Vector2) -> void:
	for old in get_children():
		if old.name.begins_with("Decor"):
			remove_child(old)
			old.queue_free()
	var short_side := minf(size.x, size.y)
	if fence:
		var inset := short_side * FENCE_INSET
		var inner := Rect2(Vector2.ONE * inset, size - Vector2.ONE * inset * 2.0)
		var h_px := FENCE_H.get_height() * FENCE_SCALE
		var v_px := FENCE_V.get_width() * FENCE_SCALE
		_add_fence_side("DecorFenceTop", FENCE_H, Rect2(inner.position, Vector2(inner.size.x, h_px)))
		_add_fence_side("DecorFenceBottom", FENCE_H,
				Rect2(Vector2(inner.position.x, inner.end.y - h_px), Vector2(inner.size.x, h_px)))
		_add_fence_side("DecorFenceLeft", FENCE_V, Rect2(inner.position, Vector2(v_px, inner.size.y)))
		_add_fence_side("DecorFenceRight", FENCE_V,
				Rect2(Vector2(inner.end.x - v_px, inner.position.y), Vector2(v_px, inner.size.y)))
	if prop != null:
		var sprite := Sprite2D.new()
		sprite.name = "DecorProp"
		sprite.texture = prop
		var k := short_side * PROP_SHARE / maxf(prop.get_width(), prop.get_height())
		sprite.scale = Vector2(k, k)
		sprite.position = size / 2.0
		add_child(sprite)


## One fence side: the texture repeated along the rect.
func _add_fence_side(node_name: String, texture: Texture2D, rect: Rect2) -> void:
	var side := Sprite2D.new()
	side.name = node_name
	side.texture = texture
	side.centered = false
	side.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	side.region_enabled = true
	side.region_rect = Rect2(Vector2.ZERO, rect.size / FENCE_SCALE)
	side.scale = Vector2(FENCE_SCALE, FENCE_SCALE)
	side.position = rect.position
	add_child(side)


## The outlined rectangle in global coordinates.
func marker_rect() -> Rect2:
	var frame := get_node("Frame") as NinePatchRect
	return Rect2(frame.global_position, frame.size * frame.scale * global_scale)


func zone_node() -> Zone:
	return _zone


## Axis-aligned bounds of the first CollisionShape2D of a zone in global coordinates (empty without a shape).
static func zone_rect(zone: Zone) -> Rect2:
	for child in zone.get_children():
		var shape_node := child as CollisionShape2D
		if shape_node == null or shape_node.shape == null:
			continue
		var local := Rect2()
		if shape_node.shape is RectangleShape2D:
			var size: Vector2 = (shape_node.shape as RectangleShape2D).size
			local = Rect2(-size / 2.0, size)
		elif shape_node.shape is CircleShape2D:
			var r: float = (shape_node.shape as CircleShape2D).radius
			local = Rect2(Vector2(-r, -r), Vector2(2.0 * r, 2.0 * r))
		else:
			continue
		return shape_node.global_transform * local
	return Rect2()


func _level() -> LevelBase:
	var node := get_parent()
	while node != null and not node is LevelBase:
		node = node.get_parent()
	return node as LevelBase
