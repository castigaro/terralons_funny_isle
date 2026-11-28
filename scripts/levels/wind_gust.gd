class_name WindGust
extends RefCounted
## Pure timeline of the wind gust event (BI-32): every gust is a warning (flags and leaves show the coming direction)
## followed by a push, with a calm gap between gusts. Directions are compass names drawn from the seeded generator,
## or fixed by the direction param. No scene access: EventEffects drives the scene from plan() and phase_at().

const DIRECTIONS := ["north", "north_east", "east", "south_east", "south", "south_west", "west", "north_west"]
const PHASE_WARNING := "warning"
const PHASE_PUSH := "push"
const PHASE_GAP := "gap"
const PHASE_DONE := "done"


## Unit vector of a compass name (north is up, (0, -1)); Vector2.ZERO for an unknown name.
static func vector(dir_name: String) -> Vector2:
	match dir_name:
		"north":
			return Vector2.UP
		"north_east":
			return Vector2(1, -1).normalized()
		"east":
			return Vector2.RIGHT
		"south_east":
			return Vector2(1, 1).normalized()
		"south":
			return Vector2.DOWN
		"south_west":
			return Vector2(-1, 1).normalized()
		"west":
			return Vector2.LEFT
		"north_west":
			return Vector2(-1, -1).normalized()
	return Vector2.ZERO


## Number of gusts: the gusts param, else wind_gust_count of the balance, at least one.
static func gust_count(params: Dictionary, cfg: Dictionary) -> int:
	return maxi(1, int(params.get("gusts", cfg.get("wind_gust_count", 1))))


## One compass name per gust: a valid direction param fixes every gust, otherwise each gust draws its own name from
## rng in order; an unknown direction warns and falls back to the seeded draw.
static func direction_names(params: Dictionary, cfg: Dictionary, rng: SeededRng) -> Array:
	var count := gust_count(params, cfg)
	var fixed := String(params.get("direction", ""))
	if fixed != "" and not DIRECTIONS.has(fixed):
		push_warning("WindGust: unknown direction %s, drawing a seeded one" % fixed)
		fixed = ""
	var out: Array = []
	for i in count:
		out.append(fixed if fixed != "" else String(DIRECTIONS[rng.randi_range(0, DIRECTIONS.size() - 1)]))
	return out


## Gusts of an event in seconds from the trigger: [{index, dir_name, dir, warn_from, push_from, push_to}].
static func plan(params: Dictionary, cfg: Dictionary, rng: SeededRng) -> Array:
	var warning := float(cfg.get("wind_warning_seconds", 1.0))
	var push := float(cfg.get("wind_push_seconds", 1.0))
	var gap := float(cfg.get("wind_gap_seconds", 0.0))
	var out: Array = []
	var t := 0.0
	var names := direction_names(params, cfg, rng)
	for i in names.size():
		out.append({"index": i, "dir_name": names[i], "dir": vector(String(names[i])), "warn_from": t,
				"push_from": t + warning, "push_to": t + warning + push})
		t += warning + push + gap
	return out


## Seconds from the trigger to the end of the last push: gusts * (warning + push) + (gusts - 1) * gap.
static func impact_seconds(params: Dictionary, cfg: Dictionary) -> float:
	var count := gust_count(params, cfg)
	var warning := float(cfg.get("wind_warning_seconds", 1.0))
	var push := float(cfg.get("wind_push_seconds", 1.0))
	var gap := float(cfg.get("wind_gap_seconds", 0.0))
	return count * (warning + push) + (count - 1) * gap


## Phase of a plan at t seconds from the trigger: {phase, index}; index is the gust of the warning or push, the next
## gust during a gap and -1 when done.
static func phase_at(gusts: Array, t: float) -> Dictionary:
	for g in gusts:
		if t < float(g["warn_from"]):
			return {"phase": PHASE_GAP, "index": int(g["index"])}
		if t < float(g["push_from"]):
			return {"phase": PHASE_WARNING, "index": int(g["index"])}
		if t < float(g["push_to"]):
			return {"phase": PHASE_PUSH, "index": int(g["index"])}
	return {"phase": PHASE_DONE, "index": -1}
