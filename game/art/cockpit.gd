class_name ArtCockpit
extends Node3D
## Right-hand-drive cockpit at true scale: ArtCockpit.new() is the automatic, ArtCockpit.new("celica") a manual coupe (five gears, see set_gate). Origin: on the ground at the centre of the car, forward -Z.
##
## Nodes (all under $Model)
##   Eye            driver's eye point: put the XR origin or flat camera so that the head rests here
##   SteeringWheel  pivot on the steering axis; use set_steer(), or turn it about its own Z
##   SpeedNeedle    moved by set_speed()
##   Selector, IndicatorStalk, WiperStalk
##   Screen         centre screen, 0.244 x 0.137 m, UV 0-1: use set_screen_texture() for the level cards
##   MirrorCentre, MirrorLeft, MirrorRight   glass only, facing +Z in their own space. See mirror_* below.
##   Cabin, Shell (bonnet, door skins, mirror housings, roof), Glass
## Manual only (no Selector): GearLever (pivot at its foot, child GearKnob), Gaiter (follows the lever by itself), Handbrake (child GripHandbrake),
##   PedalClutch, PedalBrake, PedalAccelerator (origin at the top hinge), RevNeedle. Turn them yourself or use set_lever, set_pedals, set_handbrake, set_revs.
const LAYER := 1 << 18                      ## render layer 19, "cockpit"
const MIRROR := {                           ## glass size in metres, and curve radius (0 = flat)
	"Centre": {"size": Vector2(0.226, 0.056), "radius": 0.0},
	"Left": {"size": Vector2(0.186, 0.122), "radius": 1.4},
	"Right": {"size": Vector2(0.186, 0.122), "radius": 1.4},
}
const WHEEL_TURN := 200.0                   ## degrees of wheel turn at full steer (kept low so arms never cross in VR)
const TRIM := {"seatmid": Color(0.40, 0.40, 0.41), "trimcloth": Color(0.20, 0.203, 0.21), "liner": Color(0.60, 0.60, 0.58), "deep": Color(0.30, 0.305, 0.315), "satin": Color(0.66, 0.67, 0.68), "soft": Color(0.245, 0.25, 0.26), "hard": Color(0.205, 0.208, 0.216), "fabric": Color(0.12, 0.12, 0.125), "leather": Color(0.050, 0.050, 0.053), "leather2": Color(0.060, 0.060, 0.063)}
const GATES := {   ## knob offset in metres, x right, z back. "5r": five gears, reverse where sixth would be; "6": six gears, reverse left of first
	"5r": {"1": Vector2(-0.042, -0.050), "2": Vector2(-0.042, 0.050), "3": Vector2(0, -0.050), "4": Vector2(0, 0.050), "5": Vector2(0.042, -0.050), "R": Vector2(0.042, 0.050), "N": Vector2.ZERO},
	"6": {"R": Vector2(-0.084, -0.050), "1": Vector2(-0.042, -0.050), "2": Vector2(-0.042, 0.050), "3": Vector2(0, -0.050), "4": Vector2(0, 0.050), "5": Vector2(0.042, -0.050), "6": Vector2(0.042, 0.050), "N": Vector2.ZERO}}
static var GATE: Dictionary = GATES["5r"]   ## the gate in use, see set_gate()
const KNOB := 0.24                          ## knob height above the pivot
const MAX_RPM := 8000.0
var kind := "automatic"
var manual := false
var paint := Color(0.03, 0.13, 0.32): set = set_paint
var model: Node3D
var _base := {}
var _mats := {}
var _speed := 0.0
var _digits: Label3D
var _gear: Label3D
var _arrows: Array[MeshInstance3D] = []
var _ind := 0
var _t := 0.0

static func _surface(name: String) -> Array:
	# colour, roughness, metal, specular, grain texture, repeats per metre, depth
	return {
		"soft": [Color(0.19, 0.195, 0.205), 0.75, 0.0, 0.35, "grain_n", 5.5, 0.9], "hard": [Color(0.18, 0.185, 0.195), 0.6, 0.0, 0.4, "grain_n", 8.0, 0.55],
		"liner": [Color(0.70, 0.69, 0.66), 0.95, 0.0, 0.2, "weave_n", 14.0, 0.35], "fabric": [Color(0.17, 0.175, 0.19), 0.95, 0.0, 0.2, "weave_n", 9.0, 1.0],
		"seatmid": [Color(0.32, 0.34, 0.37), 0.95, 0.0, 0.2, "cloth_n", 5.0, 1.0], "trimcloth": [Color(0.33, 0.35, 0.38), 0.92, 0.0, 0.25, "cloth_n", 5.0, 0.8],
		"leather": [Color(0.115, 0.115, 0.12), 0.48, 0.0, 0.45, "grain_n", 9.0, 0.8], "leather2": [Color(0.095, 0.095, 0.10), 0.62, 0.0, 0.4, "weave_n", 24.0, 0.9],
		"carpet": [Color(0.15, 0.15, 0.16), 1.0, 0.0, 0.1, "weave_n", 6.0, 1.4], "satin": [Color(0.60, 0.60, 0.59), 0.34, 1.0, 0.5, "", 1.0, 0.0],
		"black": [Color(0.035, 0.036, 0.04), 0.6, 0.0, 0.3, "", 1.0, 0.0], "gloss": [Color(0.045, 0.047, 0.052), 0.16, 0.0, 0.5, "", 1.0, 0.0],
		"silver": [Color(0.50, 0.51, 0.525), 0.36, 0.25, 0.6, "grain_n", 12.0, 0.12], "chrome": [Color(0.88, 0.89, 0.91), 0.2, 0.3, 0.8, "", 1.0, 0.0],
		"deep": [Color(0.23, 0.235, 0.245), 0.42, 0.0, 0.5, "grain_n", 10.0, 0.2],
		"rubber": [Color(0.10, 0.10, 0.105), 0.85, 0.0, 0.25, "grain_n", 14.0, 0.5], "thread": [Color(0.72, 0.72, 0.70), 0.9, 0.0, 0.2, "", 1.0, 0.0],
		"belt": [Color(0.12, 0.12, 0.13), 0.7, 0.0, 0.35, "weave_n", 40.0, 0.8], "red": [Color(0.75, 0.05, 0.03), 0.5, 0.0, 0.4, "", 1.0, 0.0],
		"lamp": [Color(0.85, 0.85, 0.82), 0.3, 0.0, 0.5, "", 1.0, 0.0],
	}.get(name, [Color(0.15, 0.15, 0.16), 0.6, 0.0, 0.4, "", 1.0, 0.0])

func _init(k := "automatic") -> void:
	name = "Cockpit"; kind = k; manual = k == "celica"
	if manual: paint = Color("#9c1418")
	var ps: PackedScene = Art.res("models/celica_cockpit.glb" if manual else "models/cockpit.glb")
	if ps == null: return
	model = ps.instantiate(); model.name = "Model"; add_child(model)
	if manual: _real_shell()
	if not manual: var mc := model.get_node("MirrorCentre") as Node3D; mc.rotate_object_local(Vector3.RIGHT, deg_to_rad(-1.8)); mc.translate_object_local(Vector3(0, 0, 0.0015))    # horizon across the middle of the glass
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		_base[m.name] = m.transform; m.layers = (LAYER | 1) if m.name == &"Shell" else LAYER; m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		for i in m.mesh.get_surface_count():
			var n := m.mesh.surface_get_material(i).resource_name if m.mesh.surface_get_material(i) else ""
			m.set_surface_override_material(i, _material(n, ("celica_wheel_ao" if manual else "wheel_ao") if m.name == &"SteeringWheel" else (("celica_ao" if manual else "cabin_ao") if m.name == &"Cabin" else "")))
	for n in ["Decals", "Glass", "Cluster", "Screen", "SpeedNeedle"] + (["RevNeedle"] if manual else []): _node(n).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var proxy := model.get_node_or_null("CabinShadow") as MeshInstance3D   # light stand-in, so shadows stay cheap
	if proxy: proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY; _node("Cabin").cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dials()
	set_speed(0.0); set_gear("P"); set_revs(0.0); set_paint(paint); set_gate("5r")

## Bonnet, mirror housings and wing of the outside model in place of our own shapes (node ShellOwn, kept so that deleting celica_shell.glb does no harm).
## They are on the cockpit layer only: no mirror draws them, so the wing never hides traffic behind.
func _real_shell() -> void:
	if not ResourceLoader.exists("res://art/models/celica_shell.glb"): return
	var n := (load("res://art/models/celica_shell.glb") as PackedScene).instantiate(); model.get_node("ShellOwn").free()
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		m.owner = null; m.get_parent().remove_child(m); model.add_child(m); m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.free()

func _node(n: String) -> MeshInstance3D: return model.get_node(n)

func _material(n: String, ao: String) -> Material:
	var key := n + ao
	if _mats.has(key): return _mats[key]
	var m: Material
	match n:
		"paint":
			var s := StandardMaterial3D.new(); s.roughness = 0.22; s.metallic = 0.35; s.clearcoat_enabled = false; m = s
		"decal":
			var s := ShaderMaterial.new(); s.shader = Art.res("shaders/decal.gdshader"); s.set_shader_parameter("ink", Art.tex("decals")); s.render_priority = 1; m = s
		"pattern":
			var s := StandardMaterial3D.new(); s.albedo_texture = Art.tex("celica"); s.roughness = 0.35; s.emission_enabled = true; s.emission_texture = Art.tex("celica"); s.emission_energy_multiplier = 0.25; m = s
		"cluster", "screen":
			var s := StandardMaterial3D.new(); s.albedo_color = Color(0.02, 0.02, 0.02); s.roughness = 0.2; s.metallic_specular = 0.12; s.emission_enabled = true; s.emission_texture = Art.tex("celica" if manual and n == "cluster" else n); s.emission_energy_multiplier = 0.95; m = s
		"needle":
			var s := StandardMaterial3D.new(); s.albedo_color = Color(1.0, 0.18, 0.05); s.emission_enabled = true; s.emission = Color(1.0, 0.16, 0.04); s.emission_energy_multiplier = 0.9; m = s
		"mirror":
			var s := StandardMaterial3D.new(); s.metallic = 1.0; s.roughness = 0.03; s.albedo_color = Color(0.85, 0.88, 0.9); m = s
		"glass":
			var s := ShaderMaterial.new(); s.shader = Art.res("shaders/glass.gdshader"); m = s
		_:
			var d: Array = _surface(n)
			if manual and TRIM.has(n): d[0] = TRIM[n]
			var s := ShaderMaterial.new(); s.shader = Art.res("shaders/cabin.gdshader")
			s.set_shader_parameter("colour", d[0]); s.set_shader_parameter("rough", d[1]); s.set_shader_parameter("metal", d[2]); s.set_shader_parameter("spec", d[3])
			if d[4] != "": s.set_shader_parameter("grain", Art.tex(d[4])); s.set_shader_parameter("grain_scale", d[5]); s.set_shader_parameter("grain_depth", d[6])
			else: s.set_shader_parameter("grain_depth", 0.0)
			if ao != "": s.set_shader_parameter("daylight", Art.tex(ao))
			m = s
	_mats[key] = m; return m

func _dials() -> void:
	var c := _node("Cluster")
	var frame := Node3D.new(); frame.name = "ClusterFrame"; model.add_child(frame)
	frame.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-20.0)), Vector3(0.37, 0.7715 if manual else 0.8915, -0.617))
	_digits = _label(frame, Vector3(0, -0.0245, 0.0012), 0.017); _digits.name = "SpeedDigits"
	_gear = _label(frame, Vector3(-0.107, -0.011, 0.0012), 0.030); _gear.name = "GearLetter"
	if manual: _digits.visible = false; _gear.visible = false
	for s in [-1, 1]:
		var q := MeshInstance3D.new(); var p := QuadMesh.new(); p.size = Vector2(0.0165, 0.0165); q.mesh = p; q.name = "ArrowLeft" if s < 0 else "ArrowRight"
		q.position = Vector3((0.0597 if manual else 0.0735) * s, 0.0455 if manual else 0.0475, 0.0012); q.layers = LAYER; q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_texture = Art.tex("decals")
		m.uv1_scale = Vector3(0.125, 0.125, 1); m.uv1_offset = Vector3(0.125 if s < 0 else 0.25, 0.25, 0); m.albedo_color = Color(0.10, 0.13, 0.11); q.material_override = m
		frame.add_child(q); _arrows.append(q)
	c.visible = true

func _label(p: Node3D, at: Vector3, h: float) -> Label3D:
	var l := Label3D.new(); l.font_size = 96; l.pixel_size = h / 70.0; l.outline_size = 0; l.position = at; l.layers = LAYER; l.modulate = Color(0.95, 0.97, 1.0); l.shaded = false; l.double_sided = false; l.render_priority = 2
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC; p.add_child(l); return l

func _process(dt: float) -> void:
	if manual and model: gaiter_follow()
	_t += dt
	var on := fmod(_t, 0.72) < 0.38
	for i in _arrows.size():
		var lit: bool = on and _ind != 0 and (_ind > 0) == (i == 1)
		(_arrows[i].material_override as StandardMaterial3D).albedo_color = Color(0.15, 1.0, 0.35) if lit else Color(0.10, 0.13, 0.11)

## Speed in mph: moves the needle (0-120, manual 0-140) and the digits.
func set_speed(mph: float) -> void:
	_speed = clampf(absf(mph), 0.0, 142.0 if manual else 122.0); if model == null: return
	_node("SpeedNeedle").transform = (_base[&"SpeedNeedle"] as Transform3D) * Transform3D(Basis(Vector3.BACK, deg_to_rad(130.0 - _speed * 260.0 / (140.0 if manual else 120.0))), Vector3.ZERO)
	_digits.text = str(roundi(_speed))
## Steer from -1 (full left) to 1 (full right).
func set_steer(s: float) -> void: set_wheel_angle(clampf(s, -1.0, 1.0) * WHEEL_TURN)
## Wheel angle in degrees, clockwise (right) positive.
func set_wheel_angle(deg: float) -> void:
	if model: _node("SteeringWheel").transform = (_base[&"SteeringWheel"] as Transform3D) * Transform3D(Basis(Vector3.BACK, deg_to_rad(-deg)), Vector3.ZERO)
## -1 left, 0 off, 1 right. The arrow blinks by itself and the stalk moves.
func set_indicator(dir: int) -> void:
	if dir != _ind: _t = 0.0
	_ind = signi(dir)
	if model: _node("IndicatorStalk").transform = (_base[&"IndicatorStalk"] as Transform3D) * Transform3D(Basis(Vector3.BACK, deg_to_rad(-7.0 * _ind)), Vector3.ZERO)
func is_indicator_lit() -> bool: return _ind != 0 and fmod(_t, 0.72) < 0.38
## "P", "R", "N" or "D"
func set_gear(g: String) -> void:
	if model == null: return
	_gear.text = g
	if manual: return
	_node("Selector").transform = (_base[&"Selector"] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(0, 0, {"P": -0.024, "R": -0.008, "N": 0.008, "D": 0.024}.get(g, 0.0)))
func set_paint(c: Color) -> void:
	paint = c
	if _mats.has("paint"): (_mats["paint"] as StandardMaterial3D).albedo_color = c
func set_screen_texture(t: Texture2D) -> void:
	if model: ((_mats["screen"]) as StandardMaterial3D).emission_texture = t
func eye() -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(0.37, 1.085 if manual else 1.20, 0.10))

## Manual car. Revs 0-8000, red from 6800.
func set_revs(rpm: float) -> void:
	if manual and model: _node("RevNeedle").transform = (_base[&"RevNeedle"] as Transform3D) * Transform3D(Basis(Vector3.BACK, deg_to_rad(130.0 - clampf(rpm, 0.0, MAX_RPM + 100.0) * 260.0 / MAX_RPM)), Vector3.ZERO)
## "5r" (five gears, reverse right and back) or "6" (six gears, reverse left and forward): the pattern on the knob and the places in GATE.
func set_gate(k: String) -> void:
	if not manual or model == null or not GATES.has(k): return
	GATE = GATES[k]; (_mats["pattern"] as StandardMaterial3D).uv1_offset = Vector3(0, -0.5 if k == "5r" else 0.0, 0)
## Knob offset from neutral in metres: x right, z back. See GATE for the places.
func set_lever(x: float, z: float) -> void:
	if not manual or model == null: return
	var y := Vector3(x, sqrt(KNOB * KNOB - x * x - z * z), z) / KNOB; var r := Vector3.RIGHT.slide(y).normalized()
	_node("GearLever").basis = Basis(r, y, r.cross(y)); gaiter_follow()
## The leather boot leans with the lever while its foot stays on the console, which is above the pivot (hence 1.53).
func gaiter_follow() -> void:
	var y := _node("GearLever").basis.y; y *= 1.53 / maxf(y.y, 0.3); y.y = 1.0; var b := Basis(Vector3.RIGHT, y, Vector3.BACK)
	if not _node("Gaiter").basis.is_equal_approx(b): _node("Gaiter").basis = b
## Pedals from 0 (up) to 1 (floor).
func set_pedals(clutch: float, brake: float, accelerator: float) -> void:
	if not manual or model == null: return
	for p: Array in [["PedalClutch", clutch, 22.0], ["PedalBrake", brake, 14.0], ["PedalAccelerator", accelerator, 16.0]]: _node(p[0]).basis = Basis(Vector3.RIGHT, deg_to_rad(clampf(p[1], 0.0, 1.0) * float(p[2])))
## 0 off (lying down), 1 fully on.
func set_handbrake(on: float) -> void:
	if manual and model: _node("Handbrake").basis = Basis(Vector3.RIGHT, deg_to_rad(28.0 * clampf(on, 0.0, 1.0)))

## Mirrors. which = "Centre", "Left" or "Right".
## 1. Make a SubViewport whose aspect is mirror_aspect(which), with a Camera3D in it (cull mask without layer 19 is faster).
## 2. mirror_show(which, viewport.get_texture())
## 3. Before each mirror render: mirror_aim(which, camera, head position in world space).
func mirror_glass(which: String) -> MeshInstance3D: return _node("Mirror" + which) if model else null
func mirror_aspect(which: String) -> float: return MIRROR[which].size.x / MIRROR[which].size.y
func mirror_show(which: String, t: Texture2D) -> void:
	if model == null: return
	var m := ShaderMaterial.new(); m.shader = Art.res("shaders/mirror.gdshader"); m.set_shader_parameter("view", t); mirror_glass(which).set_surface_override_material(0, m)
## Places the camera at the reflected eye, looking out through the glass. Door mirrors are gently convex, like real ones.
func mirror_aim(which: String, cam: Camera3D, head: Vector3, far := 400.0) -> void:
	if model == null: return
	var g := mirror_glass(which).global_transform.orthonormalized(); var e := g.affine_inverse() * head; var d := maxf(e.z, 0.05); var r: float = MIRROR[which].radius
	var k := 1.0 if r <= 0.0 else 1.0 / (1.0 + 2.0 * d / r); var v := Vector3(e.x, e.y, -d) * k          # virtual eye behind the glass
	cam.global_transform = Transform3D(Basis(-g.basis.x, g.basis.y, -g.basis.z), g * v); cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.set_frustum(MIRROR[which].size.y, Vector2(v.x, -v.y), d * k, far)
