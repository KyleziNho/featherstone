class_name ArtRoute
extends Node3D
## The way to drive, laid on the road: a ribbon with moving arrows, a stopping gate, the bay softly lit, the parked car's outline and the line or kerb to keep beside.
## Forward (blue, solid edges, one broad arrow) and reverse (purple, broken edges, two thin arrows) differ in shape as well as colour. The gate is amber (do this now) and turns green (done).
## Called by player/park_marks.gd. Leave the node at the origin of the world. Every place given lies on the tarmac.
##   show_route(r, strength)   when the shape changes, up to 20 times a second
##   move(at, strength)        every frame: metres driven along the first part. What is behind fades.
## r = {parts: [{pts: PackedVector3Array, back: bool, now: bool}] (the second is drawn faint), width, stop: {at, way, width} or {}, target: 4 corners or empty, good: bool,
##      edges: [{a, b, kind}], finish: Transform3D of the parked car (origin in its middle, optional)}
const LAYERS := (1 << 19) | (1 << 17)       ## seen straight and in the mirrors
const N := 64
const FADE := 0.25                          ## seconds for anything to come or go
const POST := 1.12                          ## the gate's posts show over the bonnet from the driver's seat
const EDGES := 4

var _ribbon: Array[MeshInstance3D] = []     ## now, next, and the one just finished, fading out
var _bay: MeshInstance3D
var _finish: MeshInstance3D
var _line: MeshInstance3D
var _posts: Array[MeshInstance3D] = []
var _edges: Array[MeshInstance3D] = []
var _want := {}                             ## node: strength wanted, 0 or 1
var _is := {}
var _good := 0.0
var _want_good := false
var _strength := 1.0
var _back := false
var _end := Vector3.INF


func _init() -> void:
	name = "ParkLook"
	var ladder := _ladder()
	for i in 3: _ribbon.append(_add(ladder, "route", [2, 1, 1][i]))
	_bay = _add(PlaneMesh.new(), "route_mark", 0, 0); _finish = _add(PlaneMesh.new(), "route_mark", 3, 1); _line = _add(PlaneMesh.new(), "route_mark", 4, 2)
	for i in EDGES: _edges.append(_add(PlaneMesh.new(), "route_mark", 3, 3))
	var c := CapsuleMesh.new(); c.radius = 0.024; c.height = POST; c.radial_segments = 10; c.rings = 3
	for i in 2: _posts.append(_add(c, "route_post", 4))


func show_route(r: Dictionary, strength := 1.0) -> void:
	_strength = strength
	var parts: Array = r.get("parts", []); var width: float = r.get("width", 1.9)
	for i in 2:
		var p := _even(parts[i].pts) if i < parts.size() else PackedVector4Array()
		if i == 0 and not p.is_empty():
			var e := Vector3(p[N - 1].x, p[N - 1].y, p[N - 1].z)
			if _want[_ribbon[0]] > 0.0 and (parts[0].back != _back or e.distance_to(_end) > 2.5):       # another part: the old one fades while this one comes
				var old := _ribbon[2]; _ribbon[2] = _ribbon[0]; _ribbon[0] = old; _want[_ribbon[2]] = 0.0; _is[old] = 0.0; _good = 0.0
				_mat(old).render_priority = 2; _mat(_ribbon[2]).render_priority = 1
			_back = parts[0].back; _end = e
		_want[_ribbon[i]] = 0.0 if p.is_empty() else 1.0
		if p.is_empty(): continue
		var m := _mat(_ribbon[i]); m.set_shader_parameter("path", p); m.set_shader_parameter("back", 1.0 if parts[i].back else 0.0); m.set_shader_parameter("width", width); m.set_shader_parameter("faint", 0.0 if i == 0 else 1.0); m.set_shader_parameter("gone", 0.0)
		var box := AABB(Vector3(p[0].x, p[0].y, p[0].z), Vector3.ZERO)
		for v in p: box = box.expand(Vector3(v.x, v.y, v.z))
		_ribbon[i].custom_aabb = box.grow(width)
	_want_good = r.get("good", false)
	var stop: Dictionary = r.get("stop", {}); var gate := 0.0 if stop.is_empty() else 1.0
	for n in [_line, _posts[0], _posts[1]]: _want[n] = gate
	if gate > 0.0:
		var t := _facing(stop.at, stop.way); var w: float = stop.get("width", width)
		_place(_line, t, Vector2(w + 0.2, 0.18), 0.024)
		for i in 2: _posts[i].transform = t.translated_local(Vector3((i * 2 - 1) * (w * 0.5 + 0.08), POST * 0.5, 0))
	var q := PackedVector3Array(r.get("target", [])); _want[_bay] = 1.0 if q.size() == 4 else 0.0
	if q.size() == 4: _place(_bay, _facing((q[0] + q[1] + q[2] + q[3]) * 0.25, q[1] - q[0]), Vector2(q[1].distance_to(q[2]), q[0].distance_to(q[1])) - Vector2.ONE * 0.1, 0.013)
	_want[_finish] = 1.0 if r.has("finish") else 0.0
	if r.has("finish"): _place(_finish, r.finish, Vector2(Feel.HALF_WIDTH, Feel.HALF_LENGTH) * 2.0, 0.022)
	var e: Array = r.get("edges", [])
	for i in EDGES:
		_want[_edges[i]] = 1.0 if i < e.size() else 0.0
		if i < e.size(): _place(_edges[i], _facing((e[i].a + e[i].b) * 0.5, e[i].b - e[i].a), Vector2(0.34, e[i].a.distance_to(e[i].b)), 0.021)
	set_process(true)


func move(at: float, strength := 1.0) -> void:
	_mat(_ribbon[0]).set_shader_parameter("gone", at)
	if strength != _strength: _strength = strength; set_process(true)


## Fades everything out.
func clear() -> void:
	for n in _want: _want[n] = 0.0
	set_process(true)


func _process(dt: float) -> void:
	var still := true
	var g := 1.0 if _want_good else 0.0
	if _good != g: _good = move_toward(_good, g, dt / 0.12); still = false
	for n: MeshInstance3D in _want:
		if _is[n] != _want[n]: _is[n] = move_toward(_is[n], _want[n], dt / FADE); still = false
		var a: float = _is[n] * _strength; n.visible = a > 0.01
		if n.visible: _mat(n).set_shader_parameter("strength", a); _mat(n).set_shader_parameter("good", _good if n != _ribbon[1] and n != _ribbon[2] else 0.0)
	if still: set_process(false)


func _mat(n: MeshInstance3D) -> ShaderMaterial: return n.material_override as ShaderMaterial
func _add(mesh: Mesh, shader: String, order: int, kind := -1) -> MeshInstance3D:
	var n := MeshInstance3D.new(); var m := ShaderMaterial.new(); m.shader = Art.res("shaders/%s.gdshader" % shader); m.render_priority = order
	if kind >= 0: m.set_shader_parameter("kind", kind)
	n.mesh = mesh; n.material_override = m; n.layers = LAYERS; n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; n.visible = false
	add_child(n); _want[n] = 0.0; _is[n] = 0.0; return n
func _place(n: MeshInstance3D, where: Transform3D, size: Vector2, up: float) -> void:
	(n.mesh as PlaneMesh).size = size; _mat(n).set_shader_parameter("half_size", size * 0.5); n.transform = where.translated_local(Vector3(0, up, 0))
static func _facing(at: Vector3, way: Vector3) -> Transform3D:
	var t := Vector3(way.x, 0, way.z).normalized(); return Transform3D(Basis(Vector3.UP.cross(-t), Vector3.UP, -t), at)
## N places at even distances. w = metres along.
static func _even(q: PackedVector3Array) -> PackedVector4Array:
	var out := PackedVector4Array(); var n := q.size()
	if n < 2: return out
	var run := PackedFloat32Array(); run.resize(n)
	for i in range(1, n): run[i] = run[i - 1] + q[i].distance_to(q[i - 1])
	if run[n - 1] < 0.05: return out
	var j := 0; out.resize(N)
	for i in N:
		var s := run[n - 1] * i / (N - 1)
		while j < n - 2 and run[j + 1] < s: j += 1
		var v := q[j].lerp(q[j + 1], clampf((s - run[j]) / maxf(run[j + 1] - run[j], 0.0001), 0.0, 1.0)); out[i] = Vector4(v.x, v.y, v.z, s)
	return out
static func _ladder() -> ArrayMesh:
	var v := PackedVector3Array(); var ix := PackedInt32Array(); var a := []; a.resize(Mesh.ARRAY_MAX)
	for i in N: v.append(Vector3(-1, 0, i)); v.append(Vector3(1, 0, i))
	for i in N - 1: for k in [0, 2, 1, 1, 2, 3]: ix.append(i * 2 + k)
	a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); return m
