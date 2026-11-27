extends Node
## Headless exit probe (tools/exit_check.py): runs the real game flow (scenes/main.tscn) into one scenario and quits
## through the real quit path (main.quit(): Settings.flush and Audio.quit_game), so leak warnings at exit show up.
## Usage: Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/scenes/exit_probe.tscn --
##        --exit-scenario=title|level|pause --data-dir=<dir>

const MAIN_SCENE := "res://scenes/main.tscn"
const FIRST_LEVEL := "l1_beach_camp"
const SETTLE_FRAMES := 30
const LEVEL_FRAMES := 60

var _main: Node = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	var scenario := String(CliArgs.current().get("exit-scenario", "title"))
	_main = (load(MAIN_SCENE) as PackedScene).instantiate()
	add_child(_main)
	await _frames(SETTLE_FRAMES)
	match scenario:
		"level":
			_main.call("start_level_flow", FIRST_LEVEL, false)
			await _frames(LEVEL_FRAMES)
		"pause":
			_main.call("start_level_flow", FIRST_LEVEL, false)
			await _frames(LEVEL_FRAMES)
			_main.call("pause_game")
			await _frames(SETTLE_FRAMES)
		"title":
			pass
		_:
			print("EXIT_PROBE FAIL unknown scenario %s" % scenario)
			Audio.quit_game(1)
			return
	print("EXIT_PROBE scenario=%s screen=%d" % [scenario, int(_main.call("current_screen"))])
	_main.call("quit")


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame
