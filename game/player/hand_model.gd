class_name HandModel
extends Node3D
## A bright glove with fingers that close. Its space is the OpenXR grip pose: the fist centre is the
## origin, -Z runs from little finger to thumb, +Y goes back to the wrist, the palm's back is at
## -X on the left hand and +X on the right.

const LAYER := 1 << 18

static var _solid: StandardMaterial3D
static var _ghost: StandardMaterial3D
static var _mesh: CapsuleMesh

var faded := false: set = set_faded
var pointing := false            ## first finger straight, whatever the fist does
var tip: Node3D                  ## end of the first finger
var _px := -1.0                  ## side the back of the hand is on
var _parts: Array[MeshInstance3D] = []
var _knuckles: Array[Node3D] = []
var _joints: Array[Node3D] = []
var _thumb: Node3D
var _thumb_open: Quaternion
var _thumb_shut: Quaternion
var _curl := Vector2(-1, -1)


func _init(hand: int) -> void:
	name = "Glove%d" % hand
	_px = -1.0 if hand == 0 else 1.0
	_materials()
	_part(self, Vector3(_px * 0.022, 0.026, 0.0), Vector3(0.030, 0.094, 0.082))        # palm
	_part(self, Vector3(_px * 0.022, 0.082, 0.004), Vector3(0.042, 0.050, 0.060))      # cuff
	for k in 4:
		var long: float = [0.95, 1.05, 1.0, 0.82][k]
		var knuckle := Node3D.new()
		knuckle.position = Vector3(_px * 0.022, -0.014, -0.032 + k * 0.021)
		add_child(knuckle)
		_part(knuckle, Vector3(0, -0.020 * long, 0), Vector3(0.0195, 0.052 * long, 0.0195))
		var joint := Node3D.new()
		joint.position.y = -0.040 * long
		knuckle.add_child(joint)
		_part(joint, Vector3(0, -0.018 * long, 0), Vector3(0.0175, 0.050 * long, 0.0175))
		_knuckles.append(knuckle)
		_joints.append(joint)
		if k == 0:
			tip = Node3D.new()
			tip.position.y = -0.043 * long
			joint.add_child(tip)
	_thumb = Node3D.new()
	_thumb.position = Vector3(_px * 0.014, 0.034, -0.034)
	add_child(_thumb)
	_part(_thumb, Vector3(0, -0.028, 0), Vector3(0.023, 0.068, 0.023))
	_thumb_open = Quaternion(Vector3.DOWN, Vector3(-_px * 0.25, -0.75, -0.65).normalized())
	_thumb_shut = Quaternion(Vector3.DOWN, Vector3(-_px * 0.75, -0.62, -0.10).normalized())
	curl(0.0, 0.0)


static func _materials() -> void:
	if _solid: return
	_solid = StandardMaterial3D.new()
	# Bright on purpose: the first PSVR2 player could not find dark gloves against a dark dash.
	_solid.albedo_color = Color(1.0, 0.52, 0.10)
	_solid.emission_enabled = true
	_solid.emission = Color(1.0, 0.45, 0.05)
	_solid.emission_energy_multiplier = 0.30
	_solid.roughness = 0.85
	_ghost = _solid.duplicate()
	_ghost.albedo_color = Color(0.80, 0.86, 0.95, 0.42)
	_ghost.emission = Color(0.55, 0.65, 0.80)
	_ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	_mesh = CapsuleMesh.new()
	_mesh.radius = 0.5
	_mesh.height = 2.0
	_mesh.radial_segments = 12
	_mesh.rings = 4


func _part(parent: Node3D, at: Vector3, size: Vector3) -> void:
	var m := MeshInstance3D.new()
	m.mesh = _mesh
	m.material_override = _solid
	m.layers = LAYER
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.transform = Transform3D(Basis.from_scale(Vector3(size.x, size.y * 0.5, size.z)), at)
	parent.add_child(m)
	_parts.append(m)


func set_faded(on: bool) -> void:
	if on == faded: return
	faded = on
	for p in _parts: p.material_override = _ghost if on else _solid


## 0 = open, 1 = fist. The first finger can close on its own (trigger).
func curl(fist: float, first: float) -> void:
	var now := Vector2(fist, -1.0 if pointing else first)
	if now.distance_squared_to(_curl) < 0.0001: return
	_curl = now
	for k in 4:
		var c := fist if k > 0 else 0.0 if pointing else maxf(fist, first)
		_knuckles[k].rotation.z = -_px * lerpf(0.16, 1.45, c)
		_joints[k].rotation.z = -_px * lerpf(0.18, 1.75, c)
	_thumb.quaternion = _thumb_open.slerp(_thumb_shut, fist)
