extends Node
## Test entry: runs the real game with the robot driver added.
## godot --path game --headless --fixed-fps 60 res://tests/run.tscn -- --level=<id> --pilot=<case.json>
func _ready() -> void:
	var pilot := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pilot="): pilot = a.trim_prefix("--pilot=")
	var main: PackedScene = load("res://main.tscn")
	if main == null:
		printerr("ROBOT no res://main.tscn"); get_tree().quit(3); return
	add_child(main.instantiate())
	var bot: Node = load("res://tests/robot.gd").new()
	bot.case_file = pilot
	add_child(bot)
