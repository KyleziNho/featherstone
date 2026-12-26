class_name CarControls
extends Node3D
## Real controls for every "show me" question, on top of either cockpit, each with its standard symbol:
##   horn                       middle of the wheel
##   wash_front, wash_rear      right-hand stalk: pull towards you, push away
##   lights                     dial between the wheel and the driver's door
##   demist_front, demist_rear  two buttons in the middle of the dash, by the heater or the screen
##   hazard                     red triangle in the middle of the dash
##   window                     switch on the driver's door
## None of it depends on the gears, so it is the same in a manual and an automatic, and either hand can press
## anything. This is one common layout; cars differ. dash_hands.gd and hand_controls.gd find the hands, use() does the job.

const SHOW := ["horn", "wash_front", "wash_rear", "lights", "demist_front", "demist_rear", "window"]     ## ids the examiner can ask for
const IDS := ["", "demist_front", "demist_rear", "hazard", "window", "lights", "wash_front", "wash_rear", "horn"]     ## place in the shader's list
const TOGGLES := ["lights", "demist_front", "demist_rear", "hazard"]
const GROW := 0.014              ## a finger this far past a button's edge still presses it
const STAY := 0.018              ## and this much further once it is on it
const CLOSE := 0.13              ## a hand this near makes it glow softly
const WINDOW_TIME := 1.6
const DARK := Color(0.018, 0.019, 0.022)
const FACE := Color(0.035, 0.037, 0.042)
const WHITE := Color(0.80, 0.84, 0.88)
const RED := Color(0.85, 0.03, 0.02)
const GREEN := Color(0.06, 0.95, 0.20)
## Where each one goes, per cockpit: [centre in the car's space, tilt back, turn]. The wheel, right-hand stalk and
## dials are found by node, and what is drawn on them is placed in that node's own space. A new cockpit needs a line here.
const PLACES := {
	"automatic": {"demist": [Vector3(0, 0.7085, -0.4715), -15.0, 0.0], "hazard": [Vector3(0, 0.838, -0.4845), -8.0, 0.0], "lights": [Vector3(0.672, 0.790, -0.505), -14.0, -14.0], "window": [Vector3(0.690, 0.6885, -0.285), -72.0, 0.0],
		"horn": Vector3(0, -0.024, 0.0236), "disc": 0.0250, "lamp": Vector3(0.106, 0.0455, 0.0012), "arrows": Vector3(0.0735, 0.0475, 0.0016)},
	"celica": {"demist": [Vector3(0, 0.8024, -0.5096), -14.0, 0.0], "hazard": [Vector3(0, 0.8679, -0.5239), -14.0, 0.0], "lights": [Vector3(0.630, 0.806, -0.500), -8.0, -8.0], "window": [Vector3(0.702, 0.5685, -0.285), -72.0, 0.0],
		"horn": Vector3(0, -0.036, 0.0236), "disc": 0.0300, "lamp": Vector3(0.106, 0.0520, 0.0012), "arrows": Vector3(0.0597, 0.0455, 0.0016),
		"how": {"demist_front": "Button above the middle screen", "demist_rear": "Button above the middle screen"}},
	"plain": {"demist": [Vector3(0, 0.772, -0.398), -15.0, 0.0], "hazard": [Vector3(0, 0.842, -0.422), -8.0, 0.0], "lights": [Vector3(0.665, 0.790, -0.330), -14.0, -14.0], "window": [Vector3(0.700, 0.6925, -0.225), -72.0, 0.0],
		"horn": Vector3(0, 0, 0.0092), "disc": 0.0092, "lamp": Vector3(0.105, 0.042, 0.002), "arrows": Vector3(0.128, 0.004, 0.002)}}
const CODE := "shader_type spatial;
// COLOR = linear colour. UV2.x = which control, UV2.y = 0 body, 1 symbol, 2 lamp in a button, 3 dash tell-tale, 4 only when glowing.
uniform vec4 state[9];   // on, glow, metres pressed in
uniform vec3 axis[9];
varying flat vec4 s;
varying flat float kind;
void vertex() {
	int i = int(UV2.x + 0.5);
	s = state[i];
	kind = UV2.y;
	VERTEX -= axis[i] * s.z;
	NORMAL = normalize(NORMAL);
}
void fragment() {
	vec3 cyan = vec3(0.05, 0.55, 0.85);
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.85;
	SPECULAR = 0.12;
	if (kind < 0.5) EMISSION = COLOR.rgb * 0.45 + cyan * s.y * 0.38;
	else if (kind < 1.5) { ALBEDO = vec3(0.0); EMISSION = COLOR.rgb * 0.9 + cyan * s.y * 0.4; }
	else if (kind < 2.5) { ALBEDO = COLOR.rgb * 0.06; EMISSION = COLOR.rgb * s.x * 1.4; }
	else if (kind < 3.5) { ALBEDO = COLOR.rgb * 0.03; EMISSION = COLOR.rgb * mix(0.02, 1.5, s.x); }
	else { if (s.y < 0.02) discard; ALBEDO = vec3(0.0); EMISSION = cyan * s.y; }
}"

signal hazard_tick(on: bool)

var on := {}                     ## switched on: lights, demist_front, demist_rear, hazard
var spots := {}                  ## what a fingertip can press: id -> {t: face, +Z out, half: Vector2}
var touch_z := 1.0               ## metres in front of the face found by the last touch()
var hint := ""                   ## id that blinks until this is cleared
var window_open := 0.0           ## 0 shut .. 1 open
var glass := GlassFx.new()
var place := {}                  ## this cockpit's line of PLACES

var _window_to := 0.0
var _opened := false             ## open or on its way, so the next press completes "open and close"
var _near := {}                  ## id -> 0..1, set by the hands every frame
var _push := {}                  ## id -> metres
var _state := PackedVector4Array()
var _mat: ShaderMaterial
var _knob: Node3D
var _arrows: MeshInstance3D
var _t := 0.0
var _haz := 0.0
var _st: SurfaceTool
var _made: Array = []


func _init() -> void:
	name = "CarControls"
	_state.resize(IDS.size())
	var sh := Shader.new()
	sh.code = CODE
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	for id in IDS:
		_near[id] = 0.0
		_push[id] = 0.0
	add_child(glass)


# --- Building ---------------------------------------------------------------------

static func _tilt(p: Vector3, x: float, y := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(y)) * Basis(Vector3.RIGHT, deg_to_rad(x)), p)


func _begin() -> void:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)


func _end(parent: Node) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = _st.commit()
	i.material_override = _mat
	i.layers = Cockpit.LAYER
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(i)
	_made.append(i)
	return i


## A block whose front face is at t, going back by `deep`, its front edges cut at a slant.
func _block(t: Transform3D, size: Vector2, deep: float, c: Color, id := "", cut := 0.003, kind := 0) -> void:
	var tag := Vector2(IDS.find(id), kind)
	var h := size * 0.5
	var f := [Vector3(-h.x + cut, -h.y + cut, 0), Vector3(h.x - cut, -h.y + cut, 0), Vector3(h.x - cut, h.y - cut, 0), Vector3(-h.x + cut, h.y - cut, 0)]
	var m := [Vector3(-h.x, -h.y, -cut), Vector3(h.x, -h.y, -cut), Vector3(h.x, h.y, -cut), Vector3(-h.x, h.y, -cut)]
	_quad(t, f[0], f[1], f[2], f[3], c, tag)
	for i in 4:
		var j := (i + 1) % 4
		_quad(t, m[i], m[j], f[j], f[i], c * 1.6, tag)
		_quad(t, m[i] - Vector3(0, 0, deep), m[j] - Vector3(0, 0, deep), m[j], m[i], c, tag)


func _quad(t: Transform3D, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, tag: Vector2) -> void:
	var n := (t.basis * (b - a).cross(d - a)).normalized()
	for v in [a, c, b, a, d, c]:
		_st.set_color(col)
		_st.set_uv2(tag)
		_st.set_normal(n)
		_st.add_vertex(t * v)


func _sym(id: String, t: Transform3D, size: float, c := WHITE, kind := 1.0, tag_id := "-") -> void:
	Symbols.add(_st, Symbols.shapes(id), t.translated_local(Vector3(0, 0, 0.0009)), size, c, Vector2(IDS.find(id if tag_id == "-" else tag_id), kind))


static func _at(p: Array) -> Transform3D: return _tilt(p[0], p[1], p[2])


## Which line of PLACES this cockpit uses.
static func kind_of(cockpit: Cockpit) -> String:
	if cockpit.art == null: return "plain"
	var k := str(cockpit.art.get("kind"))
	return k if PLACES.has(k) else "automatic"


## Again when the cockpit is swapped: the old parts go, the switches stay as they were.
func setup(cockpit: Cockpit) -> void:
	for m in _made: if is_instance_valid(m): m.queue_free()
	_made.clear()
	_arrows = null
	var art := cockpit.art != null
	var kind := kind_of(cockpit)
	place = PLACES[kind]
	glass.build(kind)
	var axes := PackedVector3Array()
	axes.resize(IDS.size())
	_begin()
	# Two demister buttons under the heater dials. The lamp along the bottom lights when on.
	for i in 2:
		var id: String = ["demist_front", "demist_rear"][i]
		var t := _at(place.demist).translated_local(Vector3(-0.047 + i * 0.094, 0, 0))
		_block(t, Vector2(0.084, 0.044), 0.030, FACE, id)
		_sym(id, t.translated_local(Vector3(0, 0.0030, 0)), 0.038)
		_block(t.translated_local(Vector3(0, -0.0180, 0.0008)), Vector2(0.046, 0.0045), 0.001, Color(1.0, 0.46, 0.04), id, 0.0004, 2)
		_spot(id, t, Vector2(0.042, 0.022))
	# Hazard lights.
	var h := _at(place.hazard)
	_block(h, Vector2(0.040, 0.038), 0.022 if art else 0.05, FACE, "hazard")
	_sym("hazard", h, 0.027, RED)
	_spot("hazard", h, Vector2(0.020, 0.019))
	# Headlight dial on its own small panel, where the wheel does not hide it.
	var d := _at(place.lights)
	_block(d, Vector2(0.064, 0.088), 0.085, DARK, "lights", 0.005)
	_sym("lights", d.translated_local(Vector3(0, 0.0275, 0)), 0.026)
	Symbols.add(_st, [["c", Vector2.ZERO, 0.7, 0.24]], d.translated_local(Vector3(-0.0245, -0.006, 0.0009)), 0.009, WHITE, Vector2(IDS.find("lights"), 1))
	_spot("lights", d.translated_local(Vector3(0, -0.006, 0.018)), Vector2(0.030, 0.042))
	# Window switch on the driver's armrest, facing up.
	var w := _at(place.window)
	if not art: _block(_tilt(Vector3(0.700, 0.676, -0.16), -90.0), Vector2(0.10, 0.36), 0.03, DARK)
	_block(w, Vector2(0.050, 0.046), 0.010, FACE, "window")
	_sym("window", w, 0.034)
	_spot("window", w, Vector2(0.025, 0.023))
	_end(self)
	for id in ["demist_front", "demist_rear", "hazard", "window"]: axes[IDS.find(id)] = spots[id].t.basis.z
	# The dial's knob turns: from the ring (off) to the dipped beam symbol.
	_begin()
	for i in 24:
		var a := Vector2.from_angle(i * TAU / 24) * 0.0190
		var b := Vector2.from_angle((i + 1) * TAU / 24) * 0.0190
		var tag := Vector2(IDS.find("lights"), 0)
		_quad(Transform3D.IDENTITY, Vector3(a.x, a.y, 0), Vector3(b.x, b.y, 0), Vector3(b.x * 0.94, b.y * 0.94, 0.017), Vector3(a.x * 0.94, a.y * 0.94, 0.017), FACE * (1.0 if i % 2 else 2.0), tag)
		_quad(Transform3D.IDENTITY, Vector3(a.x * 0.94, a.y * 0.94, 0.017), Vector3(b.x * 0.94, b.y * 0.94, 0.017), Vector3(0, 0, 0.018), Vector3(0, 0, 0.018), FACE * 1.3, tag)
	Symbols.add(_st, [["l", Symbols.pts([0, -0.55, 0, 0.85]), 0.26]], Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.0186)), 0.036, WHITE, Vector2(IDS.find("lights"), 1))
	_knob = _end(self)
	_knob.transform = d.translated_local(Vector3(0, -0.010, 0))
	axes[IDS.find("lights")] = Vector3(0, 0, 1)
	# Right-hand stalk: the two washer symbols face the driver through the wheel, and a tip to take hold of.
	if cockpit.wiper:
		_begin()
		var p := Transform3D(Basis.IDENTITY, Vector3(0.080, 0.0395, 0.0165))
		_block(p, Vector2(0.080, 0.037), 0.005, DARK, "wash_front")
		_sym("wash_front", p.translated_local(Vector3(-0.019, 0, 0)), 0.029)
		_sym("wash_rear", p.translated_local(Vector3(0.020, 0, 0)), 0.029)
		_block(Transform3D(Basis.IDENTITY, Vector3(0.163, 0.0265, 0.034)), Vector2(0.034, 0.026), 0.020, FACE, "wash_front", 0.005)
		_end(cockpit.wiper)
	# Horn: its symbol on the hub, and a soft disc that shows only when it glows.
	_begin()
	var hub := Transform3D(Basis.IDENTITY, place.horn)
	_sym("horn", hub, 0.030 if art else 0.050)
	Symbols.add(_st, [["c", Vector2.ZERO, 0.9, 0.16]], Transform3D(Basis.IDENTITY, Vector3(0, 0, place.disc)), 0.115, WHITE, Vector2(IDS.find("horn"), 4))
	_end(cockpit.art.model.get_node("SteeringWheel") if art else cockpit.spin)
	# Dash: green dipped beam tell-tale, and both arrows for the hazard lights.
	var face: Node3D = cockpit.art.model.get_node_or_null("ClusterFrame") if art else cockpit.face
	if face:
		_begin()
		_sym("lights", Transform3D(Basis.IDENTITY, place.lamp), 0.021 if art else 0.026, GREEN, 3.0)
		_end(face)
		_begin()
		for s in [-1.0, 1.0]: _sym("left" if s < 0.0 else "right", Transform3D(Basis.IDENTITY, Vector3(place.arrows.x * s, place.arrows.y, place.arrows.z)), 0.0165 if art else 0.026, GREEN, 1.0, "")
		_arrows = _end(face)
		_arrows.visible = false
	_mat.set_shader_parameter("axis", axes)
	_mat.set_shader_parameter("state", _state)


func _spot(id: String, t: Transform3D, half: Vector2) -> void:
	spots[id] = {"t": t, "inv": t.affine_inverse(), "half": half}


# --- Hands ----------------------------------------------------------------------

## The control in line with a fingertip in the car's space, "" for none. Sets touch_z. The one it was on already
## (was) keeps it a little longer, because the tip wanders as the finger straightens.
func touch(tip: Vector3, was := "") -> String:
	var best := ""
	var least := 9.0
	for id in spots:
		var s: Dictionary = spots[id]
		var p: Vector3 = s.inv * tip
		var out := maxf(absf(p.x) - s.half.x, absf(p.y) - s.half.y)
		if id == was and out > 0.0: out = maxf(out - STAY, 0.0)
		if out > GROW or out > least or absf(p.z) > CLOSE: continue
		least = out
		best = id
		touch_z = p.z
	return best


func clear_near() -> void:
	for id in IDS:
		_near[id] = 0.0
		_push[id] = 0.0


## A free fingertip: controls it comes close to glow softly.
func warm_up(tip: Vector3) -> void:
	for id in spots:
		if tip.distance_to(spots[id].t.origin) < CLOSE: _near[id] = maxf(_near[id], 0.18)


func over(id: String, depth: float) -> void:
	_near[id] = 1.0
	_push[id] = clampf(depth, 0.0, 0.006)


func is_glowing(id: String) -> bool: return _state[IDS.find(id)].y > 0.05


# --- Doing it ---------------------------------------------------------------------

## Works a control. True when that is what the examiner's question asks for: lights and demisters
## switched on (not off), the window opened and then closed.
func use(id: String) -> bool:
	if id != "" and IDS.has(id): _state[IDS.find(id)].z = 0.005          # it goes in and springs back, whatever pressed it
	match id:
		"horn": return true
		"wash_front": glass.wash(0)
		"wash_rear": glass.wash(1)
		"window":
			_opened = not _opened           # one press opens it, the next closes it
			_window_to = 1.0 if _opened else 0.0
			return not _opened
		"lights", "demist_front", "demist_rear", "hazard":
			on[id] = not on.get(id, false)
			if id == "hazard":
				_haz = 0.0
				return false
			if on[id] and id != "lights": glass.warm(0 if id == "demist_front" else 1)
			return on[id]
		_: return false
	return true


func is_on(id: String) -> bool: return on.get(id, false)


## Everything off and shut, for a new drive.
func reset() -> void:
	on.clear()
	hint = ""
	window_open = 0.0
	_window_to = 0.0
	_opened = false
	glass.window(0.0)
	glass.clear()


func _process(dt: float) -> void:
	_t = fmod(_t + dt, 0.9)
	if window_open != _window_to:
		window_open = move_toward(window_open, _window_to, dt / WINDOW_TIME)
		glass.window(window_open)
	if _knob: _knob.rotation.z = lerp_angle(_knob.rotation.z, 0.0 if is_on("lights") else deg_to_rad(80.0), 1.0 - exp(-dt * 18.0))
	if _arrows:
		var lit := false
		if is_on("hazard"):
			_haz = fmod(_haz + dt, 0.72)
			lit = _haz < 0.38
		if lit != _arrows.visible:
			_arrows.visible = lit
			hazard_tick.emit(lit)
	var changed := false
	for i in range(1, IDS.size()):
		var id: String = IDS[i]
		var g: float = maxf(_near[id], (1.0 if _t < 0.55 else 0.15) if hint == id else 0.0)
		var v := Vector4(1.0 if is_on(id) else 0.0, g, move_toward(_state[i].z, _push[id], dt * 0.08), 0.0)
		if v != _state[i]:
			_state[i] = v
			changed = true
	if changed: _mat.set_shader_parameter(&"state", _state)