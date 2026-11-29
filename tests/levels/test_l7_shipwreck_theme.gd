extends "res://tests/support/level_case.gd"
## Shipwreck Cove look (BI-29): the tile layers share the wet sand ground material (the volcanic ground shader with
## wet sand colours from the palette, not the L5 or L6 material), the water has its own tint, the decor holds the
## stranded hull, rigging, barrels and crates and feathered deck patches from the derived shipwreck art, carries no
## physics and no placeholder node, and the barrel spill zone keeps clear of every pen, gate slot and target.

const LEVEL := "res://scenes/levels/l7_shipwreck_cove.tscn"
const SHADER := "res://scenes/levels/art/volcanic_ground.gdshader"
const MATERIAL := "res://scenes/levels/art/wet_sand_ground_material.tres"
const OTHER_MATERIALS := ["res://scenes/levels/art/volcanic_ground_material.tres",
		"res://scenes/levels/art/mangrove_ground_material.tres"]
const ART_DIR := "res://assets/graphics/shipwreck-derived/"
const THEME_DIR := "res://assets/graphics/theme-derived/"
const TILE_LAYERS := ["Sand", "Grass", "Shore", "Details"]
const PALETTE_PARAMS := {"rock_low": "wet_sand_low", "rock_high": "wet_sand_high", "ash_tint": "wet_sand_damp",
		"stone_tint": "wet_sand_ripple"}
const FORBIDDEN := ["ColorRect", "Polygon2D", "Line2D", "StaticBody2D", "CollisionShape2D", "CollisionPolygon2D",
		"Area2D", "RigidBody2D", "CharacterBody2D"]
const PENS := ["rock_pool", "hen_crate", "galley", "lifeboat"]
const SPILL := "spill_deck"


func _decor() -> Node:
	return level.get_node("Actors/ShipwreckDecor")


func _props() -> Array:
	return _decor().find_children("*", "DecorProp", true, false)


func _texture_name(prop: Node) -> String:
	var tex: Texture2D = prop.get("texture")
	return tex.resource_path.get_file().get_basename() if tex != null else ""


func test_ground_material_is_wet_sand() -> void:
	await open_level(LEVEL, {"autostart": false})
	var first: ShaderMaterial = null
	for layer_name in TILE_LAYERS:
		var mat := (level.get_node(layer_name) as CanvasItem).material as ShaderMaterial
		check(mat != null and mat.shader != null and mat.shader.resource_path == SHADER,
				"%s uses the textured ground shader" % layer_name)
		check(mat != null and mat.resource_path == MATERIAL, "%s uses %s" % [layer_name, MATERIAL])
		check(mat != null and not OTHER_MATERIALS.has(mat.resource_path), "%s does not reuse L5 or L6" % layer_name)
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
	check(detail != null and detail.resource_path.begins_with(ART_DIR), "the wet sand is textured")


func test_water_has_its_own_tint() -> void:
	await open_level(LEVEL, {"autostart": false})
	var mat := (level.get_node("WaterBackdrop") as Sprite2D).material as ShaderMaterial
	var tint := mat.get_shader_parameter("water_tint") as Color
	check(tint.is_equal_approx(ArtPalette.color("shipwreck_water")), "shipwreck water tint")


func test_theme_differs_from_earlier_levels() -> void:
	await open_level(LEVEL, {"autostart": false})
	var theme := level.level_def().theme
	for id in ["l1_beach_camp", "l2_farm_meadow", "l3_jungle", "l4_lagoon", "l5_volcano_cliffs", "l6_mangrove_marsh"]:
		var other: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/" + id + ".json"))
		check(String(other["theme"]) != theme, "%s differs from %s" % [theme, id])


func test_decor_reads_as_a_shipwreck() -> void:
	await open_level(LEVEL, {"autostart": false})
	var counts := {"hull": 0, "rigging": 0, "cargo": 0, "deck": 0}
	for prop in _props():
		var tex: Texture2D = prop.get("texture")
		check(tex != null and (tex.resource_path.begins_with(ART_DIR) or tex.resource_path.begins_with(THEME_DIR)),
				"%s uses derived art" % prop.name)
		var name := _texture_name(prop)
		if name == "wreck_hull":
			counts["hull"] += 1
		elif name == "rigging":
			counts["rigging"] += 1
		elif name in ["barrel", "barrel_pile", "crate"]:
			counts["cargo"] += 1
		elif name == "deck_planks":
			counts["deck"] += 1
	check(counts["hull"] >= 1, "a stranded hull")
	check(counts["rigging"] >= 1, "rigging (%d)" % counts["rigging"])
	check(counts["cargo"] >= 10, "barrels and crates (%d)" % counts["cargo"])
	check(counts["deck"] >= 8, "deck plank patches (%d)" % counts["deck"])
	var reach := level.reachable_from(level.cell_of(level.spawn_position()))
	for prop in _props():
		if _texture_name(prop) == "wreck_hull":
			check_false(reach.has(level.cell_of((prop as Node2D).global_position)), "the hull lies in the water")
	var deck := _decor().get_node("Deck") as Node2D
	check_eq(deck.z_index, -2, "deck patches draw with the ground")
	check_false(deck.z_as_relative, "absolute ground layer")


func test_deck_patches_have_feathered_edges() -> void:
	var img := (load(ART_DIR + "deck_planks.png") as Texture2D).get_image()
	img.decompress()
	var w := img.get_width()
	var h := img.get_height()
	for x in w:
		check(img.get_pixel(x, 0).a < 0.05 and img.get_pixel(x, h - 1).a < 0.05, "transparent top and bottom edge")
	for y in h:
		check(img.get_pixel(0, y).a < 0.05 and img.get_pixel(w - 1, y).a < 0.05, "transparent left and right edge")
	var soft := 0
	for y in h:
		for x in w:
			var a := img.get_pixel(x, y).a
			if a > 0.05 and a < 0.95:
				soft += 1
	check(soft > w, "a soft alpha ramp, not a hard cut (%d soft pixels)" % soft)
	check(img.get_pixel(w / 2, h / 2).a > 0.95, "opaque centre")


func test_no_placeholder_or_physics_nodes() -> void:
	await open_level(LEVEL, {"autostart": false})
	for kind in FORBIDDEN:
		check_eq(_decor().find_children("*", kind, true, false), [], "decor has no %s" % kind)
	for kind in ["ColorRect", "Polygon2D", "Line2D"]:
		check_eq(level.find_children("*", kind, true, false), [], "level has no %s placeholder" % kind)


func _rect(zone_id: String) -> Rect2:
	return EventEffects._zone_rect(level.zone(zone_id))


func test_spill_zone_keeps_clear_of_pens_and_targets() -> void:
	await open_level(LEVEL, {"autostart": false})
	var radius := Balance.get_float("events", "barrage_radius_px")
	var spill := _rect(SPILL).grow(radius)
	for pen in PENS:
		check_false(spill.intersects(_rect(pen)), "%s grown by the radius misses %s" % [SPILL, pen])
	for target in tree().get_nodes_in_group(UseTarget.GROUP):
		if not level.is_ancestor_of(target):
			continue
		var pos := (target as Node2D).global_position
		if target is WearTarget:
			pos = level.get_node("HomePoints/%s" % target.get_parent().get("uid")).global_position
		check_false(spill.has_point(pos), "%s outside the spill zone and its reach" % target.name)
		if target is PenTarget:
			for slot in (target as PenTarget).slots():
				check_false(spill.has_point((slot as Node2D).global_position), "%s/%s clear" % [target.name, slot.name])
	var reach := level.reachable_from(level.cell_of(level.spawn_position()))
	var landing := 0
	for cell in reach:
		if _rect(SPILL).has_point(level.cell_center(cell)):
			landing += 1
	check(landing >= 6, "enough reachable landing cells in the spill zone (%d)" % landing)


func test_task_titles_fit_the_hud_in_both_locales() -> void:
	var HudLayout: GDScript = load("res://tests/ui/test_hud_layout.gd")
	await open_level(LEVEL, {"autostart": false})
	var hud := level.hud()
	for loc in ["en", "de"]:
		I18n.set_locale(loc)
		for view in [Vector2(1280, 720), Vector2(1920, 1080)]:
			hud.set_layout_size(view)
			await frames(1)
			HudLayout.check_task_titles(self, hud, "L7 %s %dx%d" % [loc, view.x, view.y])
			HudLayout.check_layout(self, hud, view, "L7 %s %dx%d" % [loc, view.x, view.y])
	I18n.set_locale("en")
