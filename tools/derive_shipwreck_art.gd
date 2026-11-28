extends SceneTree
## Offline art tool for Shipwreck Cove (BI-29): derives the wreck, rigging, deck, barrel and crate sprites and the wet
## sand detail texture from CC0 Kenney art already in the repo and writes them to assets/graphics/shipwreck-derived/.
## - wreck_hull.png: the damaged hull hullLarge (3) of the pirate pack with the plain torn sail sailLarge (2) slipped
##   across its deck, a broken mast stump and the crow's nest nest.png lying beside it, turned to lie almost flat.
##   The sail carries no skull, cross or flag emblem (checked by eye); no cannon, crew or flag part is used.
## - wreck_fragment.png: the damaged small hull hullSmall (3), turned the other way.
## - rigging.png: a fallen mast (the pole and plank colours of the pack) with its yard, the nest and loose rope lines
##   and a rope coil drawn into the pixels.
## - deck_planks.png: a patch of loose deck boards in the colour of the pack plank wood (4), with a feathered edge so
##   overlapping patches show no hard rectangle.
## - barrel.png, barrel_pile.png and crate.png: barrel tops and crates of the topdown-shooter tilesheet, built with the
##   helpers of tools/derive_theme_props.gd.
## - wet_sand_detail@2.png: a seamless ripple and damp-patch detail texture for the ground shader.
## Deterministic: no randomness and no clock, so a rerun writes identical bytes.
## Usage: godot --headless --path . --script res://tools/derive_shipwreck_art.gd

const Props := preload("res://tools/derive_theme_props.gd")
const OUT_DIR := "res://assets/graphics/shipwreck-derived/"
const SHIP_DIR := "res://assets/graphics/pirate-pack/PNG/Retina/Ship parts/"
const SHEET := "res://assets/graphics/topdown-characters/Tilesheet/tilesheet_complete_2X.png"
const HULL := "hullLarge (3).png"
const HULL_SMALL := "hullSmall (3).png"
## Plain cream sail with torn edges and no emblem.
const SAIL := "sailLarge (2).png"
const NEST := "nest.png"
const PLANK := "wood (4).png"
const CRATE_BIG := Rect2i(2560, 512, 128, 128)
const CRATE_SMALL := Rect2i(2688, 512, 128, 128)

const OUTLINE := Color(0.23137255, 0.17254902, 0.13333334)
const ROPE := Color("c9a46a")
const ROPE_DARK := Color("7a5a32")
const GAP := Color("3d2a1c")
const NAIL := Color("2e2620")
const HULL_SCALE := 3.2
const HULL_ANGLE := 1.35
const SMALL_SCALE := 2.4
const SMALL_ANGLE := -0.55
const DETAIL_PX := 256


func _initialize() -> void:
	var src := {}
	var files := {"hull": HULL, "hull_small": HULL_SMALL, "sail": SAIL, "nest": NEST, "plank": PLANK}
	for key in files:
		src[key] = _load(SHIP_DIR + String(files[key]))
	src["sheet"] = _load(SHEET)
	for key in src:
		if src[key] == null:
			printerr("cannot read the source art")
			quit(1)
			return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var wood := _mean(src["plank"])
	var out := {
		"wreck_hull": _wreck(src["hull"], src["sail"], src["nest"]),
		"wreck_fragment": _fragment(src["hull_small"]),
		"rigging": _rigging(src["nest"], wood),
		"deck_planks": _deck(wood),
		"barrel": _single_barrel(src["sheet"]),
		"barrel_pile": _barrel_pile(src["sheet"]),
		"crate": _crate(src["sheet"]),
		"wet_sand_detail@2": _detail(),
	}
	for name in out:
		var img: Image = out[name]
		var err := img.save_png(ProjectSettings.globalize_path(OUT_DIR + name + ".png"))
		if err != OK:
			printerr("cannot write %s (%d)" % [name, err])
			quit(1)
			return
		print("SHIPWRECK %s %dx%d" % [name, img.get_width(), img.get_height()])
	quit(0)


func _load(path: String) -> Image:
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null or img.is_empty():
		return null
	img.convert(Image.FORMAT_RGBA8)
	return img


func _mean(img: Image) -> Color:
	var acc := Color(0, 0, 0, 0)
	var n := 0.0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.5:
				acc += Color(c.r, c.g, c.b, 1.0)
				n += 1.0
	return Color(acc.r / n, acc.g / n, acc.b / n) if n > 0.0 else Color("8a5a34")


# --- Wreck -------------------------------------------------------------------------------------

func _wreck(hull: Image, sail: Image, nest: Image) -> Image:
	var h := Props._scaled(hull, int(round(hull.get_width() * HULL_SCALE)), int(round(hull.get_height() * HULL_SCALE)))
	var s := Props._rotated(Props._scaled(sail, int(round(sail.get_width() * HULL_SCALE * 0.8)),
			int(round(sail.get_height() * HULL_SCALE * 0.8))), 0.22)
	var n := Props._scaled(nest, nest.get_width() * 3, nest.get_height() * 3)
	var w := maxi(h.get_width(), s.get_width()) + 90
	var canvas := Image.create(w, h.get_height() + 16, false, Image.FORMAT_RGBA8)
	var cx := w / 2
	canvas.blend_rect(h, Rect2i(Vector2i.ZERO, h.get_size()), Vector2i(cx - h.get_width() / 2, 8))
	var sail_at := Vector2i(cx - s.get_width() / 2 + 18, 8 + int(h.get_height() * 0.34))
	canvas.blend_rect(s, Rect2i(Vector2i.ZERO, s.get_size()), sail_at)
	_stump(canvas, Vector2(cx - 6, 8 + h.get_height() * 0.36), 9.0)
	canvas.blend_rect(n, Rect2i(Vector2i.ZERO, n.get_size()), Vector2i(cx + h.get_width() / 2 - 8, 8 + int(h.get_height() * 0.62)))
	var turned := Props._rotated(canvas, HULL_ANGLE)
	Props._outline(turned, 2, OUTLINE)
	return Props._trim(turned, 2)


func _fragment(hull: Image) -> Image:
	var h := Props._scaled(hull, int(round(hull.get_width() * SMALL_SCALE)), int(round(hull.get_height() * SMALL_SCALE)))
	var turned := Props._rotated(h, SMALL_ANGLE)
	Props._outline(turned, 2, OUTLINE)
	return Props._trim(turned, 2)


## A broken mast stump: a dark ring with a splintered light top.
func _stump(img: Image, c: Vector2, r: float) -> void:
	for y in range(int(c.y - r - 3), int(c.y + r + 3)):
		for x in range(int(c.x - r - 3), int(c.x + r + 3)):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c) - r
			var a := clampf(1.5 - d, 0.0, 1.0)
			if a <= 0.0:
				continue
			var col := OUTLINE.lerp(Color("c8955c"), clampf(-d - 2.0, 0.0, 1.0))
			var under := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(under.r, under.g, under.b, under.a).lerp(Color(col, 1.0), a) if under.a > 0.0 else Color(col, a))


# --- Rigging -----------------------------------------------------------------------------------

func _sd_capsule(p: Vector2, a: Vector2, b: Vector2, r: float) -> float:
	var pa := p - a
	var ba := b - a
	var h := clampf(pa.dot(ba) / ba.dot(ba), 0.0, 1.0)
	return (pa - ba * h).length() - r


## Paints a soft-edged shape given by a distance function; colour comes from col(p, d).
func _paint(img: Image, sd: Callable, col: Callable) -> void:
	for y in img.get_height():
		for x in img.get_width():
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


func _rigging(nest: Image, wood: Color) -> Image:
	var img := Image.create(340, 200, false, Image.FORMAT_RGBA8)
	var light := wood.lightened(0.15)
	var dark := wood.darkened(0.35)
	# Loose rope lines first (under the mast), then the coil, the mast, the yard and the nest.
	var ropes := [[Vector2(70, 70), Vector2(30, 160)], [Vector2(150, 78), Vector2(120, 176)],
			[Vector2(250, 92), Vector2(300, 168)], [Vector2(200, 86), Vector2(232, 30)]]
	for r in ropes:
		_paint(img, func(p: Vector2) -> float: return _sd_capsule(p, r[0], r[1], 2.2),
				func(p: Vector2, d: float) -> Color: return ROPE_DARK.lerp(ROPE, clampf(-d, 0.0, 1.0)))
	var coil := Vector2(70, 150)
	for ring in 3:
		var rr := 26.0 - ring * 7.0
		_paint(img, func(p: Vector2) -> float: return absf(p.distance_to(coil) - rr) - 2.6,
				func(p: Vector2, d: float) -> Color: return ROPE_DARK.lerp(ROPE, clampf(-d, 0.0, 1.0)))
	var mast_a := Vector2(24, 60)
	var mast_b := Vector2(316, 104)
	_paint(img, func(p: Vector2) -> float: return _sd_capsule(p, mast_a, mast_b, 9.0),
			func(p: Vector2, d: float) -> Color: return dark.lerp(light, clampf(-d / 6.0, 0.0, 1.0)))
	_paint(img, func(p: Vector2) -> float: return _sd_capsule(p, Vector2(210, 34), Vector2(190, 160), 6.0),
			func(p: Vector2, d: float) -> Color: return dark.lerp(wood, clampf(-d / 4.0, 0.0, 1.0)))
	var n := Props._scaled(nest, nest.get_width() * 3, nest.get_height() * 3)
	img.blend_rect(n, Rect2i(Vector2i.ZERO, n.get_size()), Vector2i(262, 66))
	Props._outline(img, 2, OUTLINE)
	return Props._trim(img, 2)


# --- Deck --------------------------------------------------------------------------------------

func _deck(wood: Color) -> Image:
	var w := 320
	var h := 224
	var row_h := 28
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var centre := Vector2(w, h) / 2.0
	for row in h / row_h:
		var x := -int(Props._hash(row, 0, 3) * 90.0)
		var board := 0
		while x < w:
			var length := 90 + int(Props._hash(row, board, 5) * 80.0)
			var tint := 0.82 + Props._hash(row, board, 7) * 0.3
			var base := Props._shade(wood, tint)
			for y in range(row * row_h, row * row_h + row_h):
				for xx in range(maxi(x, 0), mini(x + length, w)):
					var c := base
					var edge := y == row * row_h or y == row * row_h + row_h - 1 or xx == x or xx == x + length - 1
					if edge:
						c = GAP
					else:
						var grain := sin(float(xx) * 0.09 + float(y) * 0.6 + Props._hash(row, board, 9) * 6.0)
						c = Props._shade(base, 0.94 + grain * 0.05 + (Props._hash(xx, y, 11) - 0.5) * 0.05)
						var nail_y := row * row_h + row_h / 2
						if (xx == x + 6 or xx == x + length - 7) and absi(y - nail_y) <= 1:
							c = NAIL
					var q := (Vector2(xx + 0.5, y + 0.5) - centre) / centre
					var r := q.length() + (_noise(xx, y, 8, 13) - 0.5) * 0.18
					var a := clampf((0.86 - r) / 0.2, 0.0, 1.0)
					if a > 0.0:
						img.set_pixel(xx, y, Color(c, a))
			x += length
			board += 1
	return img


# --- Barrels and crates ------------------------------------------------------------------------

func _single_barrel(sheet: Image) -> Image:
	var canvas := Image.create(112, 112, false, Image.FORMAT_RGBA8)
	canvas.blend_rect(Props._barrel(sheet, 96), Rect2i(0, 0, 96, 96), Vector2i(8, 8))
	Props._outline(canvas, 2, OUTLINE)
	return Props._trim(canvas, 2)


func _barrel_pile(sheet: Image) -> Image:
	var canvas := Image.create(176, 140, false, Image.FORMAT_RGBA8)
	Props._stamp(canvas, Props._barrel(sheet, 58), Vector2i(10, 60), false)
	Props._stamp(canvas, Props._barrel(sheet, 58), Vector2i(62, 72), true)
	Props._stamp(canvas, Props._scaled_keep(Props._region(sheet, CRATE_SMALL), 60), Vector2i(98, 14), true)
	Props._stamp(canvas, Props._barrel(sheet, 54), Vector2i(40, 12), true)
	Props._outline(canvas, 2, OUTLINE)
	return Props._trim(canvas, 2)


func _crate(sheet: Image) -> Image:
	var canvas := Image.create(130, 130, false, Image.FORMAT_RGBA8)
	Props._stamp(canvas, Props._rotated(Props._scaled_keep(Props._region(sheet, CRATE_BIG), 84), 0.18), Vector2i(10, 10), false)
	Props._outline(canvas, 2, OUTLINE)
	return Props._trim(canvas, 2)


# --- Ground detail -----------------------------------------------------------------------------

## Wrapped value noise on a grid of cells cells per side, smooth in [0, 1].
func _noise(x: float, y: float, cells: int, salt: int) -> float:
	var fx := x / DETAIL_PX * cells
	var fy := y / DETAIL_PX * cells
	var x0 := int(floor(fx))
	var y0 := int(floor(fy))
	var tx := smoothstep(0.0, 1.0, fx - x0)
	var ty := smoothstep(0.0, 1.0, fy - y0)
	var v00 := Props._hash(posmod(x0, cells), posmod(y0, cells), salt)
	var v10 := Props._hash(posmod(x0 + 1, cells), posmod(y0, cells), salt)
	var v01 := Props._hash(posmod(x0, cells), posmod(y0 + 1, cells), salt)
	var v11 := Props._hash(posmod(x0 + 1, cells), posmod(y0 + 1, cells), salt)
	return lerpf(lerpf(v00, v10, tx), lerpf(v01, v11, tx), ty)


func _detail() -> Image:
	var img := Image.create(DETAIL_PX, DETAIL_PX, false, Image.FORMAT_RGBA8)
	for y in DETAIL_PX:
		for x in DETAIL_PX:
			var wobble := sin(TAU * 2.0 * x / DETAIL_PX) * 0.08 + (_noise(x, y, 4, 21) - 0.5) * 0.25
			var ripple := sin(TAU * (6.0 * y / DETAIL_PX + wobble))
			var damp := _noise(x, y, 8, 23) * 0.6 + _noise(x, y, 16, 29) * 0.4
			var speck := Props._hash(x, y, 31) - 0.5
			var v := 0.5 + ripple * 0.12 + (damp - 0.5) * 0.5 + speck * 0.06
			v = clampf(v, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v, v, 1.0))
	return img
