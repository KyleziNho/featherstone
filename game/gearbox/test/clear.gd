extends SceneTree
## Nothing in the car may cut into anything else: the stick, its boot and the hand on it in every gear; the wheel and its
## column at every setting; the handbrake up and down.  Triangle against triangle, on the real models.
## godot --headless --xr-mode off -s res://gearbox/test/clear.gd -- --simvr --manual --mute --nosave [--part=stick|column|hands]
var main; var art; var gb; var bad := 0
var tri := {}                 ## mesh -> TriangleMesh
var edges := {}               ## mesh -> PackedVector3Array, pairs
func check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	if not ok: bad += 1
func _initialize() -> void:
	main = load("res://main.tscn").instantiate(); root.add_child(main); go()

func meshes(n: Node, out: Array = []) -> Array:
	if n is MeshInstance3D and n.mesh and not n is Label3D and n.name != "Glass": out.append(n)
	for c in n.get_children(): if not c.name in ["GearHand", "Gaiter"]: meshes(c, out)
	return out

func edges_of(m: Mesh) -> PackedVector3Array:
	if edges.has(m): return edges[m]
	var out := PackedVector3Array(); var seen := {}
	var f := m.get_faces()
	for i in range(0, f.size(), 3):
		for k in 3:
			var a := f[i + k]; var b := f[i + (k + 1) % 3]
			var key := [a.snapped(Vector3.ONE * 1e-5), b.snapped(Vector3.ONE * 1e-5)]
			if b < a: key.reverse()
			if seen.has(key): continue
			seen[key] = true; out.append(a); out.append(b)
	edges[m] = out
	return out

## Where the edges of a go through b, in the car.
func cuts(a: MeshInstance3D, b: MeshInstance3D) -> Array:
	if not tri.has(b.mesh): tri[b.mesh] = b.mesh.generate_triangle_mesh()
	var t: TriangleMesh = tri[b.mesh]
	var to_b := b.global_transform.affine_inverse() * a.global_transform
	if not (to_b * a.mesh.get_aabb()).intersects(b.mesh.get_aabb()): return []
	var e := edges_of(a.mesh); var out := []
	var to_car: Transform3D = main.car.body.global_transform.affine_inverse() * b.global_transform
	for i in range(0, e.size(), 2):
		var h := t.intersect_segment(to_b * e[i], to_b * e[i + 1])
		if not h.is_empty(): out.append(to_car * h.position)
	return out

func box(p: Array) -> String:
	if p.is_empty(): return "clear"
	var b := AABB(p[0], Vector3.ZERO)
	for x in p: b = b.expand(x)
	return "%d cuts, %s to %s" % [p.size(), b.position.snapped(Vector3.ONE * 0.001), b.end.snapped(Vector3.ONE * 0.001)]

## Both ways round. allow: a box in the car where two parts are meant to join.
func meet(xs: Array, ys: Array, allow := AABB()) -> Array:
	var out := []
	for x in xs: for y in ys:
		out.append_array(cuts(x, y)); out.append_array(cuts(y, x))
	return out.filter(func(p): return not allow.has_point(p))

func go() -> void:
	await create_timer(3.0).timeout
	main.set_process(false); gb = main.car.gearbox; art = main.cockpit.art
	gb.set_process(false)
	var n := func(x: String) -> Node: return art.model.get_node(x)
	var stick := meshes(n.call("GearLever")); var boot := [n.call("Gaiter")]
	var hand := meshes(gb.shown.hand); var cabin := [n.call("Cabin")]; var brake := meshes(n.call("Handbrake"))
	var wheel := meshes(n.call("SteeringWheel")); var column := meshes(n.call("Column")) + meshes(n.call("TiltLever")) + meshes(n.call("IndicatorStalk")) + meshes(n.call("WiperStalk"))
	var show := OS.get_cmdline_user_args().has("--show")
	gb.shown.hand.visible = true
	var res := {}
	var part := ""
	for a in OS.get_cmdline_user_args(): if a.begins_with("--part="): part = a.trim_prefix("--part=")
	var note := func(k: String, where: String, p: Array) -> void:
		if not res.has(k): res[k] = []
		if not p.is_empty(): res[k].append([where, p])
	var kinds := [[-1, "R"], [0, "N"], [1, "1"], [2, "2"], [3, "3"], [4, "4"], [5, "5"]]
	for up in ([0.0, 1.0] if part in ["", "stick"] else []):
		art.set_handbrake(up)
		if up == 0.0: note.call("handbrake and cabin", "down", meet(brake, cabin, AABB(Vector3(0.0, 0.35, 0.02), Vector3(0.2, 0.17, 0.3))))
		else: note.call("handbrake and cabin", "up", meet(brake, cabin, AABB(Vector3(0.0, 0.35, 0.02), Vector3(0.2, 0.17, 0.3))))
		for g in kinds:
			var s: Vector2 = gb.lever.slot(g[0])
			art.set_lever(s.x, s.y)
			gb.shown.update(1.0, true, false, s, g[0], true, false)
			for m in boot + stick: m.force_update_transform()
			var w: String = "%s, handbrake %s" % [g[1], "up" if up else "down"]
			# The stick goes down into its boot, and the boot into the console: joined below y 0.50 on purpose.
			var foot := AABB(Vector3(-0.15, 0.2, -0.4), Vector3(0.3, 0.275, 0.4))
			note.call("stick and cabin", w, meet(stick, cabin, foot))
			note.call("boot and cabin", w, meet(boot, cabin, foot))
			note.call("stick and handbrake", w, meet(stick + boot, brake))
			note.call("hand and cabin", w, meet(hand, cabin))
			note.call("hand and handbrake", w, meet(hand, brake))
			note.call("hand and wheel", w, meet(hand, wheel + column))
	art.set_handbrake(0.0)
	var lo: Vector3 = art.COLUMN_MIN; var hi: Vector3 = art.COLUMN_MAX
	if part in ["", "column"]:
		var c0 := meet(wheel, cabin); var c1 := meet(column, cabin)
		print("as built: wheel ", box(c0), " | column ", box(c1))
		for h in [lo.x, hi.x]: for r in [lo.y, hi.y]: for t in [lo.z, hi.z]:
			art.set_column(h, r, t)
			var w := "height %.2f reach %.2f tilt %.0f" % [h, r, t]
			for turn in [0.0, 90.0]:
				art.set_wheel_angle(turn)
				note.call("wheel and cabin", w, meet(wheel, cabin))
				note.call("wheel and column", w, meet(wheel, meshes(n.call("IndicatorStalk")) + meshes(n.call("WiperStalk")) + meshes(n.call("TiltLever"))))
			note.call("column and cabin", w, meet(column, cabin, AABB(Vector3(0.2, 0.5, -0.9), Vector3(0.36, 0.4, 0.40))))
	art.set_column(0, 0, 0); art.set_wheel_angle(0.0)
	# Both hands on the rim, as the game draws them, at each end of the column.
	if part in ["", "hands"]:
		var rig: Node = main.rig
		main.set_process(true); await main.start_level("learn"); main.set_process(false); if main.coach: main.coach.process_mode = Node.PROCESS_MODE_DISABLED
		if rig.get("controls") and "rest" in rig.controls: rig.controls.rest = false
		var drawn := 0
		for c in ([lo, Vector3.ZERO, hi, Vector3(lo.x, hi.y, hi.z), Vector3(hi.x, lo.y, lo.z)] if "setup" in main and main.setup else [Vector3.ZERO]):
			if "setup" in main and main.setup: main.setup._move_column(c - main.setup.column())
			for deg in [0, 30, 60, 100]:
				for squeeze in [0.0, 1.0]:
					rig.sim_state = {"grip": [squeeze, squeeze], "trigger": [0.0, 0.0], "tracked": [true, true], "stick": [Vector2.ZERO, Vector2.ZERO]}
					for k in 12:
						for i in 2: rig.hands[i].global_transform = main.car.body.global_transform * Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), main.cockpit.pivot.transform * (Vector3(cos(deg_to_rad(deg)) * (1 if i else -1), sin(deg_to_rad(deg)), 0) * 0.185))
						await process_frame
				for i in 2:
					if not rig.grab.held[i]: continue
					drawn += 1
					note.call("hands on the wheel and cabin", "%s hand, %d degrees up, column %s" % [["left", "right"][i], deg, c], meet(meshes(rig.gloves[i]), cabin))
		check(drawn >= 8, "hands were on the wheel: %d places" % drawn)
	# This test can fail: the stick where an older version once put it.
	(n.call("GearLever") as Node3D).position += Vector3(-0.08, -0.06, -0.10)
	check(not meet(stick, cabin, AABB(Vector3(-0.23, 0.14, -0.5), Vector3(0.3, 0.275, 0.4))).is_empty() or not meet(hand, cabin).is_empty(), "the old moved stick is caught")
	for k in res:
		var worst := ""
		for r in res[k]: worst += "\n         %s: %s" % [r[0], box(r[1])]
		check(res[k].is_empty(), k + worst)
	print("CLEAR ", "PASS" if bad == 0 else "FAILED %d" % bad); quit(bad)
