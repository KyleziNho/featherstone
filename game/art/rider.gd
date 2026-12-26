class_name ArtRider
extends Node3D
## A cyclist or motorcyclist for the traffic. Origin on the ground at its centre, forward -Z. Same calls as ArtVehicle, plus
## glance(), set_arm() and set_lean(). It pedals, leans, looks and puts a foot down by itself from roll().
const INFO := {   ## length, width, height, wheel radius, distance between axles (same order as ArtVehicle.INFO)
	"cyclist": [1.75, 0.62, 1.78, 0.34, 1.04], "cyclist_hivis": [1.75, 0.62, 1.78, 0.34, 1.04], "cyclist_unlit": [1.75, 0.62, 1.76, 0.34, 1.04],
	"motorbike": [1.91, 0.75, 1.75, 0.305, 1.30], "motorbike_large": [2.18, 0.89, 1.80, 0.33, 1.52]}
const LOD_FAR := [14.0, 45.0, 420.0]
const RIG := {
	"bicycle": {"front_axle": Vector2(0.34, -0.52), "rear_axle": Vector2(0.34, 0.52), "fork": Vector2(0.34, -0.473), "rake": 0.314, "crank": Vector2(0.285, 0.085), "crank_r": 0.17, "foot_x": 0.125, "ankle": Vector2(0.10, 0.13),
		"hip": Vector3(0.09, 1.03, 0.26), "shoulder": Vector3(0.185, 1.42, -0.02), "grip": Vector3(0.27, 1.055, -0.245), "ground": Vector3(-0.30, 0.088, -0.02), "shift": Vector3(0, -0.09, -0.17), "leg_len": Vector2(0.44, 0.43), "arm_len": Vector2(0.30, 0.27)},
	"motorbike": {"front_axle": Vector2(0.305, -0.66), "rear_axle": Vector2(0.305, 0.64), "fork": Vector2(0.305, -0.585), "rake": 0.454, "crank": Vector2(0.33, 0.06), "crank_r": 0.0, "foot_x": 0.20, "ankle": Vector2(0.10, 0.12),
		"hip": Vector3(0.10, 0.88, 0.24), "shoulder": Vector3(0.205, 1.35, 0.14), "grip": Vector3(0.30, 1.06, -0.12), "ground": Vector3(-0.36, 0.10, 0.06), "shift": Vector3(-0.02, -0.02, -0.04), "leg_len": Vector2(0.44, 0.43), "arm_len": Vector2(0.30, 0.27)},
	"motorbike_large": {"front_axle": Vector2(0.33, -0.77), "rear_axle": Vector2(0.33, 0.75), "fork": Vector2(0.33, -0.695), "rake": 0.454, "crank": Vector2(0.36, 0.06), "crank_r": 0.0, "foot_x": 0.22, "ankle": Vector2(0.10, 0.12),
		"hip": Vector3(0.10, 0.93, 0.22), "shoulder": Vector3(0.205, 1.40, 0.13), "grip": Vector3(0.34, 1.17, -0.16), "ground": Vector3(-0.38, 0.10, 0.04), "shift": Vector3(-0.03, -0.03, -0.06), "leg_len": Vector2(0.45, 0.44), "arm_len": Vector2(0.30, 0.27)}}
const COATS := [Color("#7a2a2a"), Color("#2c4a78"), Color("#3f4247"), Color("#355540"), Color("#8a7a62"), Color("#5a3f66")]
const FRAMES := [Color("#1c1d20"), Color("#a3201f"), Color("#1f4f8f"), Color("#d8d9d6"), Color("#2f6b4f")]
static var _meshes := {}
static var _mats := {}
var kind := "cyclist"
var length := 1.74
var width := 0.62
var bicycle := true
var _parts: Array[MeshInstance3D] = []
var _motion := Vector4.ZERO      ## wheel, crank, steer, lean
var _pose := Vector4.ZERO        ## arm, look, foot
var _lamps := Vector4.ZERO       ## front, rear, left, right
var _lights := true
var _brake := false
var _ind := 0
var _arm := 0
var _look := 0.0
var _hold := 0.0
var _t := 0.0
var _went := 0.0
var _v := 0.0
var _still := 1.0
var _lean_by_hand := NAN
var _wobble := 0.0

static func mesh(k: String, lod: int) -> Mesh:
	if _meshes.is_empty():
		var ps := Art.res("models/riders.glb") as PackedScene
		if ps == null: return null
		var n := ps.instantiate()
		for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false): _meshes[str(m.name)] = m.mesh
		n.free()
	return _meshes.get("%s_%d" % [k, lod])

static func material(k: String) -> ShaderMaterial:
	if not _mats.has(k):
		var m := ShaderMaterial.new(); m.shader = Art.res("shaders/rider.gdshader")
		for p: String in RIG[k]: m.set_shader_parameter(p, RIG[k][p])
		_mats[k] = m
	return _mats[k]

func setup(k: String, colour := Color(0, 0, 0, 0), seed := -1) -> ArtRider:
	kind = k if INFO.has(k) else "cyclist"; length = INFO[kind][0]; width = INFO[kind][1]; name = kind.capitalize(); bicycle = kind.begins_with("cyclist")
	var base := "bicycle" if bicycle else kind
	var n := seed if seed >= 0 else randi() % 1000
	for i in 3:
		var me := mesh(base, i); var mi := MeshInstance3D.new()
		if me == null:
			if i > 0: break
			var b := BoxMesh.new(); b.size = Vector3(width * 0.7, INFO[kind][2], length); mi.mesh = b; mi.position.y = b.size.y / 2.0; add_child(mi); set_process(false); return self
		mi.mesh = me; mi.material_override = material(base); mi.visibility_range_begin = 0.0 if i == 0 else LOD_FAR[i - 1]; mi.visibility_range_end = LOD_FAR[i]
		mi.custom_aabb = AABB(Vector3(-1.1, -0.1, -1.3), Vector3(2.2, 2.0, 2.6))    # room for an arm signal and a lean
		if i == 2: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; mi.name = "LOD%d" % i; add_child(mi); _parts.append(mi)
	_col(&"paint", colour if colour.a > 0.0 else FRAMES[n % FRAMES.size()])
	_col(&"legs", [Color("#23283a"), Color("#33343a"), Color("#4a4438")][n % 3] if bicycle else Color("#1b1c20"))
	var hivis := kind == "cyclist_hivis" 
	_col(&"coat", Color("#d6f01e") if hivis else COATS[(n / 3) % COATS.size()] if bicycle else [Color("#1d1e22"), Color("#2a2c31"), Color("#5b1f1f")][n % 3])
	_col(&"hat", [Color("#e8e8e4"), Color("#c23a2b"), Color("#22252a")][(n / 2) % 3] if kind != "motorbike_large" else Color("#d9dad8"))
	_lights = kind != "cyclist_unlit"
	_put(&"kit", Vector4(0.0 if kind == "cyclist_unlit" else 1.0, 1.0 if _lights else 0.0, 1.0 if hivis else 0.0, 1.0 if bicycle and n % 2 == 0 else 0.0))
	_wobble = n * 1.7; _pose.z = 1.0; _lamp(); _push(); return self

func _put(p: StringName, v: Variant) -> void:
	for m in _parts: m.set_instance_shader_parameter(p, v)
func _col(p: StringName, c: Color) -> void: var l := c.srgb_to_linear(); _put(p, Vector3(l.r, l.g, l.b))
## Frame or tank colour.
func set_colour(c: Color) -> void: _col(&"paint", c)
## Jacket colour.
func set_coat(c: Color) -> void: _col(&"coat", c)
func set_brake(on: bool) -> void: if on != _brake: _brake = on; _lamp()
func set_reverse(_on: bool) -> void: pass
## Front and rear lamps. On from the start, except cyclist_unlit, which has none fitted.
func set_headlights(on: bool) -> void: _lights = on and kind != "cyclist_unlit"; _lamp()
## -1 left, 0 off, 1 right. Motorbikes blink. A cyclist holds that arm out, and puts it back on the bar while turning.
func set_indicator(dir: int) -> void:
	if bicycle: set_arm(dir); return
	if dir != _ind: _ind = dir; _t = 0.0; _lamp()
func set_arm(dir: int) -> void: _arm = clampi(dir, -1, 1)
## A look over the shoulder, -1 left or 1 right, held for a moment.
func glance(dir: int, hold := 0.55) -> void: _look = clampf(dir, -1, 1); _hold = hold + 0.25
## Lean in radians, right positive. Leave it out and roll() works it out from speed and steering. NAN gives it back to roll().
func set_lean(rad := NAN) -> void: _lean_by_hand = rad
## Every frame: metres travelled since the last call and the front wheel angle in radians (right positive), as for ArtVehicle.
func roll(metres: float, steer := 0.0) -> void:
	_went += metres; _motion.x = fmod(_motion.x + metres / float(INFO[kind][3]), TAU); _motion.z = clampf(steer, -0.7, 0.7)

func _lamp() -> void:
	var blink := _ind != 0 and fmod(_t, 0.72) < 0.38
	var l := Vector4(1.0 if _lights else 0.0, 0.0 if not _lights else 0.45 if not bicycle else 0.9, 1.0 if blink and _ind != 1 else 0.0, 1.0 if blink and _ind > 0 else 0.0)
	if _brake and not bicycle: l.y = 1.6
	if l != _lamps: _lamps = l; _put(&"lamps", l)

func _push() -> void: _put(&"motion", _motion); _put(&"pose", _pose)

func _process(dt: float) -> void:
	if dt <= 0.0: return
	var v := _went / dt
	var a := (v - _v) / dt
	_went = 0.0
	_v = lerpf(_v, v, minf(1.0, dt * 8.0))
	_still = _still + dt if absf(v) < 0.12 else 0.0
	if _ind != 0: _t += dt; _lamp()
	var was := _motion; var pw := _pose
	# Pedals turn unless the rider is slowing or stopped.
	if bicycle and v > 0.2 and not _brake and a > -0.6: _motion.y = fmod(_motion.y + v * dt / float(INFO[kind][3]) * 0.45, TAU)
	var lean: float = _lean_by_hand
	if is_nan(lean):
		lean = clampf(atan(_v * _v * tan(_motion.z) / float(INFO[kind][4]) / 9.81), -0.55, 0.55)
		if bicycle and _v > 0.2: _wobble += dt; lean += sin(_wobble * 3.1) * 0.035 * clampf(1.6 - _v * 0.35, 0.15, 1.0)
	lean = lerpf(lean, -0.09 if bicycle else -0.07, _pose.z)
	_motion.w = lerpf(_motion.w, lean, minf(1.0, dt * 6.0))
	_pose.z = move_toward(_pose.z, 1.0 if _still > 0.15 else 0.0, dt * 3.0)
	_pose.x = move_toward(_pose.x, float(_arm) if absf(_motion.z) < 0.16 else 0.0, dt * 3.2)
	_hold = maxf(0.0, _hold - dt)
	_pose.y = move_toward(_pose.y, _look if _hold > 0.0 else 0.0, dt * 4.5)
	if _motion != was: _put(&"motion", _motion)
	if _pose != pw: _put(&"pose", _pose)
