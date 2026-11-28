class_name ArtPalette
extends RefCounted
## Art palette from data/art/palette.json: colours, outline and drop shadow rules shared by shaders, scenes and docs.

const PATH := "res://data/art/palette.json"
const REQUIRED_COLORS := ["sand", "grass", "water", "water_deep", "foliage", "outline", "ui_panel", "ui_text",
		"ui_accent", "shadow", "zone_marker"]
const FALLBACK_COLOR := "#ff00ff"
## Level override keys that hold a number in 0..1 instead of a palette colour name.
const NUMBER_OVERRIDES := ["water_tint_mix", "water_highlight_alpha"]
const OUTLINE_SHADER := preload("res://scenes/levels/art/outline.gdshader")

static var _cache: Dictionary = {}


## Reads and checks a palette file: returns {data: Dictionary, errors: Array}.
static func read(path: String = PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"data": {}, "errors": ["%s: cannot read" % path]}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return {"data": {}, "errors": ["%s: invalid JSON" % path]}
	return {"data": json.data, "errors": validate(json.data)}


## Returns the problems of a parsed palette (empty = valid).
static func validate(palette: Dictionary) -> Array:
	var errors: Array = []
	var colors: Variant = palette.get("colors")
	if not colors is Dictionary:
		return ["colors: must be an object"]
	for key in REQUIRED_COLORS:
		if not colors.has(key) or not Color.html_is_valid(str(colors[key])):
			errors.append("colors.%s: missing or not a colour" % key)
	var outline: Variant = palette.get("outline")
	if not outline is Dictionary or not colors.has(outline.get("color_key", "")) \
			or not float(outline.get("thickness_px_1080", 0.0)) > 0.0:
		errors.append("outline: needs color_key and thickness_px_1080 > 0")
	var shadow_block: Variant = palette.get("shadow")
	if not shadow_block is Dictionary or not shadow_block.get("offset") is Array or shadow_block["offset"].size() != 2:
		errors.append("shadow: needs alpha, scale, squash and offset [x, y]")
	else:
		if not colors.has(shadow_block.get("color_key", "")):
			errors.append("shadow.color_key: must name a palette colour")
		for key in ["alpha", "scale", "squash", "min_px", "tree_width_share"]:
			if not float(shadow_block.get(key, 0.0)) > 0.0:
				errors.append("shadow.%s: must be > 0" % key)
	var outlined: Variant = palette.get("outlined")
	var drawn: Variant = palette.get("drawn_outline")
	if not outlined is Array or not drawn is Array:
		errors.append("outlined and drawn_outline: must be lists of asset folder prefixes")
	else:
		for prefix in outlined:
			if drawn.has(prefix):
				errors.append("%s: listed as outlined and as drawn_outline" % prefix)
	var overrides: Variant = palette.get("level_overrides", {})
	if not overrides is Dictionary:
		errors.append("level_overrides: must be an object of level ids")
	else:
		for level_id in overrides:
			var block: Variant = overrides[level_id]
			if not block is Dictionary:
				errors.append("level_overrides.%s: must be an object" % level_id)
				continue
			for key in block:
				if key in NUMBER_OVERRIDES:
					var value: Variant = block[key]
					if not (value is float or value is int) or float(value) < 0.0 or float(value) > 1.0:
						errors.append("level_overrides.%s.%s: must be a number in 0..1" % [level_id, key])
				elif not String(key).ends_with("_key"):
					errors.append("level_overrides.%s.%s: unknown override" % [level_id, key])
				elif not colors.has(str(block[key])):
					errors.append("level_overrides.%s.%s: must name a palette colour" % [level_id, key])
	return errors


## Returns the cached palette data (loaded on first use).
static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = read()["data"]
	return _cache


static func color(color_name: String) -> Color:
	return Color.html(str(data().get("colors", {}).get(color_name, FALLBACK_COLOR)))


static func outline_color() -> Color:
	return color(str(data().get("outline", {}).get("color_key", "outline")))


## Outline thickness in screen pixels at 1920x1080.
static func outline_px() -> float:
	return float(data().get("outline", {}).get("thickness_px_1080", 1.0))


## Drop shadow block: {color, alpha, scale, squash, offset: Vector2, min_px, tree_width_share, min_contrast_on_sand}.
static func shadow() -> Dictionary:
	var block: Dictionary = data().get("shadow", {})
	var off: Array = block.get("offset", [0, 0])
	return {"color": color(str(block.get("color_key", "shadow"))), "alpha": float(block.get("alpha", 1.0)),
			"scale": float(block.get("scale", 1.0)), "squash": float(block.get("squash", 1.0)),
			"offset": Vector2(float(off[0]), float(off[1])), "min_px": float(block.get("min_px", 0.0)),
			"tree_width_share": float(block.get("tree_width_share", 1.0)),
			"min_contrast_on_sand": float(block.get("min_contrast_on_sand", 0.0))}


## True when the texture comes from a pack with a drawn outline (never gets the outline shader).
static func is_drawn_outline(texture_path: String) -> bool:
	return _matches(texture_path, data().get("drawn_outline", []))


## True when the texture comes from a pack that needs the outline shader.
static func is_outlined(texture_path: String) -> bool:
	return _matches(texture_path, data().get("outlined", []))


## Sets the palette uniforms that a shader material declares (outline_color, water_tint, highlight).
static func apply_to(material: Material) -> void:
	if not material is ShaderMaterial or material.shader == null:
		return
	var names := []
	for uniform in material.shader.get_shader_uniform_list():
		names.append(uniform["name"])
	if names.has("outline_color"):
		material.set_shader_parameter("outline_color", outline_color())
	if names.has("water_tint"):
		material.set_shader_parameter("water_tint", color(str(data().get("water_tint", "water"))))
	if names.has("highlight"):
		var hl := Color.html(str(data().get("highlight", "#ffffff")))
		hl.a = float(data().get("highlight_alpha", hl.a))
		material.set_shader_parameter("highlight", hl)


## Applies the palette to the water backdrop material of a level and returns the material to assign. When the level
## that owns node overrides the water (level_overrides water_tint_key, water_tint_mix, water_highlight_alpha), the
## shared material is duplicated first so the override never leaks into other levels or the menu island.
static func apply_level_water(material: Material, node: Node) -> Material:
	apply_to(material)
	if not material is ShaderMaterial:
		return material
	var block: Variant = data().get("level_overrides", {}).get(level_id_of(node), {})
	if not block is Dictionary or not ((block as Dictionary).has("water_tint_key") 			or (block as Dictionary).has("water_tint_mix") or (block as Dictionary).has("water_highlight_alpha")):
		return material
	var own := material.duplicate() as ShaderMaterial
	if (block as Dictionary).has("water_tint_key"):
		own.set_shader_parameter("water_tint", color(str(block["water_tint_key"])))
	if (block as Dictionary).has("water_tint_mix"):
		own.set_shader_parameter("tint_mix", float(block["water_tint_mix"]))
	if (block as Dictionary).has("water_highlight_alpha"):
		var hl := own.get_shader_parameter("highlight") as Color
		hl.a = float(block["water_highlight_alpha"])
		own.set_shader_parameter("highlight", hl)
	return own


## Gives a sprite the outline shader when its texture comes from an outlined pack (3 px on screen at any scale);
## clears a previous outline material otherwise.
static func apply_outline(sprite: Sprite2D) -> void:
	if sprite == null or sprite.texture == null:
		return
	var current := sprite.material as ShaderMaterial
	var has_outline := current != null and current.shader == OUTLINE_SHADER
	if not is_outlined(sprite.texture.resource_path):
		if has_outline:
			sprite.material = null
		return
	var mat := current if has_outline else ShaderMaterial.new()
	mat.shader = OUTLINE_SHADER
	apply_to(mat)
	mat.set_shader_parameter("outline_color", level_color(sprite, "outline_color_key", outline_color()))
	mat.set_shader_parameter("outline_px", outline_px() / maxf(absf(sprite.scale.x), 0.01))  # balance-exempt: divide guard
	sprite.material = mat


## Gives a sprite a light halo (the outline shader in the colour named by the level's halo_color_key override) when
## the level that owns it asks for one; the only case where a drawn-outline sprite gets the shader, so dark animals
## stay readable on the dark volcanic ground. Leaves the sprite unchanged in every other level.
static func apply_level_halo(sprite: Sprite2D) -> void:
	if sprite == null or sprite.texture == null:
		return
	var halo := level_color(sprite, "halo_color_key", Color.TRANSPARENT)
	if halo.a <= 0.0:
		return
	var mat := ShaderMaterial.new()
	mat.shader = OUTLINE_SHADER
	mat.set_shader_parameter("outline_color", halo)
	mat.set_shader_parameter("outline_px", outline_px() / maxf(absf(sprite.scale.x), 0.01))  # balance-exempt: divide guard
	sprite.material = mat


## Colour of a per-level override (palette "level_overrides" -> level id -> key naming a palette colour) for the
## level that owns node; fallback when the node is in no level or the level has no such override.
static func level_color(node: Node, key: String, fallback: Color) -> Color:
	var block: Variant = data().get("level_overrides", {}).get(level_id_of(node), {})
	if not block is Dictionary or not (block as Dictionary).has(key):
		return fallback
	return color(str(block[key]))


## Level id (file name of its level JSON) of the level scene that contains node, or "".
static func level_id_of(node: Node) -> String:
	var n := node
	while n != null:
		var path: Variant = n.get("level_json_path")
		if path is String and path != "":
			return String(path).get_file().get_basename()
		n = n.get_parent()
	return ""


static func _matches(texture_path: String, prefixes: Array) -> bool:
	var rel := texture_path.trim_prefix("res://")
	for prefix in prefixes:
		if rel.begins_with(str(prefix).trim_prefix("res://")):
			return true
	return false
