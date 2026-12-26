class_name GuideMark
extends Node3D
## One marker in the world: an arrow standing over a place and a line or box on the road there.
## Yellow = still to do. Green with a tick = done. Seen behind real things, never through them.

const YELLOW := Color(1.0, 0.83, 0.0)
const GREEN := Color(0.10, 0.85, 0.42)
const DARK := Color(0.05, 0.05, 0.05)
const UP := 1.9                  ## metres above the road where the arrow's tip is

var at := Vector3.ZERO           ## the place on the road
var up := UP
var size := 1.0                  ## how tall the arrow is now
var good := false
var _pics := {}                  ## [shape, good] -> mesh
var _arrow: MeshInstance3D
var _road: MeshInstance3D
var _mat: StandardMaterial3D
var _road_mat: StandardMaterial3D
var _shape := "stop"
var _quads: Array = []


func _init(layers := 1 << 19) -> void:
	_mat = _material()
	_road_mat = _material()
	_arrow = _part(_mat, layers)
	_road = _part(_road_mat, layers)
	visible = false


static func _material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.disable_fog = true
	m.render_priority = 15
	return m


func _part(m: Material, layers: int) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.material_override = m
	i.layers = layers
	i.top_level = true
	i.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(i)
	return i


## shape: "stop" a big arrow down, "give" the empty triangle of a give-way sign. place = the middle, on the road.
## quads: flat pieces on the road, four world points each.
func put(shape: String, place: Vector3, quads: Array, height := UP) -> void:
	_shape = shape
	at = place
	up = height
	_quads = quads
	set_good(false, true)


func set_good(on: bool, force := false) -> void:
	if on == good and not force: return
	good = on
	var key := [_shape, on]
	if not _pics.has(key): _pics[key] = _picture(_shape, on)
	_arrow.mesh = _pics[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(GREEN if on else YELLOW)
	for q in _quads: for k in [0, 1, 2, 0, 2, 3]: st.add_vertex(q[k])
	_road.mesh = st.commit() if not _quads.is_empty() else null
	_road.global_transform = Transform3D.IDENTITY


## Turns the arrow to the eye, at a size that stays easy to see. clear = false hides the arrow, not the line on the road.
func show_to(eye: Vector3, strength: float, clear := true, least := 0.4, most := 2.0) -> void:
	visible = strength > 0.02
	if not visible: return
	var to := Vector3(eye.x - at.x, 0, eye.z - at.z)
	size = clampf(to.length() * 0.05, least, most)
	var back := to.normalized() if to.length() > 0.1 else Vector3.BACK
	_arrow.global_transform = Transform3D(Basis.looking_at(-back, Vector3.UP).scaled(Vector3.ONE * size), at + Vector3.UP * up)
	_arrow.visible = clear
	_mat.albedo_color.a = strength * 0.9
	_road_mat.albedo_color.a = strength * 0.85


## Would the arrow stand in front of any of these? things: [middle of the foot, half width, bottom, top] in the world.
## Only things beyond it: nearer ones are drawn over the arrow anyway.
static func covers(eye: Vector3, place: Vector3, tip: float, tall: float, things: Array, half := 0.36) -> bool:
	var a := Vector2(place.x - eye.x, place.z - eye.z)
	var far := a.length()
	if far < 0.1: return false
	var wide := (tall * half) / far
	var low := (place.y + tip - eye.y) / far
	var high := (place.y + tip + tall * 1.05 - eye.y) / far
	for q in things:
		var b := Vector2(q[0].x - eye.x, q[0].z - eye.z)
		var d := b.length()
		if d < far or d > 180.0 or b.dot(a) <= 0.0: continue
		if absf(a.angle_to(b)) > wide + float(q[1]) / d + 0.006: continue
		if (q[0].y + float(q[3]) - eye.y) / d > low - 0.006 and (q[0].y + float(q[2]) - eye.y) / d < high + 0.006: return true
	return false


## A strip on the road between two points, some metres deep, following way.
static func strip(a: Vector3, b: Vector3, way: Vector3, deep: float) -> Array:
	var w := way.normalized() * deep * 0.5
	return [a - w, b - w, b + w, a + w]


## The outline of a rectangle, as four strips.
static func outline(c: Array, wide := 0.12) -> Array:
	var out := []
	for i in 4:
		var a: Vector3 = c[i]
		var b: Vector3 = c[(i + 1) % 4]
		var n := (b - a).normalized().cross(Vector3.UP) * wide * 0.5
		out.append([a - n, b - n, b + n, a + n])
	return out


# --- Drawing: tip at the origin, one unit tall, with a real thickness ----------------------------

static func _picture(shape: String, on: bool) -> ArrayMesh:
	var col := GREEN if on else YELLOW
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if shape == "give":
		_slab(st, [Vector2(0, 0), Vector2(-0.46, 0.80), Vector2(0.46, 0.80)], col, 0.05)
		_flat(st, [Vector2(0, 0.24), Vector2(-0.25, 0.68), Vector2(0.25, 0.68)], Color(0.97, 0.97, 0.97), 0.054)
	else: _slab(st, [Vector2(0, 0), Vector2(-0.34, 0.42), Vector2(-0.14, 0.42), Vector2(-0.14, 1.0), Vector2(0.14, 1.0), Vector2(0.14, 0.42), Vector2(0.34, 0.42)], col, 0.07)
	if on:                           # a tick as well, for anyone who cannot tell the green
		for d in [[0.105, DARK, 0.0], [0.065, Color.WHITE, 0.006], [0.065, Color.WHITE, -0.006]]:
			for q in [[Vector2(0.54, 0.46), Vector2(0.72, 0.28)], [Vector2(0.72, 0.28), Vector2(1.08, 0.70)]]:
				var n: Vector2 = (q[1] - q[0]).orthogonal().normalized() * d[0]
				var e: Vector2 = (q[1] - q[0]).normalized() * d[0]
				_flat(st, [q[0] - n - e, q[1] - n + e, q[1] + n + e, q[0] + n - e], d[1], d[2])
	return st.commit()


static func _slab(st: SurfaceTool, P: Array, col: Color, thick: float) -> void:
	var grown: Array = Array(Geometry2D.offset_polygon(PackedVector2Array(P), 0.035)[0])
	_flat(st, grown, DARK, 0.0)
	for z in [thick, -thick]: _flat(st, P, col, z)
	for i in P.size():
		var a: Vector2 = P[i]
		var b: Vector2 = P[(i + 1) % P.size()]
		st.set_color(col.darkened(0.45))
		for v in [Vector3(a.x, a.y, -thick), Vector3(b.x, b.y, -thick), Vector3(b.x, b.y, thick), Vector3(a.x, a.y, -thick), Vector3(b.x, b.y, thick), Vector3(a.x, a.y, thick)]: st.add_vertex(v)


static func _flat(st: SurfaceTool, P: Array, col: Color, z: float) -> void:
	st.set_color(col)
	for i in Geometry2D.triangulate_polygon(PackedVector2Array(P)): st.add_vertex(Vector3(P[i].x, P[i].y, z))
