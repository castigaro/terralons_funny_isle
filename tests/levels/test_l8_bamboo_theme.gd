extends "res://tests/support/level_case.gd"
## Bamboo Hot Springs look (BI-30): the tile layers share the stone and moss ground material (the volcanic ground shader
## with stone and moss colours from the palette, not the L5, L6 or L7 material), the water has its own turquoise
## tint, the decor holds bamboo stands and clumps, mossy pool rims and steam drifting over every inland pool, the
## level has stone geyser vents, nothing carries physics or a placeholder node, the palette differs from the Jungle
## and the Lagoon, and the vent zones keep clear of every pen, gate slot and target.

const LEVEL := "res://scenes/levels/l8_bamboo_hot_springs.tscn"
const SHADER := "res://scenes/levels/art/volcanic_ground.gdshader"
const MATERIAL := "res://scenes/levels/art/stone_moss_ground_material.tres"
const OTHER_MATERIALS := ["res://scenes/levels/art/volcanic_ground_material.tres",
		"res://scenes/levels/art/mangrove_ground_material.tres", "res://scenes/levels/art/wet_sand_ground_material.tres"]
const ART_DIR := "res://assets/graphics/bamboo-derived/"
const TILE_LAYERS := ["Sand", "Grass", "Shore", "Details"]
const PALETTE_PARAMS := {"rock_low": "bamboo_stone_dark", "rock_high": "bamboo_stone", "ash_tint": "bamboo_moss_low",
		"stone_tint": "bamboo_moss_high"}
const FORBIDDEN := ["ColorRect", "Polygon2D", "Line2D", "StaticBody2D", "CollisionShape2D", "CollisionPolygon2D",
		"Area2D", "RigidBody2D", "CharacterBody2D"]
const PENS := ["bath_house", "moss_garden", "bamboo_pen", "cool_grotto"]
const VENT_ZONES := ["west_vents", "east_vents"]


func _decor() -> Node:
	return level.get_node("Actors/BambooDecor")


func _props() -> Array:
	var out: Array = []
	for node in _decor().get_children():
		if node is SwayProp or node is DecorProp:
			out.append(node)
	return out


func _texture_name(prop: Node) -> String:
	var tex: Texture2D = prop.get("texture")
	return tex.resource_path.get_file().get_basename() if tex != null else ""


func test_ground_material_is_stone_and_moss() -> void:
	await open_level(LEVEL, {"autostart": false})
	var first: ShaderMaterial = null
	for layer_name in TILE_LAYERS:
		var mat := (level.get_node(layer_name) as CanvasItem).material as ShaderMaterial
		check(mat != null and mat.shader != null and mat.shader.resource_path == SHADER,
				"%s uses the textured ground shader" % layer_name)
		check(mat != null and mat.resource_path == MATERIAL, "%s uses %s" % [layer_name, MATERIAL])
		check(mat != null and not OTHER_MATERIALS.has(mat.resource_path), "%s does not reuse L5, L6 or L7" % layer_name)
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
	var detail: Texture2D = first.get_shader_parameter("detail_tex")
	check(detail != null and detail.resource_path.begins_with(ART_DIR), "the stone is textured")


func test_moss_patches_have_soft_edges() -> void:
	await open_level(LEVEL, {"autostart": false})
	var grass := level.get_node("Grass") as TileMapLayer
	var used := grass.get_used_cells()
	check(used.size() >= 16, "moss patches on the stone (%d cells)" % used.size())
	for cell in used:
		var border := false
		for side in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			if not used.has(cell + side):
				border = true
		if border:
			check(grass.get_cell_atlas_coords(cell).y != 4, "moss cell %s at a patch border uses a soft edge tile" % cell)


func test_water_is_turquoise_and_differs_from_jungle_and_lagoon() -> void:
	await open_level(LEVEL, {"autostart": false})
	var mat := (level.get_node("WaterBackdrop") as Sprite2D).material as ShaderMaterial
	var tint := mat.get_shader_parameter("water_tint") as Color
	check(tint.is_equal_approx(ArtPalette.color("spring_water")), "spring water tint")
	check(tint.g > tint.r + 0.2 and tint.b > tint.r + 0.2, "turquoise (green and blue over red)")
	var stone := ArtPalette.color("bamboo_stone")
	for key in ["sand", "jungle_leaf", "jungle_leaf_deep", "grass"]:
		var other := ArtPalette.color(key)
		var diff := absf(stone.r - other.r) + absf(stone.g - other.g) + absf(stone.b - other.b)
		check(diff > 0.25, "stone ground differs from %s (%.2f)" % [key, diff])
	check(not tint.is_equal_approx(ArtPalette.color("water")), "not the Lagoon water")


func test_theme_differs_from_earlier_levels() -> void:
	await open_level(LEVEL, {"autostart": false})
	var theme := level.level_def().theme
	for id in ["l1_beach_camp", "l2_farm_meadow", "l3_jungle", "l4_lagoon", "l5_volcano_cliffs", "l6_mangrove_marsh",
			"l7_shipwreck_cove"]:
		var other: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/" + id + ".json"))
		check(String(other["theme"]) != theme, "%s differs from %s" % [theme, id])


func test_decor_reads_as_a_bamboo_hot_spring() -> void:
	await open_level(LEVEL, {"autostart": false})
	var counts := {"bamboo_stalks": 0, "bamboo_clump": 0, "pool_rim": 0}
	for prop in _props():
		var tex: Texture2D = prop.get("texture")
		check(tex != null and tex.resource_path.begins_with(ART_DIR), "%s uses derived bamboo art" % prop.name)
		var name := _texture_name(prop)
		if counts.has(name):
			counts[name] += 1
	check(counts["bamboo_stalks"] >= 8, "bamboo stands (%d)" % counts["bamboo_stalks"])
	check(counts["bamboo_clump"] >= 8, "bamboo clumps (%d)" % counts["bamboo_clump"])
	check(counts["pool_rim"] >= 6, "pool rims (%d)" % counts["pool_rim"])
	var steam := _decor().get_node("Steam").get_children().filter(func(n: Node) -> bool: return n is CPUParticles2D)
	var reach := level.reachable_from(level.cell_of(level.spawn_position()))
	var pools := 0
	for s in steam:
		check_false(reach.has(level.cell_of((s as Node2D).global_position)), "%s drifts over a pool" % s.name)
		check_true((s as CPUParticles2D).emitting, "%s steams" % s.name)
		pools += 1
	check(pools >= 3, "steam over every inland pool (%d)" % pools)
	check(_effects_vents() >= 6, "stone geyser vents")


func _effects_vents() -> int:
	return level.event_effects().vents().size()


func test_no_placeholder_or_physics_nodes() -> void:
	await open_level(LEVEL, {"autostart": false})
	for kind in FORBIDDEN:
		check_eq(_decor().find_children("*", kind, true, false), [], "decor has no %s" % kind)
		check_eq(level.get_node("Vents").find_children("*", kind, true, false), [], "vents have no %s" % kind)
	for kind in ["ColorRect", "Polygon2D", "Line2D"]:
		check_eq(level.find_children("*", kind, true, false), [], "level has no %s placeholder" % kind)


func _rect(zone_id: String) -> Rect2:
	return EventEffects._zone_rect(level.zone(zone_id))


func test_vent_zones_keep_clear_of_pens_and_targets() -> void:
	await open_level(LEVEL, {"autostart": false})
	var radius := Balance.get_float("events", "geyser_radius_px")
	for zone_id in VENT_ZONES:
		for pen in PENS:
			check_false(_rect(zone_id).intersects(_rect(pen)), "%s misses %s" % [zone_id, pen])
	for vent in level.event_effects().vents():
		var reach := Rect2((vent as Node2D).global_position - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
		for pen in PENS:
			check_false(reach.intersects(_rect(pen)), "%s reach misses %s" % [vent.name, pen])
		for target in tree().get_nodes_in_group(UseTarget.GROUP):
			if not level.is_ancestor_of(target) or target is WearTarget:
				continue
			check_false(reach.has_point((target as Node2D).global_position), "%s clear of %s" % [vent.name, target.name])
			if target is PenTarget:
				for slot in (target as PenTarget).slots():
					check_false(reach.has_point((slot as Node2D).global_position), "%s clear of %s/%s" % [vent.name,
							target.name, slot.name])


func test_vents_sit_on_the_paths_to_the_goals() -> void:
	await open_level(LEVEL, {"autostart": false})
	var spawn := level.spawn_position()
	var gates := {"west_vents": "Actors/BathHouseGate", "east_vents": "Actors/MossGardenGate"}
	for zone_id in gates:
		var gate := (level.get_node(gates[zone_id]) as Node2D).global_position
		var crossed := false
		for i in 21:
			if _rect(zone_id).has_point(spawn.lerp(gate, i / 20.0)):
				crossed = true
		check_true(crossed, "the way from the spawn to %s crosses %s" % [gates[zone_id], zone_id])


func test_task_titles_fit_the_hud_in_both_locales() -> void:
	var HudLayout: GDScript = load("res://tests/ui/test_hud_layout.gd")
	await open_level(LEVEL, {"autostart": false})
	var hud := level.hud()
	for loc in ["en", "de"]:
		I18n.set_locale(loc)
		for view in [Vector2(1280, 720), Vector2(1920, 1080)]:
			hud.set_layout_size(view)
			await frames(1)
			HudLayout.check_task_titles(self, hud, "L8 %s %dx%d" % [loc, view.x, view.y])
			HudLayout.check_layout(self, hud, view, "L8 %s %dx%d" % [loc, view.x, view.y])
	I18n.set_locale("en")
