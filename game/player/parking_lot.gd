class_name ParkingLot
extends TestPad
## The place for one parking lesson: a row of bays, or a street with kerbs. Name is "park-<lesson>".

var lesson := ""


func load_scene(p_name: String) -> void:
	lesson = p_name.trim_prefix("park-")
	var tar := Art.flat("road")
	var kerb := Art.flat("kerb_x")
	var path := Art.flat("pavement")
	var white := Art.flat("paint")
	_ground()
	if lesson.ends_with("bay"):
		_slab(-45, -5.6, 45, 9, 0.0, 0.3, tar)
		for i in range(-7, 9):
			var x := i * ParkingGeo.BAY_W - ParkingGeo.BAY_W * 0.5
			_slab(x - 0.05, -5, x + 0.05, 0, 0.008, 0.008, white, false)
		_slab(-18.8, -5.05, 18.8, -4.95, 0.008, 0.008, white, false)
		_slab(-45, -6.0, 45, -5.6, 0.11, 0.4, kerb)
		_slab(-45, 9, 45, 9.4, 0.11, 0.4, kerb)
		for x in [-45.3, 45.0]: _slab(x, -6.0, x + 0.3, 9.4, 0.11, 0.4, Art.flat("kerb_z"), false)
		add_child(ArtYard.new(3).car_park())
	else:
		_slab(-90, 0, 90, ParkingGeo.ROAD, 0.0, 0.3, tar)
		for y in [-0.14, ParkingGeo.ROAD]: _slab(-90, y, 90, y + 0.14, 0.11, 0.4, kerb)
		for y in [-2.2, ParkingGeo.ROAD + 0.14]: _slab(-90, y, 90, y + 2.06, 0.12, 0.4, path)
		for i in 30: _slab(-90 + i * 6, 3.6, -86 + i * 6, 3.7, 0.008, 0.008, white, false)
		add_child(ArtYard.new(5).street(ParkingGeo.ROAD))
	var colours := [Color(0.82, 0.83, 0.82), Color(0.10, 0.24, 0.42), Color(0.42, 0.09, 0.11)]
	var cars: Array = ParkingGeo.lesson(lesson).cars
	for i in cars.size(): _car(ParkingGeo.car_at(cars[i]), colours[i % 3])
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
	body.add_child(Art.vehicle("hatchback", colour))
