class_name TestPad
extends Node3D
## Empty practice road for the "learn" level. Built in code and needs nothing from other folders.
## A closed loop driven clockwise, about 700 m, with right bends, one left bend and a stop box.

signal ready_to_drive

const HALF := 3.65            ## half the road width
const LANE := -1.85           ## middle of the left lane, from the centre line
const POINTS := [Vector2(0, 60), Vector2(0, -10), Vector2(0, -80), Vector2(8, -130), Vector2(45, -165), Vector2(95, -160), Vector2(122, -122), Vector2(112, -78), Vector2(122, -34), Vector2(130, 25), Vector2(122, 85), Vector2(92, 135), Vector2(45, 158), Vector2(8, 140), Vector2(0, 100)]

var line: PackedVector2Array = []      ## centre line, x and z, about 1 m apart
var dist: PackedFloat32Array = []
var length := 0.0
var stop_from := 0.0
var stop_to := 0.0


func load_scene(_name: String) -> void:
	_centre()
	_ground()
	_road()
	_props()
	_light()
	ready_to_drive.emit()


func _centre() -> void:
	var n := POINTS.size()
	for i in n:
		var a: Vector2 = POINTS[(i - 1 + n) % n]
		var b: Vector2 = POINTS[i]
		var c: Vector2 = POINTS[(i + 1) % n]
		var d: Vector2 = POINTS[(i + 2) % n]
		var steps := int(b.distance_to(c))
		for k in steps:
			line.append(b.cubic_interpolate(c, a, d, float(k) / steps))
	dist.append(0.0)
	for i in range(1, line.size()):
		dist.append(dist[i - 1] + line[i].distance_to(line[i - 1]))
	length = dist[-1] + line[-1].distance_to(line[0])
	stop_from = length - 15.0
	stop_to = length - 6.0


func at(s: float) -> Vector2:
	s = fposmod(s, length)
	var i := clampi(dist.bsearch(s) - 1, 0, line.size() - 1)
	var j := (i + 1) % line.size()
	return line[i].lerp(line[j], clampf((s - dist[i]) / maxf(line[i].distance_to(line[j]), 0.01), 0.0, 1.0))


## Unit vector to the right of travel, on the ground plane (x, z).
func right_at(s: float) -> Vector2:
	var d := (at(s + 1.0) - at(s - 1.0)).normalized()
	return Vector2(-d.y, d.x)


func point(s: float, side: float, y := 0.0) -> Vector3:
	var p := at(s) + right_at(s) * side
	return Vector3(p.x, y, p.y)


func frame(s: float, side := 0.0, y := 0.0) -> Transform3D:
	var r := right_at(s)
	return Transform3D(Basis(Vector3.UP, atan2(-r.y, r.x)), point(s, side, y))


## Where a point is along the road (s) and across it (side, minus = left).
func locate(p: Vector3) -> Vector2:
	var q := Vector2(p.x, p.z)
	var best := 1e9
	var bi := 0
	for i in line.size():
		var d := q.distance_squared_to(line[i])
		if d < best: best = d; bi = i
	var s := dist[bi]
	var r := right_at(s)
	var rel := q - line[bi]
	return Vector2(s + rel.dot(Vector2(r.y, -r.x)), rel.dot(r))


func spawn(_id := "") -> Transform3D:
	return frame(12.0, LANE, 0.0)


func height_at(_p: Vector3) -> float:
	return 0.0


func _strip(profile: Array, mat: Material, solid: bool) -> void:
	# profile: [side, height] pairs from left to right.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := int(length / 2.0)
	for i in n:
		var s0 := length * i / n
		var s1 := length * (i + 1) / n
		for k in profile.size() - 1:
			var a := point(s0, profile[k][0], profile[k][1])
			var b := point(s0, profile[k + 1][0], profile[k + 1][1])
			var c := point(s1, profile[k + 1][0], profile[k + 1][1])
			var d := point(s1, profile[k][0], profile[k][1])
			var nm := (b - a).cross(d - a).normalized()
			for v in [a, d, c, a, c, b]:
				st.set_normal(nm)
				st.set_uv(Vector2(v.x, v.z) * 0.25)
				st.add_vertex(v)
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = mat
	add_child(m)
	if solid: m.create_trimesh_collision()


func _mat(c: Color, noise := 0.0, scale := 1.0, rough := 0.95) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if noise > 0.0:
		var f := FastNoiseLite.new()
		f.frequency = 0.06
		f.fractal_octaves = 5
		var img := f.get_seamless_image(256, 256)
		img.convert(Image.FORMAT_RGB8)
		for y in 256:
			for x in 256:
				var g := 1.0 - noise * img.get_pixel(x, y).r + noise * randf_range(-0.25, 0.25)
				img.set_pixel(x, y, Color(g, g, g))
		img.generate_mipmaps()
		m.albedo_texture = ImageTexture.create_from_image(img)
		m.uv1_scale = Vector3.ONE * scale
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func _ground() -> void:
	var m := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = Vector2(1400, 1400)
	m.mesh = p
	var g := _mat(Color(0.30, 0.43, 0.19), 0.5, 260.0)
	m.material_override = g
	m.position = Vector3(60, -0.05, -40)
	add_child(m)
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = Vector3(1400, 1, 1400)
	c.shape = s
	b.add_child(c)
	b.position = Vector3(60, -0.55, -40)
	add_child(b)


func _road() -> void:
	_strip([[-HALF, 0.0], [HALF, 0.0]], _mat(Color(0.36, 0.36, 0.37), 0.35, 1.0), true)
	var kerb := _mat(Color(0.62, 0.61, 0.58), 0.15)
	var path := _mat(Color(0.47, 0.46, 0.44), 0.3)
	for s in [-1.0, 1.0]:
		var a := [[s * HALF, 0.0], [s * (HALF + 0.02), 0.10], [s * (HALF + 0.14), 0.11]]
		var b := [[s * (HALF + 0.14), 0.11], [s * (HALF + 2.0), 0.13], [s * (HALF + 2.6), -0.06]]
		if s < 0.0: a.reverse(); b.reverse()
		_strip(a, kerb, true)
		_strip(b, path, true)
	# Centre line: 4 m dash, 2 m gap, 100 mm wide (diagram 1004 below 40 mph).
	var white := _mat(Color(0.9, 0.9, 0.88))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var d := 0.0
	while d < length - 4.0:
		for k in 4: _paint(st, d + k, d + k + 1.0, -0.05, 0.05)
		d += 6.0
	# Stop box.
	_paint(st, stop_to, stop_to + 0.2, -HALF + 0.1, -0.15)
	st.generate_normals()
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = white
	add_child(m)


func _paint(st: SurfaceTool, s0: float, s1: float, l: float, r: float) -> void:
	var a := point(s0, l, 0.012); var b := point(s0, r, 0.012)
	var c := point(s1, r, 0.012); var e := point(s1, l, 0.012)
	for v in [a, e, c, a, c, b]: st.add_vertex(v)


func _props() -> void:
	var orange := _mat(Color(0.95, 0.30, 0.05), 0.0, 1.0, 0.6)
	var white := _mat(Color(0.93, 0.93, 0.93), 0.0, 1.0, 0.5)
	for s in [stop_from, (stop_from + stop_to) * 0.5, stop_to]:
		for side in [-HALF + 0.22, -0.12]:
			_cone(point(s, side), orange, white)
	# Plain trees and marker posts, for a sense of speed.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.12; trunk.bottom_radius = 0.2; trunk.height = 3.0; trunk.radial_segments = 7
	var crown := SphereMesh.new()
	crown.radius = 1.0; crown.height = 2.0; crown.radial_segments = 12; crown.rings = 7
	var post := BoxMesh.new()
	post.size = Vector3(0.09, 0.9, 0.09)
	var tt: Array[Transform3D] = []
	var ct: Array[Transform3D] = []
	var pt: Array[Transform3D] = []
	for i in 260:
		var s := rng.randf() * length
		var side := (HALF + rng.randf_range(5.0, 55.0)) * (1.0 if rng.randf() < 0.5 else -1.0)
		var p := point(s, side)
		var here := locate(p)
		if absf(here.y) < HALF + 4.0: continue
		var k := rng.randf_range(0.8, 1.5)
		tt.append(Transform3D(Basis.from_scale(Vector3.ONE * k), p + Vector3.UP * 1.4 * k))
		for j in 4:
			var o := Vector3(rng.randf_range(-0.9, 0.9), rng.randf_range(3.0, 5.2), rng.randf_range(-0.9, 0.9)) * k
			ct.append(Transform3D(Basis.from_scale(Vector3(1.6, 1.4, 1.6) * k * rng.randf_range(0.7, 1.1)), p + o))
	var s2 := 0.0
	while s2 < length:
		for e in [-1.0, 1.0]: pt.append(frame(s2, e * (HALF + 2.3), 0.4))
		s2 += 20.0
	_many(trunk, tt, _mat(Color(0.27, 0.20, 0.14)))
	_many(crown, ct, _mat(Color(0.20, 0.33, 0.13)))
	_many(post, pt, white)


func _many(mesh: Mesh, list: Array[Transform3D], mat: Material) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()
	for i in list.size(): mm.set_instance_transform(i, list[i])
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = mat
	add_child(n)


func _cone(p: Vector3, orange: Material, white: Material) -> void:
	for d in [[0.02, 0.17, 0.46, 0.27, orange], [0.075, 0.115, 0.12, 0.30, white], [0.21, 0.21, 0.035, 0.018, orange]]:
		var c := CylinderMesh.new()
		c.top_radius = d[0]; c.bottom_radius = d[1]; c.height = d[2]
		c.radial_segments = 16
		var m := MeshInstance3D.new()
		m.mesh = c
		m.position = p + Vector3.UP * d[3]
		m.material_override = d[4]
		add_child(m)


func _light() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_energy = 1.25
	sun.light_color = Color(1.0, 0.96, 0.89)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.28, 0.48, 0.74)
	sky_mat.sky_horizon_color = Color(0.72, 0.80, 0.86)
	sky_mat.ground_horizon_color = Color(0.60, 0.68, 0.66)
	sky_mat.ground_bottom_color = Color(0.3, 0.36, 0.25)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.9
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var w := WorldEnvironment.new()
	w.environment = e
	add_child(w)
