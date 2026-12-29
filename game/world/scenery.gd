class_name DriveScenery
extends Node3D
## Dresses the exported map: house fronts, gardens, drives, wires, verges, fields. Looks only: nothing here has
## collision, nothing stands on tarmac, and nothing taller than a garden wall is put near a junction.
## Real, from the map: every road, building outline, tree, sign and bridge. Made up: doors, gardens, fences,
## parked cars, poles and field shapes. The same map always gives the same scenery.

const LAND := 0.1
const FOOTWAY := 1.9            ## metres of pavement beside the tarmac, as in tools/build.mjs
const BRICK := {"wall_red": Color(0.40, 0.155, 0.095), "wall_brown": Color(0.235, 0.135, 0.095), "wall_render": Color(0.36, 0.18, 0.12)}
const DOORS := [Color(0.05, 0.09, 0.16), Color(0.22, 0.03, 0.03), Color(0.03, 0.10, 0.07), Color(0.70, 0.70, 0.68), Color(0.035, 0.037, 0.04), Color(0.10, 0.13, 0.17), Color(0.26, 0.13, 0.05)]
const PAINTS := [Color(0.42, 0.43, 0.44), Color(0.62, 0.62, 0.61), Color(0.015, 0.016, 0.018), Color(0.10, 0.11, 0.12), Color(0.02, 0.06, 0.16), Color(0.22, 0.02, 0.025), Color(0.05, 0.12, 0.24), Color(0.20, 0.20, 0.19)]
const BINS := [Color(0.02, 0.10, 0.045), Color(0.02, 0.08, 0.22), Color(0.10, 0.10, 0.11), Color(0.17, 0.07, 0.03)]
const LAND_SIZE := 4200.0

var _w: DriveWorld
var log_put := {}               ## name -> transforms, kept only for art/test/place.gd
var _put := {}                  ## name -> cell -> [transforms, tints]
var _flat := {}                 ## material -> cell -> [vertices, uvs, colours]
var _segs: Array = []           ## [a, b, half, road index]
var _seg_at := {}
var _b_at := {}
var _polys: Array = []
var _nodes: Array = []          ## junction points
var _node_at := {}
var _sign_at := {}
var _views := []                ## [eye, far point] left and right at each give-way line on the route
var _eaves := {}
var _open: Image
var _cm := PackedInt32Array()   ## ground grid, as in DriveWorld.ground_at
var _gn := 0
var _g0 := 0.0
var _gs := 25.0
var _rows := {}                 ## tarmac outline crossings on every half-metre line, sorted
var _near := {}                 ## 80 m squares close to a road the learner can reach


func build(world: DriveWorld) -> void:
	name = "Scenery"
	_w = world
	if Art.street("door1") == null: return
	var t := [Time.get_ticks_msec()]
	var clock := func(what: String) -> void:
		if OS.get_cmdline_user_args().has("times"): print("  scenery ", what, " ", Time.get_ticks_msec() - t[0])
		t[0] = Time.get_ticks_msec()
	_index(); clock.call("index")
	_read_walls(); clock.call("walls")
	_land(); clock.call("land")
	_wear(); clock.call("wear")
	for i in _polys.size(): _house(i)
	clock.call("houses")
	_hedges(); clock.call("hedges")
	_street(); clock.call("street")
	_fields(); clock.call("fields")
	DriveStreets.build(self); clock.call("streets")
	_bridges()
	for e in (_w.get_node("TestCentre").extras if _w.has_node("TestCentre") else []): _place(e[0], e[1], e[2])
	DrivePlaces.dress(self); clock.call("places")
	_flush(); clock.call("flush")


# --- Looking things up ------------------------------------------------------

static func _r(a: float, b: float, c := 0.0) -> float: return fposmod(sin(a * 12.9898 + b * 78.233 + c * 37.719) * 43758.5453, 1.0)
static func _cell(p: Vector2, s: float) -> Vector2i: return Vector2i(floori(p.x / s), floori(p.y / s))


func _index() -> void:
	if _w.data.has("ground"):
		var gr: Dictionary = _w.data.ground
		_cm = PackedInt32Array(gr.cm); _gn = int(gr.n); _g0 = float(gr.min); _gs = float(gr.step)
	for ring in _w.data.tarmac:
		var a := Vector2(ring[-1][0], ring[-1][1])
		for q in ring:
			var b := Vector2(q[0], q[1])
			var lo := ceili(minf(a.y, b.y) * 2.0)
			var hi := ceili(maxf(a.y, b.y) * 2.0)
			for y in range(lo, hi):
				var row: Variant = _rows.get(y)
				if row == null: row = PackedFloat32Array(); _rows[y] = row
				row.append(a.x + (b.x - a.x) * (y * 0.5 - a.y) / (b.y - a.y))
				_rows[y] = row
			a = b
	for y in _rows: _rows[y].sort()
	# With a route to follow, only streets within about 300 m of it get the small things.
	var lines: Array = [_w.data.paths[0].P] if _w.data.has("route") else _w.data.graph.edges.map(func(e: Dictionary) -> Array: return e.pts) if _w.data.has("graph") else []
	for l: Array in lines:
		for i in range(0, l.size(), 20):
			var c := _cell(Vector2(l[i][0], l[i][1]), 80.0)
			for x in range(-4, 5):
				for y in range(-4, 5): _near[c + Vector2i(x, y)] = true
	var ends := {}
	var roads: Array = _w.data.roads
	for i in roads.size():
		var r: Dictionary = roads[i]
		if r.service or str(r.cls).begins_with("motorway"): continue
		var P: Array = r.pts
		for k in P.size():
			var p := Vector2(P[k][0], P[k][1])
			var key := Vector2i(roundi(p.x * 2), roundi(p.y * 2))
			ends[key] = ends.get(key, 0) + (1 if k == 0 or k == P.size() - 1 else 2)
			if k == 0 or float(P[k][2]) - _g(p) > 0.4: continue
			var a := Vector2(P[k - 1][0], P[k - 1][1])
			_add(_seg_at, a, p, 40.0, _segs.size())
			_segs.append([a, p, float(r.half), i])
	for k in ends:
		if ends[k] < 3: continue
		var p := Vector2(k) * 0.5
		_add(_node_at, p, p, 40.0, _nodes.size())
		_nodes.append(p)
	for b in _w.data.buildings:
		var poly := PackedVector2Array()
		for q in b.pts: poly.append(Vector2(q[0], q[1]))
		if Geometry2D.is_polygon_clockwise(poly): poly.reverse()
		var lo := poly[0]
		var hi := poly[0]
		for q in poly: lo = lo.min(q); hi = hi.max(q)
		_add(_b_at, lo, hi, 25.0, _polys.size())
		_polys.append(poly)
	if _w.route_line:
		for g in _w.route_line.gives:
			var at := float(g.s) - 1.5
			var eye := Vector2(_w.route_line.at(at).x, _w.route_line.at(at).y)
			var on := Vector2(sin(_w.route_line.dir(at)), cos(_w.route_line.dir(at)))
			for side: float in [-1.0, 1.0]: _views.append([eye, eye + on * 4.0 + on.orthogonal() * side * 43.0])
	for s in _w.data.signs:
		var p := Vector2(s.x, s.y)
		_add(_sign_at, p, p, 40.0, s)


## The same answer as DriveWorld.on_tarmac to within half a metre, but quick enough to ask 100,000 times.
func _tarmac(x: float, y: float) -> bool:
	var row: Variant = _rows.get(roundi(y * 2.0))
	return row != null and (row as PackedFloat32Array).bsearch(x) % 2 == 1


func _add(grid: Dictionary, a: Vector2, b: Vector2, size: float, v: Variant) -> void:
	var lo := _cell(a.min(b), size)
	var hi := _cell(a.max(b), size)
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			var k := Vector2i(x, y)
			if not grid.has(k): grid[k] = []
			grid[k].append(v)


## Nearest proper road within about 40 m: [distance to its edge, point on its centre line, half, road index], or [].
func _road(p: Vector2) -> Array:
	var best := []
	var bd := 1e9
	var c := _cell(p, 40.0)
	for x in range(-1, 2):
		for y in range(-1, 2):
			for i in _seg_at.get(c + Vector2i(x, y), []):
				var s: Array = _segs[i]
				var q := Geometry2D.get_closest_point_to_segment(p, s[0], s[1])
				var d := q.distance_to(p) - float(s[2])
				if d < bd: bd = d; best = [d, q, s[2], s[3]]
	return best


func _built(p: Vector2, but := -1) -> bool:
	for i in _b_at.get(_cell(p, 25.0), []):
		if i != but and Geometry2D.is_point_in_polygon(p, _polys[i]): return true
	return false


## Is a junction within d (40 m at most)?
func _node_near(p: Vector2, d: float) -> bool:
	var c := _cell(p, 40.0)
	for x in range(-1, 2):
		for y in range(-1, 2):
			for i in _node_at.get(c + Vector2i(x, y), []):
				if _nodes[i].distance_squared_to(p) < d * d: return true
	return false


## Would something here stand between a driver and a sign (they read it from up to 45 m) or crowd its post?
func _hides_sign(p: Vector2) -> bool:
	var c := _cell(p, 40.0)
	for x in range(-1, 2):
		for y in range(-1, 2):
			for s in _sign_at.get(c + Vector2i(x, y), []):
				var d := p - Vector2(s.x, s.y)
				if d.length() < 1.5: return true
				var f := -(d.x * sin(s.dir) + d.y * cos(s.dir))
				if f > 0.0 and f < 45.0 and absf(d.x * cos(s.dir) - d.y * sin(s.dir)) < 1.3 + f * 0.04 and s.type != "street": return true
	return false


## Clear of tarmac by r, sampled round a circle. Yards and drives count as tarmac too.
func _clear(p: Vector2, r: float) -> bool:
	if _tarmac(p.x, p.y): return false
	for i in 6:
		var q := p + Vector2.from_angle(i * TAU / 6.0) * r
		if _tarmac(q.x, q.y): return false
	return true


# --- Putting things down ------------------------------------------------------

## A thing at map point p whose front looks along n (map directions).
func _at(p: Vector2, n: Vector2, h := LAND, scale := Vector3.ONE) -> Transform3D: return _up(p, n, h + _g(p), scale)


## The same, but tipped to lie flat on sloping ground.
func _lie(p: Vector2, n: Vector2, h: float) -> Transform3D:
	var s := n.orthogonal()
	var z := Vector3(n.x * 2.0, _g(p + n) - _g(p - n), -n.y * 2.0).normalized()
	var x := Vector3(s.x * 2.0, _g(p + s) - _g(p - s), -s.y * 2.0).normalized()
	if x.dot(Vector3.UP.cross(z)) < 0.0: x = -x
	var y := z.cross(x).normalized()
	return Transform3D(Basis(y.cross(z), y, z), Vector3(p.x, h + _g(p), -p.y))


## h is a true height here, not metres above the ground.
static func _up(p: Vector2, n: Vector2, h: float, scale := Vector3.ONE) -> Transform3D:
	var z := Vector3(n.x, 0, -n.y)
	var x := Vector3.UP.cross(z)
	return Transform3D(Basis(x * scale.x, Vector3.UP * scale.y, z * scale.z), Vector3(p.x, h, -p.y))


func _place(what: String, t: Transform3D, tint := Color.WHITE) -> void:
	if what in ["garden_hedge", "hedge_clump", "shrub", "fence_low", "fence_high", "pier", "field_hedge_body", "field_hedge_top", "bareLarge", "bareSmall"] and _in_view(Vector2(t.origin.x, -t.origin.z)): return
	var half: float = LONG.get(what, 0.0)
	if half > 0.0:                                             # both ends off the tarmac, or it is left out
		for k: float in [-1.0, -0.5, 0.5, 1.0]:
			var e := t.origin + t.basis.x * half * k
			for z: float in ([-0.3, 0.3] if half < 3.0 else [-2.0, 2.0]):
				var q := e + t.basis.z * z
				if _tarmac(q.x, -q.z): return
	if not _put.has(what): _put[what] = {}
	var size: float = REACH[what][1]
	var k := Vector2i(floori(t.origin.x / size), floori(t.origin.z / size))
	if not _put[what].has(k): _put[what][k] = [[], []]
	_put[what][k][0].append(t)
	_put[what][k][1].append(tint)


## Would it stand in the learner's view along the main road from a give-way line?
func _in_view(p: Vector2) -> bool:
	for v: Array in _views:
		if v[0].distance_squared_to(p) < 2500.0 and Geometry2D.get_closest_point_to_segment(p, v[0], v[1]).distance_squared_to(p) < 6.0: return true
	return false


## Flat quad on the ground, corners in order round it. h is metres above the ground.
func _patch(mat: String, q: Array, h: float, col := Color.WHITE) -> void:
	var o := _bucket(mat, q[0])
	var v := q.map(func(p: Vector2) -> Array: return [p, Vector2(p.x, -p.y), col])
	_lay(o, [v[0], v[1], v[2]], h)
	_lay(o, [v[0], v[2], v[3]], h)


func _bucket(mat: String, p: Vector2) -> Array:
	if not _flat.has(mat): _flat[mat] = {}
	var k := _cell(p, 120.0)
	if not _flat[mat].has(k): _flat[mat][k] = [PackedVector3Array(), PackedVector2Array(), PackedColorArray(), PackedVector3Array()]
	return _flat[mat][k]


## Lay a triangle of [point, uv, colour] on the ground, cut where the ground bends so it never sinks in or floats.
func _lay(o: Array, t: Array, h: float) -> void:
	var a: Vector2 = t[0][0]
	var b: Vector2 = t[1][0]
	var c: Vector2 = t[2][0]
	if (b - a).cross(c - a) > 0.0: t = [t[0], t[2], t[1]]
	if floorf(a.x / _gs) == floorf(b.x / _gs) and floorf(a.x / _gs) == floorf(c.x / _gs) and floorf(a.y / _gs) == floorf(b.y / _gs) and floorf(a.y / _gs) == floorf(c.y / _gs) \
			and floorf((a.x + a.y) / _gs) == floorf((b.x + b.y) / _gs) and floorf((a.x + a.y) / _gs) == floorf((c.x + c.y) / _gs):
		for v: Array in t: o[0].append(Vector3(v[0].x, h + _g(v[0]), -v[0].y)); o[1].append(v[1]); o[2].append(v[2])
		return
	var parts := [t]
	for ax in 3:
		var u := Vector3(a.x, b.x, c.x) if ax == 0 else Vector3(a.y, b.y, c.y) if ax == 1 else Vector3(a.x + a.y, b.x + b.y, c.x + c.y)
		var lo := minf(u.x, minf(u.y, u.z))
		var hi := maxf(u.x, maxf(u.y, u.z))
		for k in range(ceili((lo + 0.002) / _gs), ceili((hi - 0.002) / _gs)):
			var next := []
			for p: Array in parts:
				var A := []
				var B := []
				for i in p.size():
					var m: Array = p[i]
					var n: Array = p[(i + 1) % p.size()]
					var x: float = (m[0].x if ax == 0 else m[0].y if ax == 1 else m[0].x + m[0].y) - k * _gs
					var y: float = (n[0].x if ax == 0 else n[0].y if ax == 1 else n[0].x + n[0].y) - k * _gs
					if x >= 0.0: A.append(m)
					if x <= 0.0: B.append(m)
					if x * y < 0.0:
						var w := x / (x - y)
						var cut := [m[0].lerp(n[0], w), m[1].lerp(n[1], w), m[2].lerp(n[2], w)]
						A.append(cut); B.append(cut)
				if A.size() > 2: next.append(A)
				if B.size() > 2: next.append(B)
			parts = next
	for p: Array in parts:
		for i in range(2, p.size()):
			for v: Array in [p[0], p[i - 1], p[i]]:
				o[0].append(Vector3(v[0].x, h + _g(v[0]), -v[0].y)); o[1].append(v[1]); o[2].append(v[2])


## Ground height, the same sums as DriveWorld.ground_at.
func _g(p: Vector2) -> float:
	if _gn == 0: return 0.0
	var u := clampf((p.x - _g0) / _gs, 0.0, _gn - 1.001)
	var v := clampf((p.y - _g0) / _gs, 0.0, _gn - 1.001)
	var a := int(v) * _gn + int(u)
	u -= floorf(u); v -= floorf(v)
	if u + v <= 1.0: return (_cm[a] * (1.0 - u - v) + _cm[a + 1] * u + _cm[a + _gn] * v) * 0.01
	return (_cm[a + _gn + 1] * (u + v - 1.0) + _cm[a + _gn] * (1.0 - u) + _cm[a + 1] * (1.0 - v)) * 0.01


## Name -> how far it is drawn, cell size, casts a shadow.
const REACH := {
	"door1": [170.0, 90.0, false], "door2": [170.0, 90.0, false], "bay": [220.0, 90.0, false], "chimney": [420.0, 180.0, false], "garage_door": [170.0, 90.0, false],
	"fascia": [200.0, 90.0, false], "pipe": [110.0, 90.0, false], "wall_low": [190.0, 90.0, false], "pier": [130.0, 90.0, false], "fence_high": [230.0, 90.0, true],
	"fence_low": [110.0, 90.0, false], "bin1": [110.0, 90.0, false], "bin2": [110.0, 90.0, false], "pole": [330.0, 180.0, true], "bus_stop": [220.0, 180.0, true],
	"shelter": [260.0, 180.0, true], "litter_bin": [110.0, 180.0, false], "grit_bin": [130.0, 180.0, false], "cabinet": [130.0, 180.0, false], "railing": [130.0, 90.0, false],
	"keepleft": [240.0, 180.0, true], "gully": [55.0, 60.0, false], "manhole": [70.0, 60.0, false],
	"hedge_clump": [110.0, 60.0, false], "garden_hedge": [130.0, 90.0, false], "shrub": [120.0, 90.0, false], "field_hedge_body": [750.0, 250.0, false], "field_hedge_top": [330.0, 160.0, false],
	"treeline": [1100.0, 500.0, false], "bareLarge": [600.0, 250.0, false], "bareSmall": [450.0, 250.0, false]}
## Half length of the things that stand on the ground and must stay clear of tarmac.
const LONG := {"wall_low": 0.55, "fence_low": 1.05, "fence_high": 0.95, "garden_hedge": 1.0, "hedge_clump": 0.8, "pier": 0.3, "bin1": 0.35, "bin2": 0.35, "field_hedge_body": 4.3, "field_hedge_top": 4.3, "bareLarge": 3.2, "bareSmall": 3.0, "treeline": 31.0}
const CAR_NEAR := 70.0
const CAR_FAR := 240.0


func _mesh(n: String) -> Mesh:
	var m := Art.street(n)
	return m if m else Art.prop(n)


func _many(mesh: Mesh, list: Array, tints: Array, from: float, reach: float, shadow: bool) -> void:
	if mesh == null: return
	var mid := Vector3.ZERO
	for t: Transform3D in list: mid += t.origin
	mid /= list.size()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = list.size()
	var b := PackedFloat32Array()
	b.resize(list.size() * 16)
	var i := 0
	for n in list.size():
		var t: Transform3D = list[n]
		var c: Color = tints[n]
		b[i] = t.basis.x.x; b[i + 1] = t.basis.y.x; b[i + 2] = t.basis.z.x; b[i + 3] = t.origin.x - mid.x
		b[i + 4] = t.basis.x.y; b[i + 5] = t.basis.y.y; b[i + 6] = t.basis.z.y; b[i + 7] = t.origin.y - mid.y
		b[i + 8] = t.basis.x.z; b[i + 9] = t.basis.y.z; b[i + 10] = t.basis.z.z; b[i + 11] = t.origin.z - mid.z
		b[i + 12] = c.r; b[i + 13] = c.g; b[i + 14] = c.b; b[i + 15] = 1.0
		i += 16
	mm.buffer = b
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.position = mid
	mi.visibility_range_begin = from
	mi.visibility_range_end = reach
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _flush() -> void:
	if OS.has_feature("editor") and DisplayServer.get_name() == "headless":
		for what in _put:
			log_put[what] = []
			for k in _put[what]: log_put[what].append_array(_put[what][k][0])
	for what in _put:
		for k in _put[what]:
			var e: Array = _put[what][k]
			if str(what).begins_with("car_"):
				_many(Art.parked_car(str(what).substr(4), 1), e[0], e[1], 0.0, CAR_NEAR, true)
				_many(Art.parked_car(str(what).substr(4), 2), e[0], e[1], CAR_NEAR, CAR_FAR, false)
			else: _many(_mesh(what), e[0], e[1], 0.0, REACH[what][0], REACH[what][2])
	for mat in _flat:
		for k in _flat[mat]:
			var e: Array = _flat[mat][k]
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			var n := PackedVector3Array()
			if mat in ["wire", "hazard"]: n = e[3]   # the wire shader wants its direction
			else: n.resize(e[0].size()); n.fill(Vector3.UP)
			var tan := PackedFloat32Array()
			tan.resize(e[0].size() * 4)
			for i in e[0].size(): tan[i * 4] = 1.0; tan[i * 4 + 3] = 1.0
			a[Mesh.ARRAY_VERTEX] = e[0]; a[Mesh.ARRAY_NORMAL] = n; a[Mesh.ARRAY_TANGENT] = tan; a[Mesh.ARRAY_TEX_UV] = e[1]; a[Mesh.ARRAY_COLOR] = e[2]
			_surface(a, Art.special("wear") if mat == "wear" else Art.special("wire") if mat == "wire" else Art.special("hazard") if mat == "hazard" else _w.material(mat), 170.0 if mat in ["wear", "wire"] else 330.0)
	_put.clear(); _flat.clear()


func _surface(arrays: Array, m: Material, reach: float) -> void:
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	am.surface_set_material(0, m)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.visibility_range_end = reach
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# --- Road surface ---------------------------------------------------------------

## A dark ribbon that follows a line, from a to b metres to its right. With a total length it fades out at both ends;
## done is how much of that length came before this piece.
func _ribbon(P: PackedVector2Array, a: float, b: float, u0: float, u1: float, kind: float, h: float, start: float, done := 0.0, total := 0.0) -> void:
	var n := P.size()
	if n < 2: return
	var o := _bucket("wear", P[n / 2])
	var L := PackedFloat32Array([0.0])
	for i in range(1, n): L.append(L[i - 1] + P[i].distance_to(P[i - 1]))
	var row := []
	for i in n:
		var d := (P[mini(i + 1, n - 1)] - P[maxi(i - 1, 0)]).normalized()
		var s := Vector2(d.y, -d.x)
		var c := Color(kind, 0, 0, clampf(minf(L[i] + done, total - done - L[i]) / 6.0, 0.0, 1.0) if total > 0.0 else 1.0)
		row.append([P[i] + s * a, P[i] + s * b, start + L[i], c])
	for i in n - 1:
		var p: Array = row[i]
		var q: Array = row[i + 1]
		var v := [[p[0], Vector2(u0, p[2]), p[3]], [q[0], Vector2(u0, q[2]), q[3]], [q[1], Vector2(u1, q[2]), q[3]], [p[1], Vector2(u1, p[2]), p[3]]]
		_lay(o, [v[0], v[1], v[2]], h)
		_lay(o, [v[0], v[2], v[3]], h)


func _wear() -> void:
	var done := {}
	var ways := {}
	for way in _w.data.roads: ways[int(way.id)] = way
	if _w.data.has("graph"):
		for e in _w.data.graph.edges:
			var P := PackedVector2Array()
			for i in e.pts.size():
				var p: Array = e.pts[i]
				var v := Vector2(p[0], p[1])
				if float(p[2]) - _g(v) > 0.3: P.clear(); break
				if P.is_empty() or i == e.pts.size() - 1 or P[P.size() - 1].distance_to(v) > 2.4: P.append(v)
			if P.size() < 2 or not _near.has(_cell(P[0], 80.0)) and not _near.has(_cell(P[P.size() - 1], 80.0)): continue
			# One set of tracks for each strip of road, even where lanes share it.
			var key := Vector3i((P[0] / 1.5).round().x, (P[0] / 1.5).round().y, roundi((P[1] - P[0]).angle() * 2.0))
			if done.has(key): continue
			done[key] = true
			var start := _r(P[0].x, P[0].y) * 500.0
			var total := 0.0
			for i in range(1, P.size()): total += P[i].distance_to(P[i - 1])
			# The line is the middle of the road (off = how far left of it cars keep), so find the middle of each lane.
			var mids := [-float(e.off)]
			var way: Variant = ways.get(int(e.w))
			if way != null and int(way.lanes) >= (2 if way.oneway else 4) and not way.ring:
				var n := int(way.lanes) if way.oneway else int(way.lanes / 2)
				var wide: float = way.half * (2.0 if way.oneway else 1.0) / n
				mids = range(n).map(func(i: int) -> float: return -float(way.half) + (i + 0.5) * wide)
			var came := 0.0
			for from in range(0, P.size() - 1, 40):
				var part := P.slice(from, mini(from + 41, P.size()))
				for m: float in mids: _ribbon(part, m - 1.45, m + 1.45, -1.45, 1.45, 0.0, 0.002, start + came + m * 31.0, came, total)
				for i in range(1, part.size()): came += part[i].distance_to(part[i - 1])
			var run := 0.0
			for i in range(1, P.size()):
				run += P[i].distance_to(P[i - 1])
				if run > 55.0 + 60.0 * _r(P[i].x, P[i].y):
					run = 0.0
					var d := (P[i] - P[i - 1]).normalized()
					_place("manhole", _lie(P[i] + Vector2(d.y, -d.x) * (mids[0] + (_r(P[i].y, 3.0) - 0.5) * 1.1), d, 0.0015))
	# Dirt and leaves against the kerb, and a gully every 30 m or so.
	for k in _w.data.kerbs:
		var run := 0.0
		var part := PackedVector2Array()
		var side := 0.0
		var prev := Vector2(k.pts[0][0], k.pts[0][1])
		for i in range(1, k.pts.size()):
			var p := Vector2(k.pts[i][0], k.pts[i][1])
			var d := (p - prev)
			if d.length() < 0.05: continue
			if not _near.is_empty() and not _near.has(_cell(p, 80.0)): part = PackedVector2Array(); prev = p; continue
			var s := Vector2(d.y, -d.x).normalized()
			if side == 0.0:
				var m := (p + prev) * 0.5 + s * 0.3
				side = 1.0 if _tarmac(m.x, m.y) else -1.0
			if part.is_empty(): part.append(prev)
			part.append(p)
			run += d.length()
			if run > 24.0 + 14.0 * _r(p.x, p.y) and k.type == "kerb":
				run = 0.0
				_place("gully", _lie(p + s * side * 0.24, s * -side, 0.0015))
			if part.size() > 30:
				_ribbon(part, 0.0, 0.55 * side, 0.0, 0.55, 1.0, 0.003, i)
				part = PackedVector2Array([p])
			prev = p
		_ribbon(part, 0.0, 0.55 * side, 0.0, 0.55, 1.0, 0.003, 0.0)


# --- Houses -----------------------------------------------------------------------

## Brick colours, read back from the finished mesh (the exporter picks them).
func _read_walls() -> void:
	for c in _w.get_children():
		if not (c is MeshInstance3D) or not str(c.name).begins_with("wall_"): continue
		var mat := str(c.name).substr(0, str(c.name).find("_", 5))
		var v: PackedVector3Array = (_w.kept[str(c.name)] if _w.kept.has(str(c.name)) else c.mesh.surface_get_arrays(0))[Mesh.ARRAY_VERTEX]
		for i in range(0, v.size(), 4): _eaves[Vector2i(roundi(v[i].x), roundi(v[i].z))] = mat


func _brick(p: Vector2) -> Color:
	for x in [0, -1, 1]:
		for y in [0, -1, 1]:
			var e: Variant = _eaves.get(Vector2i(roundi(p.x) + x, roundi(-p.y) + y))
			if e != null: return BRICK.get(e, BRICK.wall_red)
	return BRICK.wall_red


func _house(i: int) -> void:
	var P: PackedVector2Array = _polys[i]
	var mid := Vector2.ZERO
	for p in P: mid += p
	mid /= P.size()
	if not _near.is_empty() and not _near.has(_cell(mid, 80.0)): return
	var rd := _road(mid)
	if rd.is_empty() or rd[0] > 42.0: return
	var area := 0.0
	for k in P.size(): area += P[k].cross(P[(k + 1) % P.size()])
	area *= 0.5
	if area > 420.0 or area < 9.0: return
	# The front is the wall that looks most squarely at the road.
	var best := -1
	var score := 0.55
	for k in P.size():
		var a := P[k]
		var b := P[(k + 1) % P.size()]
		if a.distance_to(b) < 2.4: continue
		var nn := Vector2(b.y - a.y, a.x - b.x).normalized()
		var m := (a + b) * 0.5
		var r := _road(m)
		if r.is_empty(): continue
		var s: float = nn.dot((r[1] - m).normalized()) - r[0] * 0.01
		if s > score: score = s; best = k; rd = r
	if best < 0: return
	var A := P[best]
	var B := P[(best + 1) % P.size()]
	var u := (B - A).normalized()                      # to the right, seen from inside; left as seen from the road
	var n := Vector2(u.y, -u.x)
	var l := A.distance_to(B)
	var info: Dictionary = _w.data.buildings[i]
	if not info.has("h") or info.k == "big": return
	var H := float(info.h)
	var Z := float(info.z)                                     # the floor; the wall mesh starts here
	var brick := _brick(A)
	var seed := mid.x * 0.37 + mid.y * 0.11
	var road: int = rd[3]
	var mm := (A + B) * 0.5
	# How far the garden runs before the pavement.
	var g := 0.0
	var foot: float = FOOTWAY + float(DriveStreets.front(_w.data.roads[road].name).get("verge", 0.0))
	var spare: float = rd[0] - foot - 0.25                   # no nearer to a road than this for now
	while g < 26.0:
		var q := mm + n * (g + 0.5)
		if spare < 0.5:
			var r := _road(q)
			if r.is_empty() or r[0] < foot + 0.25: break
			spare = r[0] - foot - 0.25
		if _tarmac(q.x, q.y) or _built(q, i): break
		g += 0.5
		spare -= 0.5
	if H < 2.9:
		if area < 45.0 and l < 7.0 and g > 1.0: _place("garage_door", _up(mm, n, maxf(Z, _g(mm)), Vector3(minf(1.0, (l - 0.3) / 2.35), 1, 1)), DOORS[int(_r(seed, 2) * 7)])
		return
	if area < 28.0 or H > 7.5: return
	var units := maxi(1, roundi(l / 7.2))
	var bays := maxi(1, roundi(l / 3.2))
	_place("fascia", _up(mm, n, Z + H, Vector3(l + 0.5, 1, 1)))
	var ridge := float(info.rh) - 0.35 if info.rh > H + 0.5 else 0.0
	if area / l > l * 1.02: ridge = 0.0                       # gable end to the road: the ridge runs away from us
	var busy := _node_near(mm + n * g, 30.0)
	for k in units:
		var a := A + u * l * k / units
		var w := l / units
		var s := seed + k * 3.1
		var bb := maxi(1, roundi(float(bays) / units))         # windows across this house
		var bw := w / bb
		var first := a + u * bw * 0.5
		# Doors go between windows, so nothing sits on top of anything.
		var dx := bw * (1 if bb > 1 else 0) if _r(s, 1) < 0.5 or bb < 3 else bw * (bb - 1)
		if bb == 1: dx = 0.75 if bw < 2.6 else bw * 0.12 + 0.2
		var dp := a + u * dx
		var fancy := _r(s, 4) < 0.4 and bw > 3.0
		_place("door2" if fancy else "door1", _up(dp, n, maxf(Z, _g(dp) + 0.02)), DOORS[int(_r(s, 5) * 7)])
		if bb > 1 and _r(road, 6) < 0.45 and g > 2.0 and not fancy: _place("bay", _up(first if dx > bw * 0.9 else a + u * bw * 1.5, n, maxf(Z, _g(dp)), Vector3(minf(1.0, bw / 2.6), 1, 1)), brick)
		if ridge > 0.0 and _r(s, 7) < 0.8: _place("chimney", _up(a + u * 0.6 - n * area / l * 0.5, n, Z + ridge), brick)
		if k == 0: _place("pipe", _up(a + u * 0.12, n, Z, Vector3(1, H, 1)))
		if g < 2.4: continue
		_plot(a, u, n, w, g, dx, s, road, brick, busy, i, k == 0, k == units - 1)


## Front garden of one house. a: left end of its front wall, u along it, n towards the road.
func _plot(a: Vector2, u: Vector2, n: Vector2, w: float, g: float, door: float, s: float, road: int, brick: Color, busy: bool, me: int, left_end: bool, right_end: bool) -> void:
	# Spare ground at each side, shared with next door.
	var gap := [0.0, 0.0]
	for q in 2:
		if not (left_end if q == 0 else right_end): continue
		var x := 0.6
		while x < 6.4:
			if _built((a if q == 0 else a + u * w) + u * (x if q else -x) - n * 1.5, me) or not _clear((a if q == 0 else a + u * w) + u * (x if q else -x) + n * minf(g * 0.5, 2.0), 0.2): break
			x += 0.4
		gap[q] = 3.0 if x >= 6.4 else x * 0.5
	var x0: float = -gap[0]
	var x1: float = w + gap[1]
	var at := func(x: float, z: float) -> Vector2: return a + u * x + n * z
	var end := g - 0.05
	var big := 1 if gap[1] > gap[0] else 0
	var drive := Vector2.ZERO                                  # from and to, along the wall
	var deep := -4.0
	if gap[big] >= 2.5: drive = Vector2(x0, x0 + 2.7) if big == 0 else Vector2(x1 - 2.7, x1)
	elif g >= 5.4 and _r(s, 11) < 0.8:
		drive = Vector2(x0, x0 + 2.7) if door > w * 0.5 else Vector2(x1 - 2.7, x1)
		deep = 0.25
	if drive != Vector2.ZERO:
		for z in [end - 0.4, end * 0.5]:                       # never pave over a yard, a side road or next door
			for x in [drive.x + 0.2, drive.y - 0.2]:
				if not _clear(at.call(x, z), 0.15) or _built(at.call(x, z), me): drive = Vector2.ZERO; break
	var stone: Color = [Color(0.46, 0.33, 0.27), Color(0.40, 0.40, 0.40), Color(0.27, 0.27, 0.28), Color(0.62, 0.55, 0.44)][int(_r(s, 12) * 4)]
	var front := DriveStreets.front(_w.data.roads[road].name)
	var all := drive != Vector2.ZERO and _r(s, 13) < float(front.get("paved", 0.38)) and g < (15.0 if front.has("paved") else 9.0)
	if drive != Vector2.ZERO and front.has("verge"):           # the drive carries on over the footway and the verge to the kerb
		var most := FOOTWAY + float(front.verge) + 1.5
		var d0 := DriveStreets.to_tarmac(self, at.call(drive.x, end), n, most)
		var d1 := DriveStreets.to_tarmac(self, at.call(drive.y, end), n, most)
		if maxf(d0, d1) < most: _patch("drive", [at.call(drive.x, end), at.call(drive.y, end), at.call(drive.y, end + d1 - 0.13), at.call(drive.x, end + d0 - 0.13)], LAND + 0.016, stone)
	if all: _patch("drive", [at.call(x0 + 0.1, 0.0), at.call(x1 - 0.1, 0.0), at.call(x1 - 0.1, end), at.call(x0 + 0.1, end)], LAND + 0.016, stone)
	elif drive != Vector2.ZERO:
		_patch("drive", [at.call(drive.x, deep), at.call(drive.y, deep), at.call(drive.y, end), at.call(drive.x, end)], LAND + 0.016, stone)
	var path := door > drive.y + 0.6 or door < drive.x - 0.6
	if path and not all: _patch("drive", [at.call(door - 0.5, 0.3), at.call(door + 0.5, 0.3), at.call(door + 0.5, end), at.call(door - 0.5, end)], LAND + 0.018, Color(0.52, 0.51, 0.48))
	if drive != Vector2.ZERO and not busy and _r(s, 14) < 0.62 and g > 4.9:
		var kind: String = ["hatchback", "hatchback", "suv", "saloon", "hatchback", "suv", "van"][int(_r(s, 15) * 7)]
		var len: float = ArtVehicle.INFO[kind][0]
		var z := minf(end - len * 0.5 - 0.35, len * 0.5 + 0.5 + 2.0 * _r(s, 16))
		if deep < 0.0 and end < len + 0.6: z = end - len * 0.5 - 0.35
		var c: Vector2 = at.call((drive.x + drive.y) * 0.5, z)
		if kind != "van" or g > 7.0: _park(kind, c, n if _r(s, 17) < 0.45 else -n, PAINTS[int(_r(s, 18) * 8)])
	# Edge of the pavement: one habit for each street, with a few exceptions.
	var style := int(_r(road, 21) * 5.0) if _r(s, 22) < 0.72 else int(_r(s, 23) * 5.0)
	if not all or _r(s, 24) < 0.3:
		var x := x0
		while x < x1 - 0.4:
			var step := 1.0 if style != 2 else 2.0
			var c := x + step * 0.5
			var shut := (c > drive.x - step * 0.5 and c < drive.y + step * 0.5) or (path and absf(c - door) < 0.5 + step * 0.5)
			var p: Vector2 = at.call(c, end - 0.18)
			if not shut and c + step * 0.5 <= x1 + 0.2 and _clear(p, 0.6):
				if style in [1, 4]: _place("wall_low", _at(p, n), brick)
				elif style == 2: _place("fence_low", _at(p, n), Color(0.55, 0.55, 0.55) if _r(road, 25) < 0.6 else Color(1.6, 1.9, 2.4))
				elif style == 3: _place("garden_hedge", _at(p, n, LAND, Vector3(1, 0.78 if busy else 1.05, 1)))
			x += step
		if style in [1, 4] and drive != Vector2.ZERO:
			for q: float in [drive.x - 0.2 if drive.x > x0 + 0.5 else drive.y + 0.2]:
				if q > x0 and q < x1: _place("pier", _at(at.call(q, end - 0.18), n), brick)
	# Between next-door gardens, and a tall fence or gate beside the house that closes off the back.
	if g > 4.0 and _r(s, 26) < 0.55 and right_end:
		var z := 1.2
		while z < end - 1.4:
			var p: Vector2 = at.call(x1, z)
			if _clear(p, 0.5) and not _built(p): _place("fence_low" if style != 3 else "garden_hedge", _at(p, u), Color(0.55, 0.55, 0.55))
			z += 2.0 if style != 3 else 1.0
	for q in 2:
		if gap[q] < 0.8: continue
		var z := -1.0 if drive == Vector2.ZERO or big != q or deep > -1.0 else deep
		var x: float = -gap[0] * 0.5 if q == 0 else w + gap[1] * 0.5
		var p: Vector2 = at.call(x, z)
		if _clear(p, 1.2) and not _built(p, me): _place("fence_high", _at(p, n, LAND, Vector3(gap[q] / 1.9, 1, 1)), Color(0.42, 0.42, 0.42).lerp(Color(0.75, 0.62, 0.5), _r(s, 27)))
	if not all and g > 3.5 and _r(s, 28) < 0.5: _place("shrub", _at(at.call(clampf(door + (2.2 if door < w * 0.5 else -2.2), 0.4, w - 0.4), 0.9), n, LAND, Vector3.ONE * (0.6 + 0.6 * _r(s, 29))))
	for q in int(_r(s, 30) * 3.4):
		var x := clampf(door + (1.15 + q * 0.68) * (1.0 if door < w * 0.5 else -1.0), 0.3, w - 0.3)
		_place("bin1" if q else "bin2", _at(at.call(x, 0.42), n.rotated((_r(s, q + 31) - 0.5) * 0.3)), BINS[q % 4])


func _park(kind: String, c: Vector2, facing: Vector2, paint: Color) -> void:
	var len: float = ArtVehicle.INFO[kind][0] * 0.5
	var wid: float = ArtVehicle.INFO[kind][1] * 0.5
	for a: float in [-1.0, 1.0]:
		for b: float in [-1.0, 1.0]:
			var q := c + facing * len * a + facing.orthogonal() * wid * b
			var r := _road(q)
			if _tarmac(q.x, q.y) or (not r.is_empty() and r[0] < FOOTWAY): return
			if _built(q): return
	if _hides_sign(c) or _in_view(c) or _in_view(c + facing * len) or _in_view(c - facing * len): return
	if not REACH.has("car_" + kind):
		var k := Vector2i(floori(c.x / 60.0), floori(-c.y / 60.0))
		var what := "car_" + kind
		if not _put.has(what): _put[what] = {}
		if not _put[what].has(k): _put[what][k] = [[], []]
		_put[what][k][0].append(_lie(c, -facing, LAND + 0.016))   # cars face -z
		_put[what][k][1].append(paint)


# --- Hedges -------------------------------------------------------------------------

## The map's hedges are plain boxes. Add leafy bulges along both sides so they have an edge and some depth.
func _hedges() -> void:
	for c in _w.find_children("*", "MeshInstance3D", true, false):
		if is_ancestor_of(c) or c.mesh == null or c.mesh.get_surface_count() == 0 or not str(c.name).begins_with("hedge_"): continue
		var a: Array = _w.kept[str(c.name)] if _w.kept.has(str(c.name)) else c.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var done := {}
		for i in range(0, v.size() - 2, 1):
			# two neighbouring vertices of an upright face that both touch the ground
			if absf(nn[i].y) > 0.5: continue
			var j := i + 1
			if nn[i].dot(nn[j]) < 0.99 or v[i].y - _g(Vector2(v[i].x, -v[i].z)) > 0.2 or v[j].y - _g(Vector2(v[j].x, -v[j].z)) > 0.2: continue
			var p: Vector3 = v[i] + c.position
			var q: Vector3 = v[j] + c.position
			var L := p.distance_to(q)
			if L < 0.4 or L > 200.0: continue
			var key := Vector3i(((p + q) * 0.5 * 4.0).round())
			if done.has(key): continue
			done[key] = true
			var top := 1.6
			for m in range(maxi(0, i - 3), mini(v.size(), i + 5)):
				if v[m].distance_to(v[i]) < 3.0 and nn[m].dot(nn[i]) > 0.99: top = maxf(top, v[m].y - v[i].y)
			var count := maxi(1, roundi(L / 1.0))
			for m in count:
				var t := p.lerp(q, (m + 0.5) / count)
				var r := _r(t.x, t.z)
				var n := Vector2(nn[i].x, -nn[i].z)
				var at := Vector2(t.x, -t.z)
				if _tarmac(at.x + n.x * 0.45, at.y + n.y * 0.45) or _hides_sign(at + n * 0.4): continue
				_place("hedge_clump", _at(at + n * 0.02, n.rotated((r - 0.5) * 0.3), LAND - 0.05, Vector3((L / count) * (1.0 if r < 0.5 else -1.0), top / 1.62 * (0.94 + 0.14 * r), 0.8 + 0.35 * r)))


# --- Street things --------------------------------------------------------------------

func _street() -> void:
	var lamps := {}
	for l in _w.data.lamps: _add(lamps, Vector2(l.x, l.y), Vector2(l.x, l.y), 10.0, 1)
	for i in _w.data.roads.size():
		var r: Dictionary = _w.data.roads[i]
		if r.service or r.ring or int(r.limit) > 60 or not (r.cls in ["residential", "tertiary", "unclassified", "living_street"]): continue
		if _r(i, 41) > (0.62 if r.cls == "residential" else 0.42): continue
		var side := 1.0 if _r(i, 42) < 0.5 else -1.0
		var run := 12.0 + 20.0 * _r(i, 43)
		var last := []
		for k in range(1, r.pts.size()):
			var a := Vector2(r.pts[k - 1][0], r.pts[k - 1][1])
			var b := Vector2(r.pts[k][0], r.pts[k][1])
			var d := a.distance_to(b)
			var dir := (b - a) / maxf(d, 0.01)
			var s := Vector2(dir.y, -dir.x) * side
			run += d
			while run > 38.0:
				run -= 38.0
				var p := b - dir * run + s * (float(r.half) + FOOTWAY - 0.15)
				if float(r.pts[k][2]) - _g(b) > 0.3 or not _clear(p, 0.8) or _built(p) or _hides_sign(p) or _node_near(p, 9.0) or lamps.has(_cell(p, 10.0)): last = []; continue
				_place("pole", _at(p, -s.rotated(PI / 2)))
				if not last.is_empty() and last[0].distance_to(p) < 60.0:
					for w in [-0.52, -0.2, 0.2, 0.52]: _wire(last[0] + last[1] * w, p + s * w, 8.35 + _g(last[0]), 8.35 + _g(p), 0.45)
				for h in _b_near(p, 26.0): _wire(p, h[0], 8.3 + _g(p), h[1], 0.35)
				last = [p, s]
		if r.cls == "residential" and _r(i, 44) < 0.35: _beside(r, "cabinet", 0.45, FOOTWAY - 0.25, i)
		if _r(i, 45) < 0.16: _beside(r, "grit_bin", 0.75, FOOTWAY + 0.5, i + 5)
		if r.cls != "residential" and _r(i, 46) < 0.3: _beside(r, "litter_bin", 0.3, FOOTWAY - 0.3, i + 9)
	for b in _w.data.get("busStops", []):
		var p := Vector2(b.x, b.y)
		var rd := _road(p)
		if rd.is_empty() or rd[0] > 9.0: continue
		var n: Vector2 = (rd[1] - p).normalized()
		var post: Vector2 = rd[1] - n * (rd[2] + 0.75)
		if not _clear(post, 0.4) or _hides_sign(post): continue
		_place("bus_stop", _at(post, Vector2(-sin(b.dir), -cos(b.dir))))
		var sh: Vector2 = rd[1] - n * (rd[2] + 2.35) + Vector2(sin(b.dir), cos(b.dir)) * -3.6
		if _r(p.x, p.y) < 0.6 and _clear(sh, 1.95) and not _built(sh) and not _node_near(sh, 26.0) and not _hides_sign(sh): _place("shelter", _at(sh, n))
	for s in _w.data.signs:
		if s.type == "keepleft": _place("keepleft", _up(Vector2(s.x, s.y), Vector2(-sin(s.dir), -cos(s.dir)), float(s.h)))


func _beside(r: Dictionary, what: String, at: float, out: float, seed: int) -> void:
	var k := clampi(int(r.pts.size() * at), 1, r.pts.size() - 1)
	var a := Vector2(r.pts[k - 1][0], r.pts[k - 1][1])
	var b := Vector2(r.pts[k][0], r.pts[k][1])
	var s := (b - a).normalized().orthogonal() * (1.0 if _r(seed, 47) < 0.5 else -1.0)
	var p := (a + b) * 0.5 + s * (float(r.half) + out)
	if _clear(p, 0.7) and not _built(p) and not _node_near(p, 12.0) and not _hides_sign(p): _place(what, _at(p, -s))


## Up to three house fronts near a pole: [map point, height] for the wire to land on.
func _b_near(p: Vector2, d: float) -> Array:
	var out := []
	var c := _cell(p, 25.0)
	var seen := {}
	for x in range(-1, 2):
		for y in range(-1, 2):
			for i in _b_at.get(c + Vector2i(x, y), []):
				if seen.has(i): continue
				seen[i] = true
				var P: PackedVector2Array = _polys[i]
				var best := P[0]
				for q in P:
					if q.distance_squared_to(p) < best.distance_squared_to(p): best = q
				if best.distance_to(p) > d: continue
				var e: Dictionary = _w.data.buildings[i]
				if e.get("k", "") == "house": out.append([best, float(e.z) + float(e.h) - 0.25])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0].distance_squared_to(p) < b[0].distance_squared_to(p))
	return out.slice(0, 4)


## A sagging wire in 6 pieces. The shader gives it its thickness.
func _wire(a: Vector2, b: Vector2, h0: float, h1: float, sag: float) -> void:
	var o := _bucket("wire", a)
	var prev := Vector3(a.x, h0, -a.y)
	for i in range(1, 7):
		var t := i / 6.0
		var p := a.lerp(b, t)
		var v := Vector3(p.x, lerpf(h0, h1, t) - sag * 4.0 * t * (1.0 - t), -p.y)
		var d := (v - prev).normalized()
		for q in [[prev, 0.0], [v, 0.0], [v, 1.0], [prev, 0.0], [v, 1.0], [prev, 1.0]]:
			o[0].append(q[0]); o[1].append(Vector2(q[1], 0)); o[2].append(Color.WHITE); o[3].append(d)
		prev = v


# --- Open country ------------------------------------------------------------------------

const PX := 1050                 ## 4 m to the pixel

## Where the fields are: away from buildings, the test centre, and a verge along every road.
func _land() -> void:
	_open = Image.create(PX, PX, false, Image.FORMAT_R8)
	_open.fill(Color.WHITE)
	var px := LAND_SIZE / PX
	var spot := func(p: Vector2, r: float) -> void:
		_open.fill_rect(Rect2i(roundi((p.x - r + LAND_SIZE * 0.5) / px), roundi((-p.y - r + LAND_SIZE * 0.5) / px), ceili(r * 2.0 / px), ceili(r * 2.0 / px)), Color.BLACK)
	for P in _polys: spot.call(P[0], 34.0)
	for r in _w.data.roads:
		for i in range(1, r.pts.size()):
			var a := Vector2(r.pts[i - 1][0], r.pts[i - 1][1])
			var b := Vector2(r.pts[i][0], r.pts[i][1])
			var n := ceili(a.distance_to(b) / 5.0)
			for k in n: spot.call(a.lerp(b, float(k) / n), float(r.half) + 5.0)
	for l in _w.data.get("land", []):
		if l.kind in ["grass", "recreation_ground", "water"]:
			for q in l.pts: spot.call(Vector2(q[0], q[1]), 16.0)
	if _w.data.has("testCentre"): spot.call(Vector2(_w.data.testCentre.x, _w.data.testCentre.y), 115.0)
	var g := _w.material("grass")
	if g is ShaderMaterial:
		g.set_shader_parameter("land", ImageTexture.create_from_image(_open))
		g.set_shader_parameter("land_size", LAND_SIZE)


func _is_open(p: Vector2) -> bool:
	var x := floori((p.x / LAND_SIZE + 0.5) * PX)
	var y := floori((-p.y / LAND_SIZE + 0.5) * PX)
	return x >= 0 and y >= 0 and x < PX and y < PX and _open.get_pixel(x, y).r > 0.5


## Field corner sums, the wrong way round from grass.gdshader: from field axes back to the map.
static func _field(qx: float, qy: float) -> Vector2:
	var w := Vector2(qx, qy)
	for i in 4: w = Vector2(qx - sin(w.y * 0.011) * 14.0, qy - sin(w.x * 0.009) * 16.0)
	return Vector2(w.x * 0.940 - w.y * 0.342, -(w.x * 0.342 + w.y * 0.940))


func _fields() -> void:
	var R := float(_w.data.radius) + 250.0
	for row in range(-20, 20):
		for i in 262:                                           # long sides
			var x := -2900.0 + i * 22.0
			if _field_far(Vector2(x, row * 150.0), R): continue
			var a := _field(x, row * 150.0)
			for k in 2:
				var b := _field(x + 11.0 * (k + 1), row * 150.0)
				_boundary(a, b, R); a = b
		for col in range(-15, 15):                              # short sides
			var cx := (col - fposmod(row * 0.37, 1.0)) * 210.0
			if _field_far(Vector2(cx, row * 150.0 + 75.0), R + 80.0): continue
			var a := _field(cx, row * 150.0 + 4.0)
			for k in 13:
				var b := _field(cx, row * 150.0 + 4.0 + (k + 1) * 11.0)
				_boundary(a, b, R); a = b
	# Far woods, side on to the middle of the map, only where the view is open.
	for i in 900:
		var p := Vector2(_r(i, 61) - 0.5, _r(i, 62) - 0.5) * 2.0 * (R + 300.0)
		if not _is_open(p) and p.length() < R - 250.0: continue
		if _built(p): continue
		var rd := _road(p)
		if not rd.is_empty(): continue
		var n := Vector2.from_angle(_r(i, 63) * TAU)
		if _road(p + n.orthogonal() * 30.0) or _road(p - n.orthogonal() * 30.0): continue
		_place("treeline", _at(p, n, 0.0, Vector3(1, 0.75 + 0.45 * _r(i, 64), 1)))


func _field_far(q: Vector2, R: float) -> bool:
	var p := Vector2(q.x * 0.940 - q.y * 0.342, -(q.x * 0.342 + q.y * 0.940))
	return absf(p.x) > R + 40.0 or absf(p.y) > R + 40.0 or not _is_open(p) and not _is_open(p + Vector2(20, 0)) and not _is_open(p - Vector2(20, 0))


func _boundary(a: Vector2, b: Vector2, R: float) -> void:
	var p := (a + b) * 0.5
	if absf(p.x) > R or absf(p.y) > R or not _is_open(p): return
	var r := _r(roundf(p.x), roundf(p.y))
	if r < 0.05: return                                       # gaps and gateways
	var rd := _road(p)
	if not rd.is_empty() and rd[0] < 7.0: return
	if not _clear(p, 5.0): return
	var n := (b - a).normalized().orthogonal()
	var t := _at(p, n, LAND - 0.1, Vector3(a.distance_to(b) / 7.7, 0.75 + 0.5 * r, 1.0))
	_place("field_hedge_body", t)
	_place("field_hedge_top", t)
	if r > 0.80: _place("bareLarge" if r > 0.88 else "bareSmall", _at(p, n.rotated(r * 90.0), LAND - 0.05, Vector3.ONE * (0.7 + 0.5 * _r(p.x, 5.0))))


# --- Railway bridges ------------------------------------------------------------------------

## The yellow and black strip along the bottom of a low railway bridge, and railings on top.
func _bridges() -> void:
	for b in _w.data.get("bridges", []):
		if b.kind != "rail": continue
		var half := float(b.half) + 0.04
		for k in range(1, b.pts.size()):
			var p := Vector2(b.pts[k - 1][0], b.pts[k - 1][1])
			var q := Vector2(b.pts[k][0], b.pts[k][1])
			var u := (q - p).normalized()
			var n := u.orthogonal()
			var m := (p + q) * 0.5
			var near := false
			for x in [-6.0, -3.0, 0.0, 3.0, 6.0]: near = near or _tarmac(m.x + u.x * x, m.y + u.y * x)
			if not near: continue
			for s: float in [-1.0, 1.0]:
				_strip(p + n * s * half, q + n * s * half, n * s, float(b.pts[k - 1][2]) - 1.02, float(b.pts[k][2]) - 1.02, 0.42, k * 3.0)
				_place("railing", _up(m + n * s * (half - 0.12), n * s, (float(b.pts[k][2]) + float(b.pts[k - 1][2])) * 0.5 + 1.05, Vector3(p.distance_to(q) / 2.0, 1, 1)))


func _strip(a: Vector2, b: Vector2, n: Vector2, ha: float, hb: float, tall: float, from: float) -> void:
	var o := _bucket("hazard", a)
	var L := a.distance_to(b)
	var q := [[a, ha, from, 0.0], [a, ha + tall, from, tall], [b, hb + tall, from + L, tall], [b, hb, from + L, 0.0]]
	var cw: bool = (b - a).cross(n) < 0.0
	for i in ([0, 1, 2, 0, 2, 3] if cw else [0, 2, 1, 0, 3, 2]):
		o[0].append(Vector3(q[i][0].x, q[i][1], -q[i][0].y)); o[1].append(Vector2(q[i][2], q[i][3])); o[2].append(Color.WHITE); o[3].append(Vector3(n.x, 0, -n.y))
