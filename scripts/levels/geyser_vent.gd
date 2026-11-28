class_name GeyserVent
extends Node2D
## A hot spring vent of the geyser burst event (Bamboo Hot Springs): a stone ring around a small turquoise spring with
## thin idle steam wisps (fewer under "reduce screen shake and flashes"). EventEffects finds vents by GROUP; the
## seed of a geyser event only picks which vents of its zone erupt. No physics, no gameplay of its own.

const GROUP := "geyser_vent"

@onready var wisps: CPUParticles2D = $Wisps


func _ready() -> void:
	add_to_group(GROUP)
	var cfg := Balance.get_section("events")
	var reduced := FxSettings.read_reduce(_settings_path())
	wisps.amount = maxi(1, int(cfg.get("geyser_wisp_reduced_amount" if reduced else "geyser_wisp_amount", 1)))


func _settings_path() -> String:
	var data_dir := get_node_or_null("/root/DataDir")
	return String(data_dir.call("file", FxSettings.FILE)) if data_dir != null else ""
