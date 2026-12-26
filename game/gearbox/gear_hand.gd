extends Node3D
## What the learner sees at the lever: a left hand resting palm-over on the knob, a soft glow when the
## free hand is near enough, and a small picture of the gate near the road view. Child of the lever.
const LEN := 0.24
const LAYER := 1 << 18
const PALM := Vector3(-0.002, LEN + 0.036, 0.012)
const ORANGE := Color(1.0, 0.52, 0.10)
var hand: Node3D
var halo: MeshInstance3D
var picture: Node3D
var _dot: MeshInstance3D
var _letters := {}
var _fade := 0.0
var on := 0.0                    ## 0 = the real hand, 1 = on the knob
var _six := false
var _plate: StandardMaterial3D


static func _flat(c: Color, top := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	if c.a < 1.0 or top: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if top: m.no_depth_test = true
	return m


func _mesh(mesh: Mesh, mat: Material, parent: Node3D) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = mesh; i.material_override = mat; i.layers = LAYER
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(i)
	return i


## A rounded finger bone from a to b.
func _bone(a: Vector3, b: Vector3, r: float, mat: Material) -> void:
	var c := CapsuleMesh.new()
	c.radius = r; c.height = a.distance_to(b) + 2.0 * r; c.radial_segments = 12; c.rings = 4
	var y := (b - a).normalized()
	var x := y.cross(Vector3(0.3, 0.2, 1.0)).normalized()
	_mesh(c, mat, hand).transform = Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5)


func build() -> void:
	name = "GearHand"
	var skin := StandardMaterial3D.new()
	skin.albedo_color = ORANGE; skin.roughness = 0.85
	skin.emission_enabled = true; skin.emission = Color(1.0, 0.45, 0.05); skin.emission_energy_multiplier = 0.3
	hand = Node3D.new(); hand.visible = false; add_child(hand)
	var s := SphereMesh.new(); s.radius = 0.5; s.height = 1.0; s.radial_segments = 18; s.rings = 10
	var palm := _mesh(s, skin, hand)
	palm.transform = Transform3D(Basis.from_scale(Vector3(0.086, 0.036, 0.092)), Vector3(-0.002, LEN + 0.036, 0.012))
	for i in 4:
		var x := -0.033 + i * 0.021
		var long: float = [0.0, 0.006, 0.008, 0.003][i]
		_bone(Vector3(x, LEN + 0.036, -0.022), Vector3(x, LEN + 0.020, -0.046 - long), 0.0098, skin)
		_bone(Vector3(x, LEN + 0.020, -0.046 - long), Vector3(x * 0.9, LEN - 0.012, -0.040 - long), 0.0088, skin)
	_bone(Vector3(0.034, LEN + 0.030, 0.018), Vector3(0.042, LEN + 0.004, -0.006), 0.0110, skin)
	_bone(Vector3(0.042, LEN + 0.004, -0.006), Vector3(0.030, LEN - 0.016, -0.022), 0.0096, skin)
	_bone(Vector3(0.0, LEN + 0.040, 0.050), Vector3(0.0, LEN + 0.052, 0.105), 0.0240, skin)
	var b := SphereMesh.new(); b.radius = 0.036; b.height = 0.072; b.radial_segments = 18; b.rings = 9
	halo = _mesh(b, _flat(Color(1.0, 0.6, 0.15, 0.35)), self)
	halo.position.y = LEN; halo.visible = false


## at: in the cockpit's space. Faces the eye.
func build_picture(parent: Node3D, at: Vector3, eye: Vector3) -> void:
	picture = Node3D.new(); picture.name = "GatePicture"
	parent.add_child(picture)
	picture.position = at
	picture.basis = Basis.looking_at(at - eye, Vector3.UP)
	picture.visible = false


func draw_gate(six: bool) -> void:
	if picture == null: return
	_six = six
	for c in picture.get_children(): c.free()
	_letters.clear()
	var q := QuadMesh.new(); q.size = Vector2(0.190 if six else 0.150, 0.165)
	_plate = _flat(Color(0.03, 0.045, 0.06, 0.8), true)
	_plate.render_priority = 3
	var back := _mesh(q, _plate, picture)
	back.position.x = -0.021 if six else 0.0
	var line := _flat(Color(0.62, 0.67, 0.72), true); line.render_priority = 4
	var bar := func(a: Vector2, b: Vector2):
		var m := QuadMesh.new(); m.size = (b - a).abs() + Vector2(0.004, 0.004)
		_mesh(m, line, picture).position = Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, 0.001)
	bar.call(Vector2(-0.084 if six else -0.042, 0), Vector2(0.042, 0))
	for x in [-0.042, 0.0, 0.042]: bar.call(Vector2(x, -0.045), Vector2(x, 0.045))
	if six: bar.call(Vector2(-0.084, 0), Vector2(-0.084, 0.045))
	var names := {1: Vector2(-0.042, 1), 2: Vector2(-0.042, -1), 3: Vector2(0, 1), 4: Vector2(0, -1), 5: Vector2(0.042, 1)}
	if six: names[6] = Vector2(0.042, -1); names[-1] = Vector2(-0.084, 1)
	else: names[-1] = Vector2(0.042, -1)
	for g in names:
		var l := Label3D.new()
		l.text = "R" if g < 0 else str(g)
		l.font_size = 64; l.pixel_size = 0.00036; l.outline_size = 0; l.shaded = false; l.no_depth_test = true; l.layers = LAYER; l.render_priority = 5
		l.position = Vector3(names[g].x, names[g].y * 0.064, 0.001)
		picture.add_child(l)
		_letters[g] = l
	var s := SphereMesh.new(); s.radius = 0.0095; s.height = 0.019; s.radial_segments = 16; s.rings = 8
	var dot := _flat(ORANGE, true); dot.render_priority = 6
	_dot = _mesh(s, dot, picture)


const TAKES := 0.1               ## s from the real hand to the knob, and back
## real: the controller, in the world. The drawn hand goes from there to the knob and back, never in one jump.
func update(dt: float, held: bool, near: bool, pos: Vector2, gear: int, r_open: bool, show_picture: bool, real: Variant = null) -> void:
	on = move_toward(on, 1.0 if held else 0.0, dt / TAKES) if real != null else float(held)
	hand.visible = on > 0.0
	if on > 0.0:
		# The wrist stays nearly level while the lever leans, and the arm comes from the left shoulder.
		var tilt: Basis = (get_parent() as Node3D).basis.orthonormalized()
		var want := tilt.slerp(Basis.IDENTITY, 0.65) * Basis(Vector3.UP, 0.40)
		var b := tilt.inverse() * want
		var at := Transform3D(b, Vector3(0, LEN, 0) - b * Vector3(0, LEN, 0))
		if on < 1.0:
			var r: Transform3D = global_transform.affine_inverse() * (real as Transform3D)
			var rb := (r.basis * Basis(Vector3.DOWN, Vector3.BACK, Vector3.LEFT).inverse()).orthonormalized()
			var k := smoothstep(0.0, 1.0, on)          # the palm goes straight there, turning on the way
			var palm := r.origin.lerp(at * PALM, k)
			at.basis = rb.slerp(at.basis.orthonormalized(), k)
			at.origin = palm - at.basis * PALM
		hand.transform = at
	halo.visible = near and not held
	if picture == null: return
	_fade = 0.9 if held else maxf(_fade - dt, 0.0)
	picture.visible = show_picture and _fade > 0.0
	if not picture.visible: return
	_dot.position = Vector3(pos.x, -pos.y * 0.9, 0.003)
	for g in _letters:
		_letters[g].modulate = ORANGE if g == gear else Color(0.35, 0.38, 0.42) if g == -1 and not r_open else Color(0.92, 0.95, 0.98)
