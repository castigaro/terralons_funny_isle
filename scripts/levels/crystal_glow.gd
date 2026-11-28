class_name CrystalGlow
extends Sprite2D
## Decorative crystal glow (BI-31): a soft additive halo under a crystal cluster with a slow sine pulse of its alpha
## (one cycle every two seconds or slower) that holds still under "reduce screen shake and flashes"; no light, no
## physics, no gameplay.

## Highest allowed pulse rate: a period of at least two seconds keeps the glow calm and far from any flashing.
const MAX_PULSE_HZ := 0.5
## Largest allowed alpha swing between the dim and the bright end of the pulse.
const MAX_SWING := 0.3  # balance-exempt: art safety limit, not a tuning value

@export var pulse_hz := 0.3  # balance-exempt: per-instance art default
@export var alpha_min := 0.35  # balance-exempt: per-instance art default
@export var alpha_max := 0.6  # balance-exempt: per-instance art default
@export var phase := 0.0

var _time := 0.0
var _reduced := false


func _ready() -> void:
	_reduced = FxSettings.read_reduce(_settings_path())
	if _reduced:
		modulate.a = alpha_max
		set_process(false)
	else:
		modulate.a = alpha_at(0.0, pulse_hz, alpha_min, alpha_max, phase)


func _process(delta: float) -> void:
	_time += delta
	modulate.a = alpha_at(_time, pulse_hz, alpha_min, alpha_max, phase)


func is_reduced() -> bool:
	return _reduced


## Alpha of the pulse at time t; the rate is clamped to MAX_PULSE_HZ and the swing to MAX_SWING.
static func alpha_at(t: float, hz: float, amin: float, amax: float, ph: float) -> float:
	var rate := clampf(hz, 0.0, MAX_PULSE_HZ)
	var low := maxf(amin, amax - MAX_SWING)
	return lerpf(low, amax, 0.5 + 0.5 * sin(TAU * rate * t + ph))


## Seconds of one pulse cycle for hz after the clamp (INF for no pulse).
static func period_of(hz: float) -> float:
	var rate := clampf(hz, 0.0, MAX_PULSE_HZ)
	return 1.0 / rate if rate > 0.0 else INF


func _settings_path() -> String:
	var data_dir := get_node_or_null("/root/DataDir")
	return String(data_dir.call("file", FxSettings.FILE)) if data_dir != null else ""
