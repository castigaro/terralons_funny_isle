extends SceneTree
## Offline art tool for Bamboo Hot Springs (BI-30): derives the bamboo, vent and pool rim sprites and the stone and
## moss detail texture from CC0 Kenney art already in the repo and writes them to assets/graphics/bamboo-derived/.
## - bamboo_stalks.png: a tall stand of five bamboo culms (segmented capsules with darker node rings) with leaf sprays
##   drawn in the foliage palette, on grass tufts of foliagePack_021 (foliage pack) tinted moss green.
## - bamboo_clump.png: a low clump of three culms with the same leaves and tufts.
## - stone_vent.png: a ring of rounded stones around a small turquoise spring, shaded like the rocks of the particle
##   pack's dirt_01 stamps (their alpha speckles the stone faces).
## - pool_rim.png: a cluster of mossy rounded stones with a grass tuft of foliagePack_021 for the pool shores.
## - stone_moss_detail@2.png: a seamless flagstone detail texture (wrapped cells with dark joints and speckles) for the
##   ground shader.
## Every sprite gets the dark drawn outline of the palette style. Deterministic: no randomness and no clock, so a
## rerun writes identical bytes.
## Usage: godot --headless --path . --script res://tools/derive_bamboo_art.gd

const Props := preload("res://tools/derive_theme_props.gd")
const OUT_DIR := "res://assets/graphics/bamboo-derived/"
const GRASS := "res://assets/graphics/foliage/PNG/Retina/foliagePack_021.png"
const DIRT := "res://assets/graphics/particles/PNG/dirt_01.png"

const OUTLINE := Color("26331c")
const STALK := Color("a6c24e")
const STALK_DARK := Color("5f7a2a")
const STALK_NODE := Color("4a5f22")
const LEAF := Color("4f9a3a")
const LEAF_LIGHT := Color("86c25a")
const TUFT_TINT := Color(0.55, 0.75, 0.42)
const STONE := Color("a7ada0")
const STONE_DARK := Color("5d655d")
const STONE_LIGHT := Color("d3d6c8")
const MOSS := Color("6f9a3e")
const MOSS_LIGHT := Color("9cc265")
const SPRING := Color("3fc4c0")
const SPRING_DEEP := Color("1f7f8a")
const FOAM := Color("e9fbf6")
const DETAIL_PX := 256
const DETAIL_CELLS := 6


func _initialize() -> void:
	var grass := _load(GRASS)
	var dirt := _load(DIRT)
	if grass == null or dirt == null:
		printerr("cannot read the source art")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var out := {
		"bamboo_stalks": _stand(grass, [[60, 400, -0.05, 10.0], [102, 450, 0.02, 11.0], [146, 420, 0.06, 10.0],
				[188, 360, 0.1, 9.0], [128, 300, -0.12, 8.5]], Vector2i(260, 470)),
		"bamboo_clump": _stand(grass, [[64, 230, -0.08, 9.0], [104, 270, 0.03, 9.5], [140, 210, 0.12, 8.5]],
				Vector2i(210, 300)),
		"stone_vent": _vent(dirt),
		"pool_rim": _rim(grass, dirt),
		"stone_moss_detail@2": _detail(),
	}
	for name in out:
		var img: Image = out[name]
		var err := img.save_png(ProjectSettings.globalize_path(OUT_DIR + name + ".png"))
		if err != OK:
			printerr("cannot write %s (%d)" % [name, err])
			quit(1)
			return
		print("BAMBOO %s %dx%d" % [name, img.get_width(), img.get_height()])
	quit(0)


func _load(path: String) -> Image:
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null or img.is_empty():
		return null
	img.convert(Image.FORMAT_RGBA8)
	return img


# --- Shapes ------------------------------------------------------------------------------------

func _sd_capsule(p: Vector2, a: Vector2, b: Vector2, r: float) -> float:
	var pa := p - a
	var ba := b - a
	var h := clampf(pa.dot(ba) / ba.dot(ba), 0.0, 1.0)
	return (pa - ba * h).length() - r


func _sd_ellipse(p: Vector2, c: Vector2, r: Vector2) -> float:
	var q := (p - c) / r
	return (q.length() - 1.0) * minf(r.x, r.y)


## Leaf blade from base along dir: a pointed ellipse of length len and width w.
func _sd_leaf(p: Vector2, base: Vector2, dir: Vector2, length: float, w: float) -> float:
	var q := p - base
	var u := q.dot(dir)
	var v := q.dot(Vector2(-dir.y, dir.x))
	var t := clampf(u / length, 0.0, 1.0)
	var half := w * 0.5 * sin(PI * t) * (1.0 - 0.35 * t)
	if u < 0.0 or u > length:
		return minf(q.length(), (q - dir * length).length()) + 0.5
	return absf(v) - half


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


func _box(a: Vector2, b: Vector2, pad: float) -> Rect2i:
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * pad
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * pad
	return Rect2i(Vector2i(lo.floor()), Vector2i((hi - lo).ceil()) + Vector2i.ONE)


# --- Bamboo ------------------------------------------------------------------------------------

## A stand of culms [base x, height, lean, radius] on tufts; canvas size size.
func _stand(grass: Image, culms: Array, size: Vector2i) -> Image:
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var ground := size.y - 18
	var tops: Array = []
	for i in culms.size():
		var c: Array = culms[i]
		var base := Vector2(float(c[0]), float(ground))
		var top := base + Vector2(float(c[2]) * float(c[1]), -float(c[1]))
		_culm(img, base, top, float(c[3]), i)
		tops.append([base, top])
	for i in tops.size():
		_leaves(img, tops[i][0], tops[i][1], i)
	var tuft := grass.duplicate() as Image
	_tint(tuft, TUFT_TINT)
	var tw := tuft.get_width()
	var th := tuft.get_height()
	tuft.resize(int(tw * 0.8), int(th * 0.8), Image.INTERPOLATE_BILINEAR)
	for k in 3:
		var x := int(size.x * (0.18 + 0.3 * k)) - tuft.get_width() / 2
		img.blend_rect(tuft, Rect2i(Vector2i.ZERO, tuft.get_size()), Vector2i(x, size.y - tuft.get_height() - 4))
	Props._outline(img, 2, OUTLINE)
	return Props._trim(img, 2)


## One culm from base to top: a shaded capsule with a node ring every segment.
func _culm(img: Image, base: Vector2, top: Vector2, r: float, salt: int) -> void:
	var axis := (top - base).normalized()
	var side := Vector2(-axis.y, axis.x)
	_paint(img, _box(base, top, r + 3.0), func(p: Vector2) -> float: return _sd_capsule(p, base, top, r),
			func(p: Vector2, _d: float) -> Color:
				var across := (p - base).dot(side) / r
				var shade := 1.0 - 0.45 * absf(across + 0.25)
				return STALK_DARK.lerp(STALK, clampf(shade, 0.0, 1.0)))
	var length := base.distance_to(top)
	var seg := 40.0 + Props._hash(salt, 1, 3) * 12.0
	var t := seg
	while t < length - 8.0:
		var at := base + axis * t
		_paint(img, _box(at - side * (r + 2.0), at + side * (r + 2.0), 5.0),
				func(p: Vector2) -> float: return _sd_capsule(p, at - side * (r + 1.0), at + side * (r + 1.0), 2.2),
				func(_p: Vector2, _d: float) -> Color: return STALK_NODE)
		t += seg


## Leaf sprays at the upper nodes of a culm: pointed blades fanning out to both sides.
func _leaves(img: Image, base: Vector2, top: Vector2, salt: int) -> void:
	var axis := (top - base).normalized()
	for k in 4:
		var at := top.lerp(base, 0.08 + 0.17 * k)
		for s: float in [-1.0, 1.0]:
			var ang := s * (0.9 + 0.35 * Props._hash(salt, k, int(s * 7.0) + 11)) - 0.25 * s * k
			var dir := axis.rotated(ang)
			var length := 46.0 + 22.0 * Props._hash(salt, k, int(s * 3.0) + 17)
			var w := 13.0
			_paint(img, _box(at, at + dir * length, w), func(p: Vector2) -> float: return _sd_leaf(p, at, dir, length, w),
					func(p: Vector2, d: float) -> Color:
						var mid := clampf(-d / 3.0, 0.0, 1.0)
						var along := clampf((p - at).dot(dir) / length, 0.0, 1.0)
						return LEAF.lerp(LEAF_LIGHT, mid * (1.0 - along) * 0.8))


func _tint(img: Image, mul: Color) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(c.r * mul.r, c.g * mul.g, c.b * mul.b, c.a))


# --- Stones ------------------------------------------------------------------------------------

## A rounded stone at c with radii r: lit from the upper left, speckled by the dirt stamp alpha, optional moss cap.
func _stone(img: Image, c: Vector2, r: Vector2, dirt: Image, moss: bool, salt: int) -> void:
	var dw := dirt.get_width()
	var dh := dirt.get_height()
	_paint(img, _box(c - r, c + r, 3.0), func(p: Vector2) -> float: return _sd_ellipse(p, c, r),
			func(p: Vector2, _d: float) -> Color:
				var q := (p - c) / r
				var lit := clampf(0.55 - 0.45 * (q.x + q.y) * 0.7, 0.0, 1.0)
				var col := STONE_DARK.lerp(STONE, lit)
				if lit > 0.8:
					col = col.lerp(STONE_LIGHT, (lit - 0.8) * 3.0)
				var speck := dirt.get_pixel(int(p.x * 3.0 + salt * 37) % dw, int(p.y * 3.0 + salt * 53) % dh).a
				col = Props._shade(col, 1.0 - speck * 0.18)
				if moss and q.y < -0.15 + 0.25 * sin(q.x * 5.0 + salt):
					var m := MOSS.lerp(MOSS_LIGHT, clampf(-q.y, 0.0, 1.0) * 0.7)
					col = col.lerp(m, 0.85)
				return col)


func _vent(dirt: Image) -> Image:
	var img := Image.create(190, 140, false, Image.FORMAT_RGBA8)
	var c := Vector2(95, 72)
	var water := Vector2(44, 27)
	_paint(img, _box(c - water, c + water, 3.0), func(p: Vector2) -> float: return _sd_ellipse(p, c, water),
			func(p: Vector2, d: float) -> Color:
				var depth := clampf(-d / 18.0, 0.0, 1.0)
				return SPRING.lerp(SPRING_DEEP, depth))
	for k in 3:
		var bc := c + Vector2(-14 + 15 * k, -4 + 5 * (k % 2))
		var br := 4.0 - k * 0.6
		_paint(img, _box(bc, bc, br + 2.0), func(p: Vector2) -> float: return absf(p.distance_to(bc) - br) - 0.9,
				func(_p: Vector2, _d: float) -> Color: return FOAM)
	var stones := 11
	for k in stones:
		var a := TAU * float(k) / float(stones) + 0.2
		var sc := c + Vector2(cos(a) * 62.0, sin(a) * 40.0)
		var sr := Vector2(17.0, 13.0) * (0.85 + 0.3 * Props._hash(k, 2, 5))
		_stone(img, sc, sr, dirt, false, k)
	Props._outline(img, 2, OUTLINE)
	return Props._trim(img, 2)


func _rim(grass: Image, dirt: Image) -> Image:
	var img := Image.create(240, 150, false, Image.FORMAT_RGBA8)
	var stones := [[Vector2(52, 98), Vector2(38, 30)], [Vector2(112, 86), Vector2(46, 36)],
			[Vector2(176, 100), Vector2(36, 28)], [Vector2(86, 120), Vector2(30, 20)], [Vector2(150, 122), Vector2(28, 19)]]
	for k in stones.size():
		_stone(img, stones[k][0], stones[k][1], dirt, true, k + 20)
	var tuft := grass.duplicate() as Image
	_tint(tuft, TUFT_TINT)
	tuft.resize(int(tuft.get_width() * 0.7), int(tuft.get_height() * 0.7), Image.INTERPOLATE_BILINEAR)
	img.blend_rect(tuft, Rect2i(Vector2i.ZERO, tuft.get_size()), Vector2i(196 - tuft.get_width() / 2, 144 - tuft.get_height()))
	Props._outline(img, 2, OUTLINE)
	return Props._trim(img, 2)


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
			var px := (cx + 0.15 + 0.7 * Props._hash(wx, wy, 61)) * size
			var py := (cy + 0.15 + 0.7 * Props._hash(wx, wy, 67)) * size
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
			var joint := clampf((float(cell[1]) - float(cell[0])) / 7.0, 0.0, 1.0)
			var tone := (Props._hash(int(cell[2]), 3, 71) - 0.5) * 0.22
			var speck := Props._hash(x, y, 73) - 0.5
			var v := 0.56 + tone + speck * 0.07
			v = lerpf(0.18, v, smoothstep(0.0, 1.0, joint))
			v = clampf(v, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v, v, 1.0))
	return img
