extends SceneTree
## An older version moved the stick to the hand and saved that. It must be dropped, and what the stick learnt kept.
## Uses its own copy of the saved file and puts the real one back.  godot --headless --xr-mode off -s res://gearbox/test/place.gd -- --simvr --manual --mute
func _initialize() -> void:
	const F := "user://gearbox.json"
	var was := FileAccess.get_file_as_string(F) if FileAccess.file_exists(F) else ""
	var bad := 0
	for c in [[0.27, 0.27], [7.0, 0.10], ["x", 0.10]]:
		FileAccess.open(F, FileAccess.WRITE).store_string(JSON.stringify({"place": [-0.08, 0.12, 0.16], "lean": c[0], "gate": "5r", "help": "gears"}))
		var gb: Node = load("res://gearbox/gearbox.gd").new()
		var car: Node3D = load("res://player/player_car.gd").new(); root.add_child(car)
		var cabin := Node3D.new(); root.add_child(cabin)
		gb.attach(car, null, cabin)
		var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(F))
		var ok: bool = not j.has("place") and is_equal_approx(gb.lever.lean, c[1]) and is_equal_approx(j.lean, c[1]) and gb._stick.position == Vector3(0, 0.40, -0.20)
		print("ok   " if ok else "FAIL ", "saved place dropped, arm %s becomes %s: %s" % [c[0], gb.lever.lean, j])
		if not ok: bad += 1
		car.queue_free(); cabin.queue_free()
	if was != "": FileAccess.open(F, FileAccess.WRITE).store_string(was)
	else: DirAccess.remove_absolute(F)
	print("PLACE ", "PASS" if bad == 0 else "FAILED %d" % bad); quit(bad)
