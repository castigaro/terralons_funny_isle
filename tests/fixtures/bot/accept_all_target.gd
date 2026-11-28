extends Node2D
## Use target for bot driver tests: accepts any carried object and keeps it; with follow set it stays on that node.

var target_kind := "test_target"
var used := 0
var follow: Node2D = null


func _ready() -> void:
	add_to_group(UseTarget.GROUP)
	process_physics_priority = -200


func _physics_process(_delta: float) -> void:
	if follow != null and is_instance_valid(follow):
		global_position = follow.global_position


func accepts(_obj: Object) -> bool:
	return true


func use(_obj: Object) -> void:
	used += 1
