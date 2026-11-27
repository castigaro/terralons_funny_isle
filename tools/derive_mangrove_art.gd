extends SceneTree
## Offline art tool for Mangrove Marsh (BI-28): writes the crab sprite and the mangrove decor sprites to
## assets/graphics/mangrove-derived/.
## - crab.png: drawn from signed distance shapes in the round-outline style of the animal pack (dark outline of the
##   shell colour, white eyes with dark pupils), 150x128 like the pack's head sprites.
## - mangrove_tree.png: the round canopy of foliagePack_040 (tinted olive) on a fan of stilt roots built from the
##   bare branch foliagePack_023 (flipped, sheared, tinted root brown).
## - mangrove_roots.png: a low clump of the same stilt roots without a canopy.
## - reeds.png: three grass tufts of foliagePack_021 stretched into reeds with drawn cattail heads.
## Deterministic: no randomness and no clock, so a rerun writes identical bytes.
## Usage: godot --headless --path . --script res://tools/derive_mangrove_art.gd

const OUT_DIR := "res://assets/graphics/mangrove-derived/"
const FOLIAGE := "res://assets/graphics/foliage/PNG/Retina/"
const CANOPY := "foliagePack_040.png"
const BRANCH := "foliagePack_023.png"
const GRASS := "foliagePack_021.png"

# --- Crab ---
const CRAB_W := 150
const CRAB_H := 128
const OUTLINE_PX := 5.0
const SHELL := Color("e8573a")
const CLAW := Color("f06a45")
const LEG := Color("c9452c")
const BELLY := Color("f58a5e")
const PUPIL := Color("2e2620")
const OUTLINE_DARKEN := 0.55

# --- Decor tints ---
const CANOPY_TINT := Color(0.5, 0.66, 0.4)
const ROOT_TINT := Color(0.78, 0.66, 0.54)
const ROOT_DARK := Color("5a3d26")
const ROOT_FACE := Color("b08a5e")
const REED_TINT := Color(0.52, 0.62, 0.32)
const CATTAIL := Color("6b4a2c")
const CATTAIL_RIM := Color("3f2a18")


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_save(_crab(), "crab")
	_save(_tree(), "mangrove_tree")
	_save(_roots(), "mangrove_roots")
	_save(_reeds(), "reeds")
	quit()


func _save(img: Image, name: String) -> void:
	var path := ProjectSettings.globalize_path(OUT_DIR + name + ".png")
	img.save_png(path)
	print("MANGROVE %s %dx%d" % [name, img.get_width(), img.get_height()])


# --- Crab ---------------------------------------------------------------------------------------

func _sd_ellipse(p: Vector2, c: Vector2, r: Vector2) -> float:
	var q := (p - c) / r
	return (q.length() - 1.0) * minf(r.x, r.y)


func _sd_circle(p: Vector2, c: Vector2, r: float) -> float:
	return p.distance_to(c) - r


func _sd_capsule(p: Vector2, a: Vector2, b: Vector2, r: float) -> float:
	var pa := p - a
	var ba := b - a
	var h := clampf(pa.dot(ba) / ba.dot(ba), 0.0, 1.0)
	return (pa - ba * h).length() - r


## [distance to the union, colour of the topmost part under p]; parts later in the list are drawn on top.
func _crab_shape(p: Vector2) -> Array:
	var parts: Array = []
	for s in [-1.0, 1.0]:
		for i in 3:
			var a := Vector2(75 + s * 28, 80 + i * 10)
			parts.append([_sd_capsule(p, a, a + Vector2(s * 34, 8 + i * 6), 4.5), LEG])
		parts.append([_sd_capsule(p, Vector2(75 + s * 30, 64), Vector2(75 + s * 50, 44), 6.0), LEG])
		var cc := Vector2(75 + s * 54, 32)
		var claw := _sd_circle(p, cc, 19.0)
		var notch := _sd_ellipse(p, cc + Vector2(s * 6, -14), Vector2(7, 12))
		parts.append([maxf(claw, -notch), CLAW])
		parts.append([_sd_capsule(p, Vector2(75 + s * 12, 60), Vector2(75 + s * 16, 38), 3.5), LEG])
		parts.append([_sd_circle(p, Vector2(75 + s * 16, 32), 9.0), Color.WHITE])
	parts.append([_sd_ellipse(p, Vector2(75, 78), Vector2(44, 32)), SHELL])
	parts.append([_sd_ellipse(p, Vector2(75, 90), Vector2(26, 12)), BELLY])
	var best := INF
	var col := Color.TRANSPARENT
	for part in parts:
		best = minf(best, part[0])
		if part[0] < 0.5:
			col = part[1]
	var pupils := minf(_sd_circle(p, Vector2(63, 33), 4.0), _sd_circle(p, Vector2(93, 33), 4.0))
	return [best, col, pupils]


func _crab() -> Image:
	var outline := SHELL.darkened(OUTLINE_DARKEN)
	var img := Image.create(CRAB_W, CRAB_H, false, Image.FORMAT_RGBA8)
	for y in CRAB_H:
		for x in CRAB_W:
			var s: Array = _crab_shape(Vector2(x, y) + Vector2(0.5, 0.5))
			var d: float = s[0]
			var a := clampf(OUTLINE_PX - d + 0.5, 0.0, 1.0)
			if a <= 0.0:
				continue
			var inner := clampf(-d + 0.5, 0.0, 1.0)
			var c: Color = outline.lerp(s[1], inner) if s[1].a > 0.0 else outline
			if s[2] < 0.5:
				c = PUPIL.lerp(c, clampf(s[2] + 0.5, 0.0, 1.0))
			c.a = a
			img.set_pixel(x, y, c)
	return img


# --- Decor --------------------------------------------------------------------------------------

func _load(name: String) -> Image:
	var img := Image.load_from_file(ProjectSettings.globalize_path(FOLIAGE + name))
	img.convert(Image.FORMAT_RGBA8)
	return img


func _tint(img: Image, mul: Color) -> void:
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(c.r * mul.r, c.g * mul.g, c.b * mul.b, c.a))


## Shears an image horizontally by k pixels per row (k < 0 leans left at the bottom).
func _shear(img: Image, k: float) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	var extra := int(ceilf(absf(k) * h))
	var out := Image.create(w + extra, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var dx := int(k * y) + (extra if k < 0.0 else 0)
		for x in w:
			var c := img.get_pixel(x, y)
			if c.a > 0.0:
				out.set_pixel(x + dx, y, c)
	return out


## A fan of count stilt roots with their tops meeting at (cx, top) of out.
func _root_fan(out: Image, cx: int, top: int, count: int, spread: float, height_share: float) -> void:
	var root := _load(BRANCH)
	root.flip_y()
	_tint(root, ROOT_TINT)
	for i in count:
		var lean := (float(i) - float(count - 1) / 2.0) * spread
		var r := _shear(root, lean)
		r.resize(r.get_width(), int(r.get_height() * height_share), Image.INTERPOLATE_BILINEAR)
		var x := cx - r.get_width() / 2 + int(lean * r.get_height() * 0.5)
		out.blend_rect(r, Rect2i(Vector2i.ZERO, r.get_size()), Vector2i(x, top))


func _tree() -> Image:
	var canopy := _load(CANOPY)
	_tint(canopy, CANOPY_TINT)
	canopy.resize(int(canopy.get_width() * 1.5), int(canopy.get_height() * 0.62), Image.INTERPOLATE_BILINEAR)
	var cw := canopy.get_width()
	var ch := canopy.get_height()
	var out := Image.create(cw + 160, ch + 150, false, Image.FORMAT_RGBA8)
	_root_fan(out, (cw + 160) / 2, ch - 70, 5, 0.35, 0.7)
	out.blend_rect(canopy, Rect2i(Vector2i.ZERO, canopy.get_size()), Vector2i(80, 0))
	return out


func _roots() -> Image:
	var out := Image.create(300, 210, false, Image.FORMAT_RGBA8)
	_root_fan(out, 150, 20, 4, 0.45, 0.62)
	_stump(out, Vector2(150, 30), Vector2(50, 26))
	return out


## A cut stump knot where the roots meet: a root-brown ellipse with a dark rim and a lighter cut face.
func _stump(img: Image, c: Vector2, r: Vector2) -> void:
	var rim := ROOT_DARK
	var face := ROOT_FACE
	for y in range(int(c.y - r.y - 3), int(c.y + r.y + 3)):
		for x in range(int(c.x - r.x - 3), int(c.x + r.x + 3)):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var p := Vector2(x, y) + Vector2(0.5, 0.5)
			var d := _sd_ellipse(p, c, r)
			var a := clampf(2.5 - d, 0.0, 1.0)
			if a <= 0.0:
				continue
			var inner := _sd_ellipse(p, c + Vector2(0, -3), r - Vector2(8, 7))
			var col := rim.lerp(face, clampf(-inner, 0.0, 1.0) * 0.6)
			var under := img.get_pixel(x, y)
			col.a = 1.0
			img.set_pixel(x, y, under.lerp(col, a) if under.a > 0.0 else Color(col, a))


func _reeds() -> Image:
	var grass := _load(GRASS)
	_tint(grass, REED_TINT)
	var w := grass.get_width()
	var h := grass.get_height()
	var out := Image.create(w * 2 + 20, h * 3 + 30, false, Image.FORMAT_RGBA8)
	var tufts := [[Vector2i(0, h / 2), 2.4], [Vector2i(w / 2 + 10, 0), 3.0], [Vector2i(w, h / 3), 2.6]]
	for t in tufts:
		var tuft := grass.duplicate() as Image
		tuft.resize(w, int(h * float(t[1])), Image.INTERPOLATE_BILINEAR)
		var at: Vector2i = t[0]
		out.blend_rect(tuft, Rect2i(Vector2i.ZERO, tuft.get_size()), Vector2i(at.x, out.get_height() - tuft.get_height()))
		_cattail(out, Vector2(at.x + w * 0.55, out.get_height() - tuft.get_height() + 14))
	return out


## A cattail head: a dark-rimmed brown capsule with a thin tip.
func _cattail(img: Image, top: Vector2) -> void:
	for y in range(int(top.y) - 26, int(top.y) + 30):
		for x in range(int(top.x) - 12, int(top.x) + 12):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var p := Vector2(x, y) + Vector2(0.5, 0.5)
			var body := _sd_capsule(p, top + Vector2(0, -2), top + Vector2(0, 18), 7.0)
			var tip := _sd_capsule(p, top + Vector2(0, -22), top + Vector2(0, -2), 1.5)
			var d := minf(body, tip)
			var a := clampf(2.5 - d, 0.0, 1.0)
			if a <= 0.0:
				continue
			var c := CATTAIL_RIM.lerp(CATTAIL, clampf(-d - 1.0, 0.0, 1.0))
			c.a = maxf(img.get_pixel(x, y).a, a)
			img.set_pixel(x, y, c)
