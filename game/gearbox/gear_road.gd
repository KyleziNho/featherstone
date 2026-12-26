extends "res://player/test_pad.gd"
## Made-up practice road for the gear lessons, level "gears-<lesson>": a long flat road, a 1 in 10 hill,
## a roundabout, or (for bends) the headset check's own loop. Not a real place.

const LINE := 230.0                 ## roundabout: metres from the start to the give-way line
const RING := 17.0
const ISLAND := 7.0
const HILL_START := 60.0
var kind := ""
var other: Node3D                   ## the car on the roundabout
var other_a := -1.0                 ## its angle, -1 = not there


func load_scene(p_name: String) -> void:
	kind = p_name.trim_prefix("gears-")
	if kind == "bend":
		super.load_scene(p_name)
		return
	_ground()
	var tar := _mat(Color(0.36, 0.36, 0.37), 0.35, 1.0)
	var end := LINE if kind == "roundabout" else 230.0 if kind == "hill" else 700.0
	var kerb := _mat(Color(0.62, 0.61, 0.58))
	var white := _mat(Color(0.9, 0.9, 0.88))
	_ribbon(-20.0, end, [[-HALF, 0.0], [HALF, 0.0]], tar, true)
	for s in [-1.0, 1.0]:
		var a := [[s * HALF, 0.0], [s * (HALF + 0.02), 0.10], [s * (HALF + 0.14), 0.11]]
		var b := [[s * (HALF + 0.14), 0.11], [s * (HALF + 2.0), 0.13], [s * (HALF + 14.0), -99.0]]
		if s < 0.0: a.reverse(); b.reverse()
		_ribbon(-20.0, end, a, kerb, true)
		_ribbon(-20.0, end, b, _mat(Color(0.30, 0.43, 0.19)), true)
	var d := -18.0
	while d < end - 5.0:
		_ribbon(d, d + 4.0, [[-0.05, 0.012], [0.05, 0.012]], white, false)
		d += 6.0
	if kind == "roundabout": _roundabout(tar, white)
	_green()
	_light()
	ready_to_drive.emit()


func height(d: float) -> float:
	if kind != "hill": return 0.0
	# Eases into 1 in 10 between 15 and 30 m, and out again between 130 and 145 m.
	var up := func(x: float) -> float: return 0.0 if x <= 0.0 else 0.1 * x * x / 30.0 if x < 15.0 else 0.1 * (x - 7.5)
	return up.call(d - 15.0) - up.call(d - 130.0)


func height_at(p: Vector3) -> float: return height(-p.z) if kind == "hill" else 0.0


func spawn(_id := "") -> Transform3D:
	if kind == "bend": return super.spawn()
	if kind == "hill": return Transform3D(Basis.IDENTITY, Vector3(LANE, height(HILL_START), -HILL_START))
	return Transform3D(Basis.IDENTITY, Vector3(LANE, 0, 0))


## Metres from the front bumper to the give-way line, + = not there yet.
func to_line(car: Node3D) -> float: return LINE + car.global_position.z - 2.1


## Bend: tightest radius (m) in the next stretch, and metres to where the bend starts.
func bend_ahead(from: float) -> Vector2:
	var s := from
	while s < from + 400.0 and _radius(s) > 90.0: s += 2.0
	var start := s
	var r := 999.0
	while s < start + 120.0 and _radius(s) < 110.0:
		r = minf(r, _radius(s))
		s += 2.0
	return Vector2(r, start - from)


func _radius(s: float) -> float:
	var a := (at(s) - at(s - 8.0)).normalized()
	var b := (at(s + 8.0) - at(s)).normalized()
	return 8.0 / maxf(absf(a.angle_to(b)), 0.001)


## Profile: [side, height]; -99 = down to the grass.
func _ribbon(from: float, to: float, profile: Array, mat: Material, solid: bool) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := maxi(1, int((to - from) / (3.0 if kind == "hill" else 40.0)))
	for i in n:
		var d0 := lerpf(from, to, float(i) / n)
		var d1 := lerpf(from, to, float(i + 1) / n)
		for k in profile.size() - 1:
			var q: Array[Vector3] = []
			for e in [[k, d0], [k + 1, d0], [k + 1, d1], [k, d1]]:
				var p: Array = profile[e[0]]
				q.append(Vector3(p[0], -0.06 if p[1] < -90.0 else height(e[1]) + p[1], -e[1]))
			var nm := (q[1] - q[0]).cross(q[3] - q[0]).normalized()
			for v in [q[0], q[3], q[2], q[0], q[2], q[1]]:
				st.set_normal(nm); st.set_uv(Vector2(v.x, v.z) * 0.25); st.add_vertex(v)
	var m := MeshInstance3D.new()
	m.mesh = st.commit(); m.material_override = mat
	add_child(m)
	if solid: m.create_trimesh_collision()


func _disc(r: float, top: float, thick: float, at_: Vector3, mat: Material, solid: bool) -> void:
	var c := CylinderMesh.new()
	c.top_radius = r; c.bottom_radius = r; c.height = thick; c.radial_segments = 64; c.rings = 1
	var m := MeshInstance3D.new()
	m.mesh = c; m.material_override = mat; m.position = at_ + Vector3.UP * (top - thick * 0.5)
	add_child(m)
	if solid: m.create_trimesh_collision()


func _roundabout(tar: Material, white: Material) -> void:
	var mid := Vector3(0, 0, -(LINE + RING - 0.6))
	_disc(RING, 0.002, 0.3, mid, tar, true)
	_disc(ISLAND, 0.12, 0.3, mid, _mat(Color(0.62, 0.61, 0.58)), true)
	_disc(ISLAND - 0.3, 0.16, 0.3, mid, _mat(Color(0.30, 0.43, 0.19)), false)
	for a in [0.0, 90.0, 270.0]:
		var b := BoxMesh.new(); b.size = Vector3(HALF * 2.0, 0.3, 60.0)
		var m := MeshInstance3D.new(); m.mesh = b; m.material_override = tar
		m.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(a)), mid) * Transform3D(Basis.IDENTITY, Vector3(0, -0.149, -RING - 29.0))
		add_child(m); m.create_trimesh_collision()
	# Give-way line: two broken lines across the left lane.
	for row in [0.0, 0.3]:
		for i in 4: _ribbon(LINE + row, LINE + row + 0.2, [[-HALF + 0.15 + i * 0.9, 0.014], [-HALF + 0.75 + i * 0.9, 0.014]], white, false)
	other = Node3D.new()
	add_child(other)
	if ResourceLoader.exists("res://art/art.gd"): other.add_child(load("res://art/art.gd").vehicle("hatchback", Color(0.75, 0.08, 0.07)))
	other.visible = false


## Sends a car round from the right. It passes in front of the learner's entry, then leaves ahead of them on the left.
func send_other() -> void:
	other_a = 120.0
	other.visible = true


## True while that car is still a reason to wait.
func other_near() -> bool: return other_a > -35.0 and other != null and other.visible


func _physics_process(dt: float) -> void:
	if other == null or not other.visible: return
	# Angle 0 = straight in front of the entry, + = to the learner's right. 15 mph round an 12 m circle.
	other_a -= rad_to_deg(6.7 / 12.0) * dt
	var a := deg_to_rad(other_a)
	var mid := Vector3(0, 0, -(LINE + RING - 0.6))
	other.position = mid + Vector3(sin(a), 0, cos(a)) * 12.0
	other.rotation.y = a + PI / 2.0
	if other_a < -80.0: other.visible = false; other_a = -1.0


func _green() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 9
	var trunk := CylinderMesh.new(); trunk.top_radius = 0.12; trunk.bottom_radius = 0.2; trunk.height = 3.0; trunk.radial_segments = 7
	var crown := SphereMesh.new(); crown.radius = 1.0; crown.height = 2.0; crown.radial_segments = 12; crown.rings = 7
	var post := BoxMesh.new(); post.size = Vector3(0.09, 0.9, 0.09)
	var tt: Array[Transform3D] = []; var ct: Array[Transform3D] = []; var pt: Array[Transform3D] = []
	for i in 200:
		var p := Vector3(rng.randf_range(24.0, 70.0) * (1.0 if i % 2 else -1.0), 0, -rng.randf_range(-20.0, 700.0))
		if kind == "roundabout" and p.z < -(LINE - 30.0): p.x = signf(p.x) * rng.randf_range(60.0, 110.0); p.z = -rng.randf_range(LINE + 60.0, LINE + 140.0)
		var k := rng.randf_range(0.8, 1.5)
		tt.append(Transform3D(Basis.from_scale(Vector3.ONE * k), p + Vector3.UP * 1.4 * k))
		for j in 4: ct.append(Transform3D(Basis.from_scale(Vector3(1.6, 1.4, 1.6) * k * rng.randf_range(0.7, 1.1)), p + Vector3(rng.randf_range(-0.9, 0.9), rng.randf_range(3.0, 5.2), rng.randf_range(-0.9, 0.9)) * k))
	var d := -20.0
	while d < (LINE - 15.0 if kind == "roundabout" else 220.0 if kind == "hill" else 700.0):
		for s in [-1.0, 1.0]: pt.append(Transform3D(Basis.IDENTITY, Vector3(s * (HALF + 1.8), height(d) + 0.5, -d)))
		d += 20.0
	_many(trunk, tt, _mat(Color(0.27, 0.20, 0.14))); _many(crown, ct, _mat(Color(0.20, 0.33, 0.13))); _many(post, pt, _mat(Color(0.93, 0.93, 0.93)))
