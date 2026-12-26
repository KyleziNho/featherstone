class_name Mirrors
extends Node3D
## Three real mirrors. Each is a small camera placed at the reflected eye position, so the view
## shifts properly when you move your head. Only one is redrawn per frame, and none that you
## cannot see, which keeps the cost to one small extra view.

const SPECS := {
	"left": {pos = Vector3(-0.98, 0.98, -0.52), size = Vector2(0.20, 0.135), wide = 1.7, px = Vector2i(320, 216), aim = Vector3(-0.16, -0.05, 1.0)},
	"rear": {pos = Vector3(0.0, 1.36, -0.50), size = Vector2(0.25, 0.068), wide = 1.35, px = Vector2i(448, 122), aim = Vector3(0.0, -0.035, 1.0)},
	"right": {pos = Vector3(0.98, 0.98, -0.52), size = Vector2(0.20, 0.135), wide = 1.7, px = Vector2i(320, 216), aim = Vector3(0.16, -0.05, 1.0)},
}
const SHADER := "shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
uniform sampler2D tex : source_color, filter_linear;
void fragment() {
	vec2 u = vec2(1.0 - UV.x, UV.y);
	vec2 d = abs(UV - 0.5) * 2.0;
	float edge = smoothstep(1.0, 0.93, max(d.x, d.y));
	ALBEDO = texture(tex, u).rgb * mix(0.12, 0.94, edge);
}"

var camera: Camera3D
var glass := {}
var redraws := 0
var _views := {}
var _cams := {}
var _order: Array[String] = ["right", "rear", "left"]
var _next := 0
var _aimed := false
var own: Node                    ## game/setup/setup.gd: the learner sets the glass, nothing here turns it


const ART_NAMES := {"left": "Left", "rear": "Centre", "right": "Right"}
var art: Node3D


## With an art cockpit its own glass is used, and it works out the reflection.
func setup(cam: Camera3D, p_art: Node3D = null) -> void:
	camera = cam
	art = p_art
	var sh := Shader.new()
	sh.code = SHADER
	for id in SPECS:
		var s: Dictionary = SPECS[id]
		var vp := SubViewport.new()
		vp.size = s.px
		if art: vp.size.y = roundi(s.px.x / art.mirror_aspect(ART_NAMES[id]))
		vp.msaa_3d = Viewport.MSAA_2X
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		vp.positional_shadow_atlas_size = 0
		vp.use_xr = false
		add_child(vp)
		var c := Camera3D.new()
		c.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		c.cull_mask = 0xFFFFF & ~((1 << 18) | (1 << 19))
		c.current = true
		vp.add_child(c)
		_views[id] = vp
		_cams[id] = c
		if art:
			art.mirror_show(ART_NAMES[id], vp.get_texture())
			glass[id] = art.mirror_glass(ART_NAMES[id])
			continue
		var m := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = s.size
		m.mesh = q
		m.layers = 1 << 18
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("tex", vp.get_texture())
		m.material_override = mat
		m.position = s.pos
		add_child(m)
		# Plain housing that turns with the glass.
		var h := MeshInstance3D.new()
		var b := BoxMesh.new()
		var deep := 0.02 if id == "rear" else 0.09
		b.size = Vector3(q.size.x + 0.024, q.size.y + 0.022, deep)
		h.mesh = b
		var hm := StandardMaterial3D.new()
		hm.albedo_color = Color(0.07, 0.075, 0.085)
		hm.roughness = 0.6
		h.material_override = hm
		h.layers = 1 << 18
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		h.position.z = -deep * 0.5 - 0.003
		m.add_child(h)
		glass[id] = m


## Another car's glass, the same small cameras.
func change(p_art: Node3D) -> void:
	if art == null or p_art == null or art == p_art: return
	art = p_art
	for id in SPECS:
		_views[id].size.y = roundi(_views[id].size.x / art.mirror_aspect(ART_NAMES[id]))      # its glass may have another shape
		art.mirror_show(ART_NAMES[id], _views[id].get_texture())
		glass[id] = art.mirror_glass(ART_NAMES[id])


## Turn each glass so the driver sees straight behind, like setting mirrors before a drive.
func adjust(eye_local: Vector3) -> void:
	_aimed = true
	if art: return
	for id in glass:
		var m: MeshInstance3D = glass[id]
		var to_eye := (eye_local - m.position).normalized()
		var n := (to_eye + (SPECS[id].aim as Vector3).normalized()).normalized()
		m.basis = Basis.looking_at(-n, Vector3.UP)


## In a headset a late frame means the next one has two steps of driving to do as well, and can be late again, and so on:
## the game sticks at half speed. A mirror is the one thing that can wait, so while frames are late only every other
## frame draws one.
var _drew := false
static func give_way(dt: float, drew: bool) -> bool: return drew and dt > 1.4 / Engine.physics_ticks_per_second


func _process(dt: float) -> void:
	if camera == null: return
	if not _aimed: adjust(to_local(camera.global_position))
	if get_viewport().use_xr and give_way(dt, _drew):
		_drew = false
		return
	_drew = true
	for _i in _order.size():
		var id := _order[_next]
		_next = (_next + 1) % _order.size()
		if _visible(id):
			_draw(id)
			return


const DIP := 7.0                 ## degrees, both door mirrors, for parking lessons only
const CLEAR := 0.03              ## metres in front of the glass where the picture starts, past the housing's own rim
var _tilt := {"left": 0.0, "right": 0.0, "rear": 0.0}


## Tilts the door mirrors down so they show the road beside the back wheels, like the
## mirror-adjust switch. At the normal setting they show nothing nearer than about 7 metres.
## Only the reflection turns. The glass you see stays in its housing: turned for real, its lower
## edge went behind the housing's black back plate, which hid the bottom third of the mirror.
func dip(on: bool) -> void:
	if own and art and art.manual:       # its glass really turns, housing and all
		own.dip(on)
		return
	for id in ["left", "right"]: _tilt[id] = deg_to_rad(DIP if on else 0.0)


## Where each glass is, seen from the seated eye (car space): degrees, yaw + = right, pitch + = up. For Look.place().
func where(eye_local: Vector3) -> Dictionary:
	var out := {}
	for id in glass:
		var g: MeshInstance3D = glass[id]
		var p := to_local(g.global_transform * g.get_aabb().get_center()) - eye_local
		out[id] = Vector2(rad_to_deg(atan2(p.x, -p.z)), rad_to_deg(asin(clampf(p.normalized().y, -1.0, 1.0))))
	return out


func camera_of(id: String) -> Camera3D: return _cams[id]
func aspect_of(id: String) -> float: return float(_views[id].size.x) / _views[id].size.y


func _visible(id: String) -> bool:
	var to: Vector3 = (glass[id].global_position - camera.global_position).normalized()
	return to.dot(-camera.global_basis.z) > 0.42      # within about 65 degrees of straight ahead


func _draw(id: String) -> void:
	aim(id)
	_views[id].render_target_update_mode = SubViewport.UPDATE_ONCE
	redraws += 1


## Puts the mirror's camera where it belongs for the eye now, without drawing.
func aim(id: String, cam: Camera3D = _cams[id]) -> void:
	var m: MeshInstance3D = glass[id]
	if art and art.has_method("set_mirror"):       # its own daylight, glass size and reflection
		art.mirror_aim(ART_NAMES[id], cam, camera.global_position, 260.0)
		if art.manual:                             # only CLEAR is added
			var more := (cam.near + CLEAR) / cam.near
			cam.set_frustum(cam.size * more, cam.frustum_offset * more, cam.near * more, cam.far)
			return
	var g := m.global_transform.orthonormalized() * Transform3D((own.soft(id) if own else Basis.IDENTITY) * Basis(Vector3.RIGHT, _tilt[id]), Vector3.ZERO)
	if art:                      # the same sums as ArtCockpit.mirror_aim, with the tilt and CLEAR
		var spec: Dictionary = art.MIRROR[ART_NAMES[id]]
		var h := g.affine_inverse() * camera.global_position
		var d := maxf(h.z, 0.05)
		var k: float = 1.0 if spec.radius <= 0.0 else 1.0 / (1.0 + 2.0 * d / spec.radius)
		var v: Vector3 = Vector3(h.x, h.y, -d) * k          # the eye behind the glass
		var grow: float = (d * k + CLEAR) / (d * k)
		cam.global_transform = Transform3D(Basis(-g.basis.x, g.basis.y, -g.basis.z), g * v)
		cam.set_frustum(spec.size.y * grow, Vector2(v.x, -v.y) * grow, d * k * grow, 260.0)
		return
	var e := g.affine_inverse() * camera.global_position
	if e.z < 0.05: return
	var size: Vector2 = (m.mesh as QuadMesh).size * float(SPECS[id].wide)
	var c := cam
	# Behind the glass, looking out of it: right and forward both flip, up stays.
	c.global_transform = g * Transform3D(Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD), Vector3(e.x, e.y, -e.z))
	c.set_frustum(size.y, Vector2(e.x, -e.y), e.z, 260.0)

