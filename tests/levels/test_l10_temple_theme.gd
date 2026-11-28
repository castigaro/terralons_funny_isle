extends "res://tests/support/level_case.gd"
## Sky Temple Ruins look (BI-32): the tile layers share the temple flagstone ground material (the volcanic ground shader
## with light limestone and pale grass colours from the palette, not an earlier material), grass patches have soft
## edges, the sea has its own light sky blue tint, the decor holds columns, broken columns, stairs, owl statues and
## wind banners from the derived temple art, nothing carries physics or a placeholder node, decor keeps out of zones,
## gates and the spawn, the stone differs from the Volcano Cliffs, the Jungle and the Bamboo Hot Springs, and the
## German task titles fit the HUD with eight rows.

const LEVEL := "res://scenes/levels/l10_sky_temple_ruins.tscn"
const SHADER := "res://scenes/levels/art/volcanic_ground.gdshader"
const MATERIAL := "res://scenes/levels/art/temple_flagstone_ground_material.tres"
const OTHER_MATERIALS := ["res://scenes/levels/art/volcanic_ground_material.tres",
		"res://scenes/levels/art/mangrove_ground_material.tres", "res://scenes/levels/art/wet_sand_ground_material.tres",
		"res://scenes/levels/art/stone_moss_ground_material.tres"]
const ART_DIR := "res://assets/graphics/temple-derived/"
const TILE_LAYERS := ["Sand", "Grass", "Shore", "Details"]
const PALETTE_PARAMS := {"rock_low": "temple_stone_dark", "rock_high": "temple_stone_light",
		"ash_tint": "temple_grass_low", "stone_tint": "temple_stone"}
const FORBIDDEN := ["ColorRect", "Polygon2D", "Line2D", "StaticBody2D", "CollisionShape2D", "CollisionPolygon2D",
		"Area2D", "RigidBody2D", "CharacterBody2D"]
const GROUPS := {"Columns": "column", "BrokenColumns": "column_broken", "Stairs": "stairs", "Statues": "statue"}


func _decor() -> Node:
	return level.get_node("Actors/TempleDecor")


func _texture_name(prop: Node) -> String:
	var tex: Texture2D = prop.get("texture")
	return tex.resource_path.get_file().get_basename() if tex != null else ""


func test_ground_material_is_temple_flagstone() -> void:
	await open_level(LEVEL, {"autostart": false})
	var first: ShaderMaterial = null
	for layer_name in TILE_LAYERS:
		var mat := (level.get_node(layer_name) as CanvasItem).material as ShaderMaterial
		check(mat != null and mat.shader != null and mat.shader.resource_path == SHADER,
				"%s uses the textured ground shader" % layer_name)
		check(mat != null and mat.resource_path == MATERIAL, "%s uses %s" % [layer_name, MATERIAL])
		check(mat != null and not OTHER_MATERIALS.has(mat.resource_path), "%s does not reuse an earlier ground" % layer_name)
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
	check(detail != null and detail.resource_path.begins_with(ART_DIR), "the flagstones are textured")


func test_grass_patches_have_soft_edges() -> void:
	await open_level(LEVEL, {"autostart": false})
	var grass := level.get_node("Grass") as TileMapLayer
	var used := grass.get_used_cells()
	check(used.size() >= 16, "grass patches between the flagstones (%d cells)" % used.size())
	for cell in used:
		var border := false
		for side in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			if not used.has(cell + side):
				border = true
		if border:
			check(grass.get_cell_atlas_coords(cell).y != 4, "grass cell %s at a patch border uses a soft edge tile" % cell)


func test_sea_is_sky_blue_and_stone_differs_from_other_themes() -> void:
	await open_level(LEVEL, {"autostart": false})
	var mat := (level.get_node("WaterBackdrop") as Sprite2D).material as ShaderMaterial
	var tint := mat.get_shader_parameter("water_tint") as Color
	check(tint.is_equal_approx(ArtPalette.color("sky_sea")), "sky sea tint")
	check(tint.b > tint.r + 0.2 and tint.b > tint.g, "light blue (blue over red and green)")
	check(not tint.is_equal_approx(ArtPalette.color("water")), "not the Lagoon water")
	var stone := ArtPalette.color("temple_stone")
	for key in ["volcano_rock_low", "volcano_rock_high", "jungle_leaf", "jungle_leaf_deep", "bamboo_stone",
			"bamboo_moss_high"]:
		if not ArtPalette.data()["colors"].has(key):
			continue
		var other := ArtPalette.color(key)
		var diff := absf(stone.r - other.r) + absf(stone.g - other.g) + absf(stone.b - other.b)
		check(diff > 0.2, "temple stone differs from %s (%.2f)" % [key, diff])


func test_theme_differs_from_earlier_levels() -> void:
	await open_level(LEVEL, {"autostart": false})
	var theme := level.level_def().theme
	for path in DirAccess.get_files_at("res://data/levels/"):
		if not path.ends_with(".json") or path.begins_with("l10_"):
			continue
		var other: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/" + path))
		check(String(other["theme"]) != theme, "%s differs from %s" % [theme, path])


func test_decor_reads_as_temple_ruins() -> void:
	await open_level(LEVEL, {"autostart": false})
	var counts := {}
	for group in GROUPS:
		counts[group] = 0
	var banners := 0
	for node in _decor().get_children():
		if node is WindBanner:
			banners += 1
			continue
		if not node is DecorProp:
			continue
		var tex: Texture2D = node.get("texture")
		check(tex != null and tex.resource_path.begins_with(ART_DIR), "%s uses derived temple art" % node.name)
		var name := _texture_name(node)
		for group in GROUPS:
			if name == String(GROUPS[group]):
				counts[group] += 1
	check(counts["Columns"] >= 8, "columns (%d)" % counts["Columns"])
	check(counts["BrokenColumns"] >= 6, "broken columns (%d)" % counts["BrokenColumns"])
	check(counts["Stairs"] >= 3, "stairs (%d)" % counts["Stairs"])
	check(counts["Statues"] >= 3, "statues (%d)" % counts["Statues"])
	check(banners >= 6, "wind banners (%d)" % banners)
	for b in level.event_effects().banners():
		var pole := (b as Node).get_node("Pole") as Sprite2D
		var cloth := (b as Node).get_node("Cloth") as Sprite2D
		check(pole.texture.resource_path.begins_with(ART_DIR), "%s pole is derived art" % b.name)
		check(cloth.texture.resource_path.begins_with(ART_DIR), "%s cloth is derived art" % b.name)


func test_no_placeholder_or_physics_nodes() -> void:
	await open_level(LEVEL, {"autostart": false})
	for kind in FORBIDDEN:
		check_eq(_decor().find_children("*", kind, true, false), [], "decor has no %s" % kind)
	for kind in ["ColorRect", "Polygon2D", "Line2D"]:
		check_eq(level.find_children("*", kind, true, false), [], "level has no %s placeholder" % kind)


func test_decor_keeps_out_of_zones_gates_and_spawn() -> void:
	await open_level(LEVEL, {"autostart": false})
	var spawn := level.spawn_position()
	var gates: Array = tree().get_nodes_in_group(UseTarget.GROUP).filter(func(n: Node) -> bool:
		return level.is_ancestor_of(n) and n is PenTarget)
	check_eq(gates.size(), 7, "seven pen gates")
	for node in _decor().get_children():
		var pos := (node as Node2D).global_position
		for zone_id in level.zone_ids():
			check_false(level.zone(zone_id).contains_point(pos), "%s stands outside %s" % [node.name, zone_id])
		check(pos.distance_to(spawn) > 100.0, "%s keeps clear of the spawn" % node.name)
		for gate in gates:
			check(pos.distance_to((gate as Node2D).global_position) > 100.0, "%s keeps clear of %s" % [node.name, gate.name])


func test_task_titles_fit_the_hud_in_both_locales() -> void:
	var HudLayout: GDScript = load("res://tests/ui/test_hud_layout.gd")
	await open_level(LEVEL, {"autostart": false})
	var hud := level.hud()
	check_eq(hud.task_rows().size(), 8, "eight task rows")
	for loc in ["en", "de"]:
		I18n.set_locale(loc)
		for view in [Vector2(1280, 720), Vector2(1920, 1080)]:
			hud.set_layout_size(view)
			await frames(1)
			HudLayout.check_task_titles(self, hud, "L10 %s %dx%d" % [loc, view.x, view.y])
			HudLayout.check_layout(self, hud, view, "L10 %s %dx%d" % [loc, view.x, view.y])
	I18n.set_locale("en")
