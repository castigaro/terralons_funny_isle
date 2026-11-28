class_name WindBanner
extends Node2D
## A temple pennant on a wooden pole (Sky Temple Ruins, BI-32): the cloth hangs in a slow idle sway, leans toward
## the coming wind direction during a gust warning and streams along it during the push. EventEffects finds banners
## by GROUP and drives them with lean() and calm(); the sway and the flutter stop under "reduce screen shake and
## flashes". No physics, no gameplay of its own.

const GROUP := "wind_banner"

var _dir := Vector2.ZERO
var _share := 0.0
var _time := 0.0
var _reduced := false
var _cfg := {}

@onready var cloth: Sprite2D = $Cloth
@onready var pole: Sprite2D = $Pole
@onready var shadow: DropShadow = $Shadow


func _ready() -> void:
	add_to_group(GROUP)
	_cfg = Balance.get_section("events")
	_reduced = FxSettings.read_reduce(_settings_path())
	_time = SwayPhase.phase(global_position)
	if pole.texture != null:
		shadow.fit(pole.texture.get_width() * pole.scale.x * 2.0)
	cloth.rotation = target_rotation()


func _process(delta: float) -> void:
	_time += delta
	var speed := float(_cfg.get("wind_banner_turn_speed", 1.0))
	cloth.rotation = lerp_angle(cloth.rotation, target_rotation(), minf(1.0, speed * delta))


## Leans the cloth toward dir by share (0 calm, 1 streaming along dir); a zero dir keeps the last side.
func lean(dir: Vector2, share: float) -> void:
	if dir == Vector2.ZERO:
		return
	_dir = dir.normalized()
	_share = clampf(share, 0.0, 1.0)
	if not is_zero_approx(_dir.x):
		cloth.scale.x = absf(cloth.scale.x) * signf(_dir.x)


func calm() -> void:
	_dir = Vector2.ZERO
	_share = 0.0


## The wind direction the banner shows (Vector2.ZERO when calm).
func lean_direction() -> Vector2:
	return _dir


func lean_share() -> float:
	return _share


## Cloth rotation for the current state: drooping with a slow sway when calm, along the wind when leaning.
func target_rotation() -> float:
	var flipped := cloth.scale.x < 0.0
	var droop := deg_to_rad(float(_cfg.get("wind_banner_droop_degrees", 0.0)))
	var calm_angle := -droop if flipped else droop
	var wiggle := 0.0
	if not _reduced:
		var seconds := maxf(float(_cfg.get("wind_banner_sway_seconds", 1.0)), 0.1)  # balance-exempt: division guard
		var amp := float(_cfg.get("wind_banner_sway_degrees", 0.0)) * (1.0 - _share) \
				+ float(_cfg.get("wind_banner_flutter_degrees", 0.0)) * _share
		wiggle = deg_to_rad(amp) * sin(TAU * _time / seconds)
	if _dir == Vector2.ZERO:
		return calm_angle + wiggle
	var along := _dir.angle() - (PI if flipped else 0.0)
	return lerp_angle(calm_angle, along, _share) + wiggle


func _settings_path() -> String:
	var data_dir := get_node_or_null("/root/DataDir")
	return String(data_dir.call("file", FxSettings.FILE)) if data_dir != null else ""
