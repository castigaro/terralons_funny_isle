extends TestCase
## AnimalBrain (pure): the sideways gait of the crab moves mostly left and right; normal-gait kinds are unchanged.

const H := preload("res://tests/support/entity_helpers.gd")


func _sums(kind: String, seed_value: int) -> Vector2:
	var b := H.brain(kind, seed_value, Vector2(100, 100))
	var res := H.run(b, H.ticks_for(10.0), Vector2(100, 100), func(p: Vector2) -> Dictionary: return H.perception(p))
	var sum := Vector2.ZERO
	for intent in res["intents"]:
		var v: Vector2 = intent["velocity"]
		sum += Vector2(absf(v.x), absf(v.y))
	return sum


func test_crab_scuttles_sideways() -> void:
	check_eq(H.def("crab").get("gait"), AnimalBrain.GAIT_SIDEWAYS, "crab has the sideways gait")
	var crab := Vector2.ZERO
	var chicken := Vector2.ZERO
	for seed_value in [3, 11, 29, 41, 57]:
		var sum := _sums("crab", seed_value)
		check(sum.x > 0.0, "crab moves (seed %d)" % seed_value)
		check(sum.x > sum.y, "seed %d: horizontal %.0f above vertical %.0f" % [seed_value, sum.x, sum.y])
		print("gait seed %d crab x/y %.2f" % [seed_value, sum.x / maxf(sum.y, 1.0)])
		crab += sum
		chicken += _sums("chicken", seed_value)
	check(crab.x / crab.y > 1.5 * chicken.x / chicken.y, "crab clearly more sideways than the chicken (%.2f vs %.2f)"
			% [crab.x / crab.y, chicken.x / chicken.y])


func test_normal_gait_is_unchanged() -> void:
	check_false(H.def("chicken").has("gait"), "chicken has no gait key")
	var plain := H.brain("chicken", 7, Vector2.ZERO)
	var d := H.def("chicken").duplicate()
	d["gait"] = AnimalBrain.GAIT_NORMAL
	var explicit := AnimalBrain.new(d, H.config(), SeededRng.new(7), Vector2.ZERO)
	var a := H.run(plain, H.ticks_for(6.0), Vector2.ZERO, func(p: Vector2) -> Dictionary: return H.perception(p))
	var c := H.run(explicit, H.ticks_for(6.0), Vector2.ZERO, func(p: Vector2) -> Dictionary: return H.perception(p))
	check(a["pos"].is_equal_approx(c["pos"]), "explicit normal gait moves exactly like no gait")
	var sum := _sums("chicken", 3)
	check(sum.y > sum.x * 0.3, "chicken also walks vertically (%.0f vs %.0f)" % [sum.y, sum.x])


func test_sideways_target_stays_inside_a_confine() -> void:
	var b := H.brain("crab", 5, Vector2.ZERO)
	var confine = H.RectConfine.new(Rect2(-100, -100, 200, 200))
	var res := H.run(b, H.ticks_for(8.0), Vector2.ZERO,
			func(p: Vector2) -> Dictionary: return H.perception(p, null, Vector2.ZERO, {"confine": confine}))
	check(Rect2(-100, -100, 200, 200).grow(1.0).has_point(res["pos"]), "stays in the pen: %s" % str(res["pos"]))
