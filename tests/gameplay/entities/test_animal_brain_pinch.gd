extends TestCase
## AnimalBrain (pure): the pinch cooldown of kinds with a pinch block.

const H := preload("res://tests/support/entity_helpers.gd")


func test_only_pinching_kinds_can_pinch() -> void:
	check_false(H.brain("chicken").can_pinch(), "no pinch block, no pinch")
	check_true(H.brain("crab").can_pinch(), "a free crab can pinch")


func test_no_pinch_while_carried_flying_or_unreachable() -> void:
	var b := H.brain("crab")
	b.grab()
	check_false(b.can_pinch(), "carried")
	b.start_flight()
	check_false(b.can_pinch(), "in flight")
	b.release()
	check_true(b.can_pinch(), "free again")
	b.set_unreachable(true)
	check_false(b.can_pinch(), "unreachable")


func test_cooldown_expires_and_reset_clears_it() -> void:
	var b := H.brain("crab")
	var cooldown: float = H.def("crab")["pinch"]["cooldown_s"]
	b.note_pinch()
	check_false(b.can_pinch(), "cooling down")
	H.run(b, H.ticks_for(cooldown) - 2, Vector2.ZERO, func(p: Vector2) -> Dictionary: return H.perception(p))
	check_false(b.can_pinch(), "still cooling down just before cooldown_s")
	H.run(b, 3, Vector2.ZERO, func(p: Vector2) -> Dictionary: return H.perception(p))
	check_true(b.can_pinch(), "cooldown over after cooldown_s")
	b.note_pinch()
	b.reset(Vector2.ZERO)
	check_true(b.can_pinch(), "reset clears the cooldown")
	var chicken := H.brain("chicken")
	chicken.note_pinch()
	check_eq(chicken.pinch_left, 0.0, "note_pinch without a block does nothing")
