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
##   Manual car: MirrorCentre carries MirrorCentreHousing; MirrorSwitch and MirrorPad (door) with touch points, +Z towards the driver; Column, TiltLever/Grip
##   Cabin, Shell (bonnet, door skins, mirror housings, roof), Glass
## Manual only (no Selector): GearLever (pivot at its foot, child GearKnob), Gaiter (follows the lever by itself), Handbrake (child GripHandbrake),
##   PedalClutch, PedalBrake, PedalAccelerator (origin at the top hinge), RevNeedle. Turn them yourself or use set_lever, set_pedals, set_handbrake, set_revs.
const LAYER := 1 << 18                      ## render layer 19, "cockpit"
const MIRROR := {                           ## glass size in metres, and curve radius (0 = flat)
	"Centre": {"size": Vector2(0.226, 0.056), "radius": 0.0},
	"Left": {"size": Vector2(0.186, 0.122), "radius": 1.4},
	"Right": {"size": Vector2(0.186, 0.122), "radius": 1.4},
}
const CENTRE_GLASS := Vector2(0.248, 0.060)  ## middle mirror glass of the manual car
const DOOR_GLASS := Vector2(0.168, 0.095)   ## door mirror glass of the manual car
const MIRROR_RANGE := {"Centre": Vector2(30, 20), "Left": Vector2(14, 12), "Right": Vector2(14, 12)}   ## most degrees of yaw and pitch from the starting position
const COLUMN_MIN := Vector3(-0.03, -0.02, -4.0)   ## height m, reach m (towards the driver), tilt degrees (wheel facing up)
const COLUMN_MAX := Vector3(0.03, 0.04, 4.0)
const MIRROR_ONLY := 1 << 17                ## render layer 18: drawn in mirrors, never for the driver
const HEADROOM := 3.0                       ## mirror pictures are stored this much darker, so that the sky does not burn out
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
var _turn := {}
var _col := Transform3D.IDENTITY
var _col_set := Vector3.ZERO
var _wheel := 0.0
var _side := 0
static var _mirror_air := {}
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
	if manual: paint = Color("#5c5e60")
	var ps: PackedScene = Art.res("models/celica_cockpit.glb" if manual else "models/cockpit.glb")
	if ps == null: return
	model = ps.instantiate(); model.name = "Model"; add_child(model)
	if manual: _real_shell(); _name_points()
	if not manual: var mc := model.get_node("MirrorCentre") as Node3D; mc.rotate_object_local(Vector3.RIGHT, deg_to_rad(-1.8)); mc.translate_object_local(Vector3(0, 0, 0.0015))    # horizon across the middle of the glass
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		_base[m.name] = m.transform; m.layers = (LAYER | 1) if m.name == &"Shell" and not model.has_node("Flank") else (MIRROR_ONLY if m.name in [&"MirrorCabin", &"Flank"] else LAYER); m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		for i in m.mesh.get_surface_count():
			var n := m.mesh.surface_get_material(i).resource_name if m.mesh.surface_get_material(i) else ""
			m.set_surface_override_material(i, _material(n, ("celica_wheel_ao" if manual else "wheel_ao") if m.name == &"SteeringWheel" else (("celica_ao" if manual else "cabin_ao") if m.name == &"Cabin" else ("shade" if m.name in [&"Column", &"TiltLever"] else ""))))
	var side := model.get_node_or_null("Flank") as MeshInstance3D    # seen edge-on in a door mirror, the sun's highlight on this paint breaks into black spots: leave that highlight out here
	if side:
		for i in side.mesh.get_surface_count():
			var sm := side.get_surface_override_material(i)
			if sm and sm == _mats.get("paint"):
				var sp := sm.duplicate() as StandardMaterial3D; sp.specular_mode = BaseMaterial3D.SPECULAR_DISABLED; _mats["paint_side"] = sp; side.set_surface_override_material(i, sp)
	for n in ["Decals", "Glass", "Cluster", "Screen", "SpeedNeedle"] + (["RevNeedle", "MirrorCabin", "MirrorCentre/MirrorCentreHousing", "MirrorLampLeft", "MirrorLampRight", "MirrorSwitchKnob", "MirrorPadKey"] if manual else []): _node(n).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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

func _name_points() -> void:      # node names have to differ in the model file
	for q in [["STouchLeft", "MirrorSwitch", "TouchLeft"], ["STouchOff", "MirrorSwitch", "TouchOff"], ["STouchRight", "MirrorSwitch", "TouchRight"], ["PTouchUp", "MirrorPad", "TouchUp"], ["PTouchDown", "MirrorPad", "TouchDown"], ["PTouchLeft", "MirrorPad", "TouchLeft"], ["PTouchRight", "MirrorPad", "TouchRight"]]: model.get_node(q[1] + "/" + q[0]).name = q[2]
func _shade() -> Texture2D:       # even half-light under the dashboard
	var i := Image.create(4, 4, false, Image.FORMAT_RGB8); i.fill(Color(0.42, 0.42, 0.42)); return ImageTexture.create_from_image(i)

func _material(n: String, ao: String) -> Material:
	var key := n + ao
	if _mats.has(key): return _mats[key]
	var m: Material
	match n:
		"paint":
			var s := StandardMaterial3D.new(); s.roughness = 0.30 if manual else 0.22; s.metallic = 0.20 if manual else 0.35; s.metallic_specular = 0.32 if manual else 0.5; s.clearcoat_enabled = false; m = s
		"decal":
			var s := ShaderMaterial.new(); s.shader = Art.res("shaders/decal.gdshader"); s.set_shader_parameter("ink", Art.tex("decals")); s.render_priority = 1; m = s
		"pattern":
			var s := StandardMaterial3D.new(); s.albedo_texture = Art.tex("celica"); s.roughness = 0.35; s.emission_enabled = true; s.emission_texture = Art.tex("celica"); s.emission_energy_multiplier = 0.25; m = s
		"cluster", "screen":
			var s := StandardMaterial3D.new(); s.albedo_color = Color(0.02, 0.02, 0.02); s.roughness = 0.2; s.metallic_specular = 0.12; s.emission_enabled = true; s.emission_texture = Art.tex("celica" if manual and n == "cluster" else n); s.emission_energy_multiplier = 0.95; m = s
		"needle":
			var s := StandardMaterial3D.new(); s.albedo_color = Color(1.0, 0.18, 0.05); s.emission_enabled = true; s.emission = Color(1.0, 0.16, 0.04); s.emission_energy_multiplier = 0.9; m = s
		"mark":
			var s := StandardMaterial3D.new(); s.albedo_color = Color(0.92, 0.94, 0.95); s.roughness = 0.6; s.emission_enabled = true; s.emission = Color(0.9, 0.95, 1.0); s.emission_energy_multiplier = 0.35; m = s
		"mlamp":
			var s := StandardMaterial3D.new(); s.albedo_color = Color(0.10, 0.07, 0.03); s.roughness = 0.35; m = s
		"mirrorcabin":
			var s := ShaderMaterial.new(); s.shader = Art.res("shaders/mirror_cabin.gdshader"); m = s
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
			if ao == "shade": s.set_shader_parameter("daylight", _shade())
			elif ao != "": s.set_shader_parameter("daylight", Art.tex(ao))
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
	_wheel = deg
	if model: _node("SteeringWheel").transform = _col * (_base[&"SteeringWheel"] as Transform3D) * Transform3D(Basis(Vector3.BACK, deg_to_rad(-deg)), Vector3.ZERO)
## -1 left, 0 off, 1 right. The arrow blinks by itself and the stalk moves.
func set_indicator(dir: int) -> void:
	if dir != _ind: _t = 0.0
	_ind = signi(dir)
	if model: _node("IndicatorStalk").transform = _col * (_base[&"IndicatorStalk"] as Transform3D) * Transform3D(Basis(Vector3.BACK, deg_to_rad(-7.0 * _ind)), Vector3.ZERO)
func is_indicator_lit() -> bool: return _ind != 0 and fmod(_t, 0.72) < 0.38
## "P", "R", "N" or "D"
func set_gear(g: String) -> void:
	if model == null: return
	_gear.text = g
	if manual: return
	_node("Selector").transform = (_base[&"Selector"] as Transform3D) * Transform3D(Basis.IDENTITY, Vector3(0, 0, {"P": -0.024, "R": -0.008, "N": 0.008, "D": 0.024}.get(g, 0.0)))
func set_paint(c: Color) -> void:
	paint = c
	for k in ["paint", "paint_side"]:
		if _mats.has(k): (_mats[k] as StandardMaterial3D).albedo_color = c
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
func mirror_size(which: String) -> Vector2: return (CENTRE_GLASS if which == "Centre" else DOOR_GLASS) if manual else MIRROR[which].size
func mirror_aspect(which: String) -> float: var s := mirror_size(which); return s.x / s.y
## What a well set mirror shows of our own car, in cockpit space. window: opening of the back window (left, bottom, width, height), a flat hole at window_z.
## flank: outermost line of the right side at the height of the horizon in a door mirror (the left side is its mirror image).
func mirror_view() -> Dictionary: return {"window": Rect2(-0.435, 0.979, 0.870, 0.222), "window_z": 1.43, "flank": PackedVector3Array([Vector3(0.759, 0.88, 0.5), Vector3(0.773, 0.88, 0.8), Vector3(0.783, 0.88, 1.1), Vector3(0.769, 0.88, 1.4), Vector3(0.724, 0.88, 1.7)])}
## The point a mirror turns about, in cockpit space: the ball joint for "Centre" (manual car), otherwise the glass itself.
func mirror_joint(which: String) -> Vector3: return (model.get_node("MirrorJoint") as Node3D).position if manual and which == "Centre" else (_base[StringName("Mirror" + which)] as Transform3D).origin
## Turns a mirror from its starting position: first yaw about the car's up axis (+ faces the car's right), then pitch about the glass's own X (+ faces up). Degrees.
func set_mirror(which: String, yaw: float, pitch: float) -> void:
	if model == null: return
	var m: Vector2 = MIRROR_RANGE[which]; var v := Vector2(clampf(yaw, -m.x, m.x), clampf(pitch, -m.y, m.y)); _turn[which] = v
	var b := _base[StringName("Mirror" + which)] as Transform3D; var j := mirror_joint(which); var q := Basis(Vector3.UP, deg_to_rad(v.x)) * b.basis * Basis(Vector3.RIGHT, deg_to_rad(-v.y))
	mirror_glass(which).transform = Transform3D(q, j + q * (b.basis.inverse() * (b.origin - j)))
func get_mirror(which: String) -> Vector2: return _turn.get(which, Vector2.ZERO)
## Mirror control on the driver's door (manual car): -1 left, 0 off, 1 right. Turns the selector and lights the lamp of that side.
func set_mirror_switch(side: int) -> void:
	_side = signi(side); if not manual or model == null: return
	_node("MirrorSwitchKnob").transform = (_base[&"MirrorSwitchKnob"] as Transform3D) * Transform3D(Basis(Vector3.BACK, deg_to_rad(-42.0 * _side)), Vector3.ZERO)
	for s in [-1, 1]:
		var l := StandardMaterial3D.new(); l.roughness = 0.35; l.albedo_color = Color(0.10, 0.07, 0.03)
		if s == _side: l.albedo_color = Color(1.0, 0.62, 0.12); l.emission_enabled = true; l.emission = Color(1.0, 0.55, 0.08); l.emission_energy_multiplier = 2.2
		_node("MirrorLampLeft" if s < 0 else "MirrorLampRight").set_surface_override_material(0, l)
func get_mirror_switch() -> int: return _side
## Tips the four-way pad: x right, y up, -1 to 1.
func set_mirror_pad(v: Vector2) -> void:
	if not manual or model == null: return
	v = v.limit_length(1.0); _node("MirrorPadKey").transform = (_base[&"MirrorPadKey"] as Transform3D) * Transform3D(Basis(Vector3.UP, deg_to_rad(7.0 * v.x)) * Basis(Vector3.RIGHT, deg_to_rad(-7.0 * v.y)), Vector3(0, 0, -0.0016 * v.length()))
## Steering column (manual car): height in metres, reach in metres towards the driver, tilt in degrees (+ turns the face of the wheel up). Wheel, stalks, cover and lever move together.
func set_column(height: float, reach: float, tilt: float) -> void:
	if not manual or model == null: return
	_col_set = Vector3(height, reach, tilt).clamp(COLUMN_MIN, COLUMN_MAX); var w := _base[&"SteeringWheel"] as Transform3D; var axis := w.basis.z.normalized(); var foot := w.origin - axis * 0.33
	_col = Transform3D(Basis.IDENTITY, Vector3.UP * _col_set.x + axis * _col_set.y + foot) * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-_col_set.z)), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -foot)
	set_wheel_angle(_wheel); set_indicator(_ind)
	for n in ["WiperStalk", "Column"]: _node(n).transform = _col * (_base[StringName(n)] as Transform3D)
	set_tilt_lever(_tilt)
func get_column() -> Vector3: return _col_set
var _tilt := 0.0
## Lever under the column: 0 locked, 1 open (pushed down).
func set_tilt_lever(open: float) -> void:
	_tilt = clampf(open, 0.0, 1.0)
	if manual and model: _node("TiltLever").transform = _col * (_base[&"TiltLever"] as Transform3D) * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(38.0 * _tilt)), Vector3.ZERO)
func mirror_show(which: String, t: Texture2D) -> void:
	if model == null: return
	var m := ShaderMaterial.new(); m.shader = Art.res("shaders/mirror.gdshader"); m.set_shader_parameter("view", t); mirror_glass(which).set_surface_override_material(0, m)
## The camera's own copy of the daylight, without the film-like colour curve: the driver's view adds that once for everything, the mirror picture included.
func _plain_air(cam: Camera3D) -> void:
	var e := cam.environment; if e != null: return
	var world := cam.get_world_3d(); var src: Environment = world.environment if world and world.environment else (world.fallback_environment if world else null)
	if src == null: return
	if not _mirror_air.has(src): var d := src.duplicate() as Environment; d.tonemap_mode = Environment.TONE_MAPPER_LINEAR; d.tonemap_exposure = 1.0 / HEADROOM; d.glow_enabled = false; d.adjustment_enabled = false; _mirror_air = {src: d}
	cam.environment = _mirror_air[src]
## The mirrors get a sun of their own with one near shadow instead of the main sun's set: shadows were nearly half the cost of a mirror picture.
## The main sun moves to the cockpit's layer, which mirror cameras leave out and every other camera has; its twin is on the layer that only mirrors draw.
static var _sun: DirectionalLight3D
static var _sun_wait := 0
static func mirror_sun(cam: Camera3D) -> void:
	if is_instance_valid(_sun) or cam.cull_mask & LAYER: return
	_sun_wait -= 1; if _sun_wait > 0: return
	_sun_wait = 60
	for l: DirectionalLight3D in cam.get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		if l.get_world_3d() != cam.get_world_3d() or not l.shadow_enabled or not l.visible: continue
		var t := l.duplicate(0) as DirectionalLight3D; for c in t.get_children(): t.remove_child(c); c.free()
		t.name = "MirrorSun"; t.transform = Transform3D.IDENTITY; t.layers = MIRROR_ONLY; t.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL; t.directional_shadow_max_distance = 45.0
		l.layers = LAYER; l.add_child(t); _sun = l; return
## Places the camera at the reflected eye, looking out through the glass. Door mirrors are gently convex, like real ones.
func mirror_aim(which: String, cam: Camera3D, head: Vector3, far := 400.0) -> void:
	if model == null: return
	_plain_air(cam); mirror_sun(cam); var mm := mirror_glass(which).get_surface_override_material(0) as ShaderMaterial
	if mm and cam.environment: mm.set_shader_parameter("gain", HEADROOM)
	var g := mirror_glass(which).global_transform.orthonormalized(); var e := g.affine_inverse() * head; var d := maxf(e.z, 0.05); var r: float = MIRROR[which].radius
	var k := 1.0 if r <= 0.0 else 1.0 / (1.0 + 2.0 * d / r); var v := Vector3(e.x, e.y, -d) * k          # virtual eye behind the glass
	cam.global_transform = Transform3D(Basis(-g.basis.x, g.basis.y, -g.basis.z), g * v); cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.set_frustum(mirror_size(which).y, Vector2(v.x, -v.y), d * k, far)
