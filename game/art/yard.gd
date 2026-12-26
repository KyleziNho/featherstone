class_name ArtYard
extends Node3D
## Surroundings of the made-up practice places (car park, street, practice roads): houses, hedges, lamps, trees, parked cars. Looks only, nothing here can be driven into,
## except cars() with solid = true. Places are lesson metres: x east, y north. Everything is gathered first and drawn in a few batches by done().
const PAINTS := [Color(0.42, 0.43, 0.44), Color(0.62, 0.62, 0.61), Color(0.02, 0.022, 0.025), Color(0.10, 0.11, 0.12), Color(0.02, 0.06, 0.16), Color(0.22, 0.02, 0.025), Color(0.05, 0.12, 0.24)]
const DOORS := [Color(0.05, 0.09, 0.16), Color(0.22, 0.03, 0.03), Color(0.03, 0.10, 0.07), Color(0.70, 0.70, 0.68), Color(0.10, 0.13, 0.17)]
const BINS := [Color(0.02, 0.10, 0.045), Color(0.10, 0.10, 0.11), Color(0.02, 0.08, 0.22)]
const BRICK := {"wall_red": Color(0.40, 0.155, 0.095), "wall_brown": Color(0.235, 0.135, 0.095), "wall_render": Color(0.36, 0.18, 0.12)}
const SHADOW := ["bareLarge", "bareSmall", "conifer", "evergreen", "lamp", "fence_high", "garden_hedge", "wall_low"]
const UNIT := 6.4       ## width of a house: two window bays
var _put := {}          ## name: [transforms, tints]
var _tools := {}
var _rng := RandomNumberGenerator.new()


func _init(p_seed := 7) -> void: name = "Yard"; _rng.seed = p_seed
## Where a thing at (x, y) stands when its front looks towards n.
static func at(x: float, y: float, n := Vector2(0, 1), h := 0.0, scale := Vector3.ONE) -> Transform3D:
	return Transform3D(Basis(Vector3(-n.y, 0, -n.x) * scale.x, Vector3.UP * scale.y, Vector3(n.x, 0, -n.y) * scale.z), Vector3(x, h, -y))
func put(what: String, t: Transform3D, tint := Color.WHITE) -> void:
	if not _put.has(what): _put[what] = [[], []]
	_put[what][0].append(t); _put[what][1].append(tint)
func tree(kind: String, x: float, y: float, k := 1.0) -> void: put(kind, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * k * _rng.randf_range(0.85, 1.15)), Vector3(x, -0.06, -y)))
## A row of things from a to b. gaps: [from, to] in x.
func row(what: String, a: Vector2, b: Vector2, step: float, scale := Vector3.ONE, tint := Color.WHITE, gaps := []) -> void:
	var d := (b - a).normalized(); var s := step * 0.5
	while s < a.distance_to(b):
		var p := a + d * s; s += step
		if gaps.any(func(g: Vector2) -> bool: return p.x > g.x and p.x < g.y): continue
		put(what, at(p.x, p.y, d.orthogonal(), 0.0, scale), tint)
func patch(mat: String, x0: float, y0: float, x1: float, y1: float, h: float, col := Color.WHITE) -> void:
	_quad(mat, [Vector3(x0, h, -y0), Vector3(x0, h, -y1), Vector3(x1, h, -y1), Vector3(x1, h, -y0)], [Vector2(x0, -y0), Vector2(x0, -y1), Vector2(x1, -y1), Vector2(x1, -y0)], col)
## Wheel tracks (kind 0) or gutter dirt (kind 1, from the kerb towards `side`) on a straight road along x.
func wear(x0: float, x1: float, y: float, kind: int, side := 1.0, strength := 1.0) -> void:
	var a := -1.5 if kind == 0 else 0.0; var b := 1.5 if kind == 0 else 0.6; var x := x0
	while x < x1 - 0.01:
		var e := minf(x + 20.0, x1)
		var q := [Vector3(x, 0.005, -(y + a * side)), Vector3(e, 0.005, -(y + a * side)), Vector3(e, 0.005, -(y + b * side)), Vector3(x, 0.005, -(y + b * side))]; var uv := [Vector2(a, x), Vector2(a, e), Vector2(b, e), Vector2(b, x)]
		if (q[2] - q[0]).cross(q[1] - q[0]).y < 0.0: q.reverse(); uv.reverse()
		_quad("wear", q, uv, Color(float(kind), 0, 0, strength)); x = e


## Corners clockwise as seen from the front.
func _quad(mat: String, q: Array, uv: Array, col := Color.WHITE) -> void:
	if not _tools.has(mat): _tools[mat] = SurfaceTool.new(); _tools[mat].begin(Mesh.PRIMITIVE_TRIANGLES)
	var st: SurfaceTool = _tools[mat]; var n: Vector3 = (q[2] - q[0]).cross(q[1] - q[0]).normalized()
	for i in [0, 1, 2, 0, 2, 3]: st.set_normal(n); st.set_color(col); st.set_uv(uv[i]); st.add_vertex(q[i])


## Houses side by side. The front wall runs along y from x0; front = 1 looks north, -1 south.
func houses(x0: float, y: float, front: float, units: int, wall := "wall_red", roof := "roof_grey", deep := 8.0) -> void:
	var L := UNIT * units; var e := 5.3; var ridge := 7.9; var y1 := y - front * deep; var n := Vector2(0, front)
	block(x0, minf(y, y1), x0 + L, maxf(y, y1), e, ridge, wall, roof); put("fascia", at(x0 + L * 0.5, y, n, e, Vector3(L + 0.5, 1, 1)))
	for k in units:
		var a := x0 + k * UNIT
		put("door1" if (k + units) % 3 else "door2", at(a + UNIT * 0.5, y, n, 0.02), DOORS[_rng.randi() % 5])       # between the two windows
		if k % 2 == 0: put("chimney", at(a + UNIT, y - front * deep * 0.5, n, ridge - 0.3), BRICK[wall])
		put("pipe", at(a + 0.12, y, n, 0.0, Vector3(1, e, 1)))
		for j in 1 + _rng.randi() % 2: put("bin%d" % (j + 1), at(a + 0.8 + j * 0.7, y + front * 0.5, n), BINS[_rng.randi() % 3])
## A plain building with a pitched roof, the ridge along x.
func block(x0: float, y0: float, x1: float, y1: float, eaves: float, ridge: float, wall: String, roof: String) -> void:
	var ring := [Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]; var f := func(p: Vector2, h: float) -> Vector3: return Vector3(p.x, h, -p.y)
	var st := maxf(1.0, roundf(eaves / 2.7))
	for i in 4:
		var p: Vector2 = ring[i]; var q: Vector2 = ring[(i + 1) % 4]; var n := maxf(1.0, roundf(p.distance_to(q) / 3.2))
		_quad(wall, [f.call(p, 0.0), f.call(p, eaves), f.call(q, eaves), f.call(q, 0.0)], [Vector2(0, st), Vector2(0, 0), Vector2(n, 0), Vector2(n, st)])
	var m := (y0 + y1) * 0.5; var o := 0.35; var s := Vector2((y1 - y0) * 0.5 + o, ridge - eaves).length(); var l := x1 - x0 + o * 2.0; var uv := [Vector2(0, s), Vector2(0, 0), Vector2(l, 0), Vector2(l, s)]
	_quad(roof, [f.call(Vector2(x0 - o, y0 - o), eaves - 0.05), f.call(Vector2(x0 - o, m), ridge), f.call(Vector2(x1 + o, m), ridge), f.call(Vector2(x1 + o, y0 - o), eaves - 0.05)], uv)
	_quad(roof, [f.call(Vector2(x1 + o, y1 + o), eaves - 0.05), f.call(Vector2(x1 + o, m), ridge), f.call(Vector2(x0 - o, m), ridge), f.call(Vector2(x0 - o, y1 + o), eaves - 0.05)], uv)
	for k in 2:
		var x := x0 if k == 0 else x1; var a := Vector2(x, y1 if k == 0 else y0); var b := Vector2(x, y0 if k == 0 else y1); var top: Vector3 = f.call(Vector2(x, m), ridge - 0.05); var z := Vector2(0.03, 0.03)
		_quad(wall, [f.call(a, eaves), top, top + Vector3(0, 0, 0.001 if k == 0 else -0.001), f.call(b, eaves)], [z, z, z, z])
## Parked cars, one batch for each kind. list: [kind, x, y, heading in radians anticlockwise from east, paint number]
func cars(list: Array, solid := true) -> void:
	for c in list:
		var i: Array = Art.size(c[0]); var t := Transform3D(Basis(Vector3.UP, c[3] - PI / 2), Vector3(c[1], 0, -c[2])); put("car_" + c[0], t, PAINTS[c[4] % PAINTS.size()])
		if not solid: continue
		var b := StaticBody3D.new(); b.collision_layer = 4; b.collision_mask = 0; var s := CollisionShape3D.new(); var x := BoxShape3D.new(); x.size = Vector3(i[1], i[2] - 0.25, i[0]); s.shape = x; s.position.y = i[2] * 0.5 + 0.12; b.add_child(s); b.transform = t; add_child(b)


func done() -> ArtYard:
	for what: String in _put:
		var l: Array = _put[what][0]; var c: Array = _put[what][1]
		if what.begins_with("car_"): _many(Art.parked_car(what.substr(4), 1), l, c, true, 0.0, 60.0); _many(Art.parked_car(what.substr(4), 2), l, c, false, 60.0, 260.0)
		else: _many(Art.lamp() if what == "lamp" else Art.street(what) if Art.street(what) else Art.prop(what), l, c, what in SHADOW, 0.0, 0.0)
	for m: String in _tools:
		_tools[m].generate_tangents(); var n := MeshInstance3D.new(); n.mesh = _tools[m].commit(); n.material_override = Art.special("wear") if m == "wear" else Art.material(m)
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if m.begins_with("wall") or m.begins_with("roof") else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(n)
	_put.clear(); _tools.clear(); return self
## In squares of 50 m, so that what is out of sight is not drawn.
func _many(mesh: Mesh, list: Array, tints: Array, shadow: bool, from: float, to: float) -> void:
	if mesh == null: return
	var cells := {}
	for i in list.size(): var k := Vector2i(floori(list[i].origin.x / 50.0), floori(list[i].origin.z / 50.0)); cells.get_or_add(k, []).append(i)
	for k in cells:
		var mid: Vector3 = list[cells[k][0]].origin; var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = mesh; mm.instance_count = cells[k].size()
		for j in cells[k].size(): var t: Transform3D = list[cells[k][j]]; t.origin -= mid; mm.set_instance_transform(j, t); mm.set_instance_custom_data(j, tints[cells[k][j]])
		var n := MultiMeshInstance3D.new(); n.multimesh = mm; n.position = mid; n.visibility_range_begin = from; n.visibility_range_end = to
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(n)


## Round the row of bays: hedge, trees and a hall behind, houses across the road, lamps, and cars in the bays well away from the lesson.
func car_park() -> ArtYard:
	row("garden_hedge", Vector2(-45, -6.9), Vector2(45, -6.9), 1.05); row("garden_hedge", Vector2(-45, 10.6), Vector2(45, 10.6), 1.05, Vector3(1, 0.8, 1))
	for x in [-45.9, 45.9]: row("garden_hedge", Vector2(x, -6.4), Vector2(x, 10.4), 1.05)
	block(-34, -31, 16, -17, 4.2, 6.6, "wall_red", "roof_grey"); patch("pavement", -36, -16.8, 18, -14.4, 0.02)
	for h in [[-46, "wall_brown", "roof_clay"], [-14, "wall_red", "roof_grey"], [18, "wall_render", "roof_grey"]]: houses(h[0], 27, -1, 4, h[1], h[2])
	patch("pavement", -90, 11.6, 90, 13.2, 0.03); patch("road", -90, 13.2, 90, 19.0, -0.03); patch("pavement", -90, 19.0, 90, 21.0, 0.03)
	row("wall_low", Vector2(-46, 21.3), Vector2(44, 21.3), 1.0, Vector3.ONE, BRICK.wall_red, [Vector2(-28, -25), Vector2(-12, -9), Vector2(4, 7), Vector2(24, 27)])
	for x in [-33.0, -11.0, 11.0, 33.0]: put("lamp", at(x, 9.75, Vector2(-1, 0)))
	for d in [["bareLarge", -24, -11], ["bareSmall", -9, -10.5], ["bareLarge", 7, -11.5], ["bareSmall", 22, -10], ["bareLarge", 34, -12], ["evergreen", 28, -15], ["evergreen", -38, -12], ["bareSmall", -16, 23.7], ["bareSmall", 14.5, 24], ["evergreen", 46, 24]]: tree(d[0], d[1], d[2])
	for y in [2.6, 6.6]: wear(-44, 44, y, 0, 1.0, 0.8)
	wear(-45, 45, 9.0, 1, -1.0); wear(-45, 45, -5.6, 1, 1.0, 0.8)
	var W := ParkingGeo.BAY_W; var up := PI / 2
	cars([["saloon", -4 * W, -2.5, up, 0], ["hatchback", -6 * W, -2.6, -up, 5], ["suv", -7 * W, -2.5, up, 2], ["hatchback", 5 * W, -2.5, up, 1], ["van", 7 * W, -2.45, up, 1]])
	far(); return done()
## Both sides of a street along x. The kerbs are at y = 0 and y = road.
func street(road: float) -> ArtYard:
	for s in [[-9.0, 1.0, -2.2], [road + 9.0, -1.0, road + 2.2]]:
		var y: float = s[0]; var f: float = s[1]; var edge: float = s[2]; var x := -96.0; var k := 0 if f > 0 else 2
		while x < 90.0:
			var n: int = [4, 2, 2, 4][k % 4]; houses(x, y, f, n, ["wall_red", "wall_brown", "wall_red", "wall_render"][k % 4], ["roof_grey", "roof_clay"][k % 2])
			for i in n:
				var a := x + i * UNIT; var gap := [Vector2(a + 2.6, a + 3.8)]; patch("drive", a + 2.7, minf(y, edge), a + 3.7, maxf(y, edge), 0.03, Color(0.52, 0.51, 0.48))
				if (k + i) % 3 == 0: row("garden_hedge", Vector2(a, edge - f * 0.45), Vector2(a + UNIT, edge - f * 0.45), 1.05, Vector3(1, 0.85, 1), Color.WHITE, gap)
				else: row("wall_low", Vector2(a, edge - f * 0.25), Vector2(a + UNIT, edge - f * 0.25), 1.0, Vector3.ONE, BRICK.wall_red, gap)
				if _rng.randf() < 0.45: put("shrub", at(a + 5.4, y + f * 1.2, Vector2(0, f), 0.0, Vector3.ONE * _rng.randf_range(0.6, 1.0)))
			x += n * UNIT; row("fence_high", Vector2(x, y - f), Vector2(x + 3.4, y - f), 1.7, Vector3(0.9, 1, 1), Color(0.42, 0.42, 0.42)); tree("bareSmall" if k % 2 else "evergreen", x + 1.7, y - f * 5.0, 0.9)
			x += 3.4; k += 1
	for i in 6: put("lamp", at(-75.0 + i * 30.0, -1.85 if i % 2 else road + 1.85, Vector2(1, 0) if i % 2 else Vector2(-1, 0), 0.1))
	wear(-90, 90, road * 0.25, 0); wear(-90, 90, road * 0.75, 0); wear(-90, 90, 0.0, 1); wear(-90, 90, road, 1, -1.0)
	far(); return done()
## Far trees all round, so that no place ends in an empty field.
func far(mid := Vector2.ZERO, rx := 150.0, ry := 150.0) -> void:
	var n := ceili((rx + ry) * PI / 68.0)
	for i in n: var a := TAU * i / n; put("treeline", at(mid.x + cos(a) * rx, mid.y + sin(a) * ry, Vector2(-cos(a), -sin(a)), -0.3, Vector3(1.15, 0.8, 1)))
