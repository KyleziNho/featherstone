class_name ParkingLot
extends TestPad
## The place for one parking lesson: a row of bays, or a street with kerbs. Name is "park-<lesson>".

var lesson := ""


func load_scene(p_name: String) -> void:
	lesson = p_name.trim_prefix("park-")
	var tar := _mat(Color(0.36, 0.36, 0.37), 0.35, 1.0)
	tar.uv1_triplanar = true
	tar.uv1_world_triplanar = true
	tar.uv1_scale = Vector3.ONE * 0.25
	var kerb := _mat(Color(0.62, 0.61, 0.58))
	var path := _mat(Color(0.47, 0.46, 0.44))
	var white := _mat(Color(0.93, 0.93, 0.91))
	_ground()
	if lesson.ends_with("bay"):
		_slab(-45, -5.6, 45, 9, 0.0, 0.3, tar)
		for i in range(-7, 9):
			var x := i * ParkingGeo.BAY_W - ParkingGeo.BAY_W * 0.5
			_slab(x - 0.05, -5, x + 0.05, 0, 0.008, 0.008, white, false)
		_slab(-18.8, -5.05, 18.8, -4.95, 0.008, 0.008, white, false)
		_slab(-45, -6.0, 45, -5.6, 0.11, 0.4, kerb)
		_slab(-45, 9, 45, 9.4, 0.11, 0.4, kerb)
	else:
		_slab(-90, 0, 90, ParkingGeo.ROAD, 0.0, 0.3, tar)
		for y in [-0.14, ParkingGeo.ROAD]: _slab(-90, y, 90, y + 0.14, 0.11, 0.4, kerb)
		for y in [-2.2, ParkingGeo.ROAD + 0.14]: _slab(-90, y, 90, y + 2.06, 0.12, 0.4, path)
		for i in 30: _slab(-90 + i * 6, 3.6, -86 + i * 6, 3.7, 0.008, 0.008, white, false)
	var colours := [Color(0.82, 0.83, 0.82), Color(0.10, 0.24, 0.42), Color(0.42, 0.09, 0.11)]
	var cars: Array = ParkingGeo.lesson(lesson).cars
	for i in cars.size(): _car(ParkingGeo.car_at(cars[i]), colours[i % 3])
	_trees()
	_light()
	ready_to_drive.emit()


func spawn(_id := "") -> Transform3D:
	return ParkingGeo.car_at(ParkingGeo.lesson(lesson).start)


func _slab(x0: float, y0: float, x1: float, y1: float, top: float, thick: float, mat: Material, solid := true) -> void:
	var b := BoxMesh.new()
	b.size = Vector3(x1 - x0, thick, y1 - y0)
	var m := MeshInstance3D.new()
	m.mesh = b
	m.material_override = mat
	m.position = Vector3((x0 + x1) * 0.5, top - thick * 0.5, -(y0 + y1) * 0.5)
	add_child(m)
	if solid: m.create_convex_collision()


func _car(t: Transform3D, colour: Color) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 4          # traffic: solid, but not ground to the wheels
	body.collision_mask = 0
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = Vector3(1.76, 1.3, 4.08)
	c.shape = s
	c.position.y = 0.85
	body.add_child(c)
	add_child(body)
	body.transform = t
	if ResourceLoader.exists("res://art/art.gd"):
		var art: GDScript = load("res://art/art.gd")
		if art.can_instantiate():
			body.add_child(art.call("vehicle", "hatchback", colour))
			return
	for d in [[Vector3(1.76, 0.75, 4.08), 0.68, colour], [Vector3(1.5, 0.5, 2.1), 1.28, Color(0.1, 0.12, 0.14)]]:
		var b := BoxMesh.new()
		b.size = d[0]
		var m := MeshInstance3D.new()
		m.mesh = b
		m.position.y = d[1]
		m.material_override = _mat(d[2], 0.0, 1.0, 0.4)
		body.add_child(m)


func _trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.12; trunk.bottom_radius = 0.2; trunk.height = 3.0; trunk.radial_segments = 7
	var crown := SphereMesh.new()
	crown.radius = 1.0; crown.height = 2.0; crown.radial_segments = 12; crown.rings = 7
	var tt: Array[Transform3D] = []
	var ct: Array[Transform3D] = []
	for i in 90:
		var y := rng.randf_range(12.0, 60.0) * (1.0 if i % 2 else -1.0)
		var p := Vector3(rng.randf_range(-75, 75), 0, -y)
		var k := rng.randf_range(0.8, 1.5)
		tt.append(Transform3D(Basis.from_scale(Vector3.ONE * k), p + Vector3.UP * 1.4 * k))
		for j in 4:
			ct.append(Transform3D(Basis.from_scale(Vector3(1.6, 1.4, 1.6) * k * rng.randf_range(0.7, 1.1)), p + Vector3(rng.randf_range(-0.9, 0.9), rng.randf_range(3.0, 5.2), rng.randf_range(-0.9, 0.9)) * k))
	_many(trunk, tt, _mat(Color(0.27, 0.20, 0.14)))
	_many(crown, ct, _mat(Color(0.20, 0.33, 0.13)))
