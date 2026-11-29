extends "res://tests/support/level_case.gd"
## Every node of every level that draws a black-backed texture (the particle pack: white on opaque black) blends
## additively, also the effects spawned by each scheduled event; otherwise it shows as a black square.

var _black_backed := {}


func _campaign() -> Campaign:
	return Campaign.load_file("res://data/campaign.json")["campaign"]


## True if the PNG behind texture has an opaque black corner (read from the bytes, works headless).
func _is_black_backed(texture: Texture2D) -> bool:
	var path := texture.resource_path
	if not path.ends_with(".png"):
		return false
	if not _black_backed.has(path):
		var image := Image.new()
		image.load_png_from_buffer(FileAccess.get_file_as_bytes(path))
		var corner := image.get_pixel(0, 0)
		_black_backed[path] = corner.a > 0.5 and corner.get_luminance() < 0.05
	return bool(_black_backed[path])


static func _is_additive(node: CanvasItem) -> bool:
	var material := node.material
	if material == null and node.use_parent_material and node.get_parent() is CanvasItem:
		material = (node.get_parent() as CanvasItem).material
	return material is CanvasItemMaterial and (material as CanvasItemMaterial).blend_mode == CanvasItemMaterial.BLEND_MODE_ADD


## Paths of nodes below root that draw a black-backed texture without additive blending.
func _offenders(root: Node) -> Array:
	var out := []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		stack.append_array(node.get_children())
		if not node is CanvasItem or not "texture" in node:
			continue
		var texture = node.get("texture")
		if texture is Texture2D and _is_black_backed(texture) and not _is_additive(node):
			out.append("%s (%s)" % [root.get_path_to(node), (texture as Texture2D).resource_path.get_file()])
	return out


func test_no_black_backed_texture_draws_without_additive_blending() -> void:
	var campaign := _campaign()
	for id in campaign.ids():
		await open_level(String(campaign.entry(id)["scene"]))
		var effects := level.event_effects()
		for entry: Dictionary in level.level_def().events:
			EventBus.event_triggered.emit(String(entry["id"]))
			if effects.has_method("impact_at"):
				effects.impact_at(entry, level.castaway().global_position)
		await physics_frames(3)
		var offenders := _offenders(level)
		check(offenders.is_empty(), "%s: black-backed textures without additive blending: %s" % [id, offenders])
		level.queue_free()
		await frames(1)
