extends TestCase
## WindGust (BI-32): the pure wind timeline – seeded directions, compass vectors, warning, push and gap timings,
## impact seconds and phase boundaries.

const CFG := {"wind_warning_seconds": 1.5, "wind_push_seconds": 2.5, "wind_gap_seconds": 1.0, "wind_gust_count": 1}


func _names(params: Dictionary, seed_value: int) -> Array:
	return WindGust.direction_names(params, CFG, SeededRng.new(seed_value))


func test_directions_are_seeded() -> void:
	check_eq(_names({"gusts": 3}, 1010), _names({"gusts": 3}, 1010), "same seed, same directions")
	var seen := {}
	for s in range(1, 30):
		var names := _names({"gusts": 3}, s)
		check_eq(names.size(), 3, "one name per gust (seed %d)" % s)
		for n in names:
			check_has(WindGust.DIRECTIONS, n, "known name %s" % n)
		seen[str(names)] = true
	check(seen.size() > 5, "different seeds give different directions (%d)" % seen.size())


func test_fixed_direction_applies_to_every_gust() -> void:
	check_eq(_names({"gusts": 3, "direction": "west"}, 7), ["west", "west", "west"], "fixed west")
	check_eq(_names({}, 7).size(), 1, "default gust count from the balance")


func test_unknown_direction_falls_back_to_the_seeded_draw() -> void:
	check_eq(_names({"gusts": 2, "direction": "upwards"}, 11), _names({"gusts": 2}, 11), "seeded fallback")


func test_vectors_are_unit_length() -> void:
	check_eq(WindGust.vector("north"), Vector2(0, -1), "north is up")
	check_eq(WindGust.vector("east"), Vector2(1, 0), "east is right")
	check_eq(WindGust.vector("nowhere"), Vector2.ZERO, "unknown name")
	for n in WindGust.DIRECTIONS:
		check(absf(WindGust.vector(n).length() - 1.0) < 0.0001, "%s has unit length" % n)
	check(WindGust.vector("south_west").x < 0.0 and WindGust.vector("south_west").y > 0.0, "south west points down left")


func test_plan_timings() -> void:
	var plan := WindGust.plan({"gusts": 2}, CFG, SeededRng.new(3))
	check_eq(plan.size(), 2, "two gusts")
	check(float(CFG["wind_warning_seconds"]) >= 1.0, "warning of at least 1 s")
	check_eq(plan[0]["warn_from"], 0.0, "first warning at the trigger")
	check_eq(plan[0]["push_from"], 1.5, "first push after the warning")
	check_eq(plan[0]["push_to"], 4.0, "first push lasts 2.5 s")
	check_eq(plan[1]["warn_from"], 5.0, "second warning after a 1 s gap")
	check_eq(plan[1]["push_to"], 9.0, "second push ends at 9 s")
	for g in plan:
		check_eq(g["dir"], WindGust.vector(String(g["dir_name"])), "vector matches the name")


func test_impact_seconds_formula() -> void:
	check_eq(WindGust.impact_seconds({}, CFG), 4.0, "one gust")
	check_eq(WindGust.impact_seconds({"gusts": 2}, CFG), 9.0, "two gusts")
	check_eq(WindGust.impact_seconds({"gusts": 3}, CFG), 14.0, "three gusts")
	var plan := WindGust.plan({"gusts": 3}, CFG, SeededRng.new(1))
	check_eq(plan[-1]["push_to"], WindGust.impact_seconds({"gusts": 3}, CFG), "plan ends at impact_seconds")


func test_phase_boundaries() -> void:
	var plan := WindGust.plan({"gusts": 2}, CFG, SeededRng.new(5))
	check_eq(WindGust.phase_at(plan, 0.0), {"phase": "warning", "index": 0}, "warning at 0")
	check_eq(WindGust.phase_at(plan, 1.49), {"phase": "warning", "index": 0}, "warning until 1.5")
	check_eq(WindGust.phase_at(plan, 1.5), {"phase": "push", "index": 0}, "push from 1.5")
	check_eq(WindGust.phase_at(plan, 3.99), {"phase": "push", "index": 0}, "push until 4")
	check_eq(WindGust.phase_at(plan, 4.5), {"phase": "gap", "index": 1}, "gap before the second gust")
	check_eq(WindGust.phase_at(plan, 5.0), {"phase": "warning", "index": 1}, "second warning")
	check_eq(WindGust.phase_at(plan, 7.0), {"phase": "push", "index": 1}, "second push")
	check_eq(WindGust.phase_at(plan, 9.0), {"phase": "done", "index": -1}, "done at the end")
