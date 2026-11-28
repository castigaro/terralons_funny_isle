extends SceneTree
## Offline art tool for Sky Temple Ruins (BI-32): derives the temple set dressing, the wind banner and the leaf particle
## from CC0 Kenney art already in the repo and writes them to assets/graphics/temple-derived/.
## - column.png: a fluted limestone column (plinth, shaft with flutes and cracks, capital) on grass tufts of
##   foliagePack_021 (foliage pack) tinted pale green; the stone is speckled by the alpha of the particle pack's dirt_01.
## - column_broken.png: a broken column stump with a jagged top and fallen drums beside it.
## - stairs.png: a flight of four weathered steps between two side blocks.
## - statue.png: a friendly stone owl guardian on a plinth.
## - banner.png: a warm red pennant with a gold border and a sun disc; pole.png: its wooden pole with a gold finial.
## - leaf.png: a small leaf for the wind particles.
## - wind_arrow.png: a 64x64 east-pointing arrow with a shaft and a sharp head for the wind chip of the HUD.
## - flagstone_detail@2.png: a seamless detail texture of cut limestone blocks in running bond with dark joints,
##   hairline cracks and speckles for the ground shader.
## Every sprite gets the dark drawn outline of the palette style. Deterministic: no randomness and no clock, so a
## rerun writes identical bytes.
## Usage: godot --headless --path . --script res://tools/derive_temple_art.gd

const Props := preload("res://tools/derive_theme_props.gd")
const OUT_DIR := "res://assets/graphics/temple-derived/"
const GRASS := "res://assets/graphics/foliage/PNG/Retina/foliagePack_021.png"
const DIRT := "res://assets/graphics/particles/PNG/dirt_01.png"

const OUTLINE := Color("3a3024")
const STONE := Color("d8ccae")
const STONE_LIGHT := Color("f0e7cf")
const STONE_DARK := Color("9a8e72")
const CRACK := Color("6e6450")
const MOSS := Color("8fa45a")
const TUFT_TINT := Color(0.72, 0.82, 0.55)
const CLOTH := Color("b8433a")
const CLOTH_DARK := Color("82302a")
const GOLD := Color("e0b44c")
const WOOD := Color("8a5a34")
const WOOD_DARK := Color("5e3b20")
const LEAF := Color("7fae3e")
const LEAF_LIGHT := Color("b5d36a")
const EYE := Color("f6e7a8")
const DETAIL_PX := 256
const DETAIL_ROWS := 6


func _initialize() -> void:
	var grass := _load(GRASS)
	var dirt := _load(DIRT)
	if grass == null or dirt == null:
		printerr("cannot read the source art")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var out := {
		"column": _column(grass, dirt),
		"column_broken": _broken(grass, dirt),
		"stairs": _stairs(dirt),
		"statue": _statue(grass, dirt),
		"banner": _banner(),
		"pole": _pole(),
		"leaf": _leaf(),
		"wind_arrow": _wind_arrow(),
		"flagstone_detail@2": _detail(),
	}
	for name in out:
		var img: Image = out[name]
		var err := img.save_png(ProjectSettings.globalize_path(OUT_DIR + name + ".png"))
		if err != OK:
			printerr("cannot write %s (%d)" % [name, err])
			quit(1)
			return
		print("TEMPLE %s %dx%d" % [name, img.get_width(), img.get_height()])
	quit(0)


func _load(path: String) -> Image:
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null or img.is_empty():
		return null
	img.convert(Image.FORMAT_RGBA8)
	return img


# --- Shapes ------------------------------------------------------------------------------------

func _sd_box(p: Vector2, c: Vector2, half: Vector2, r: float) -> float:
	var q := (p - c).abs() - half + Vector2.ONE * r
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - r


func _sd_ellipse(p: Vector2, c: Vector2, r: Vector2) -> float:
	var q := (p - c) / r
	return (q.length() - 1.0) * minf(r.x, r.y)


func _sd_segment(p: Vector2, a: Vector2, b: Vector2, r: float) -> float:
	var pa := p - a
	var ba := b - a
	var h := clampf(pa.dot(ba) / maxf(ba.dot(ba), 0.0001), 0.0, 1.0)
	return (pa - ba * h).length() - r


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


func _rect_of(c: Vector2, half: Vector2, pad: float) -> Rect2i:
	var lo := c - half - Vector2.ONE * pad
	return Rect2i(Vector2i(lo.floor()), Vector2i((half * 2.0 + Vector2.ONE * pad * 2.0).ceil()) + Vector2i.ONE)


## Weathered limestone colour at p: lit from the left by across (-1..1), speckled by the dirt stamp alpha.
func _stone_col(p: Vector2, across: float, dirt: Image, salt: int) -> Color:
	var lit := clampf(0.62 - 0.4 * across, 0.0, 1.0)
	var col := STONE_DARK.lerp(STONE, lit)
	if lit > 0.75:
		col = col.lerp(STONE_LIGHT, (lit - 0.75) * 2.5)
	var speck := dirt.get_pixel(int(p.x * 3.0 + salt * 37) % dirt.get_width(), int(p.y * 3.0 + salt * 53) % dirt.get_height()).a
	return Props._shade(col, 1.0 - speck * 0.16)


## A stone block centred at c with half size half and a small corner radius.
func _block(img: Image, c: Vector2, half: Vector2, dirt: Image, salt: int) -> void:
	_paint(img, _rect_of(c, half, 2.0), func(p: Vector2) -> float: return _sd_box(p, c, half, 3.0),
			func(p: Vector2, _d: float) -> Color: return _stone_col(p, (p.x - c.x) / half.x, dirt, salt))


## A hairline crack polyline.
func _crack(img: Image, pts: Array) -> void:
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		_paint(img, _rect_of((a + b) * 0.5, ((b - a) * 0.5).abs(), 3.0),
				func(p: Vector2) -> float: return _sd_segment(p, a, b, 0.9),
				func(_p: Vector2, _d: float) -> Color: return CRACK)


## A fluted shaft from top to bottom (y) of width w centred at x; jagged gives the broken top a saw edge.
func _shaft(img: Image, x: float, top: float, bottom: float, w: float, dirt: Image, jagged: bool) -> void:
	var half := Vector2(w * 0.5, (bottom - top) * 0.5)
	var c := Vector2(x, (top + bottom) * 0.5)
	_paint(img, _rect_of(c, half, 2.0), func(p: Vector2) -> float:
				var d := _sd_box(p, c, half, 1.0)
				if jagged:
					var saw := top + 10.0 + 9.0 * absf(sin((p.x - x) * 0.21)) + 6.0 * Props._hash(int(p.x / 6.0), 1, 9)
					d = maxf(d, saw - p.y)
				return d,
			func(p: Vector2, _d: float) -> Color:
				var across := (p.x - x) / half.x
				var col := _stone_col(p, across, dirt, 3)
				var flute := absf(sin(across * PI * 3.5))
				return Props._shade(col, 0.86 + 0.14 * flute))


func _tufts(img: Image, grass: Image, xs: Array, ground: int, scale: float) -> void:
	var tuft := grass.duplicate() as Image
	for y in tuft.get_height():
		for x in tuft.get_width():
			var t := tuft.get_pixel(x, y)
			tuft.set_pixel(x, y, Color(t.r * TUFT_TINT.r, t.g * TUFT_TINT.g, t.b * TUFT_TINT.b, t.a))
	tuft.resize(int(tuft.get_width() * scale), int(tuft.get_height() * scale), Image.INTERPOLATE_BILINEAR)
	for x in xs:
		img.blend_rect(tuft, Rect2i(Vector2i.ZERO, tuft.get_size()),
				Vector2i(int(x) - tuft.get_width() / 2, ground - tuft.get_height()))


# --- Temple props ------------------------------------------------------------------------------

func _column(grass: Image, dirt: Image) -> Image:
	var img := Image.create(150, 340, false, Image.FORMAT_RGBA8)
	_block(img, Vector2(75, 312), Vector2(56, 13), dirt, 1)
	_block(img, Vector2(75, 293), Vector2(46, 8), dirt, 2)
	_shaft(img, 75, 46, 286, 62, dirt, false)
	_block(img, Vector2(75, 40), Vector2(44, 8), dirt, 4)
	_block(img, Vector2(75, 22), Vector2(56, 12), dirt, 5)
	_crack(img, [Vector2(62, 120), Vector2(68, 146), Vector2(64, 170), Vector2(71, 196)])
	_crack(img, [Vector2(90, 230), Vector2(84, 252), Vector2(88, 270)])
	_moss(img, Vector2(52, 300), Vector2(22, 8))
	_tufts(img, grass, [30, 122], 336, 0.55)
	Props._outline(img, 2, OUTLINE)
	return Props._trim(img, 2)


func _broken(grass: Image, dirt: Image) -> Image:
	var img := Image.create(230, 220, false, Image.FORMAT_RGBA8)
	_block(img, Vector2(90, 192), Vector2(56, 13), dirt, 6)
	_shaft(img, 90, 64, 182, 62, dirt, true)
	_crack(img, [Vector2(80, 110), Vector2(86, 134), Vector2(82, 160)])
	_drum(img, Vector2(182, 186), Vector2(30, 22), dirt, 7)
	_drum(img, Vector2(160, 206), Vector2(16, 10), dirt, 8)
	_moss(img, Vector2(66, 196), Vector2(20, 7))
	_tufts(img, grass, [28, 205], 216, 0.5)
	Props._outline(img, 2, OUTLINE)
	return Props._trim(img, 2)


## A fallen column drum seen end-on: an ellipse with a darker rim and concentric tool marks.
func _drum(img: Image, c: Vector2, r: Vector2, dirt: Image, salt: int) -> void:
	_paint(img, _rect_of(c, r, 2.0), func(p: Vector2) -> float: return _sd_ellipse(p, c, r),
			func(p: Vector2, d: float) -> Color:
				var col := _stone_col(p, (p.x - c.x) / r.x, dirt, salt)
				var ring := absf(sin(((p - c) / r).length() * 9.0))
				col = Props._shade(col, 0.9 + 0.1 * ring)
				return col.lerp(STONE_DARK, clampf(1.0 + d / 4.0, 0.0, 1.0) * 0.6))


func _moss(img: Image, c: Vector2, r: Vector2) -> void:
	_paint(img, _rect_of(c, r, 2.0), func(p: Vector2) -> float:
				return _sd_ellipse(p, c, r) + 3.0 * Props._hash(int(p.x / 3.0), int(p.y / 3.0), 21),
			func(p: Vector2, _d: float) -> Color: return MOSS.lerp(Color("b6c97a"), Props._hash(int(p.x), int(p.y), 23) * 0.5))


func _stairs(dirt: Image) -> Image:
	var img := Image.create(300, 190, false, Image.FORMAT_RGBA8)
	var steps := 4
	for k in steps:
		var y := 166.0 - k * 34.0
		var half_w := 112.0 - k * 6.0
		_block(img, Vector2(150, y), Vector2(half_w, 16), dirt, 10 + k)
		_paint(img, _rect_of(Vector2(150, y - 13.0), Vector2(half_w - 4.0, 3.0), 1.0),
				func(p: Vector2) -> float: return _sd_box(p, Vector2(150, y - 13.0), Vector2(half_w - 4.0, 3.0), 1.0),
				func(_p: Vector2, _d: float) -> Color: return STONE_LIGHT)
	for s: float in [-1.0, 1.0]:
		_block(img, Vector2(150 + s * 126.0, 112), Vector2(18, 70), dirt, 20 + int(s))
	_crack(img, [Vector2(96, 150), Vector2(110, 160), Vector2(104, 176)])
	_crack(img, [Vector2(190, 92), Vector2(200, 104)])
	_moss(img, Vector2(40, 176), Vector2(16, 6))
	_moss(img, Vector2(262, 70), Vector2(12, 5))
	Props._outline(img, 2, OUTLINE)
	return Props._trim(img, 2)


func _statue(grass: Image, dirt: Image) -> Image:
	var img := Image.create(170, 260, false, Image.FORMAT_RGBA8)
	_block(img, Vector2(85, 232), Vector2(58, 18), dirt, 30)
	_block(img, Vector2(85, 206), Vector2(48, 9), dirt, 31)
	var body := Vector2(85, 150)
	_paint(img, _rect_of(body, Vector2(44, 52), 2.0), func(p: Vector2) -> float: return _sd_ellipse(p, body, Vector2(42, 50)),
			func(p: Vector2, _d: float) -> Color:
				var col := _stone_col(p, (p.x - body.x) / 42.0, dirt, 32)
				var feather := absf(sin((p.y - body.y) * 0.32 + absf(p.x - body.x) * 0.12))
				return Props._shade(col, 0.9 + 0.1 * feather))
	var head := Vector2(85, 84)
	_paint(img, _rect_of(head, Vector2(38, 32), 2.0), func(p: Vector2) -> float: return _sd_ellipse(p, head, Vector2(36, 30)),
			func(p: Vector2, _d: float) -> Color: return _stone_col(p, (p.x - head.x) / 36.0, dirt, 33))
	for s: float in [-1.0, 1.0]:
		var tip := head + Vector2(s * 30.0, -38.0)
		_paint(img, _rect_of(head + Vector2(s * 24.0, -26.0), Vector2(12, 16), 2.0),
				func(p: Vector2) -> float: return _sd_segment(p, head + Vector2(s * 20.0, -18.0), tip, 6.0),
				func(p: Vector2, _d: float) -> Color: return _stone_col(p, s * 0.6, dirt, 34))
		var eye := head + Vector2(s * 15.0, 2.0)
		_paint(img, _rect_of(eye, Vector2(12, 12), 1.0), func(p: Vector2) -> float: return _sd_ellipse(p, eye, Vector2(11, 11)),
				func(p: Vector2, d: float) -> Color: return STONE_DARK if d > -3.0 else EYE)
		_paint(img, _rect_of(eye, Vector2(5, 5), 1.0), func(p: Vector2) -> float: return _sd_ellipse(p, eye, Vector2(4, 4)),
				func(_p: Vector2, _d: float) -> Color: return OUTLINE)
		var wing := body + Vector2(s * 30.0, 8.0)
		_paint(img, _rect_of(wing, Vector2(16, 38), 2.0), func(p: Vector2) -> float: return _sd_ellipse(p, wing, Vector2(14, 36)),
				func(p: Vector2, _d: float) -> Color: return Props._shade(_stone_col(p, s, dirt, 35), 0.85))
	var beak := head + Vector2(0, 16)
	_paint(img, _rect_of(beak, Vector2(6, 8), 1.0), func(p: Vector2) -> float:
				var q := p - beak
				return maxf(absf(q.x) - (6.0 - (q.y + 6.0) * 0.45), absf(q.y) - 6.0),
			func(_p: Vector2, _d: float) -> Color: return GOLD.lerp(STONE_DARK, 0.4))
	_crack(img, [Vector2(104, 132), Vector2(110, 150), Vector2(106, 168)])
	_moss(img, Vector2(60, 238), Vector2(20, 7))
	_tufts(img, grass, [30, 140], 256, 0.5)
	Props._outline(img, 2, OUTLINE)
	return Props._trim(img, 2)


## Pennant streaming to the right from its left edge: a red cloth with a swallowtail end, gold border and sun disc.
func _banner() -> Image:
	var img := Image.create(150, 80, false, Image.FORMAT_RGBA8)
	var sd := func(p: Vector2) -> float:
		var top := 10.0 + p.x * 0.06
		var bottom := 70.0 - p.x * 0.06
		var d := maxf(top - p.y, p.y - bottom)
		d = maxf(d, 4.0 - p.x)
		var notch := 140.0 - absf(p.y - 40.0) * 0.9
		return maxf(d, p.x - notch)
	_paint(img, Rect2i(0, 0, 150, 80), sd, func(p: Vector2, d: float) -> Color:
			var wave := 0.9 + 0.1 * sin(p.x * 0.12)
			var col := Props._shade(CLOTH.lerp(CLOTH_DARK, clampf((p.y - 40.0) / 40.0, 0.0, 1.0) * 0.5), wave)
			if d > -5.0:
				col = GOLD
			var sun := Vector2(46, 40)
			var r := p.distance_to(sun)
			if r < 12.0:
				col = GOLD
			elif r < 20.0 and absf(sin(atan2(p.y - sun.y, p.x - sun.x) * 6.0)) > 0.75:
				col = GOLD
			return col)
	Props._outline(img, 2, OUTLINE)
	return Props._trim(img, 2)


func _pole() -> Image:
	var img := Image.create(40, 240, false, Image.FORMAT_RGBA8)
	_paint(img, Rect2i(10, 14, 20, 222), func(p: Vector2) -> float: return _sd_box(p, Vector2(20, 126), Vector2(5, 108), 2.0),
			func(p: Vector2, _d: float) -> Color: return WOOD_DARK.lerp(WOOD, clampf(1.0 - (p.x - 15.0) / 10.0, 0.0, 1.0)))
	var knob := Vector2(20, 14)
	_paint(img, _rect_of(knob, Vector2(10, 10), 1.0), func(p: Vector2) -> float: return _sd_ellipse(p, knob, Vector2(9, 9)),
			func(p: Vector2, _d: float) -> Color: return GOLD.lerp(Color("fff1b8"), clampf(1.0 - p.distance_to(knob + Vector2(-3, -3)) / 7.0, 0.0, 1.0)))
	Props._outline(img, 2, OUTLINE)
	return Props._trim(img, 2)


func _leaf() -> Image:
	var img := Image.create(40, 24, false, Image.FORMAT_RGBA8)
	var c := Vector2(20, 12)
	_paint(img, Rect2i(0, 0, 40, 24), func(p: Vector2) -> float: return _sd_ellipse(p, c, Vector2(15, 7)),
			func(p: Vector2, _d: float) -> Color:
				var vein := absf(p.y - c.y) < 0.9
				return LEAF.lerp(Color("4f7a26"), 0.5) if vein else LEAF.lerp(LEAF_LIGHT, clampf((c.y - p.y) / 7.0, 0.0, 1.0)))
	Props._outline(img, 1, OUTLINE)
	return Props._trim(img, 1)


## East-pointing arrow on a 64x64 canvas (rotation 0 = east): a 14 px shaft and a sharp 38 px head, light fill with
## the 3 px palette outline; not trimmed, so the arrow turns around the canvas centre.
func _wind_arrow() -> Image:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	var tip := Vector2(60, 32)
	var up := Vector2(19, -26).normalized()
	var down := Vector2(19, 26).normalized()
	_paint(img, Rect2i(0, 0, 64, 64), func(p: Vector2) -> float:
				var shaft := _sd_box(p, Vector2(21, 32), Vector2(16, 7), 1.0)
				var head := maxf(maxf((p - tip).dot(up), (p - tip).dot(down)), 34.0 - p.x)
				return minf(shaft, head),
			func(p: Vector2, _d: float) -> Color: return STONE_LIGHT.lerp(Color.WHITE, clampf((40.0 - p.y) / 30.0, 0.0, 1.0) * 0.6))
	Props._outline(img, 3, OUTLINE)
	return img


# --- Ground detail -----------------------------------------------------------------------------

## Seamless cut-stone blocks in running bond: each row has its own block widths summing to DETAIL_PX and a row
## offset; joints are dark, every block gets its own tone, speckles and some a hairline crack.
func _detail() -> Image:
	var img := Image.create(DETAIL_PX, DETAIL_PX, false, Image.FORMAT_RGBA8)
	var row_h := float(DETAIL_PX) / DETAIL_ROWS
	var rows: Array = []
	for r in DETAIL_ROWS:
		var cuts: Array = [0.0]
		var x := 0.0
		var k := 0
		while true:
			var w := 52.0 + 40.0 * Props._hash(r, k, 81)
			if x + w > DETAIL_PX - 40.0:
				break
			x += w
			cuts.append(x)
			k += 1
		cuts.append(float(DETAIL_PX))
		rows.append({"cuts": cuts, "shift": float(int(Props._hash(r, 0, 83) * DETAIL_PX))})
	for y in DETAIL_PX:
		var r := int(y / row_h)
		var fy := fmod(float(y) + 0.5, row_h)
		var info: Dictionary = rows[r]
		var cuts: Array = info["cuts"]
		for x in DETAIL_PX:
			var lx := fposmod(float(x) + 0.5 + float(info["shift"]), float(DETAIL_PX))
			var idx := 0
			while idx < cuts.size() - 2 and lx >= float(cuts[idx + 1]):
				idx += 1
			var edge_x := minf(lx - float(cuts[idx]), float(cuts[idx + 1]) - lx)
			var edge := minf(edge_x, minf(fy, row_h - fy))
			var joint := smoothstep(0.0, 4.0, edge - 1.0)
			var tone := (Props._hash(r, idx, 85) - 0.5) * 0.2
			var speck := Props._hash(x, y, 87) - 0.5
			var v := 0.6 + tone + speck * 0.08
			if Props._hash(r, idx, 89) > 0.6:
				var cx := float(cuts[idx]) + (float(cuts[idx + 1]) - float(cuts[idx])) * (0.3 + 0.4 * Props._hash(r, idx, 91))
				var line := absf(lx - (cx + sin(fy * 0.35 + idx) * 4.0 + fy * 0.25))
				if line < 0.8:
					v -= 0.22
			v = lerpf(0.2, v, joint)
			v = clampf(v, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v, v, 1.0))
	return img
