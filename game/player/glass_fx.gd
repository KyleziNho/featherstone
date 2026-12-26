class_name GlassFx
extends Node3D
## What the controls do to the glass: washer spray and wipers front and rear, warm air from the demisters,
## and the driver's side window. Each pane is one mesh, hidden (so free) unless something is happening.
## The water is always see-through: washing must never hide the road.

const LAYER := 1 << 18
const WASH := 3.6                ## seconds: spray, then three sweeps
const HEAT := 3.0
const DROP := 0.50               ## metres the side window goes down
## Glass per cockpit. front: [half width, narrower at the top by, foot y, height, foot z, back by, bulge]; back: the same
## without the bulge, then how high the spray and wiper are drawn (the mirror sees only the top of a long sloping one); side: [foot x, in by, foot y, height, front z at the foot, at the top, rear z].
const PANES := {
	"automatic": {"front": [0.72, 0.155, 0.968, 0.452, -1.052, 0.775, 0.055], "back": [0.63, 0.08, 0.94, 0.44, 1.82, -0.30, 0.53], "side": [0.722, 0.127, 0.955, 0.475, -0.95, -0.24, 0.42]},
	"celica": {"front": [0.72, 0.155, 0.848, 0.366, -1.045, 0.800, 0.060], "back": [0.64, 0.10, 0.890, 0.250, 1.80, -0.68, 0.38], "side": [0.722, 0.145, 0.835, 0.375, -0.95, -0.22, 0.60]}}
const PANE := "shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never;
uniform float wash = -1.0;   // seconds since the washer started, below 0 = off
uniform float heat = -1.0;   // seconds since the demister was switched on
uniform float mist = 0.0;    // how misted up, 0..1
uniform float rear = 0.0;
uniform vec4 pivots = vec4(0.0); // x of each wiper; z = blade length, w = furthest angle
varying vec2 p;
float hash(vec2 v) { return fract(sin(dot(v, vec2(12.9898, 78.233))) * 43758.5453); }
void vertex() { p = UV2; }
void fragment() {
	vec3 col = vec3(0.86, 0.92, 0.96);
	float a = 0.0;
	if (wash >= 0.0) {
		float jet = smoothstep(0.0, 0.25, wash) * (1.0 - smoothstep(1.0, 1.3, wash));
		float wet = smoothstep(0.15, 0.7, wash) * (1.0 - smoothstep(1.4, 3.3, wash));
		vec2 cell = floor(p / 0.016);
		vec2 o = fract(p / 0.016) - 0.5 + (vec2(hash(cell), hash(cell + 7.0)) - 0.5) * 0.5;
		float spot = (1.0 - smoothstep(0.12, 0.34, length(o))) * step(0.45, hash(cell + 3.0));
		a = max(a, wet * (0.09 + 0.42 * spot) * smoothstep(0.62, 0.35, p.y));
		for (int k = 0; k < 2; k++) {
			vec2 q = p - vec2(k == 0 ? pivots.x : pivots.y, 0.0) - vec2(rear > 0.5 ? 0.0 : -0.24, 0.0);
			float up = min(wash * 1.6, 0.44);
			float fan = abs(q.x) / (0.02 + q.y * 0.42);
			float streak = 0.5 + 0.5 * sin(atan(q.x, q.y + 0.03) * 34.0);
			a = max(a, jet * 0.55 * (1.0 - smoothstep(0.7, 1.0, fan)) * streak * step(0.0, q.y) * (1.0 - smoothstep(up - 0.08, up, q.y)));
		}
		float turn = clamp((wash - 0.6) / 3.0, 0.0, 1.0) * 3.0;
		float ang = radians(3.0) + pivots.w * (0.5 - 0.5 * cos(turn * 6.2832));
		vec2 dir = vec2(-cos(ang), sin(ang));
		for (int k = 0; k < 2; k++) {
			vec2 q = p - vec2(k == 0 ? pivots.x : pivots.y, 0.012);
			float along = dot(q, dir);
			float off = abs(q.x * dir.y - q.y * dir.x);
			float width = along > pivots.z * 0.28 ? 0.0075 : 0.0045;
			float blade = (1.0 - smoothstep(width - 0.0015, width + 0.0015, off)) * step(0.0, along) * step(along, pivots.z);
			col = mix(col, vec3(0.015), blade);
			a = max(a, blade * 0.96);
		}
	}
	float clear = heat >= 0.0 ? heat * 0.42 : -1.0;
	a = max(a, mist * 0.62 * smoothstep(clear - 0.12, clear, p.y));
	if (heat >= 0.0) {
		float fade = smoothstep(0.0, 0.3, heat) * (1.0 - smoothstep(2.1, 3.0, heat));
		if (rear > 0.5) {
			float wire = 1.0 - smoothstep(0.0025, 0.005, abs(fract(p.y / 0.055) - 0.5) * 0.055);
			col = mix(col, vec3(1.0, 0.50, 0.14), wire * fade);
			a = max(a, wire * fade * 0.8);
		} else {
			float x = p.x + 0.014 * sin(p.y * 34.0 - heat * 7.0);
			float line = 1.0 - smoothstep(0.004, 0.012, abs(fract(x / 0.16) - 0.5) * 0.16);
			float puff = smoothstep(0.0, 0.1, p.y) * (1.0 - smoothstep(heat * 0.35, heat * 0.35 + 0.15, p.y));
			col = mix(col, vec3(1.0, 0.72, 0.42), line * puff);
			a = max(a, line * puff * fade * 0.26);
		}
	}
	ALBEDO = col;
	ALPHA = a;
}"
const SIDE := "shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never;
void fragment() {
	float edge = smoothstep(0.018, 0.010, UV.y);
	ALBEDO = mix(vec3(0.62, 0.74, 0.72), vec3(0.10, 0.22, 0.19), edge);
	ALPHA = mix(0.035 + 0.03 * smoothstep(0.02, 0.0, abs(fract(UV.x * 1.4 + UV.y * 0.5) - 0.5)), 0.85, edge);
}"

var front: MeshInstance3D
var back: MeshInstance3D
var side: MeshInstance3D
var _side: Array
var _front: ShaderMaterial
var _back: ShaderMaterial
var _wash: Array[float] = [-1.0, -1.0]        ## front, rear
var _heat: Array[float] = [-1.0, -1.0]
var _mist: Array[float] = [0.0, 0.0]


func _init() -> void:
	name = "GlassFx"
	var sh := Shader.new()
	sh.code = PANE
	_front = ShaderMaterial.new()
	_back = ShaderMaterial.new()
	for m in [_front, _back]: m.shader = sh
	_front.set_shader_parameter("pivots", Vector4(0.08, 0.62, 0.50, deg_to_rad(98)))
	_back.set_shader_parameter("pivots", Vector4(0.02, 0.02, 0.34, deg_to_rad(150)))
	_back.set_shader_parameter("rear", 1.0)


## For the cockpit in use, again when it changes ("plain" has the automatic's glass).
func build(kind: String) -> void:
	for m in [front, back, side]: if m: m.queue_free()
	var g: Dictionary = PANES.get(kind, PANES.automatic)
	var f: Array = g.front
	var b: Array = g.back
	_side = g.side
	front = _pane(func(x: float, t: float) -> Vector3: return Vector3(x * (f[0] - f[1] * t), f[2] + f[3] * t - 0.012 * x * x, f[4] + f[5] * t - f[6] * (1.0 - x * x) * (1.0 - 0.3 * t)), Vector2(f[3], f[5]).length(), _front, LAYER)
	# The rear window is seen in the middle mirror, whose camera does not draw the cockpit's own layer.
	back = _pane(func(x: float, t: float) -> Vector3: return Vector3(x * (b[0] - b[1] * t), b[2] + b[3] * t, b[4] + b[5] * t), b[6], _back, 1)
	var s := ShaderMaterial.new()
	s.shader = Shader.new()
	s.shader.code = SIDE
	side = _pane(func(x: float, t: float) -> Vector3: return Vector3(_side[0] - _side[1] * t, _side[2] + _side[3] * t, lerpf(lerpf(_side[4], _side[5], t), _side[6], x * 0.5 + 0.5)), _side[3], s, LAYER)
	side.visible = true


func _pane(at: Callable, high: float, m: Material, layer: int) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in 8:
		for c in 12:
			for q in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var x: float = (c + q[1]) / 6.0 - 1.0
				var t: float = (r + q[0]) / 8.0
				var v: Vector3 = at.call(x, t)
				st.set_uv(Vector2(x * 0.5 + 0.5, 1.0 - t))
				st.set_uv2(Vector2(v.x, t * high))
				st.add_vertex(v)
	st.index()
	var i := MeshInstance3D.new()
	i.mesh = st.commit()
	i.material_override = m
	i.layers = layer
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	i.visible = false
	add_child(i)
	return i


## 0 = front, 1 = rear.
func wash(which: int) -> void: _wash[which] = 0.0
func washing(which: int) -> bool: return _wash[which] >= 0.0
func warm(which: int) -> void: _heat[which] = 0.0
func warming(which: int) -> bool: return _heat[which] >= 0.0


## For practice: mist the glass up, so that the demister has something to clear.
func fog(which: int, k: float) -> void:
	_mist[which] = k
	_heat[which] = -1.0


## 0 = shut, 1 = open.
func window(open: float) -> void:
	side.position = Vector3(_side[1], -_side[3], 0.0) * open * (DROP / 0.475)
	side.visible = open < 0.98


func clear() -> void:
	for i in 2:
		_wash[i] = -1.0
		_heat[i] = -1.0
		_mist[i] = 0.0


func _process(dt: float) -> void:
	_step(0, front, _front, dt)
	_step(1, back, _back, dt)


func _step(i: int, pane: MeshInstance3D, m: ShaderMaterial, dt: float) -> void:
	if _wash[i] >= 0.0:
		_wash[i] += dt
		if _wash[i] > WASH: _wash[i] = -1.0
	if _heat[i] >= 0.0:
		_heat[i] += dt
		if _heat[i] > HEAT:
			_heat[i] = -1.0
			_mist[i] = 0.0
	var busy := _wash[i] >= 0.0 or _heat[i] >= 0.0 or _mist[i] > 0.0
	if not busy and not pane.visible: return
	pane.visible = busy
	m.set_shader_parameter(&"wash", _wash[i])
	m.set_shader_parameter(&"heat", _heat[i])
	m.set_shader_parameter(&"mist", _mist[i])