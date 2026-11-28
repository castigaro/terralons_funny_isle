extends "res://tests/support/level_case.gd"
## Rain drops of every shipped rain_panic event (QA-5): the drop texture of the particle pack is white on an opaque
## black background, so the drops must blend additively; drawn with normal blending each drop is a black square with
## a ring (about a hundred of them during the L9 shard shower).

## Level -> its rain_panic event id.
const RAIN_EVENTS := {
	"l2_farm_meadow": "rain_shower",
	"l6_mangrove_marsh": "marsh_shower",
	"l7_shipwreck_cove": "gull_squall",
	"l8_bamboo_hot_springs": "steam_shower",
	"l9_crystal_caves": "shard_shower",
	"l10_sky_temple_ruins": "storm_shower",
}
## The L9 cave floor under the rain tint, the darkest floor a shower falls on.
const CAVE_FLOOR := Color8(80, 78, 104)


func _scene(id: String) -> String:
	var campaign: Campaign = Campaign.load_file("res://data/campaign.json")["campaign"]
	return String(campaign.entry(id)["scene"])


## The source image of a texture, read from the PNG bytes (works headless, no import needed).
func _source_image(texture: Texture2D) -> Image:
	var image := Image.new()
	image.load_png_from_buffer(FileAccess.get_file_as_bytes(texture.resource_path))
	return image


## Colour that a texel tinted with tint leaves on a floor colour under the node's blend mode.
static func _drawn(floor_color: Color, texel: Color, tint: Color, material: Material) -> Color:
	var src := texel * tint
	if material is CanvasItemMaterial and (material as CanvasItemMaterial).blend_mode == CanvasItemMaterial.BLEND_MODE_ADD:
		return Color(floor_color.r + src.r * src.a, floor_color.g + src.g * src.a, floor_color.b + src.b * src.a, 1.0)
	return Color(floor_color.lerp(Color(src.r, src.g, src.b), src.a), 1.0)


func test_rain_drops_leave_no_black_squares() -> void:
	var floor_color := CAVE_FLOOR
	for id in RAIN_EVENTS:
		await open_level(_scene(id))
		var event_id := String(RAIN_EVENTS[id])
		EventBus.event_triggered.emit(event_id)
		await physics_frames(2)
		var layer := level.event_effects().get_node_or_null("Rain_%s" % event_id)
		check(layer != null, "%s: rain layer of %s" % [id, event_id])
		if layer == null:
			continue
		var drops := layer.get_node_or_null("Drops") as CPUParticles2D
		check(drops != null and drops.texture != null, "%s: drops with a texture" % id)
		if drops == null or drops.texture == null:
			continue
		var image := _source_image(drops.texture)
		var corner := image.get_pixel(0, 0)
		var centre := image.get_pixel(image.get_width() / 2, image.get_height() / 2)
		var corner_drawn := _drawn(floor_color, corner, drops.color, drops.material)
		var centre_drawn := _drawn(floor_color, centre, drops.color, drops.material)
		check(corner_drawn.is_equal_approx(floor_color),
				"%s: the drop background leaves the floor unchanged (%s on %s)" % [id, corner_drawn, floor_color])
		check(centre_drawn.get_luminance() >= floor_color.get_luminance() - 0.01,
				"%s: the drop centre never darkens the floor (%s)" % [id, centre_drawn])
		var ring_drawn := floor_color
		for x in image.get_width():
			var px := _drawn(floor_color, image.get_pixel(x, image.get_height() / 2), drops.color, drops.material)
			if px.get_luminance() > ring_drawn.get_luminance():
				ring_drawn = px
		check(ring_drawn.get_luminance() - floor_color.get_luminance() >= 0.15,
				"%s: the drop ring stands out brighter than the floor (%s)" % [id, ring_drawn])
		level.queue_free()
		await frames(1)
