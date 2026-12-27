extends Node3D
## A small live picture beside a mirror: the same view in a perfectly set glass, and one short hint under it.
## Used while a mirror is being set (player/first_minute.gd). Lives in the car's space.

const GREEN := Color(0.50, 0.95, 0.65)
const AMBER := Color(1.0, 0.76, 0.25)
const EVERY := 8                 ## frames between two pictures
const PICTURE := "shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, depth_draw_opaque;
uniform sampler2D view : source_color, filter_linear;
uniform vec2 size;
uniform float inner;   // 0 none, -1 the car is on the left, 1 on the right
uniform float strip;
uniform float gain = 1.0;
void fragment() {
	vec2 q = abs((UV - 0.5) * size) - size * 0.5 + 0.018;
	float d = length(max(q, 0.0)) - 0.018;
	vec3 c = texture(view, vec2(1.0 - UV.x, UV.y)).rgb * gain * vec3(0.93, 0.95, 0.96);
	if (inner != 0.0) {
		float line = 1.0 - smoothstep(0.0012, 0.0020, abs(UV.y - 0.5) * size.y);
		c = mix(c, vec3(1.0, 0.80, 0.30), line * step(0.45, fract(UV.x * size.x / 0.014)));
		float x = inner < 0.0 ? UV.x : 1.0 - UV.x;
		c = mix(c, vec3(0.35, 0.90, 1.0), 0.45 * (1.0 - step(strip, x)));
	}
	ALBEDO = mix(c, vec3(0.02), smoothstep(-0.004, -0.002, d));
	ALPHA = 1.0 - smoothstep(-0.0005, 0.0005, d);
}"

var setup: Node
var id := ""
var _best := Vector2.ZERO
var _view: SubViewport
var _cam: Camera3D
var _mat: ShaderMaterial
var _hint: Label3D
var _tick: Node3D
var _n := 0


func show_for(p_setup: Node, p_id: String) -> void:
	setup = p_setup; id = p_id
	_best = setup.best(id)
	var game: Node = setup.main
	var size: Vector2 = setup.views[id].size
	_view = SubViewport.new()
	_view.size = Vector2i(512, roundi(512.0 * size.y / size.x))
	_view.msaa_3d = Viewport.MSAA_2X
	_view.positional_shadow_atlas_size = 0
	_view.use_xr = false
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cam.cull_mask = game.mirrors.camera_of(id).cull_mask
	_cam.current = true
	_view.add_child(_cam)
	var at := seen_at(setup._glass(id).origin)
	transform = facing({"rear": Vector2(at.x, at.y - 15), "left": Vector2(at.x + 19, at.y - 1), "right": Vector2(at.x - 30, at.y + 17)}[id], 0.58)
	var pic := size * (1.0 if id == "rear" else 1.1)
	add_child(CardPanel.plate(Vector2(pic.x + 0.024, pic.y + 0.048), CardPanel.BASE, 0.014, 0))
	var q := MeshInstance3D.new()
	var m := QuadMesh.new(); m.size = pic; q.mesh = m
	var sh := Shader.new(); sh.code = PICTURE
	_mat = ShaderMaterial.new(); _mat.shader = sh; _mat.render_priority = 2
	_mat.set_shader_parameter("view", _view.get_texture())
	_mat.set_shader_parameter("size", pic)
	_mat.set_shader_parameter("inner", {"left": 1.0, "right": -1.0}.get(id, 0.0))
	_mat.set_shader_parameter("strip", setup.View.STRIP)
	q.material_override = _mat; q.layers = CardPanel.LAYER
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.position = Vector3(0, 0.011, 0.003)
	add_child(q)
	_hint = CardPanel.text("", 0.0165, AMBER)
	_hint.position = Vector3(0, -pic.y * 0.5 - 0.006, 0.004)
	add_child(_hint)
	_tick = CardPanel.icon(true, 0.022)
	_tick.position = Vector3(0, -pic.y * 0.5 - 0.006, 0.005)
	add_child(_tick)
	tell(false)


## The hint is what the glass still needs, in two or three words; a tick when it is right.
func tell(good: bool) -> void:
	_hint.text = "" if good else setup.advice(id)
	_tick.visible = good


func _process(_dt: float) -> void:
	if setup == null: return
	_n += 1
	if _n % EVERY != 1: return
	var was: Vector2 = setup.angles(id)
	setup._show(id, _best)
	setup.main.mirrors.aim(id, _cam)
	setup._show(id, was)
	if "HEADROOM" in setup.art and _cam.environment: _mat.set_shader_parameter("gain", setup.art.HEADROOM)      # stored darker, as in cockpit.gd
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE


## Yaw to the right and pitch up from the driver's eye, in degrees.
func seen_at(p: Vector3) -> Vector2:
	var d: Vector3 = (p - setup.rig.eye()).normalized()
	return Vector2(rad_to_deg(atan2(d.x, -d.z)), rad_to_deg(asin(d.y)))


func facing(a: Vector2, far: float) -> Transform3D:
	var way := Basis(Vector3.UP, deg_to_rad(-a.x)) * Basis(Vector3.RIGHT, deg_to_rad(a.y)) * Vector3.FORWARD
	return Transform3D(Basis.looking_at(way, Vector3.UP), setup.rig.eye() + way * far)
