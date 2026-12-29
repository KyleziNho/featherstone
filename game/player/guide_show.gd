class_name GuideShow
extends Node3D
## Draws what guide.gd wants shown: a soft ribbon on the road, a glowing frame
## round a mirror, chevrons to the side to look, an arrow at the stalk, a mark on the speedometer, a ring on the gate. The words are on the one display, ui/hud.gd.
## Everything is made once at the start of a drive. While driving, only a few shader numbers and positions change.

const WIDE := 1.25               ## ribbon, metres: well inside the lane, so the painted lines stay in sight
const OFF := 0.07                ## the frame stands this much nearer than the glass, clear of the mirror's own shell
const PIECE := 100               ## metres of ribbon in one mesh
const AMBER := Color(1.0, 0.76, 0.25)      ## do this now. Cyan is for things to touch, green for done: status/smooth.md

const RIBBON := "shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
uniform float nose; uniform float line; uniform float slow_a; uniform float slow_b; uniform float show; uniform float far = 68.0; uniform float strong = 1.0;
void fragment() {
	float s = UV.y; float d = s - nose; float u = abs(UV.x);
	float a = smoothstep(1.0, 7.0, d) * (1.0 - smoothstep(far * 0.62, far, d)) * show;
	float soft = 1.0 - smoothstep(0.55, 1.0, u);
	vec3 c = vec3(0.78, 0.80, 1.0); float k = 0.30 * strong * soft;
	if (COLOR.r > 0.5) k *= 0.6 * step(fract(s / 3.0), 0.35);
	else if (s > line) k *= 0.85 * step(fract(s / 2.4 + u * 0.35), 0.5);
	if (s > slow_a && s < slow_b) { c = vec3(1.0, 0.62, 0.10); k = mix(0.16, 0.55, step(fract(s / 3.0), 0.30)) * soft; }
	ALBEDO = c; ALPHA = a * k;
}"
const RING := "shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never;
uniform vec2 size; uniform float wide = 0.007;
void fragment() {
	vec2 p = abs((UV - 0.5) * size) - size * 0.5 + 0.022;
	float d = length(max(p, 0.0)) + min(max(p.x, p.y), 0.0) - 0.022;
	float e = fwidth(d);
	float in_ = smoothstep(-wide - e, -wide, d) * (1.0 - smoothstep(-e, 0.0, d));
	ALBEDO = vec3(1.0, 0.76, 0.25); ALPHA = in_ * (0.72 + 0.28 * sin(TIME * 4.0));
}"

var main: Node
var pieces: Array = []
var rings := {}
var looks := {}
var stalk := {}
var pip: MeshInstance3D
var gate: MeshInstance3D
var _ribbon: ShaderMaterial
var _pip_mph := -1.0
var _placed := ""              ## what was lit when the frames were last put on the real mirrors
var _place_t := 0.0
var _here := -1                  ## the piece of ribbon the car is on
var _gate_g := 0
var _tick: MeshInstance3D
var _tick_t := 0.0


func setup(game: Node) -> void:
	main = game
	name = "GuideShow"
	_ribbon = ShaderMaterial.new()
	_ribbon.shader = Shader.new()
	_ribbon.shader.code = RIBBON
	_ribbon.render_priority = -1
	for side in ["left", "rear", "right"]:
		var q := MeshInstance3D.new()
		q.mesh = QuadMesh.new()
		var m := ShaderMaterial.new()
		m.shader = Shader.new() if rings.is_empty() else (rings.left.material_override as ShaderMaterial).shader
		if rings.is_empty(): m.shader.code = RING
		m.render_priority = 7
		q.material_override = m
		_plain(q)
		main.car.body.add_child(q)
		rings[side] = q
	for side in [-1, 1]:
		var n := Node3D.new()
		for k in 3:
			var c := CardIcon.make("go", 0.06, AMBER, 8)
			c.position.x = k * 0.05 * side
			if side < 0: c.rotation.z = PI
			n.add_child(c)
		n.visible = false
		main.car.body.add_child(n)
		looks[side] = n
		var a := CardIcon.make("arrow", 0.045, AMBER, 8)
		if side > 0: a.rotation.z = PI          # up is right, down is left
		(a.material_override as StandardMaterial3D).no_depth_test = true      # the rim of the wheel is in front of it
		var holder := Node3D.new()
		holder.add_child(a)
		holder.visible = false
		main.car.body.add_child(holder)
		stalk[side] = holder
	_tick = CardIcon.make("tick", 1.0, Rewards.GREEN, 9)
	_tick.visible = false
	main.car.body.add_child(_tick)
	pip = _tri(AMBER)
	hush()


static func _plain(m: MeshInstance3D) -> void:
	m.layers = CardPanel.LAYER
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false


static func _pen_mesh(b: CardIcon.Pen, order: int) -> MeshInstance3D:
	var m := CardIcon.make("go", 1.0, Color.WHITE, order)
	m.mesh = b.done()
	return m


static func _tri(c: Color) -> MeshInstance3D:
	var b := CardIcon.Pen.new()
	b.c = c
	b.tri(Vector2(0, -0.5), Vector2(0.42, 0.4), Vector2(-0.42, 0.4))
	var m := _pen_mesh(b, 8)
	m.scale = Vector3.ONE * 0.011
	m.visible = false
	return m


## A new drive: the ribbon for this road, and everything that depends on which car it is.
func begin(plan: GuidePlan) -> void:
	hush()
	for p in pieces: p.queue_free()
	pieces.clear()
	var w: Node = main.world
	var L := plan.line
	var at := 0
	while at < int(L.L) - 12:
		var n := mini(PIECE, int(L.L) - 10 - at)
		var v := PackedVector3Array()
		var uv := PackedVector2Array()
		var col := PackedColorArray()
		var idx := PackedInt32Array()
		for k in n + 1:
			var s := float(at + k)
			var p := L.at(s)
			var a := L.dir(s)
			var mid := DriveWorld.to3(p.x, p.y, p.z)
			var side := Vector3(cos(a), 0, sin(a)) * WIDE * 0.5
			var odd := 0.0
			for u in plan.unsure: if s > u[0] and s < u[1]: odd = 1.0
			for x in [-1.0, 1.0]:
				var q: Vector3 = mid + side * x
				q.y = w.height_at(q) + 0.04
				v.append(q)
				uv.append(Vector2(x, s))
				col.append(Color(odd, 0, 0))
			if k < n: idx.append_array(PackedInt32Array([k * 2, k * 2 + 2, k * 2 + 1, k * 2 + 1, k * 2 + 2, k * 2 + 3]))
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_COLOR] = col
		arr[Mesh.ARRAY_INDEX] = idx
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var m := MeshInstance3D.new()
		m.mesh = mesh
		m.material_override = _ribbon
		_plain(m)
		add_child(m)
		pieces.append(m)
		at += PIECE
	place()
	# The speedometer turns its needle about this point.
	if not is_instance_valid(pip): pip = _tri(AMBER)          # it went with the other car's dials
	elif pip.get_parent(): pip.get_parent().remove_child(pip)
	var art: Node3D = main.cockpit.art
	if art and art.get("_base") is Dictionary and art._base.has(&"SpeedNeedle"):
		(art.model.find_child("SpeedNeedle", true, false) as Node3D).get_parent().add_child(pip)
	_pip_mph = -1.0
	gate = null


## The mirrors, the seat and the head can all be moved: put the frames back on the real glass when one lights, and twice a second after.
func follow(dt: float) -> void:
	_place_t -= dt
	var lit := ""
	for k in rings: if rings[k].visible: lit = k
	for k in looks: if looks[k].visible: lit = "look"
	if lit == "": _placed = ""; return
	if lit == _placed and _place_t > 0.0: return
	_placed = lit
	_place_t = 0.5
	place()


## Where the frames and the sign go, from where the eye and the mirrors are now.
func place() -> void:
	var eye: Vector3 = main.rig.eye()
	var inv: Transform3D = main.car.body.global_transform.affine_inverse()
	for side in rings:
		var g: MeshInstance3D = main.mirrors.glass.get(side)
		if g == null: continue
		var t := inv * g.global_transform
		var box := g.get_aabb()
		var lo := Vector2(9, 9)
		var hi := Vector2(-9, -9)
		var mid := t * box.get_center()
		var look := Basis.looking_at(mid - eye, Vector3.UP)
		for i in 8:
			var p := look.inverse() * (t * box.get_endpoint(i) - mid)
			lo = lo.min(Vector2(p.x, p.y))
			hi = hi.max(Vector2(p.x, p.y))
		var q: MeshInstance3D = rings[side]
		var near := 1.0 - OFF / (eye - mid).length()        # it stands nearer than the glass, so it is made smaller
		lo *= near
		hi *= near
		var size := hi - lo + Vector2(0.026, 0.026)
		if (q.mesh as QuadMesh).size.distance_to(size) > 0.001: (q.mesh as QuadMesh).size = size
		(q.material_override as ShaderMaterial).set_shader_parameter("size", size)
		q.transform = Transform3D(look, mid + look * Vector3((lo.x + hi.x) * 0.5, (lo.y + hi.y) * 0.5, 0.0) + (eye - mid).normalized() * OFF)
	for side in looks:
		var yaw := deg_to_rad(33.0 if side > 0 else -30.0)
		var at := eye + Vector3(sin(yaw), -0.135, -cos(yaw)) * 0.8
		looks[side].transform = Transform3D(Basis.looking_at(at - eye, Vector3.UP), at)


func hush() -> void:
	_tick.visible = false
	if is_instance_valid(pip): pip.visible = false
	for k in rings: rings[k].visible = false
	for k in looks: looks[k].visible = false
	for k in stalk: stalk[k].visible = false
	for p in pieces: p.visible = false
	_here = -1
	if is_instance_valid(gate): gate.visible = false


## Every frame while help is on. line = the line to wait at if need be, slow = [from, to] or 0, 0.
func road(nose: float, line: float, slow_a: float, slow_b: float, k: float) -> void:
	var here := int(nose) / PIECE
	if here != _here:
		_here = here
		for i in pieces.size(): pieces[i].visible = i >= here and i <= here + 2
	_ribbon.set_shader_parameter("nose", nose)
	_ribbon.set_shader_parameter("line", line)
	_ribbon.set_shader_parameter("slow_a", slow_a)
	_ribbon.set_shader_parameter("slow_b", slow_b)
	_ribbon.set_shader_parameter("show", k)


## How far ahead the ribbon is seen, and how strongly.
func reach(far: float, strong: float) -> void:
	_ribbon.set_shader_parameter("far", far)
	_ribbon.set_shader_parameter("strong", strong)


## Seen: a green tick under that mirror for a moment.
func tick(side: String) -> void:
	if not rings.has(side): return
	var q: MeshInstance3D = rings[side]
	_tick.transform = q.transform * Transform3D(Basis.from_scale(Vector3.ONE * 0.032), Vector3(0.0, -(q.mesh as QuadMesh).size.y * 0.5 - 0.02, 0.0))
	_tick.visible = true
	_tick_t = 0.9


func fade_tick(dt: float) -> void:
	if _tick_t <= 0.0: return
	_tick_t -= dt
	if _tick_t <= 0.0: _tick.visible = false


func mirror(side: String, on: bool) -> void: rings[side].visible = on
func look_to(side: int, on: bool) -> void: looks[side].visible = on


## An arrow at the end of the stalk, the way it has to go.
func stalk_to(side: int) -> void:
	for k in stalk:
		stalk[k].visible = k == side
		if k == side and main.cockpit.stalk:
			var eye: Vector3 = main.rig.eye()
			# From the real stalk, wherever the wheel and the seat have been put.
			var t: Transform3D = main.car.body.global_transform.affine_inverse() * (main.cockpit.stalk as Node3D).global_transform.orthonormalized()
			var at: Vector3 = t * Vector3(-0.137, 0.0235 + 0.052 * k, 0.020)
			stalk[k].transform = Transform3D(Basis.looking_at(at - eye, Vector3.UP), at)


## The amber mark on the speedometer: about the speed to be at.
func speed_mark(mph: float) -> void:
	if not is_instance_valid(pip) or not pip.is_inside_tree(): return
	pip.visible = mph > 0.0
	if absf(mph - _pip_mph) < 0.6: return
	_pip_mph = mph
	var top := 140.0 if main.cockpit.art.manual else 120.0
	pip.transform = (main.cockpit.art._base[&"SpeedNeedle"] as Transform3D) * Transform3D(Basis(Vector3.BACK, deg_to_rad(130.0 - mph * 260.0 / top)), Vector3.ZERO) * Transform3D(Basis.from_scale(Vector3.ONE * 0.015), Vector3(0, 0.046, 0.004))


## A ring round the gear to be in, on the gate picture that shows while the hand is on the lever.
func gate_ring(g: int) -> void:
	var gb: Node = main.car.gearbox
	if gb == null or gb.shown == null or gb.shown.picture == null: return
	if not is_instance_valid(gate):
		if g == 0: return
		var b := CardIcon.Pen.new()
		b.c = AMBER
		b.ring(Vector2.ZERO, 0.5, 0.11)
		gate = _pen_mesh(b, 9)
		gate.scale = Vector3.ONE * 0.036
		(gate.material_override as StandardMaterial3D).no_depth_test = true
		gb.shown.picture.add_child(gate)
		_gate_g = 0
	gate.visible = g != 0
	if g == _gate_g or not gb.shown._letters.has(g): return
	_gate_g = g
	gate.position = gb.shown._letters[g].position + Vector3(0, 0, 0.002)
