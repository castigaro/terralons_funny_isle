extends "res://tests/support/level_case.gd"
## Mangrove Marsh look (BI-28): the tile layers share the mangrove ground material (the volcanic ground shader with
## mud, moss and shallows colours from the palette, not the L5 material), the water is tinted murky, the decor holds
## mangrove trees in the water, root clumps and reeds from the derived mangrove art, carries no physics and no
## placeholder node, and the crab is big enough at 720p.

const LEVEL := "res://scenes/levels/l6_mangrove_marsh.tscn"
const SHADER := "res://scenes/levels/art/volcanic_ground.gdshader"
const MATERIAL := "res://scenes/levels/art/mangrove_ground_material.tres"
const L5_MATERIAL := "res://scenes/levels/art/volcanic_ground_material.tres"
const ART_DIR := "res://assets/graphics/mangrove-derived/"
const TILE_LAYERS := ["Sand", "Grass", "Shore", "Details"]
const PALETTE_PARAMS := {"rock_low": "mangrove_mud_low", "rock_high": "mangrove_mud_high", "ash_tint": "mangrove_moss",
		"stone_tint": "mangrove_shallows"}
const MIN_DECOR := {"Tree": 12, "Roots": 12, "Reeds": 20}
const FORBIDDEN := ["ColorRect", "Polygon2D", "Line2D", "StaticBody2D", "CollisionShape2D", "CollisionPolygon2D"]


func _decor() -> Node:
	return level.get_node("Actors/MangroveDecor")


func test_ground_material_is_the_mangrove_mud() -> void:
	await open_level(LEVEL, {"autostart": false})
	var first: ShaderMaterial = null
	for layer_name in TILE_LAYERS:
		var mat := (level.get_node(layer_name) as CanvasItem).material as ShaderMaterial
		check(mat != null and mat.shader != null and mat.shader.resource_path == SHADER,
				"%s uses the textured ground shader" % layer_name)
		check(mat != null and mat.resource_path == MATERIAL, "%s uses %s" % [layer_name, MATERIAL])
		check(mat != null and mat.resource_path != L5_MATERIAL, "%s does not reuse the volcano material" % layer_name)
		if first == null:
			first = mat
		check(mat == first, "%s shares the one ground material" % layer_name)
	if first == null:
		return
	for param in PALETTE_PARAMS:
		var got: Color = first.get_shader_parameter(param)
		var want := ArtPalette.color(PALETTE_PARAMS[param])
		for ch in 3:
			check(absf(got[ch] - want[ch]) <= 1.0 / 255.0 + 0.0005, "%s equals palette %s" % [param, PALETTE_PARAMS[param]])
	check(first.get_shader_parameter("detail_tex") != null, "the mud is textured")


func test_water_is_murky() -> void:
	await open_level(LEVEL, {"autostart": false})
	var mat := (level.get_node("WaterBackdrop") as Sprite2D).material as ShaderMaterial
	var tint := mat.get_shader_parameter("water_tint") as Color
	check(tint.is_equal_approx(ArtPalette.color("mangrove_water")), "mangrove water tint")
	check(tint.g > tint.b and tint.r > tint.b, "olive-brown, not blue: %s" % tint)
	check(float(mat.get_shader_parameter("tint_mix")) >= 0.7, "the tint dominates the water texture")


func test_decor_reads_as_a_mangrove() -> void:
	await open_level(LEVEL, {"autostart": false})
	var counts := {}
	for prop in _decor().get_children():
		check(prop is SwayProp, "%s is a sway prop" % prop.name)
		var sway := prop as SwayProp
		check(sway.texture != null and sway.texture.resource_path.begins_with(ART_DIR),
				"%s uses the derived mangrove art" % prop.name)
		check_eq(sway.footprint_radius, 0.0, "%s is walk-through" % prop.name)
		var layer := String(prop.name).rstrip("0123456789")
		counts[layer] = int(counts.get(layer, 0)) + 1
	for layer in MIN_DECOR:
		check(int(counts.get(layer, 0)) >= MIN_DECOR[layer], "%d %s props (at least %d)" % [counts.get(layer, 0), layer,
				MIN_DECOR[layer]])
	var reach := level.reachable_from(level.cell_of(level.spawn_position()))
	var in_water := 0
	for prop in _decor().get_children():
		var base := (prop as Node2D).global_position - Vector2(0, 64)
		if String(prop.name).begins_with("Tree") and not reach.has(level.cell_of(base)):
			in_water += 1
	check(in_water >= MIN_DECOR["Tree"] / 2, "most mangrove trees stand in the water (%d)" % in_water)


func test_no_placeholder_or_physics_nodes() -> void:
	await open_level(LEVEL, {"autostart": false})
	for kind in FORBIDDEN:
		check_eq(_decor().find_children("*", kind, true, false), [], "decor has no %s" % kind)
	for kind in ["ColorRect", "Polygon2D"]:
		check_eq(level.find_children("*", kind, true, false), [], "level has no %s placeholder" % kind)


func test_crab_is_big_enough_at_720p() -> void:
	await open_level(LEVEL, {"autostart": false})
	var crabs := tree().get_nodes_in_group("animal").filter(
			func(n: Node) -> bool: return level.is_ancestor_of(n) and String(n.get("kind")) == "crab")
	check_eq(crabs.size(), 3, "three crabs")
	for crab in crabs:
		var body := crab.get_node("Visual/Body") as Sprite2D
		var px: Vector2 = body.texture.get_size() * body.global_scale.abs() * (720.0 / 1080.0)
		check(minf(px.x, px.y) >= 24.0, "%s %s px at 1280x720" % [crab.name, px])
