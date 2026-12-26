class_name Cockpit
extends Node3D
## What you sit in: dash, wheel, dials, bonnet, pillars. Uses the art cockpit when there is one
## and draws its own plain one otherwise (or with --plain), so the car always works on its own.

const LAYER := 1 << 18
const WHEEL_POS := Vector3(0.36, 0.84, -0.34)
const WHEEL_TILT := 24.0      ## degrees back from upright

var pivot: Node3D             ## fixed frame of the wheel (does not spin)
var spin: Node3D              ## the part that turns
var speed_label: Label3D
var gear_label: Label3D
var status_label: Label3D
var arrows: Array[MeshInstance3D] = []
var art: Node3D
var kind := "automatic"       ## or "celica", the manual
var _screen: SubViewport
var screen: DashScreen
var glass: Node3D
var _face := Transform3D.IDENTITY
var blink_on := false
var _blink := 0.0
var _mats := {}
# Gear selector and indicator stalk. hand_controls.gd moves them while a hand is on them.
const SELECTOR_AT := Vector3(-0.01, 0.505, -0.225)      ## middle of its travel
const PLACE := 0.016                                     ## between gear places
const KNOB := 0.125                                      ## its height
var selector: Node3D
var stalk: Node3D
var wiper: Node3D             ## right-hand stalk: washers
var wiper_at := 0.0           ## -1 pushed away .. 1 pulled towards you, while held
var controls: CarControls     ## buttons, dial, window switch and what they do
var face: Node3D              ## the plain cockpit's dials
var lever_at := -1.0          ## 0 = P .. 3 = D while held, below 0 = follow the gear
var stalk_free := true
var stalk_at := 0.0           ## -1 left (down) .. 1 right (up) while held
var _gear := "D"
var _ind := 0
var _wiper_shown := 0.0
var _stalk_home := Transform3D.IDENTITY
var _wiper_home := Transform3D.IDENTITY
var _parts := {}              ## item: its meshes
var _glowing := {}
var _glow: StandardMaterial3D
var _rim_glow: MeshInstance3D

signal tick(on: bool)


func mat(c: Color, rough := 0.8, glow := 0.0) -> StandardMaterial3D:
	var k := "%s %s %s" % [c, rough, glow]
	if not _mats.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = c
			m.emission_energy_multiplier = glow
		_mats[k] = m
	return _mats[k]


func _add(mesh: Mesh, t: Transform3D, m: Material, parent: Node3D = self) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = mesh
	i.transform = t
	i.material_override = m
	i.layers = LAYER
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(i)
	return i


func box(size: Vector3, pos: Vector3, m: Material, rot := Vector3.ZERO, parent: Node3D = self) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _add(b, Transform3D(Basis.from_euler(rot * PI / 180.0), pos), m, parent)


## Thick bar between two points.
func bar(a: Vector3, b: Vector3, w: float, d: float, m: Material) -> void:
	var z := (b - a).normalized()
	var x := Vector3.UP.cross(z).normalized() if absf(z.y) < 0.99 else Vector3.RIGHT
	var bm := BoxMesh.new()
	bm.size = Vector3(w, d, a.distance_to(b))
	_add(bm, Transform3D(Basis(x, z.cross(x), z), (a + b) * 0.5), m)


## Curved surface through rows of points (all rows the same length).
func sheet(rows: Array, m: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for r in rows.size() - 1:
		for c in rows[r].size() - 1:
			for p in [rows[r][c], rows[r + 1][c], rows[r + 1][c + 1], rows[r][c], rows[r + 1][c + 1], rows[r][c + 1]]:
				st.add_vertex(p)
	st.index()
	st.generate_normals()
	var dm: StandardMaterial3D = m.duplicate()
	dm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add(st.commit(), Transform3D.IDENTITY, dm)


func setup(which := "automatic") -> void:
	kind = which
	art = _find_art(kind)
	if art:
		_adopt()
		_fit_art()
	else:
		_plain()
		_wheel()
		_dials()
		_plain_controls()
	_find_controls()
	controls = CarControls.new()
	add_child(controls)
	controls.setup(self)


## The art cockpit, only if it loads completely; anything less and the plain one is used.
func _find_art(which: String) -> Node3D:
	if OS.get_cmdline_user_args().has("--plain") or not ResourceLoader.exists("res://art/art.gd"): return null
	var s: Script = load("res://art/art.gd")
	if s == null or not s.can_instantiate(): return null
	var n: Variant = s.call("cockpit", which)
	if n is Node3D and n.get("model") != null and n.has_method("set_wheel_angle") and n.has_method("mirror_aim") and n.model.has_node("SteeringWheel"): return n
	if n is Node: n.free()
	return null


## Swap to the other car's inside: "automatic" or "celica". Wheel, screen and stalk stay the same objects for
## everyone who holds on to them. Without art (--plain) the one plain cockpit does for both.
func use(which: String) -> void:
	if kind == which: return
	kind = which
	var other := _find_art(which) if art else null
	if other == null: return
	for item in _parts: glow(item, false)
	remove_child(art)
	art.queue_free()
	art = other
	_fit_art()
	art.set_screen_texture(_screen.get_texture())
	_find_controls()
	controls.setup(self)


## How far this car's seat is from the automatic's: the Celica's is 11.5 cm lower.
func low() -> Vector3: return Vector3(0, art.eye().origin.y - VRRig.EYE.y, 0) if art else Vector3.ZERO


## Room above the head for raising the seat.
func headroom() -> float: return 0.10 if art and art.manual else VRRig.SEAT_MAX.y


func _fit_art() -> void:
	add_child(art)
	var w: Node3D = art.model.get_node("SteeringWheel")
	pivot.global_transform = w.global_transform.orthonormalized()
	art.set_gear("D")

	art.set_indicator(0)
	var letter: Node3D = art.model.get_node_or_null("ClusterFrame/GearLetter")
	if art.manual and letter:            # the real one shows no gear, but a learner looks for it: small, in the rev counter
		letter.visible = true
		letter.position = Vector3(-0.0835, 0.016, 0.0016)
		letter.scale = Vector3.ONE * 0.55
		letter.modulate = Color(0.35, 1.0, 0.55)
	selector = art.model.get_node_or_null("Selector")
	stalk = art.model.get_node_or_null("IndicatorStalk")
	wiper = art.model.get_node_or_null("WiperStalk")
	glass = art.model.get_node_or_null("Screen")
	_face = Transform3D.IDENTITY
	lever_at = -1.0
	stalk_free = true
	wiper_at = 0.0
	_wiper_shown = 0.0


func _adopt() -> void:
	pivot = Node3D.new()
	pivot.name = "WheelPivot"
	add_child(pivot)
	# The centre screen becomes the status readout.
	_screen = SubViewport.new()
	_screen.size = Vector2i(768, 432)
	_screen.disable_3d = true
	_screen.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_screen)
	screen = DashScreen.new()
	_screen.add_child(screen)
	art.set_screen_texture(_screen.get_texture())


func _plain_controls() -> void:
	selector = Node3D.new()
	add_child(selector)
	box(Vector3(0.012, 0.08, 0.012), Vector3(0, 0.09, 0), mat(Color(0.30, 0.31, 0.33), 0.4), Vector3.ZERO, selector)
	box(Vector3(0.045, 0.05, 0.05), Vector3(0, KNOB, 0), mat(Color(0.34, 0.36, 0.39), 0.4), Vector3.ZERO, selector)
	stalk = Node3D.new()
	add_child(stalk)
	stalk.transform = Transform3D(pivot.basis, Vector3(0.33, 0.822, -0.405))
	box(Vector3(0.14, 0.014, 0.014), Vector3(-0.07, 0.012, 0.010), mat(Color(0.34, 0.36, 0.39), 0.4), Vector3(0, 8, -10), stalk)
	wiper = Node3D.new()
	add_child(wiper)
	wiper.transform = Transform3D(pivot.basis, Vector3(0.39, 0.822, -0.405))
	box(Vector3(0.14, 0.014, 0.014), Vector3(0.07, 0.012, 0.010), mat(Color(0.34, 0.36, 0.39), 0.4), Vector3(0, -8, 10), wiper)


func _find_controls() -> void:
	if stalk: _stalk_home = stalk.transform
	if wiper: _wiper_home = wiper.transform
	var wheel_node: Node3D = art.model.get_node("SteeringWheel") if art else spin
	for d in [["wheel", wheel_node], ["selector", selector], ["stalk", stalk], ["wiper", wiper], ["lever", art.model.get_node_or_null("GearLever") if art else null]]:
		var l: Array = []
		if d[1] is MeshInstance3D: l.append(d[1])
		if d[1]: l.append_array(d[1].find_children("*", "MeshInstance3D", true, false))
		_parts[d[0]] = l
		_glowing[d[0]] = false
	if _rim_glow: return
	_glow = StandardMaterial3D.new()
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glow.albedo_color = Color(0.10, 0.50, 0.65, 0.55)
	# The wheel gets a soft ring round its rim only: lighting all of it hid the dials.
	var ring := TorusMesh.new()
	ring.inner_radius = 0.166; ring.outer_radius = 0.204
	ring.rings = 48; ring.ring_segments = 10
	var soft: StandardMaterial3D = _glow.duplicate()
	soft.albedo_color.a = 0.28
	_rim_glow = _add(ring, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO), soft, pivot)
	_rim_glow.visible = false


var _flash := 0.0

## The rim lights up for a moment: green when a hand has taken it, amber when it has let go.
func flash_rim(took: bool) -> void:
	_flash = 0.3
	(_rim_glow.material_override as StandardMaterial3D).albedo_color = Color(0.20, 0.95, 0.45, 0.45) if took else Color(1.0, 0.60, 0.10, 0.40)
	_rim_glow.visible = true


func _fade_rim(dt: float) -> void:
	if _flash <= 0.0: return
	_flash -= dt
	if _flash > 0.0: return
	(_rim_glow.material_override as StandardMaterial3D).albedo_color = Color(0.10, 0.50, 0.65, 0.28)
	_rim_glow.visible = is_glowing("wheel")


## Light an item up: "wheel", "selector", "stalk", "wiper" or "lever" (the manual's).
func glow(item: String, on: bool) -> void:
	if _glowing.get(item, on) == on: return
	_glowing[item] = on
	if item == "wheel":
		_rim_glow.visible = on or _flash > 0.0
		return
	for m: MeshInstance3D in _parts[item]: m.material_overlay = _glow if on else null


func is_glowing(item: String) -> bool: return _glowing.get(item, false)


## Top of the gear lever, in the car's space.
func knob() -> Vector3:
	var at := lever_at if lever_at >= 0.0 else float(HandControls.GEARS.find(_gear))
	return SELECTOR_AT + Vector3(0, KNOB, (at - 1.5) * PLACE)


func _stalk_now() -> Transform3D:
	return _stalk_home * Transform3D(Basis(Vector3.BACK, deg_to_rad(-7.0 * (float(_ind) if stalk_free else stalk_at))), Vector3.ZERO)


## A point along the stalk, 0 at the column and 1 at its tip, in the car's space.
func stalk_point(k: float) -> Vector3:
	return _stalk_now() * (Vector3(-0.137, 0.0235, 0.020) * k)


func stalk_up() -> Vector3: return _stalk_home.basis.y


## The same for the right-hand stalk, at rest.
func wiper_point(k: float) -> Vector3: return _wiper_home * (Vector3(0.137, 0.0235, 0.020) * k)
func wiper_pull() -> Vector3: return _wiper_home.basis.z


func _place_controls(car: PlayerCar) -> void:
	_gear = car.gear
	_ind = car.indicator
	if selector and (lever_at >= 0.0 or art == null): selector.position = knob() - Vector3(0, KNOB, 0)
	if stalk and (not stalk_free or art == null): stalk.transform = _stalk_now()
	if wiper and wiper_at != _wiper_shown:
		_wiper_shown = wiper_at
		wiper.transform = _wiper_home * Transform3D(Basis(Vector3.UP, deg_to_rad(-8.0 * wiper_at)), Vector3.ZERO)


func set_status(text: String) -> void:
	if status_label: status_label.text = text
	if screen and screen.status != text:
		screen.status = text
		if screen.face == "status": redraw()


func redraw() -> void:
	if screen == null: return
	screen.queue_redraw()
	_screen.render_target_update_mode = SubViewport.UPDATE_ONCE


## Where a fingertip is on the centre screen: x and y from 0 to 1, z = metres in front of it.
func on_screen(p: Vector3) -> Vector3:
	if glass == null: return Vector3(-1, -1, 1)
	if _face == Transform3D.IDENTITY:
		# Work out the screen's plane from its mesh, whatever way it was modelled.
		var arr := (glass as MeshInstance3D).mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var u: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var tl := 0; var tr := 0; var bl := 0
		for i in v.size():
			if u[i].x + u[i].y < u[tl].x + u[tl].y: tl = i
			if u[i].x - u[i].y > u[tr].x - u[tr].y: tr = i
			if u[i].x - u[i].y < u[bl].x - u[bl].y: bl = i
		var x := v[tr] - v[tl]
		var y := v[bl] - v[tl]
		_face = Transform3D(Basis(x, y, y.cross(x).normalized()), v[tl])
	return _face.affine_inverse() * (glass.global_transform.affine_inverse() * p)


func _plain() -> void:
	var dark := mat(Color(0.075, 0.08, 0.09), 0.9)
	var soft := mat(Color(0.13, 0.135, 0.15), 0.95)
	var trim := mat(Color(0.34, 0.36, 0.39), 0.4)
	var paint := mat(Color(0.05, 0.22, 0.36), 0.25)
	# Dash: a rolled top that falls towards the screen, and a face below it.
	var rows := []
	for p in [Vector2(0.46, -0.36), Vector2(0.72, -0.40), Vector2(0.86, -0.45), Vector2(0.905, -0.52), Vector2(0.915, -0.65), Vector2(0.90, -0.85), Vector2(0.88, -1.02)]:
		var row := []
		for i in 9:
			var x := lerpf(-0.78, 0.78, i / 8.0)
			row.append(Vector3(x, p.x - 0.015 * absf(x), p.y + 0.10 * x * x))
		rows.append(row)
	sheet(rows, dark)
	box(Vector3(1.44, 0.035, 0.02), Vector3(0, 0.70, -0.385), trim)
	# Bonnet: gentle crown, just in view as in a real hatchback.
	rows = []
	for p in [Vector2(0.90, -1.05), Vector2(0.905, -1.25), Vector2(0.88, -1.5), Vector2(0.82, -1.75), Vector2(0.70, -1.93), Vector2(0.52, -2.0)]:
		var row := []
		for i in 9:
			var x := lerpf(-0.80, 0.80, i / 8.0)
			row.append(Vector3(x * (1.0 + (p.y + 1.05) * 0.06), p.x - 0.07 * x * x, p.y + 0.18 * x * x))
		rows.append(row)
	sheet(rows, paint)
	# Pillars, roof edge and doors.
	for s in [-1.0, 1.0]:
		bar(Vector3(s * 0.80, 0.88, -1.0), Vector3(s * 0.62, 1.40, -0.36), 0.055, 0.05, soft)
		bar(Vector3(s * 0.62, 1.40, -0.36), Vector3(s * 0.60, 1.42, 0.9), 0.06, 0.05, soft)
		bar(Vector3(s * 0.74, 0.80, 0.42), Vector3(s * 0.60, 1.42, 0.40), 0.06, 0.13, soft)
		box(Vector3(0.10, 0.55, 1.9), Vector3(s * 0.79, 0.62, -0.05), soft)
		box(Vector3(0.11, 0.03, 1.9), Vector3(s * 0.785, 0.905, -0.05), dark)
		bar(Vector3(s * 0.80, 0.93, -0.60), Vector3(s * 0.90, 0.95, -0.58), 0.05, 0.04, dark)
	sheet([[Vector3(-0.62, 1.40, -0.36), Vector3(0, 1.43, -0.42), Vector3(0.62, 1.40, -0.36)], [Vector3(-0.6, 1.43, 0.3), Vector3(0, 1.47, 0.3), Vector3(0.6, 1.43, 0.3)], [Vector3(-0.6, 1.42, 0.95), Vector3(0, 1.45, 0.95), Vector3(0.6, 1.42, 0.95)]], mat(Color(0.5, 0.5, 0.49), 1.0))
	bar(Vector3(0.0, 1.385, -0.53), Vector3(0.0, 1.43, -0.46), 0.02, 0.02, dark)
	# Middle console, screen housing and floor.
	box(Vector3(0.24, 0.32, 0.8), Vector3(0, 0.42, 0.05), soft)
	box(Vector3(1.5, 0.05, 2.2), Vector3(0, 0.22, 0), dark)


func _wheel() -> void:
	pivot = Node3D.new()
	pivot.name = "WheelPivot"
	add_child(pivot)
	pivot.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-WHEEL_TILT)), WHEEL_POS)
	spin = Node3D.new()
	pivot.add_child(spin)
	var rim := mat(Color(0.055, 0.055, 0.06), 0.75)
	var trim := mat(Color(0.30, 0.31, 0.33), 0.4)
	var t := TorusMesh.new()
	t.inner_radius = 0.170; t.outer_radius = 0.200
	t.rings = 48; t.ring_segments = 12
	_add(t, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3.ZERO), rim, spin)
	var hub := CylinderMesh.new()
	hub.top_radius = 0.058; hub.bottom_radius = 0.066; hub.height = 0.04
	_add(hub, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 0, -0.012)), rim, spin)
	box(Vector3(0.12, 0.030, 0.016), Vector3(-0.112, 0.0, -0.012), trim, Vector3.ZERO, spin)
	box(Vector3(0.12, 0.030, 0.016), Vector3(0.112, 0.0, -0.012), trim, Vector3.ZERO, spin)
	box(Vector3(0.034, 0.12, 0.016), Vector3(0, -0.112, -0.012), trim, Vector3.ZERO, spin)
	# Bright mark at the top so straight ahead is easy to feel and see.
	box(Vector3(0.016, 0.034, 0.034), Vector3(0, 0.185, 0), mat(Color(0.95, 0.62, 0.08), 0.6, 0.4), Vector3.ZERO, spin)
	bar(WHEEL_POS + Vector3(0, -0.02, -0.03), WHEEL_POS + Vector3(0, -0.14, -0.30), 0.09, 0.08, rim)


func label(text: String, size_m: float, c := Color.WHITE) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = 96
	l.pixel_size = size_m / 96.0
	l.outline_size = 0
	l.modulate = c
	l.shaded = false
	l.double_sided = false
	l.layers = LAYER
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return l


func _dials() -> void:
	# Seen through the gap between the rim and the hub.
	face = Node3D.new()
	add_child(face)
	face.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-20)), Vector3(0.36, 0.918, -0.47))
	box(Vector3(0.30, 0.115, 0.012), Vector3(0, 0, -0.01), mat(Color(0.02, 0.025, 0.03), 0.6), Vector3.ZERO, face)
	speed_label = label("0", 0.075)
	speed_label.position = Vector3(-0.012, 0.004, 0.002)
	face.add_child(speed_label)
	var mph := label("mph", 0.02, Color(0.65, 0.72, 0.78))
	mph.position = Vector3(-0.012, -0.040, 0.002)
	face.add_child(mph)
	gear_label = label("D", 0.05, Color(0.5, 0.9, 0.65))
	gear_label.position = Vector3(0.082, 0.004, 0.002)
	face.add_child(gear_label)
	for s in [-1.0, 1.0]:
		var p := PrismMesh.new()
		p.size = Vector3(0.026, 0.022, 0.001)
		var a := _add(p, Transform3D(Basis(Vector3.BACK, s * -PI / 2), Vector3(s * 0.128, 0.004, 0.0)), mat(Color(0.03, 0.10, 0.05), 0.8), face)
		arrows.append(a)
	# Centre screen: what the headset is doing.
	var scr := Node3D.new()
	add_child(scr)
	scr.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(14)) * Basis(Vector3.RIGHT, deg_to_rad(-14)), Vector3(-0.02, 0.985, -0.56))
	box(Vector3(0.30, 0.15, 0.014), Vector3(0, 0, -0.01), mat(Color(0.015, 0.03, 0.045), 0.5), Vector3.ZERO, scr)
	status_label = label("", 0.0165, Color(0.85, 0.93, 1.0))
	status_label.position = Vector3(-0.14, 0.063, 0.002)
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.width = 0.28 / status_label.pixel_size
	scr.add_child(status_label)


func update(car: PlayerCar, wheel_deg: float, dt: float) -> void:
	_fade_rim(dt)
	if art:
		art.set_wheel_angle(wheel_deg)
		art.set_speed(car.speed_mph)
		art.set_gear(car.gearbox.gear_text() if car.gearbox else car.gear)
		art.set_indicator(car.indicator)
		_place_controls(car)
		var lit: bool = art.is_indicator_lit()
		if lit != blink_on: tick.emit(lit)
		blink_on = lit
		return
	spin.basis = Basis(Vector3.BACK, deg_to_rad(-wheel_deg))
	speed_label.text = str(roundi(car.speed_mph))
	gear_label.text = car.gearbox.gear_text() if car.gearbox else car.gear
	_place_controls(car)
	if car.indicator != 0:
		_blink += dt
		var on := fmod(_blink, 0.72) < 0.36
		if on != blink_on: tick.emit(on)
		blink_on = on
	else:
		if blink_on: tick.emit(false)
		blink_on = false
		_blink = 0.0
	for i in 2:
		var lit := blink_on and car.indicator == (-1 if i == 0 else 1)
		arrows[i].material_override = mat(Color(0.2, 1.0, 0.35), 0.8, 2.0) if lit else mat(Color(0.03, 0.10, 0.05), 0.8)
