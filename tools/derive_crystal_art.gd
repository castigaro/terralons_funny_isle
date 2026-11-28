extends SceneTree
## Offline art tool for Crystal Caves (BI-31): draws the crystal, cave rock and banana peel sprites and the cave floor
## detail texture in the outlined flat style of the Kenney packs already in the repo and writes them to
## assets/graphics/crystal-derived/.
## - crystal_cluster_a/b/c.png: faceted crystal shards (lit and shaded facets, a bright ridge and a sparkle from the
##   particle pack's star_06) in cyan, violet and rose on a small dark rock base.
## - crystal_glow.png: a soft white halo for the additive glow pulse under each cluster.
## - cave_rock_wall.png and cave_rock_small.png: clusters of dark rounded cave rocks, speckled by the alpha of the
##   particle pack's dirt_01 stamps.
## - banana_peel.png: a cartoon banana peel: a curved yellow body with a brown stem on top and three drooping peel
##   flaps with cream insides and brown tips.
## - cave_floor_detail@2.png: a seamless cracked rock detail texture (wrapped cells with dark cracks and speckles) for
##   the ground shader.
## Every sprite gets the dark drawn outline of the palette style. Deterministic: no randomness and no clock, so a
## rerun writes identical bytes.
## Usage: godot --headless --path . --script res://tools/derive_crystal_art.gd

const Props := preload("res://tools/derive_theme_props.gd")
const OUT_DIR := "res://assets/graphics/crystal-derived/"
const DIRT := "res://assets/graphics/particles/PNG/dirt_01.png"
const STAR := "res://assets/graphics/particles/PNG/star_06.png"

const OUTLINE := Color("1b1726")
const ROCK := Color("5a5470")
const ROCK_DARK := Color("2b2736")
const ROCK_LIGHT := Color("948bb0")
## Crystal colours: [lit facet, shaded facet, ridge highlight].
const CRYSTALS := {
	"a": [Color("7fe8f2"), Color("2f9fc0"), Color("e6fdff")],
	"b": [Color("b996ff"), Color("6a48c8"), Color("f1e8ff")],
	"c": [Color("ff9fd0"), Color("c4508f"), Color("ffeaf5")],
}
const PEEL := Color("f6d33c")
const PEEL_DARK := Color("d9a521")
const PEEL_INSIDE := Color("fff3c4")
const PEEL_TIP := Color("7a5524")
const DETAIL_PX := 256
const DETAIL_CELLS := 5


func _initialize() -> void:
	var dirt := _load(DIRT)
	var star := _load(STAR)
	if dirt == null or star == null:
		printerr("cannot read the source art")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var out := {
		"crystal_cluster_a": _cluster("a", [[70, 150, -0.32, 22], [112, 200, 0.02, 28], [154, 140, 0.34, 21],
				[92, 96, -0.6, 15], [140, 90, 0.62, 14]], Vector2i(230, 240), dirt, star),
		"crystal_cluster_b": _cluster("b", [[80, 170, -0.18, 25], [124, 120, 0.3, 20], [56, 104, -0.55, 16],
				[150, 80, 0.7, 13]], Vector2i(210, 220), dirt, star),
		"crystal_cluster_c": _cluster("c", [[66, 120, -0.25, 20], [100, 150, 0.12, 22], [134, 96, 0.5, 16]],
				Vector2i(190, 190), dirt, star),
		"crystal_glow": _glow(),
		"cave_rock_wall": _rocks(Vector2i(300, 190), [[Vector2(70, 120), Vector2(62, 52)],
				[Vector2(160, 96), Vector2(76, 64)], [Vector2(238, 124), Vector2(54, 46)],
				[Vector2(118, 150), Vector2(48, 30)], [Vector2(200, 156), Vector2(44, 28)]], dirt),
		"cave_rock_small": _rocks(Vector2i(170, 120), [[Vector2(66, 70), Vector2(48, 40)],
				[Vector2(116, 82), Vector2(38, 30)], [Vector2(88, 96), Vector2(30, 18)]], dirt),
		"banana_peel": _peel(),
		"cave_floor_detail@2": _detail(),
	}
	for name in out:
		var img: Image = out[name]
		var err := img.save_png(ProjectSettings.globalize_path(OUT_DIR + name + ".png"))
		if err != OK:
			printerr("cannot write %s (%d)" % [name, err])
			quit(1)
			return
		print("CRYSTAL %s %dx%d" % [name, img.get_width(), img.get_height()])
	quit(0)


func _load(path: String) -> Image:
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null or img.is_empty():
		return null
	img.convert(Image.FORMAT_RGBA8)
	return img


# --- Shapes ------------------------------------------------------------------------------------

func _sd_ellipse(p: Vector2, c: Vector2, r: Vector2) -> float:
	var q := (p - c) / r
	return (q.length() - 1.0) * minf(r.x, r.y)


## Signed distance to a convex or concave polygon (negative inside).
func _sd_poly(p: Vector2, pts: PackedVector2Array) -> float:
	var d := (p - pts[0]).length_squared()
	var s := 1.0
	var n := pts.size()
	var j := n - 1
	for i in n:
		var e := pts[j] - pts[i]
		var w := p - pts[i]
		var b := w - e * clampf(w.dot(e) / e.dot(e), 0.0, 1.0)
		d = minf(d, b.length_squared())
		var c1 := p.y >= pts[i].y
		var c2 := p.y < pts[j].y
		var c3 := e.x * w.y > e.y * w.x
		if (c1 and c2 and c3) or (not c1 and not c2 and not c3):
			s = -s
		j = i
	return s * sqrt(d)


## Paints a soft-edged shape given by a distance function over rect; colour comes from col(p, d).
func _paint(img: Image, rect: Rect2i, sd: Callable, col: Callable) -> void:
	var r := rect.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var p := Vector2(x + 0.5, y + 0.5)
			var d: float = sd.call(p)
			var a := clampf(0.5 - d, 0.0, 1.0)
			if a <= 0.0:
				continue
			var c: Color = col.call(p, d)
			var under := img.get_pixel(x, y)
			if under.a > 0.0:
				var mixed := Color(under.r, under.g, under.b).lerp(c, a)
				img.set_pixel(x, y, Color(mixed.r, mixed.g, mixed.b, maxf(under.a, a)))
			else:
				img.set_pixel(x, y, Color(c, a))


func _poly_box(pts: PackedVector2Array, pad: float) -> Rect2i:
	var lo := pts[0]
	var hi := pts[0]
	for q in pts:
		lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
		hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
	lo -= Vector2.ONE * pad
	hi += Vector2.ONE * pad
	return Rect2i(Vector2i(lo.floor()), Vector2i((hi - lo).ceil()) + Vector2i.ONE)


# --- Rocks -------------------------------------------------------------------------------------

## A rounded cave rock at c with radii r: lit from the upper left, speckled by the dirt stamp alpha.
func _rock(img: Image, c: Vector2, r: Vector2, dirt: Image, salt: int) -> void:
	var dw := dirt.get_width()
	var dh := dirt.get_height()
	var box := Rect2i(Vector2i((c - r).floor()) - Vector2i(3, 3), Vector2i((r * 2.0).ceil()) + Vector2i(7, 7))
	_paint(img, box, func(p: Vector2) -> float: return _sd_ellipse(p, c, r),
			func(p: Vector2, _d: float) -> Color:
				var q := (p - c) / r
				var lit := clampf(0.55 - 0.45 * (q.x + q.y) * 0.7, 0.0, 1.0)
				var col := ROCK_DARK.lerp(ROCK, lit)
				if lit > 0.8:
					col = col.lerp(ROCK_LIGHT, (lit - 0.8) * 3.0)
				var speck := dirt.get_pixel(int(p.x * 3.0 + salt * 37) % dw, int(p.y * 3.0 + salt * 53) % dh).a
				return Props._shade(col, 1.0 - speck * 0.22))


func _rocks(size: Vector2i, stones: Array, dirt: Image) -> Image:
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for k in stones.size():
		_rock(img, stones[k][0], stones[k][1], dirt, k + 3)
	Props._outline(img, 2, OUTLINE)
	return Props._trim(img, 2)


# --- Crystals ----------------------------------------------------------------------------------

## A cluster of shards [base x, height, lean, half width] on a rock base; canvas size size.
func _cluster(key: String, shards: Array, size: Vector2i, dirt: Image, star: Image) -> Image:
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var ground := float(size.y - 26)
	var order: Array = range(shards.size())
	order.sort_custom(func(a: int, b: int) -> bool: return float(shards[a][1]) > float(shards[b][1]))
	for i: int in order:
		var s: Array = shards[i]
		_shard(img, Vector2(float(s[0]), ground), float(s[1]), float(s[2]), float(s[3]), CRYSTALS[key], i)
	var mid := size.x * 0.5
	_rock(img, Vector2(mid - 46, ground + 6), Vector2(36, 18), dirt, 11)
	_rock(img, Vector2(mid + 40, ground + 8), Vector2(32, 16), dirt, 12)
	_rock(img, Vector2(mid - 4, ground + 12), Vector2(44, 15), dirt, 13)
	Props._outline(img, 2, OUTLINE)
	var top: Array = shards[order[0]]
	var tip := Vector2(float(top[0]) + sin(float(top[2])) * float(top[1]), ground - cos(float(top[2])) * float(top[1]))
	var sparkle := _luma_alpha(star)
	sparkle.resize(34, 34, Image.INTERPOLATE_BILINEAR)
	img.blend_rect(sparkle, Rect2i(Vector2i.ZERO, sparkle.get_size()), Vector2i(tip) + Vector2i(-6, 4))
	return Props._trim(img, 2)


## One shard: a six-sided prism leaning by lean radians, left facet lit, right facet shaded, bright centre ridge.
func _shard(img: Image, base: Vector2, height: float, lean: float, half: float, cols: Array, salt: int) -> void:
	var up := Vector2(sin(lean), -cos(lean))
	var side := Vector2(-up.y, up.x)
	var body := height - half * 1.3
	var tip := base + up * height
	var pts := PackedVector2Array([base - side * half, base - side * half + up * body, tip,
			base + side * half + up * body, base + side * half])
	var ridge := 0.12 + 0.1 * Props._hash(salt, 4, 9)
	_paint(img, _poly_box(pts, 3.0), func(p: Vector2) -> float: return _sd_poly(p, pts),
			func(p: Vector2, _d: float) -> Color:
				var across := (p - base).dot(side) / half
				var along := clampf((p - base).dot(up) / height, 0.0, 1.0)
				var col: Color = (cols[0] as Color).lerp(cols[1], clampf((across + 1.0) * 0.5, 0.0, 1.0) * 0.35) \
						if across < ridge else (cols[1] as Color)
				if absf(across - ridge) < 0.09:
					col = col.lerp(cols[2], 0.75)
				return col.lerp(cols[2], along * along * 0.35))


## White sprite whose alpha is the luma of src (the particle pack stars are white on black).
func _luma_alpha(src: Image) -> Image:
	var out := Image.create(src.get_width(), src.get_height(), false, Image.FORMAT_RGBA8)
	for y in src.get_height():
		for x in src.get_width():
			var c := src.get_pixel(x, y)
			out.set_pixel(x, y, Color(1, 1, 1, Props._luma(c) * c.a))
	return out


## Soft radial halo, white with a smooth falloff (tinted and pulsed in the level).
func _glow() -> Image:
	var px := 192
	var img := Image.create(px, px, false, Image.FORMAT_RGBA8)
	var c := Vector2(px, px) * 0.5
	for y in px:
		for x in px:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c) / (px * 0.5)
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a) * 0.85
			if a > 0.0:
				img.set_pixel(x, y, Color(1, 1, 1, a))
	return img


# --- Banana peel -------------------------------------------------------------------------------

func _peel() -> Image:
	var img := Image.create(170, 170, false, Image.FORMAT_RGBA8)
	var c := Vector2(85, 98)
	_tongue(img, c, 2.95, 70.0, -1.0)
	_tongue(img, c, 0.19, 70.0, 1.0)
	_body(img, c, c + Vector2(14, -78), c + Vector2(-18, -42))
	_tongue(img, c + Vector2(0, 4), 1.75, 56.0, 0.35)
	Props._outline(img, 3, OUTLINE)
	return Props._trim(img, 2)


## The curved banana body from base to top along a bend control point, tapering to a brown stem.
func _body(img: Image, base: Vector2, top: Vector2, bend: Vector2) -> void:
	var pts := PackedVector2Array()
	var steps := 12
	var side := []
	for i in steps + 1:
		var t := float(i) / steps
		var at := _bez(base, bend, top, t)
		var tangent := (_bez(base, bend, top, minf(t + 0.05, 1.0)) - _bez(base, bend, top, maxf(t - 0.05, 0.0))).normalized()
		var w := 17.0 * (1.0 - 0.75 * t * t) + 1.5
		side.append([at, Vector2(-tangent.y, tangent.x) * w])
	for e in side:
		pts.append(e[0] + e[1])
	for i in range(side.size() - 1, -1, -1):
		pts.append(side[i][0] - side[i][1])
	_paint(img, _poly_box(pts, 3.0), func(p: Vector2) -> float: return _sd_poly(p, pts),
			func(p: Vector2, _d: float) -> Color:
				var along := clampf((p.y - base.y) / (top.y - base.y), 0.0, 1.0)
				var shade := clampf((p.x - _bez(base, bend, top, along).x) / 17.0, -1.0, 1.0)
				var col := PEEL.lerp(PEEL_DARK, clampf(0.15 + shade * 0.45, 0.0, 1.0))
				if along > 0.86:
					col = col.lerp(PEEL_TIP, minf(1.0, (along - 0.86) * 8.0))
				return col)
	var stem := top + (top - bend).normalized() * 4.0
	_paint(img, Rect2i(Vector2i(stem) - Vector2i(8, 8), Vector2i(16, 16)),
			func(p: Vector2) -> float: return _sd_ellipse(p, stem, Vector2(4.5, 5.5)),
			func(_p: Vector2, _d: float) -> Color: return PEEL_TIP)


## One floppy peel tongue from the centre at angle, length len and curl (bend of the tip): yellow skin, a cream
## inside stripe and a brown tip.
func _tongue(img: Image, c: Vector2, angle: float, length: float, curl: float) -> void:
	var dir := Vector2.from_angle(angle)
	var tip_dir := dir.rotated(curl)
	var mid := c + dir * length * 0.55
	var tip := mid + tip_dir * length * 0.5
	var pts := PackedVector2Array()
	var steps := 10
	for i in steps + 1:
		var t := float(i) / steps
		var at := _bez(c, mid, tip, t)
		var tangent := (_bez(c, mid, tip, minf(t + 0.05, 1.0)) - _bez(c, mid, tip, maxf(t - 0.05, 0.0))).normalized()
		var w := 18.0 * (1.0 - 0.5 * t) + 2.5
		pts.append(at + Vector2(-tangent.y, tangent.x) * w)
	for i in range(steps, -1, -1):
		var t := float(i) / steps
		var at := _bez(c, mid, tip, t)
		var tangent := (_bez(c, mid, tip, minf(t + 0.05, 1.0)) - _bez(c, mid, tip, maxf(t - 0.05, 0.0))).normalized()
		var w := 18.0 * (1.0 - 0.5 * t) + 2.5
		pts.append(at - Vector2(-tangent.y, tangent.x) * w)
	_paint(img, _poly_box(pts, 3.0), func(p: Vector2) -> float: return _sd_poly(p, pts),
			func(p: Vector2, d: float) -> Color:
				var along := clampf((p - c).length() / length, 0.0, 1.0)
				var col := PEEL.lerp(PEEL_DARK, along * 0.4)
				if d < -5.0 and along > 0.25 and along < 0.7:
					col = col.lerp(PEEL_INSIDE, 0.8)
				if along > 0.72:
					col = col.lerp(PEEL_TIP, minf(1.0, (along - 0.72) * 5.0))
				return col)


func _bez(a: Vector2, b: Vector2, c: Vector2, t: float) -> Vector2:
	return a.lerp(b, t).lerp(b.lerp(c, t), t)


# --- Ground detail -----------------------------------------------------------------------------

## Distances to the nearest and second nearest wrapped cell point and the nearest cell id.
func _cells(x: float, y: float) -> Array:
	var size := float(DETAIL_PX) / DETAIL_CELLS
	var gx := int(floor(x / size))
	var gy := int(floor(y / size))
	var d1 := INF
	var d2 := INF
	var id := 0
	for oy in range(-1, 2):
		for ox in range(-1, 2):
			var cx := gx + ox
			var cy := gy + oy
			var wx := posmod(cx, DETAIL_CELLS)
			var wy := posmod(cy, DETAIL_CELLS)
			var px := (cx + 0.1 + 0.8 * Props._hash(wx, wy, 81)) * size
			var py := (cy + 0.1 + 0.8 * Props._hash(wx, wy, 87)) * size
			var d := Vector2(x - px, y - py).length()
			if d < d1:
				d2 = d1
				d1 = d
				id = wy * DETAIL_CELLS + wx
			elif d < d2:
				d2 = d
	return [d1, d2, id]


func _detail() -> Image:
	var img := Image.create(DETAIL_PX, DETAIL_PX, false, Image.FORMAT_RGBA8)
	for y in DETAIL_PX:
		for x in DETAIL_PX:
			var cell := _cells(x + 0.5, y + 0.5)
			var crack := clampf((float(cell[1]) - float(cell[0])) / 4.0, 0.0, 1.0)
			var tone := (Props._hash(int(cell[2]), 5, 91) - 0.5) * 0.26
			var speck := Props._hash(x, y, 93) - 0.5
			var v := 0.55 + tone + speck * 0.09 - float(cell[0]) / (DETAIL_PX / DETAIL_CELLS) * 0.12
			v = lerpf(0.22, v, smoothstep(0.0, 1.0, crack))
			v = clampf(v, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v, v, 1.0))
	return img
