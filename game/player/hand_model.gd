class_name HandModel
extends Node3D
## One driving glove: a single skinned mesh with four jointed fingers and a thumb.
##
## Its space is the OpenXR grip pose. The origin is the middle of whatever the hand holds,
## -Z runs from little finger to thumb and +Y goes back to the wrist, so a finger held out straight
## points along -Y. +X comes out of the left palm and goes into the right one, so the back of the
## hand is at -X on the left hand and +X on the right.
##
## The meshes come from hand/bake.gd (our own work, nothing downloaded).

enum Pose { RELAXED, POINT, WHEEL, LEVER }

const LAYER := 1 << 18
const BLEND := 0.12              ## seconds from one pose to the next
const TIP := 0.0080              ## glove beyond the last bone of the first finger
const FULL := 0.9                ## a fist value this high is completely closed

# The right hand, laid flat with its fingers fanned out as it was modelled. The left is its mirror.
const KNUCKLE: Array[Vector3] = [Vector3(0.0310, 0.0120, -0.0310), Vector3(0.0335, 0.0100, -0.0100), Vector3(0.0325, 0.0140, 0.0105), Vector3(0.0290, 0.0210, 0.0295)]
const FAN: Array[float] = [15.0, 4.0, -8.0, -21.0]       ## degrees towards the thumb
const BONES: Array[Vector3] = [Vector3(0.043, 0.026, 0.021), Vector3(0.047, 0.029, 0.022), Vector3(0.043, 0.027, 0.022), Vector3(0.034, 0.021, 0.020)]
const THUMB_AT := Vector3(0.0170, 0.0800, -0.0200)
const THUMB_WAY := Vector3(-0.22, -0.62, -0.75)
const THUMB_NAIL := Vector3(0.62, 0.0, -0.78)
const THUMB_BONES := Vector3(0.043, 0.034, 0.025)

# Joint angles in degrees. Four fingers, first to little: sideways, knuckle, middle joint, end joint.
# Then the thumb: sideways, roll and bend at its root, then its two joints. Worked out by
# `hand/bake.gd -- solve`, which closes each finger until it touches the thing being held.
# The first finger is the same relaxed and pointing, so 	ip does not jump as a button comes near.
static var OPEN: Array[PackedFloat32Array] = [
	[-13, 6, 10, 5, -2, 21, 30, 16, 8, 26, 34, 18, 18, 30, 36, 18, 0, 0, 4, 12, 14],
	[-13, 6, 10, 5, -3, 62, 88, 45, 8, 64, 86, 45, 19, 66, 82, 42, -15, 0, 13, 49, 44],
	[-11, 4, 38, 22, -2, 6, 40, 24, 8, 9, 40, 24, 18, 6, 38, 22, 0, 0, -12, 14, 16],
	[-8, 4, 22, 14, -1, 6, 24, 16, 6, 8, 24, 16, 14, 10, 24, 14, -8, 0, 4, 8, 10]]
static var SHUT: Array[PackedFloat32Array] = [
	[-12, 26, 60, 46, -3, 27, 76, 48, 8, 23, 60, 47, 19, 8, 49, 20, -4, -3, -15, 48, 60],
	[-13, 6, 10, 5, -3, 62, 88, 45, 8, 64, 86, 45, 19, 66, 82, 42, -15, 0, 13, 49, 44],
	[-12, 26, 60, 46, -3, 27, 76, 48, 8, 23, 60, 47, 19, 8, 49, 20, -4, -3, -15, 48, 60],
	[-8, 26, 66, 30, -1, 27, 42, 36, 6, 21, 36, 36, 14, 28, 60, 34, -19, -6, 25, 20, 18]]

static var _solid: ShaderMaterial
static var _ghost: ShaderMaterial
static var _skin: Array[Skin] = [null, null]

var pose := Pose.RELAXED: set = set_pose
var pointing := false: set = set_pointing    ## first finger straight, whatever the fist or the pose
var faded := false: set = set_faded         ## pale and see-through: this hand is not being tracked
var highlight := 0.0: set = set_highlight    ## 0..1, a soft light round the edge
var tip: Node3D                              ## end of the first finger, for touching things
var mesh: MeshInstance3D
var _px := -1.0                  ## side the back of the hand is on
var _bones: Skeleton3D
var _open: PackedFloat32Array
var _shut: PackedFloat32Array
var _from_open: PackedFloat32Array
var _from_shut: PackedFloat32Array
var _k := 1.0
var _ghostly := 0.0
var _curl := Vector2.ZERO


func _init(hand: int) -> void:
	name = "Glove%d" % hand
	_px = -1.0 if hand == 0 else 1.0
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_open = OPEN[0].duplicate()
	_shut = SHUT[0].duplicate()
	_from_open = _open.duplicate()
	_from_shut = _shut.duplicate()
	_materials()
	_bones = skeleton(_px)
	add_child(_bones)
	mesh = MeshInstance3D.new()
	mesh.mesh = load("res://player/hand/glove_%s.res" % ("left" if hand == 0 else "right"))
	if _skin[hand] == null: _skin[hand] = _bones.create_skin_from_rest_transforms()
	mesh.skin = _skin[hand]
	mesh.material_override = _solid
	mesh.layers = LAYER
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mesh.custom_aabb = AABB(Vector3(-0.13, -0.13, -0.13), Vector3(0.26, 0.29, 0.26))    # any pose fits
	_bones.add_child(mesh)
	mesh.skeleton = NodePath("..")
	tip = Node3D.new()
	add_child(tip)
	set_process(false)
	_apply()


static func _materials() -> void:
	if _solid: return
	_solid = ShaderMaterial.new()
	_solid.shader = load("res://player/hand/glove.gdshader")
	# The ghost draws its depth first, so the far fingers do not show through the near ones.
	_ghost = ShaderMaterial.new()
	_ghost.shader = load("res://player/hand/ghost_depth.gdshader")
	_ghost.render_priority = 1
	var look := ShaderMaterial.new()
	look.shader = load("res://player/hand/ghost.gdshader")
	look.render_priority = 2
	_ghost.next_pass = look


## Palm, then three bones for each finger, then three for the thumb. In every bone -Y runs along the
## bone, Z is the hinge and X points to the back of the finger (on the right hand).
static func skeleton(px := 1.0) -> Skeleton3D:
	var s := Skeleton3D.new()
	s.add_bone("palm")
	for f in 5:
		var long := THUMB_BONES if f == 4 else BONES[f]
		for j in 3:
			var b := s.add_bone("%s%d" % [["index", "middle", "ring", "little", "thumb"][f], j])
			var t := digit(f) if j == 0 else Transform3D(Basis.IDENTITY, Vector3(0, -long[j - 1], 0))
			if px < 0.0: t = Transform3D(Basis(_mirror(t.basis.get_rotation_quaternion())), Vector3(-t.origin.x, t.origin.y, t.origin.z))
			s.set_bone_parent(b, 0 if j == 0 else b - 1)
			s.set_bone_rest(b, t)
			s.set_bone_pose(b, t)
	return s


## Where a digit starts, on the right hand as it was modelled.
static func digit(f: int) -> Transform3D:
	if f < 4: return Transform3D(Basis(Vector3.RIGHT, deg_to_rad(FAN[f])), KNUCKLE[f])
	var y := -THUMB_WAY.normalized()
	var x := (THUMB_NAIL - y * THUMB_NAIL.dot(y)).normalized()
	return Transform3D(Basis(x, y, x.cross(y)), THUMB_AT)


static func _mirror(q: Quaternion) -> Quaternion:
	return Quaternion(q.x, -q.y, -q.z, q.w)


## How far a joint has turned from the way it was modelled (right hand). `a` holds joint angles.
static func turn(a: PackedFloat32Array, f: int, j: int) -> Quaternion:
	if f < 4:
		var bend := Quaternion(Vector3.BACK, -deg_to_rad(a[f * 4 + 1 + j]))
		return bend if j > 0 else Quaternion(Vector3.RIGHT, deg_to_rad(a[f * 4])) * bend
	if j > 0: return Quaternion(Vector3.BACK, -deg_to_rad(a[18 + j]))
	return Quaternion(Vector3.RIGHT, deg_to_rad(a[16])) * Quaternion(Vector3.BACK, -deg_to_rad(a[18])) * Quaternion(Vector3.UP, deg_to_rad(a[17]))


func set_pose(p: Pose) -> void:
	if p == pose: return
	pose = p
	_blend()


func set_pointing(on: bool) -> void:
	if on == pointing: return
	pointing = on
	_blend()


func _blend() -> void:
	for n in _open.size():
		_from_open[n] = _open[n]
		_from_shut[n] = _shut[n]
	_k = 0.0
	set_process(true)


## Finish any blend at once.
func snap() -> void:
	_k = 1.0
	_ghostly = 1.0 if faded else 0.0
	_mix()
	_apply()
	_show_ghost()


func set_faded(on: bool) -> void:
	if on == faded: return
	faded = on
	set_process(true)


func set_highlight(x: float) -> void:
	if is_equal_approx(x, highlight): return
	highlight = x
	mesh.set_instance_shader_parameter(&"glow", x)


## 0 = open, 1 = closed round whatever this pose holds. The first finger can close on its own (trigger).
func curl(fist: float, first: float) -> void:
	var now := Vector2(fist, first)
	if now.distance_squared_to(_curl) < 0.00001: return
	_curl = now
	_apply()


func _process(dt: float) -> void:
	if _k < 1.0:
		_k = minf(_k + dt / BLEND, 1.0)
		_mix()
		_apply()
	var want := 1.0 if faded else 0.0
	if _ghostly != want:
		_ghostly = move_toward(_ghostly, want, dt / 0.2)
		_show_ghost()
	if _k >= 1.0 and _ghostly == want: set_process(false)


func _show_ghost() -> void:
	var m := _ghost if _ghostly > 0.0 else _solid
	if mesh.material_override != m: mesh.material_override = m
	mesh.set_instance_shader_parameter(&"ghost", _ghostly)


func _mix() -> void:
	var s := smoothstep(0.0, 1.0, _k)
	var p := Pose.POINT if pointing else pose
	for n in _open.size():
		_open[n] = lerpf(_from_open[n], OPEN[p][n], s)
		_shut[n] = lerpf(_from_shut[n], SHUT[p][n], s)


func _apply() -> void:
	var fist := smoothstep(0.0, 1.0, clampf(_curl.x / FULL, 0.0, 1.0))
	var first := maxf(fist, clampf(_curl.y / FULL, 0.0, 1.0))
	for n in _open.size(): _angles[n] = lerpf(_open[n], _shut[n], first if n < 4 else fist)
	var at := Transform3D.IDENTITY
	for f in 5:
		for j in 3:
			var b := 1 + f * 3 + j
			var q := turn(_angles, f, j)
			if _px < 0.0: q = _mirror(q)
			var rest := _bones.get_bone_rest(b)
			var r := rest.basis.get_rotation_quaternion() * q
			_bones.set_bone_pose_rotation(b, r)
			if f == 0: at = at * Transform3D(Basis(r), rest.origin)
	tip.transform = at * Transform3D(Basis.IDENTITY, Vector3(0, -BONES[0].z - TIP, 0))

var _angles := PackedFloat32Array(OPEN[0])
