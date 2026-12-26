extends SceneTree
## Checks what world/scenery.gd put down: nothing on tarmac, nothing hiding a sign, nothing tall in the view at give-way lines.
##   --headless -s res://art/test/place.gd -- [scene]
const FLAT := ["manhole", "gully"]
func _initialize() -> void: _run()
func _run() -> void:
	await process_frame; var a := OS.get_cmdline_user_args(); var w: DriveWorld = load("res://world/world.gd").new(); root.add_child(w); w.load_scene(a[0] if a.size() else "rio-10"); var sc: DriveScenery = w.get_node("Scenery")
	var things := []; var count := {}; var bad := {}
	for what in sc.log_put:
		var box: AABB = Art.parked_car(str(what).substr(4), 2).get_aabb() if str(what).begins_with("car_") else sc._mesh(what).get_aabb()
		for t: Transform3D in sc.log_put[what]:
			count[what] = count.get(what, 0) + 1
			var top := 0.0; var on := false; var c := t * box.get_center(); var r := 0.0
			for k in 8:
				var q := t * box.get_endpoint(k); top = maxf(top, q.y - w.ground_at(q.x, -q.z)); r = maxf(r, Vector2(q.x - c.x, q.z - c.z).length()); on = on or (box.get_endpoint(k).y * t.basis.y.length() < 2.0 and w.on_tarmac(q.x, -q.z))
			if on and not what in FLAT and not what in ["railing", "fascia", "chimney"]:
				if not bad.has(what): bad[what] = []
				bad[what].append(Vector2(c.x, -c.z).round())
			if top > 1.05 and not what in ["chimney", "fascia", "railing"]: things.append([Vector2(c.x, -c.z), r, what, top])
	print("placed ", count)
	for k in bad: print("ON TARMAC ", k, " ", bad[k].size(), " ", bad[k].slice(0, 5))
	if bad.is_empty(): print("tarmac: clear")
	var hid := {}
	for s in w.data.signs:
		if s.type == "street": continue
		var f := Vector2(-sin(s.dir), -cos(s.dir))
		for t in things:
			var d: Vector2 = t[0] - Vector2(s.x, s.y); var along := d.dot(f)
			if t[3] > 1.6 and along > 1.0 and along < 45.0 and absf(d.cross(f)) < 0.6 + along * 0.03 and t[2] != "keepleft": hid[t[2]] = hid.get(t[2], 0) + 1
	print("in front of signs, over 1.6 m tall ", hid)
	var tall := {}
	for g in w.route_line.gives:
		var s := float(g.s if g is Dictionary else g[0] if g is Array else g) - 1.5
		var e := Vector2(w.route_line.at(s).x, w.route_line.at(s).y); var dir := w.route_line.dir(s); var fw := Vector2(sin(dir), cos(dir))
		for side: float in [-1.0, 1.0]:
			var far := e + fw * 4.0 + fw.orthogonal() * side * 43.0
			for t in things:
				if Geometry2D.get_closest_point_to_segment(t[0], e, far).distance_to(t[0]) < t[1] * 0.6:
					if not tall.has(t[2]): tall[t[2]] = []
					tall[t[2]].append(roundi(s))
	print("in the view at give-way lines ", tall); quit()
