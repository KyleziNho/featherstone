class_name TouchAreas
extends Node3D
## Every place in the car a hand can take or press: how big it is, who wins between two, and how it is shown.
## The same numbers decide both, so what is drawn is what works. Lives in the car's space.
##
## SIZE: [shown, reach], metres from the part. A hand inside the shown shape always gets that part. Up to `reach` a
## near miss still counts, and between two parts the one whose shape is nearer wins: least().
## While something is asked for, its shape is EXTRA bigger, on screen and for the hand, and it gets the near misses.
##
##   ask("lever", TouchAreas.HOLD)   show it: HOLD cyan, NOW amber. ask_only([[id, tint], ...]) = these and no others
##   done("lever")                    green for a moment
##   Otherwise a shape only shows, faintly, when a hand comes near something it can take.

const Lever := preload("res://gearbox/gear_lever.gd")
const SIZE := {"wheel": [0.035, Feel.GRAB_REACH], "stalk": [0.030, 0.090], "selector": [0.050, 0.12], "lever": [0.055, Lever.REACH], "brake": [0.045, 0.12],
	"rear": [0.055, 0.17], "tilt": [0.020, 0.11], "finger": [0.026, 0.026], "hover": [0.026, 0.026], "screen": [0.0, 0.0]}
const EXTRA := 0.015
const PULL := 0.09                ## and between two parts it wins by this much more: they were just told to take it
const ASKED_REACH := 0.16
const HOLD := Color(0.35, 0.90, 1.0)
const NOW := Color(1.0, 0.76, 0.25)
const DONE := Color(0.50, 0.95, 0.65)
const FLAT_Y := 0.7              ## height counts for less at the gear stick: gear_lever.gd far()
const LAYER := 1 << 19           ## the driver's eyes only, no mirror
const GREEN_FOR := 0.45

var rig: VRRig
var asked := {}                  ## id -> colour
var touch: Node3D                ## which button on the door is asked for
var _hover: Node3D               ## the door button a finger would press now
var _near := {}                  ## a hand could take it now, told by whoever decides
var _lit := {}                   ## the same, last frame
var _green := {}
var _mesh := {}                  ## id -> [node, shape key, strength]
var _shader: Shader = load("res://art/shaders/touch.gdshader")
var _spark: MeshInstance3D
var _bead: MeshInstance3D
var _arrow: Node3D
var _path: PackedVector3Array = []
var _t := 0.0
var _pointing := false


func _init(p_rig: VRRig) -> void:
	rig = p_rig
	name = "TouchAreas"


# --- The numbers -------------------------------------------------------------------------------

func shown(id: String) -> float: return SIZE[id][0] + (EXTRA if asked.has(id) else 0.0)


## How far a hand that is `far` from a part is outside its shape. Below 0 = inside. The smallest wins.
func margin(id: String, far: float) -> float: return far - shown(id) - (PULL if asked.has(id) else 0.0)


## The furthest a hand may be and still take it.
func reach(id: String) -> float: return maxf(SIZE[id][1], ASKED_REACH) if asked.has(id) else SIZE[id][1]


## The two ends of the line a part's shape is drawn round, in the car's space, or [] when this car has no such part.
func line(id: String) -> Array:
	var c := rig.cockpit
	if c == null: return []
	var box: Node = rig.car.gearbox
	var inv := rig.car.body.global_transform.affine_inverse()
	match id:
		"stalk": return [c.stalk_point(0.45), c.stalk_point(1.2)] if c.stalk else []
		"selector": return [c.knob(), c.knob()] if c.selector and box == null else []
		"lever":
			if box == null or box._root == null: return []
			var at: Transform3D = inv * box._root.global_transform
			var knob := Vector3(box.lever.pos.x, box.Model.LEN, box.lever.pos.y)
			return [at * knob, at * (knob + box.lever.land)]
		"brake":
			var g: Node3D = box._brake_node.get_node_or_null("GripHandbrake") if box and box._brake_node else null
			return [inv * g.global_position, inv * g.global_position] if g else []
		"rear", "tilt":
			return rig.setup_node.area(id) if rig.setup_node else []
		"finger", "hover":
			var b := touch if id == "finger" else _hover
			return [inv * (b.global_transform.orthonormalized() * Vector3(0, 0, -0.006)), inv * (b.global_transform.orthonormalized() * Vector3(0, 0, 0.010))] if is_instance_valid(b) else []
	return []


## From a hand to a part, in the car's space, measured the way the game does when it decides.
func far(id: String, p: Vector3) -> float:
	if id == "wheel": return rig.grab.rim_distance(rig.wheel_pivot.global_transform.affine_inverse() * (rig.car.body.global_transform * p))
	var l := line(id)
	if l.is_empty(): return 9.0
	var flat := Vector3(1, FLAT_Y, 1) if id == "lever" else Vector3.ONE
	return (p * flat).distance_to(Geometry3D.get_closest_point_to_segment(p * flat, l[0] * flat, l[1] * flat))


# --- Asking for something -------------------------------------------------------------------------

func ask(id: String, tint := HOLD) -> void: asked[id] = tint


func ask_only(list: Array) -> void:
	asked.clear()
	for a in list: asked[a[0]] = a[1]


func done(id: String) -> void:
	asked.erase(id)
	_green[id] = GREEN_FOR


## Told every frame by whoever would take the hand.
func near(id: String) -> void: _near[id] = true
func hover(b: Node3D) -> void:
	if b == touch and asked.has("finger"): near("finger")
	else: _hover = b; near("hover")
func lit(id: String) -> bool: return _lit.has(id)


## An amber bead runs along these points, again and again: the way the hand goes. [] = none.
func show_way(points: PackedVector3Array) -> void:
	if points.is_empty() != _path.is_empty(): _t = 0.0
	_path = points


## The finger that has to squeeze, or -1.
func squeeze(hand: int) -> void:
	_spark.visible = hand >= 0 and rig.origin != null and rig.tracked(hand) and rig.trigger(hand) < 0.3
	if _spark.visible:
		_spark.global_position = rig.fingertip(hand)
		_spark.scale = Vector3.ONE * (1.0 + 0.25 * sin(Time.get_ticks_msec() * 0.007))


## An arrow, flat to the eye, its tip towards `way`. Vector3.INF = none.
func point(at: Vector3, way := Vector3.DOWN) -> void:
	_pointing = at != Vector3.INF
	if _pointing: _point(at, way)


func _point(at: Vector3, way: Vector3) -> void:
	_arrow.visible = at != Vector3.INF
	if not _arrow.visible: return
	var z := (rig.eye() - at).normalized()
	var y := (way - z * way.dot(z)).normalized()
	_arrow.position = at + y * 0.008 * sin(Time.get_ticks_msec() * 0.006)
	_arrow.basis = Basis(y.cross(z), y, z)


func clear() -> void:
	asked.clear()
	show_way([])
	point(Vector3.INF)
	squeeze(-1)


# --- Drawing ---------------------------------------------------------------------------------------

func _ready() -> void:
	_spark = _solid(_ball(0.011), NOW, self)
	_bead = _solid(_ball(0.009), NOW, self)
	_arrow = Node3D.new()
	add_child(_arrow)
	var head := PrismMesh.new(); head.size = Vector3(0.040, 0.026, 0.004)
	var stem := BoxMesh.new(); stem.size = Vector3(0.014, 0.028, 0.004)
	_solid(head, NOW, _arrow).position.y = 0.013
	_solid(stem, NOW, _arrow).position.y = -0.014
	for n in _arrow.get_children(): (n.material_override as StandardMaterial3D).no_depth_test = true; n.visible = true
	_arrow.visible = false


static func _ball(r: float) -> SphereMesh:
	var s := SphereMesh.new(); s.radius = r; s.height = r * 2.0; s.radial_segments = 16; s.rings = 8
	return s


func _solid(mesh: Mesh, c: Color, to: Node3D) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.render_priority = 14
	var i := MeshInstance3D.new()
	i.mesh = mesh; i.material_override = m; i.layers = LAYER; i.visible = false
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	to.add_child(i)
	return i


func _process(dt: float) -> void:
	_t += dt
	_bead.visible = _path.size() > 1
	if _bead.visible:
		var go := _long(_path) * smoothstep(0.0, 1.0, minf(fmod(_t, 1.6) / 1.1, 1.0))
		_bead.position = _path[-1]
		for i in range(1, _path.size()):
			var d := _path[i - 1].distance_to(_path[i])
			if d > 0.0 and go <= d:
				_bead.position = _path[i - 1].lerp(_path[i], go / d)
				break
			go -= d
	# The rim hides these two from the seat, so an arrow in front of it points at them, and shows through.
	if not _pointing:
		var hidden := ["stalk", "tilt"].filter(func(id): return asked.has(id) and not line(id).is_empty())
		if hidden.is_empty(): _point(Vector3.INF, Vector3.DOWN)
		else:
			var end: Vector3 = line(hidden[0])[-1]
			_point(end + (rig.eye() - end).normalized() * 0.05 + Vector3(0, 0.06, 0), Vector3.DOWN)
	var c := rig.cockpit
	for id in SIZE:
		if id == "screen": continue
		if _green.has(id):
			_green[id] -= dt
			if _green[id] <= 0.0: _green.erase(id)
		var by_hand: bool = _near.has(id) or c != null and id in ["wheel", "stalk", "selector"] and c.is_glowing(id)
		var want := 1.0 if asked.has(id) or _green.has(id) else 0.0 if not by_hand else 0.9 if id == "hover" else 0.45
		if want == 0.0 and not _mesh.has(id): continue
		_draw(id, want, DONE if _green.has(id) else asked.get(id, HOLD), 1.0 if by_hand else 0.0, dt)
	_lit = _near.duplicate()
	_near.clear()


static func _long(p: PackedVector3Array) -> float:
	var d := 0.0
	for i in range(1, p.size()): d += p[i - 1].distance_to(p[i])
	return d


func _draw(id: String, want: float, tint: Color, close: float, dt: float) -> void:
	if not _mesh.has(id):
		var i := _solid(null, HOLD, self)
		var m := ShaderMaterial.new()
		m.shader = _shader; m.render_priority = 5
		i.material_override = m
		_mesh[id] = [i, null, 0.0]
	var s: Array = _mesh[id]
	s[2] = move_toward(s[2], want, dt / 0.18)
	var n: MeshInstance3D = s[0]
	n.visible = s[2] > 0.0
	if not n.visible: return
	var m: ShaderMaterial = n.material_override
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("strength", s[2])
	m.set_shader_parameter("near", close)
	var g: Node3D = rig.cockpit.glass if rig.cockpit else null
	if g:
		rig.cockpit.on_screen(Vector3.ZERO)          # makes sure its plane is known
		var f: Transform3D = g.global_transform * rig.cockpit._face
		m.set_shader_parameter("screen_at", f.origin); m.set_shader_parameter("screen_x", f.basis.x); m.set_shader_parameter("screen_y", f.basis.y)
	var r := shown(id)
	if id == "wheel":
		if s[1] != r:
			s[1] = r
			n.mesh = _arcs(rig.grab.radius, r)
		var pivot := rig.wheel_pivot.global_transform.orthonormalized()
		# It does not turn with the wheel: the hands go to a quarter to three.
		n.transform = rig.car.body.global_transform.affine_inverse() * pivot * Transform3D(Basis(Vector3.BACK, -rig.wheel_pivot.rotation.z), Vector3.ZERO)
		return
	var l := line(id)
	if l.is_empty(): n.visible = false; return
	if id in ["finger", "hover"]: r = _finger_wide(touch if id == "finger" else _hover)
	var flat := FLAT_Y if id == "lever" else 1.0
	var way: Vector3 = (l[1] - l[0]) * Vector3(1, flat, 1)
	var key := [r, snappedf(way.length(), 0.004)]
	if s[1] != key:
		s[1] = key
		if id in ["finger", "hover"]:
			var d := CylinderMesh.new(); d.top_radius = r; d.bottom_radius = r; d.height = maxf(way.length(), 0.004); d.radial_segments = 28
			n.mesh = d
		else:
			var k := CapsuleMesh.new(); k.radius = r; k.height = way.length() + 2.0 * r; k.radial_segments = 28; k.rings = 8
			n.mesh = k
	var up := way.normalized() if way.length() > 0.001 else Vector3.UP
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	n.transform = Transform3D(Basis.from_scale(Vector3(1, 1.0 / flat, 1)) * Basis(side, up, side.cross(up)), (l[0] + l[1]) * 0.5)


## The wheel can be held anywhere round the rim. Shown are only the two parts where the hands belong, a quarter to three,
## as thick as the real area: a whole ring would hide the dials and the screen.
static func _arcs(big: float, r: float) -> ArrayMesh:
	const HALF := 0.34              ## radians each way
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 0
	for mid in [0.0, PI]:
		# Round ends: the first and last rows are half a ball.
		var rows := []
		for k in 7: rows.append([mid - HALF, PI / 2 * (k / 6.0 - 1.0)])
		for k in range(1, 12): rows.append([mid - HALF + HALF * 2.0 * k / 12.0, 0.0])
		for k in 7: rows.append([mid + HALF, PI / 2 * k / 6.0])
		for row in rows:
			var out := Vector3(cos(row[0]), sin(row[0]), 0)
			var on := Vector3(-sin(row[0]), cos(row[0]), 0)
			for j in 17:
				var a := TAU * j / 16.0
				var normal := (out * cos(a) + Vector3.BACK * sin(a)) * cos(row[1]) + on * sin(row[1])
				st.set_normal(normal)
				st.add_vertex(out * big + normal * r)
		for i in rows.size() - 1:
			for j in 16:
				var q := n + i * 17 + j
				for v in [q, q + 1, q + 17, q + 1, q + 18, q + 17]: st.add_index(v)
		n += rows.size() * 17
	return st.commit()


## A finger on the door gets the nearest button, so a shape ends half way to the next one.
func _finger_wide(b: Node3D) -> float:
	var r: float = SIZE.finger[0]
	for t in rig.setup_node._touch.values():
		if t != b: r = minf(r, b.global_position.distance_to(t.global_position) * 0.5)
	return r
