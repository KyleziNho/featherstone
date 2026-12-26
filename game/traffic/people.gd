class_name DrivePeople
extends Node3D
## People at zebras and crossings. They wait at the kerb, and only step out when the learner can stop gently.
var world: Node
var list: Array = []      ## one per crossing on the route
var _rng := RandomNumberGenerator.new()

func setup(w: Node) -> void:
	world = w
	_rng.seed = 21
	for e in w.data.get("route", {}).get("events", []):
		if e.kind == "crossing" and e.type in ["zebra", "signal"]: list.append({"e": e, "state": "none", "t": 0.0, "node": null, "chance": 0.55 if e.type == "zebra" else 0.7, "rolled": false, "side": 1, "line": e.sLine, "at": Vector2.ZERO, "dir": e.get("dir", w.route_line.dir(e.s + 3.0)), "half": float(e.get("half", 3.4))})
		# Now and then someone is crossing the road the learner turns into.
		elif e.kind == "turn" and e.get("side"): list.append({"e": e, "state": "none", "t": 0.0, "node": null, "chance": 0.22, "rolled": false, "side": 1, "line": float(e.side.s) - 2.5, "at": Vector2(e.side.x, e.side.y), "dir": e.side.dir, "half": float(e.side.half)})
	for q in list:
		if q.e.kind == "crossing": q.at = _mid(q.e)

func state(id: String) -> String:
	for q in list:
		if q.e.id == id: return q.state
	return "none"

## Someone is on, or waiting at, the zebra on this map node.
func wants(node: float) -> bool:
	for q in list:
		if q.e.get("type", "") == "zebra" and q.e.get("node", -1) == node and q.state != "none": return true
	return false

func reset() -> void:
	for q in list:
		if q.node: q.node.queue_free()
		q.node = null; q.state = "none"; q.rolled = false

func _figure() -> Node3D:
	var b := AnimatableBody3D.new()
	b.sync_to_physics = false
	b.collision_layer = 4
	b.collision_mask = 0
	b.add_to_group("pedestrian")
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.25; cap.height = 1.7
	cs.shape = cap; cs.position.y = 0.85
	b.add_child(cs)
	var art: Script = load("res://art/art.gd") if ResourceLoader.exists("res://art/art.gd") else null
	var look: Variant = art.call("person") if art and art.has_method("person") else null
	if look is Node3D: b.add_child(look)
	else:
		var coat: Color = [Color(0.55, 0.12, 0.12), Color(0.15, 0.25, 0.45), Color(0.75, 0.6, 0.2), Color(0.2, 0.35, 0.25)][_rng.randi() % 4]
		for p in [[0.17, 0.85, 0.43, Color(0.13, 0.14, 0.18)], [0.23, 0.72, 1.1, coat], [0.115, 0.23, 1.6, Color(0.72, 0.55, 0.44)]]:
			var m := MeshInstance3D.new()
			var c := CapsuleMesh.new()
			c.radius = p[0]; c.height = maxf(p[1], p[0] * 2.0); c.radial_segments = 10; c.rings = 3
			var mat := StandardMaterial3D.new()
			mat.albedo_color = p[3]; mat.roughness = 0.9
			c.material = mat
			m.mesh = c; m.position.y = p[2]
			b.add_child(m)
	return b

func _physics_process(dt: float) -> void:
	var tr: DriveTraffic = world.traffic
	if tr == null or world.track == null: return
	var s: float = world.track.s
	for q in list:
		var e: Dictionary = q.e
		var d: float = q.line - s - DriveTraffic.NOSE     # nose to the stop line
		if q.state == "none":
			if s >= 0.0 and d < 120.0 and d > 60.0 and not q.rolled:
				q.rolled = true
				if _rng.randf() < q.chance:
					q.state = "waiting"; q.t = 0.0; q.side = 1 if _rng.randf() < 0.5 else -1
					q.node = _figure()
					add_child(q.node)
					_place(q, 0.0)
					q.node.reset_physics_interpolation()
			elif s < 0.0 or d > 200.0 or d < -60.0: q.rolled = false
			continue
		if q.state == "waiting":
			q.t += dt
			var v: float = tr.pv
			var go := false
			if e.get("type", "") == "signal": go = world.signal_state(e.stop_id) == "red" and q.t > 1.0
			else:
				# Step out only if the learner is stopped, or far enough to stop gently (2 m/s2 after 1.2 s).
				var near := d > -8.0 and d < 90.0
				go = q.t > 1.5 and (not near or v < 0.6 or (d > 0.0 and v < 4.5 and v * 1.2 + v * v / 4.0 < d - 1.0))
				if d < -3.0 and d > -12.0: go = false
				for c in tr.cars:
					if absf(c.x - q.at.x) < 26.0 and absf(c.y - q.at.y) < 26.0 and c.v > 1.5: go = false
			if go: q.state = "crossing"; q.t = 0.0
			elif d < -70.0 or d > 220.0: _gone(q)
		elif q.state == "crossing":
			q.t += dt
			var w: float = q.half * 2.0 + 1.6
			_place(q, q.t * 1.35)
			if q.t * 1.35 > w: q.state = "done"; q.t = 0.0
		else:
			q.t += dt
			_place(q, q.half * 2.0 + 1.6 + q.t * 1.2)
			if q.t > 2.5: _gone(q)

func _gone(q: Dictionary) -> void:
	if q.node: q.node.queue_free()
	q.node = null
	q.state = "none"

func _mid(e: Dictionary) -> Vector2:
	if e.has("x"): return Vector2(e.x, e.y)
	var p: Vector3 = world.route_line.at(e.s + 3.0)
	return Vector2(p.x, p.y)

func _place(q: Dictionary, along: float) -> void:
	var m: Vector2 = q.at
	var d: float = q.dir
	var r := Vector2(cos(d), -sin(d)) * float(q.side)
	var o: float = -(q.half + 0.8) + along
	var p := m + r * o
	q.node.global_transform = Transform3D(Basis(Vector3.UP, -atan2(r.x, r.y)), Vector3(p.x, world.ground_at(p.x, p.y) + (0.11 if absf(o) > q.half else 0.0), -p.y))
