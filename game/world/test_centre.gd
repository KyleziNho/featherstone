class_name TestCentre
extends Node3D
## Featherstone test centre yard: building, bays, parked cars, hedges and trees, traced from the aerial photo.
## Metres from the reference point (52.640545, -2.11383), x east, y north. The tarmac comes from tools/scenes.mjs.
## From the photo: outlines and places. Guessed: heights, colours, windows, the sign and which cars are there.

const LAND := 0.1
const PAINT := Color(0.88, 0.88, 0.85)
const COLOURS := [Color(0.80, 0.81, 0.80), Color(0.08, 0.09, 0.11), Color(0.12, 0.25, 0.44), Color(0.45, 0.08, 0.10), Color(0.42, 0.44, 0.46)]

var _w: DriveWorld
var _tools := {}


func build(world: DriveWorld, at: Dictionary) -> void:
	name = "TestCentre"
	_w = world
	position = DriveWorld.to3(at.x, at.y)
	# Main block with a pitched roof, and the lower strip along its west side.
	_block(Vector2(-2.3, 5.3), 17.0, 49.2, 3.1, 5.2, "wall_red", "roof_grey")
	_block(Vector2(-13.4, -0.7), 5.6, 75.2, 2.7, 3.3, "wall_red", "roof_grey")
	_block(Vector2(6.6, 27.8), 3.0, 5.4, 2.5, 2.5, "wall_render", "roof_grey")
	_block(Vector2(-52.0, 69.0), 13.0, 13.0, 2.8, 5.0, "wall_brown", "roof_clay")
	# Bays: nose-in row beside the lane, a row on the west edge and one along the north edge.
	_bays(Vector2(5.8, -65.6), Vector2(0, 1), Vector2(1, 0), 15)
	_bays(Vector2(-45.8, 15.0), Vector2(-0.09, 0.996), Vector2(1, 0.09), 10)
	_bays(Vector2(-41.6, 55.6), Vector2(1, 0.03), Vector2(-0.03, 1), 10)
	for n in [1, 2, 5, 9, 10, 13]: _car("hatchback" if n % 2 else "suv", Vector2(8.3, -64.4 + n * 2.4), PI / 2 if n != 5 else -PI / 2, n)
	for n in [2, 7]: _car("hatchback", Vector2(-43.4 - n * 0.22, 16.2 + n * 2.4), -PI / 2, n + 1)
	for n in [1, 2]: _car("saloon", Vector2(-40.4 + n * 2.4, 57.9), PI, n + 2)
	for n in 6: _car(["hatchback", "saloon", "hatchback", "suv", "hatchback", "van"][n], Vector2(-14.2 - 3.6 - n * 0.58, -26.0 + n * 7.4), -0.08, n)
	_car("lorry", Vector2(-23.2, 21.0), -0.08, 0)
	_hedge([Vector2(-51.6, 57), Vector2(-50.6, 41), Vector2(-46.0, 3), Vector2(-40.6, -17), Vector2(-36.6, -47), Vector2(-35.1, -71)])
	_hedge([Vector2(45.4, 61), Vector2(47.4, 3), Vector2(49.4, -52), Vector2(48.4, -83)])
	_flush()
	_trees()
	_sign(Vector2(-31.5, -76.0), 1.0)
	_sign(Vector2(11.5, -14.0), PI)
	if ResourceLoader.exists("res://art/art.gd"):
		var p := Art.person()
		add_child(p)
		p.position = DriveWorld.to3(7.3, -20.6)
		p.rotation.y = -1.2


func _tool(mat: String) -> SurfaceTool:
	if not _tools.has(mat):
		_tools[mat] = SurfaceTool.new()
		_tools[mat].begin(Mesh.PRIMITIVE_TRIANGLES)
	return _tools[mat]


## Corners clockwise as seen from the front. uv in the units the art folder expects.
func _quad(mat: String, q: Array, uv: Array) -> void:
	var st := _tool(mat)
	var n: Vector3 = (q[2] - q[0]).cross(q[1] - q[0]).normalized()
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_normal(n)
		st.set_color(Color.WHITE)
		st.set_uv(uv[i])
		st.add_vertex(q[i])


func _flush() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = DriveWorld.LAYER_GROUND
	body.collision_mask = 0
	body.add_to_group("solid")
	add_child(body)
	for mat in _tools:
		_tools[mat].generate_tangents()
		var m: ArrayMesh = _tools[mat].commit()
		m.surface_set_material(0, _w.material(mat))
		var mi := MeshInstance3D.new()
		mi.mesh = m
		if mat == "paint": mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		if mat.begins_with("wall") or mat == "hedge":
			var cs := CollisionShape3D.new()
			cs.shape = m.create_trimesh_shape()
			body.add_child(cs)
	_tools.clear()


## The whole building leans 4.8 degrees west of north, as on the map.
func _block(c: Vector2, w: float, l: float, eaves: float, ridge: float, wall: String, roof: String) -> void:
	var u := Vector2(0.9965, 0.0837)
	var v := Vector2(-0.0837, 0.9965)
	var at := func(a: float, b: float, h: float) -> Vector3:
		var p := c + u * a + v * b
		return Vector3(p.x, h, -p.y)
	var a := w * 0.5
	var b := l * 0.5
	var ring := [Vector2(-a, -b), Vector2(a, -b), Vector2(a, b), Vector2(-a, b)]
	for i in 4:
		var p: Vector2 = ring[i]
		var q: Vector2 = ring[(i + 1) % 4]
		var n := maxf(1.0, roundf(p.distance_to(q) / 3.2))
		_quad(wall, [at.call(p.x, p.y, 0.0), at.call(p.x, p.y, eaves), at.call(q.x, q.y, eaves), at.call(q.x, q.y, 0.0)], [Vector2(0, 1), Vector2(0, 0), Vector2(n, 0), Vector2(n, 1)])
	var o := 0.35
	var s := Vector2(a + o, ridge - eaves).length()
	for k: float in [1.0, -1.0]:
		_quad(roof, [at.call(k * (a + o), -k * (b + o), eaves - 0.05), at.call(0, -k * (b + o), ridge), at.call(0, k * (b + o), ridge), at.call(k * (a + o), k * (b + o), eaves - 0.05)], [Vector2(0, s), Vector2(0, 0), Vector2(l, 0), Vector2(l, s)])
		var e: float = k * b
		var st := _tool(wall)
		var tri := [at.call(-k * a, -e, eaves), at.call(0, -e, ridge - 0.05), at.call(k * a, -e, eaves)]
		for p: Vector3 in tri:
			st.set_normal(Vector3(-v.x * k, 0, v.y * k))
			st.set_color(Color.WHITE)
			st.set_uv(Vector2(0.03, 0.03))
			st.add_vertex(p)


## n bays, 2.4 m wide and 4.8 m long, from a corner: `along` the row, `deep` into the bay.
func _bays(from: Vector2, along: Vector2, deep: Vector2, n: int) -> void:
	for i in n + 1: _line(from + along * 2.4 * i, from + along * 2.4 * i + deep * 4.8)


func _line(p: Vector2, q: Vector2) -> void:
	var d := (q - p).normalized() * 0.05
	var s := Vector2(-d.y, d.x)
	var f := func(z: Vector2) -> Vector3: return Vector3(z.x, 0.012, -z.y)
	_quad("paint", [f.call(p - s), f.call(p + s), f.call(q + s), f.call(q - s)], [p, p, q, q])


func _hedge(line: Array) -> void:
	for i in line.size() - 1:
		var p: Vector2 = line[i]
		var q: Vector2 = line[i + 1]
		var s := (q - p).normalized().orthogonal() * 0.6
		var n := p.distance_to(q)
		var h := 1.9
		var f := func(z: Vector2, y: float) -> Vector3: return Vector3(z.x, y, -z.y)
		for k: float in [1.0, -1.0]:
			var a: Vector2 = p if k > 0 else q
			var b: Vector2 = q if k > 0 else p
			_quad("hedge", [f.call(a + s * k, 0), f.call(a + s * k, h), f.call(b + s * k, h), f.call(b + s * k, 0)], [Vector2(0, h), Vector2(0, 0), Vector2(n, 0), Vector2(n, h)])
		_quad("hedge", [f.call(p - s, h), f.call(q - s, h), f.call(q + s, h), f.call(p + s, h)], [Vector2(0, 0), Vector2(n, 0), Vector2(n, 1.2), Vector2(0, 1.2)])


## dir is a compass heading in radians: 0 north, clockwise.
func _car(kind: String, p: Vector2, dir: float, n: int) -> void:
	if not ResourceLoader.exists("res://art/art.gd"): return
	var info: Array = ArtVehicle.INFO[kind]
	var body := StaticBody3D.new()
	body.collision_layer = 4          # traffic: solid, but not ground to the wheels
	body.collision_mask = 0
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = Vector3(info[1], info[2] - 0.25, info[0])
	c.shape = s
	c.position.y = info[2] * 0.5 + 0.12
	body.add_child(c)
	body.add_child(Art.vehicle(kind, COLOURS[n % COLOURS.size()]))
	add_child(body)
	body.transform = DriveWorld.pose(p.x, p.y, 0.0, dir)


func _trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var spots := {"bareLarge": [], "bareSmall": [], "conifer": [], "evergreen": []}
	var put := func(kind: String, x: float, y: float, k := 1.0) -> void:
		spots[kind].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * k * rng.randf_range(0.85, 1.15)), DriveWorld.to3(x, y, LAND - 0.05)))
	# One tree on each grass island, and the big one by the way in.
	put.call("bareLarge", 14.0, 43.0); put.call("evergreen", 28.5, -55.5); put.call("bareLarge", -20.5, -64.0, 1.1); put.call("evergreen", -23.5, -58.0)
	# The dark row and the wood south of the yard, kept clear of the lane.
	for i in 17: put.call("conifer", -22.0 + i * 4.2, -92.5 + rng.randf_range(-0.8, 0.8), 1.25)
	for i in 110:
		var y := rng.randf_range(-138.0, -97.0)
		put.call(["bareLarge", "bareSmall", "conifer", "evergreen"][i % 4], rng.randf_range(-24.0 - (y + 97.0) * 0.283, 52.0), y)
	for i in 14: put.call(["bareLarge", "evergreen", "bareSmall"][i % 3], -33.0 + i * 3.9, 69.0 + rng.randf_range(-3, 4))
	for i in 15: put.call(["evergreen", "bareSmall", "bareLarge"][i % 3], 52.0 + rng.randf_range(-0.5, 3), 58.0 - i * 9.6)
	if ResourceLoader.exists("res://art/art.gd"):
		for kind in spots:
			var here: Array = spots[kind].map(func(t: Transform3D) -> Transform3D: return Transform3D(t.basis, t.origin + position))
			_w.scatter(Art.tree(kind), here, 420.0)


func _sign(p: Vector2, dir: float) -> void:
	var n := Node3D.new()
	add_child(n)
	n.transform = DriveWorld.pose(p.x, p.y, LAND, dir)
	for d in [[Vector3(2.3, 0.95, 0.05), Vector3(0, 1.55, 0), Color(0.05, 0.22, 0.42)], [Vector3(0.07, 1.2, 0.07), Vector3(-0.95, 0.55, 0), Color(0.5, 0.52, 0.54)], [Vector3(0.07, 1.2, 0.07), Vector3(0.95, 0.55, 0), Color(0.5, 0.52, 0.54)]]:
		var b := BoxMesh.new()
		b.size = d[0]
		var mi := MeshInstance3D.new()
		mi.mesh = b
		mi.position = d[1]
		mi.material_override = Art.plain(d[2], 0.6)
		n.add_child(mi)
	for t in [["Featherstone", 0.24, 1.76], ["Driving Test Centre", 0.19, 1.42]]:
		var l := Label3D.new()
		l.text = t[0]
		l.font_size = 64
		l.pixel_size = t[1] / 64.0
		l.outline_size = 0
		l.double_sided = false
		l.shaded = false
		l.position = Vector3(0, t[2], 0.03)
		n.add_child(l)
