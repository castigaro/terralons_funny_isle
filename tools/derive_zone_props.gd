extends SceneTree
## One-off art tool: builds the goal zone props that no imported pack folder holds (deterministic, the committed PNGs
## are the result): the crow's nest and the small dinghy of the pirate pack, downscaled out of the excluded ship
## folders, and a snowflake and a mine cart with crystals drawn from simple shapes in the outlined flat style.
## Usage: godot --headless --path . --script res://tools/derive_zone_props.gd

const OUT_DIR := "res://assets/graphics/zone-props-derived/"
const PIRATE := "res://assets/graphics/pirate-pack/PNG/Retina/"
const COPIES := {
	"nest.png": "Ship parts/nest.png",
	"dinghy.png": "Ships/dinghySmall1.png",
}
## Longest side of every prop in texture pixels.
const SIZE := 128
const OUTLINE := Color8(50, 35, 25)
const ICE := Color8(235, 248, 255)
const ICE_EDGE := Color8(70, 130, 200)


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var ok := true
	for out_name: String in COPIES:
		var src := Image.load_from_file(ProjectSettings.globalize_path(PIRATE + String(COPIES[out_name])))
		ok = ok and src != null and _save(fit(src), out_name)
	ok = ok and _save(snowflake(), "snowflake.png")
	ok = ok and _save(mine_cart(), "mine_cart.png")
	quit(0 if ok else 1)


func _save(img: Image, out_name: String) -> bool:
	var path := OUT_DIR + out_name
	if img.save_png(ProjectSettings.globalize_path(path)) != OK:
		printerr("cannot write %s" % path)
		return false
	print("DERIVED %s" % path)
	return true


## Crops src to its visible pixels and scales it so the longest side is SIZE.
static func fit(src: Image) -> Image:
	src.convert(Image.FORMAT_RGBA8)
	var img := src.get_region(src.get_used_rect())
	var k := float(SIZE) / maxf(img.get_width(), img.get_height())
	img.resize(maxi(1, roundi(img.get_width() * k)), maxi(1, roundi(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
	return img


static func _blank() -> Image:
	return Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)


## Blends colour over the pixel with coverage a.
static func _plot(img: Image, x: int, y: int, color: Color, a: float) -> void:
	if a <= 0.0 or x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
		return
	var c := color
	c.a = color.a * clampf(a, 0.0, 1.0)
	img.set_pixel(x, y, img.get_pixel(x, y).blend(c))


## Thick line from a to b with round caps and a one pixel soft edge.
static func line(img: Image, a: Vector2, b: Vector2, width: float, color: Color) -> void:
	var r := width * 0.5
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * (r + 1.0)
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * (r + 1.0)
	for y in range(floori(lo.y), ceili(hi.y)):
		for x in range(floori(lo.x), ceili(hi.x)):
			var p := Vector2(x + 0.5, y + 0.5)
			var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
			_plot(img, x, y, color, r + 0.5 - d)


## Filled polygon with a outline of width outline_px.
static func polygon(img: Image, points: PackedVector2Array, fill: Color, outline_px: float, edge: Color) -> void:
	var rect := Rect2(points[0], Vector2.ZERO)
	for p in points:
		rect = rect.expand(p)
	for y in range(floori(rect.position.y), ceili(rect.end.y)):
		for x in range(floori(rect.position.x), ceili(rect.end.x)):
			if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), points):
				_plot(img, x, y, fill, 1.0)
	if outline_px > 0.0:
		for i in points.size():
			line(img, points[i], points[(i + 1) % points.size()], outline_px, edge)


static func disc(img: Image, centre: Vector2, radius: float, color: Color) -> void:
	for y in range(floori(centre.y - radius - 1.0), ceili(centre.y + radius + 1.0)):
		for x in range(floori(centre.x - radius - 1.0), ceili(centre.x + radius + 1.0)):
			_plot(img, x, y, color, radius + 0.5 - Vector2(x + 0.5, y + 0.5).distance_to(centre))


## Six-armed snowflake: blue edge under a white core, one pair of side branches per arm.
static func snowflake() -> Image:
	var img := _blank()
	var c := Vector2(SIZE, SIZE) * 0.5
	var r := SIZE * 0.44
	for pass_i in 2:
		var color := ICE_EDGE if pass_i == 0 else ICE
		var grow := 5.0 if pass_i == 0 else 0.0
		for k in 6:
			var dir := Vector2.from_angle(deg_to_rad(k * 60.0 - 90.0))
			line(img, c, c + dir * r, SIZE * 0.07 + grow, color)
			var base := c + dir * r * 0.58
			for s in [-1.0, 1.0]:
				line(img, base, base + dir.rotated(deg_to_rad(45.0 * s)) * r * 0.32, SIZE * 0.055 + grow, color)
		disc(img, c, SIZE * 0.08 + grow * 0.5, color)
	return img


## Wooden mine cart on two wheels with three crystals sticking out.
static func mine_cart() -> Image:
	var img := _blank()
	var s := float(SIZE)
	var crystals := [[0.34, Color8(150, 110, 200)], [0.5, Color8(120, 200, 230)], [0.66, Color8(220, 120, 180)]]
	for entry: Array in crystals:
		var x: float = entry[0]
		polygon(img, PackedVector2Array([Vector2(s * x - s * 0.09, s * 0.34), Vector2(s * x, s * 0.1),
				Vector2(s * x + s * 0.09, s * 0.34)]), entry[1], 3.0, Color8(60, 40, 80))
	polygon(img, PackedVector2Array([Vector2(s * 0.1, s * 0.32), Vector2(s * 0.9, s * 0.32), Vector2(s * 0.8, s * 0.74),
			Vector2(s * 0.2, s * 0.74)]), Color8(120, 95, 70), 5.0, OUTLINE)
	for x in [0.36, 0.64]:
		line(img, Vector2(s * x, s * 0.38), Vector2(s * x, s * 0.7), 3.0, Color8(80, 60, 42))
	polygon(img, PackedVector2Array([Vector2(s * 0.06, s * 0.27), Vector2(s * 0.94, s * 0.27), Vector2(s * 0.94, s * 0.35),
			Vector2(s * 0.06, s * 0.35)]), Color8(120, 120, 130), 3.0, Color8(40, 40, 45))
	for x in [0.3, 0.7]:
		disc(img, Vector2(s * x, s * 0.8), s * 0.11, Color8(20, 20, 24))
		disc(img, Vector2(s * x, s * 0.8), s * 0.085, Color8(55, 55, 62))
		disc(img, Vector2(s * x, s * 0.8), s * 0.03, Color8(160, 160, 165))
	return img
