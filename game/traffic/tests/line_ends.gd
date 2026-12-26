extends Node3D
## Traffic lines with no other line going on from them (not used, because a car would vanish at the end). Also turns no car could make.
## godot --path game --headless --xr-mode off res://traffic/tests/line_ends.tscn -- --scene=rio-9
func _ready() -> void:
	var scene := "rio-10"
	for q in OS.get_cmdline_user_args(): if q.begins_with("--scene="): scene = q.substr(8)
	var w: Node3D = load("res://world/world.gd").new()
	add_child(w)
	w.load_scene(scene)
	var t: DriveTraffic = w.traffic
	t.route = w.route_line
	var t0 := Time.get_ticks_msec()
	t._link_once()
	print("links ms ", Time.get_ticks_msec() - t0, "  changes at ", t.lines.map(func(l): return "%d/%d" % [l.leave, l.L]))
	var ends := 0
	var sharp := {}
	for i in t.lines.size():
		var l := t.lines[i]
		var s := 10.0
		if l.leave < 0.0 and not l.unused: ends += 1
		while s < l.L - 10.0:
			var turn := absf(rad_to_deg(angle_difference(l.dir(s - 7.0), l.dir(s + 7.0))))
			if turn > 125.0 and not l.unused:
				var p := l.at(s)
				var k := "%d %d" % [roundi(p.x / 15.0), roundi(p.y / 15.0)]
				if not sharp.has(k): sharp[k] = "SHARP %d degrees in 14 m at x %d y %d, line %d: route %d m, %d m away" % [turn, p.x, p.y, i, w.route_line.project(p.x, p.y).x, w.route_line.project(p.x, p.y).z]
			s += 3.0
	for k in sharp: print(sharp[k])
	print("%s: %d of %d lines lead nowhere, %d turns too sharp" % [scene, ends, t.lines.size(), sharp.size()])
	get_tree().quit()
