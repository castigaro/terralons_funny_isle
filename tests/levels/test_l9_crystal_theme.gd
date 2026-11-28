extends "res://tests/support/level_case.gd"
## Crystal Caves look (BI-31): the tile layers share the crystal ground material (the textured ground shader with dark
## cave colours from the palette and the cracked rock detail, not an earlier material), lichen patches have soft edges,
## the water is dark cave water, the decor holds cave rock walls along the edge, crystal clusters in three colours with
## slowly pulsing glow halos and small rocks, the whole level stays visible (no CanvasModulate, light, occluder or fog),
## nothing carries physics or a placeholder node, the banana peels lie on open floor and the task titles fit the HUD.

const LEVEL := "res://scenes/levels/l9_crystal_caves.tscn"
const SHADER := "res://scenes/levels/art/volcanic_ground.gdshader"
const MATERIAL := "res://scenes/levels/art/crystal_ground_material.tres"
const OTHER_MATERIALS := ["res://scenes/levels/art/volcanic_ground_material.tres",
		"res://scenes/levels/art/mangrove_ground_material.tres", "res://scenes/levels/art/wet_sand_ground_material.tres",
		"res://scenes/levels/art/stone_moss_ground_material.tres"]
const ART_DIR := "res://assets/graphics/crystal-derived/"
const TILE_LAYERS := ["Sand", "Grass", "Shore", "Details"]
const PALETTE_PARAMS := {"rock_low": "crystal_floor_low", "rock_high": "crystal_floor_high", "ash_tint": "crystal_ash",
		"stone_tint": "crystal_stone"}
const FORBIDDEN := ["ColorRect", "Polygon2D", "Line2D", "StaticBody2D", "CollisionShape2D", "CollisionPolygon2D",
		"Area2D", "RigidBody2D", "CharacterBody2D"]
const NO_DARKNESS := ["CanvasModulate", "PointLight2D", "DirectionalLight2D", "LightOccluder2D", "WorldEnvironment"]
const PEELS := ["BananaPeel1", "BananaPeel2", "BananaPeel3"]


func _decor() -> Node:
	return level.get_node("Actors/CrystalDecor")


func _props() -> Array:
	return _decor().get_children().filter(func(n: Node) -> bool: return n is DecorProp)


func _texture_name(prop: Node) -> String:
	var tex: Texture2D = prop.get("texture")
	return tex.resource_path.get_file().get_basename() if tex != null else ""


func test_ground_material_is_dark_textured_cave_rock() -> void:
	await open_level(LEVEL, {"autostart": false})
	var first: ShaderMaterial = null
	for layer_name in TILE_LAYERS:
		var mat := (level.get_node(layer_name) as CanvasItem).material as ShaderMaterial
		check(mat != null and mat.shader != null and mat.shader.resource_path == SHADER,
				"%s uses the textured ground shader" % layer_name)
		check(mat != null and mat.resource_path == MATERIAL, "%s uses %s" % [layer_name, MATERIAL])
		check(mat != null and not OTHER_MATERIALS.has(mat.resource_path), "%s does not reuse an earlier level" % layer_name)
		if first == null:
			first = mat
	if first == null:
		return
	for param in PALETTE_PARAMS:
		var got: Color = first.get_shader_parameter(param)
		var want := ArtPalette.color(PALETTE_PARAMS[param])
		for ch in 3:
			check(absf(got[ch] - want[ch]) <= 1.0 / 255.0 + 0.0005, "%s equals palette %s" % [param, PALETTE_PARAMS[param]])
	var high: Color = first.get_shader_parameter("rock_high")
	check(high.get_luminance() < 0.5, "a dark cave floor (%.2f)" % high.get_luminance())
	var detail: Texture2D = first.get_shader_parameter("detail_tex")
	check(detail != null and detail.resource_path.begins_with(ART_DIR), "the floor is textured")


func test_floor_patches_have_soft_edges() -> void:
	await open_level(LEVEL, {"autostart": false})
	var grass := level.get_node("Grass") as TileMapLayer
	var used := grass.get_used_cells()
	check(used.size() >= 16, "lichen patches on the floor (%d cells)" % used.size())
	for cell in used:
		var border := false
		for side in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			if not used.has(cell + side):
				border = true
		if border:
			check(grass.get_cell_atlas_coords(cell).y != 4, "patch cell %s uses a soft edge tile" % cell)
	check((level.get_node("Shore") as TileMapLayer).get_used_cells().size() > 40, "soft shore edges around the floor")


func test_water_is_dark_cave_water() -> void:
	await open_level(LEVEL, {"autostart": false})
	var mat := (level.get_node("WaterBackdrop") as Sprite2D).material as ShaderMaterial
	var tint := mat.get_shader_parameter("water_tint") as Color
	check(tint.is_equal_approx(ArtPalette.color("cave_water")), "cave water tint")
	check(tint.get_luminance() < 0.25, "dark water")
	check(not tint.is_equal_approx(ArtPalette.color("water")), "not the Lagoon water")


func test_theme_differs_from_earlier_levels() -> void:
	await open_level(LEVEL, {"autostart": false})
	var theme := level.level_def().theme
	for id in ["l1_beach_camp", "l2_farm_meadow", "l3_jungle", "l4_lagoon", "l5_volcano_cliffs", "l6_mangrove_marsh",
			"l7_shipwreck_cove", "l8_bamboo_hot_springs"]:
		var other: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/" + id + ".json"))
		check(String(other["theme"]) != theme, "%s differs from %s" % [theme, id])
	check_eq(level.find_children("*", "LavaGlow", true, false), [], "no lava glow of the volcano")


func test_decor_reads_as_a_crystal_cave() -> void:
	await open_level(LEVEL, {"autostart": false})
	var counts := {"cave_rock_wall": 0, "cave_rock_small": 0, "crystal": 0}
	var colours := {}
	for prop in _props():
		var tex: Texture2D = prop.get("texture")
		check(tex != null and tex.resource_path.begins_with(ART_DIR), "%s uses derived crystal art" % prop.name)
		var name := _texture_name(prop)
		if name.begins_with("crystal_cluster_"):
			counts["crystal"] += 1
			colours[name] = true
		elif counts.has(name):
			counts[name] += 1
	check(counts["cave_rock_wall"] >= 12, "rock walls (%d)" % counts["cave_rock_wall"])
	check(counts["crystal"] >= 10, "crystal clusters (%d)" % counts["crystal"])
	check(counts["cave_rock_small"] >= 4, "small rocks (%d)" % counts["cave_rock_small"])
	check_eq(colours.size(), 3, "three crystal colours")
	var glows := _decor().get_node("Glows").get_children()
	var pool_glows := glows.filter(func(g: Node) -> bool: return String(g.name).begins_with("PoolGlow"))
	check_eq(glows.size() - pool_glows.size(), counts["crystal"], "one glow per crystal cluster")
	check(pool_glows.size() >= 3, "a glow over every inland pool (%d)" % pool_glows.size())
	for g in glows:
		check(g is CrystalGlow, "%s is a CrystalGlow" % g.name)
		var hz := float(g.get("pulse_hz"))
		check(CrystalGlow.period_of(hz) >= 2.0, "%s pulses with a period of at least 2 s" % g.name)
		var mat := (g as CanvasItem).material as CanvasItemMaterial
		check(mat != null and mat.blend_mode == CanvasItemMaterial.BLEND_MODE_ADD, "%s glows additively" % g.name)
	check(CrystalGlow.period_of(9.0) >= 2.0, "even a fast setting is clamped to a 2 s period")


func test_whole_level_is_visible_without_placeholders_or_physics() -> void:
	await open_level(LEVEL, {"autostart": false})
	for kind in NO_DARKNESS:
		check_eq(level.find_children("*", kind, true, false), [], "no %s (no fog of war)" % kind)
	for kind in FORBIDDEN:
		check_eq(_decor().find_children("*", kind, true, false), [], "decor has no %s" % kind)
	for kind in ["ColorRect", "Polygon2D", "Line2D"]:
		check_eq(level.find_children("*", kind, true, false), [], "level has no %s placeholder" % kind)


func test_banana_peels_lie_on_open_floor_apart() -> void:
	await open_level(LEVEL, {"autostart": false})
	var reach := level.reachable_from(level.cell_of(level.spawn_position()))
	var spots: Array = []
	for peel_name in PEELS:
		var peel := level.get_node("Actors/" + peel_name) as Item
		check_eq(peel.kind, "banana_peel", "%s is a banana peel" % peel_name)
		check_true(reach.has(level.cell_of(peel.home)), "%s lies on reachable floor" % peel_name)
		check_eq(level.zones_at(peel.home).filter(func(z: String) -> bool: return level.zone(z).contains), [],
				"%s lies outside every pen" % peel_name)
		for other: Vector2 in spots:
			check(peel.home.distance_to(other) >= 150.0, "%s keeps 150 px from the other peels" % peel_name)
		spots.append(peel.home)


func test_task_titles_fit_the_hud_in_both_locales() -> void:
	var HudLayout: GDScript = load("res://tests/ui/test_hud_layout.gd")
	await open_level(LEVEL, {"autostart": false})
	var hud := level.hud()
	for loc in ["en", "de"]:
		I18n.set_locale(loc)
		for view in [Vector2(1280, 720), Vector2(1920, 1080)]:
			hud.set_layout_size(view)
			await frames(1)
			HudLayout.check_task_titles(self, hud, "L9 %s %dx%d" % [loc, view.x, view.y])
			HudLayout.check_layout(self, hud, view, "L9 %s %dx%d" % [loc, view.x, view.y])
	I18n.set_locale("en")
