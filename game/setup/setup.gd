extends Node
## The driver's own settings: three mirrors, steering wheel, seat. Moved by hand, by the switch on the door, by keys
## or a pad, only while the car stands still. Kept for each car in user://setup.json and used in every drive.
## main.gd makes one and calls attach(self). The hooks are in game/setup/connect.patch.
##
## For others:
##   useful(id) -> bool, why(id) -> String ("it shows only sky"), good(id) -> bool
##   glass_direction(id) -> Vector3, the way the glass faces, in the car's space
##   signal changed(what)      "left", "rear", "right", "wheel", "seat", "all"
##   car.mirrors_bad, car.adjusting

signal changed(what: String)

const View := preload("res://setup/view.gd")
const Hum := preload("res://setup/hum.gd")
const IDS := ["left", "rear", "right"]
const ART := {"left": "Left", "rear": "Centre", "right": "Right"}
const FILE := "user://setup.json"
const LAYER_BACK := 1 << 16      ## the back window's frame: only the middle mirror sees it
const REACH := 0.17              ## metres from the middle mirror where L1 or R1 takes it
const EASY := 0.28               ## the same while the mirror is being asked for
const RIM := 0.13
const LOST := 0.45               ## a hand this far away has let go
const CALM := 0.10               ## seconds of smoothing, so a shaking hand does not show
const WRIST := 0.7               ## degrees of glass for each degree of wrist
const MOTOR := 3.5               ## degrees a second: slow enough to stop where you want
const KEY_TURN := 7.0
const DIP := 7.0                 ## door mirrors down, parking lessons only
const WHEEL_LOW := Vector3(-0.02, -0.005, -4.0)      ## lower or further away, fingers on the rim go into the dash (gearbox/test/clear.gd)
const LEVER_REACH := 0.11
const FINGER := 0.026            ## metres sideways a fingertip may be off
const SEAT_STEP := 0.1           ## metres a second with keys

var main: Node
var car: Node3D
var rig: Node3D
var art: Node3D
var kind := ""
var all := {}                    ## car -> {mirrors, own, column, seat, asked}
var views := {}
var asking := ""                 ## what the session wants: "", seat, wheel, stick, rear, left, right
var held: Array[String] = ["", ""]           ## "rear", "wheel" or "lever" in each hand
var moving := ""                 ## door mirror whose motor runs
var side := 0                    ## the switch: -1 left, 0 off, 1 right
var pad := Vector2.ZERO
var file := FILE
var keep := true
var session: Node                ## comfort.gd while it runs

var _seat := Vector3.INF
var _start := {}                 ## glass as the car came, for a cockpit without set_mirror
var _dip := false
var _soft := {}
var _want := {}                  ## mirror angles before smoothing
var _hand: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _on: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]   ## where the glove sits on what it holds
var _squeezed: Array[bool] = [false, false]
var _late: Array[float] = [9.0, 9.0]
var _tick := Vector2.ZERO
var _finger: Array[String] = ["", ""]
var _ready_to: Array[bool] = [false, false]
var _pushed: Array[bool] = [false, false]
var _touch := {}
var _hum: AudioStreamPlayer
var _pace := 0.0
var _save_in := 0.0
var _check := 0.0
var _glow: Material
var _glowing := false
var _near_was := false
var _was_enabled := false
var _frame: MeshInstance3D
var _warned := false             ## bad mirrors are mentioned once each time the game starts
var _told := 0.0
var _by_stick := false
var _key := {}


func attach(p_main: Node) -> void:
	main = p_main
	car = main.car
	rig = main.rig
	if "setup_node" in rig: rig.setup_node = self
	if "own" in main.mirrors: main.mirrors.own = self
	keep = not main._testing()
	if main.args.has("setup-file"):
		file = main.args["setup-file"]
		keep = true
	_read()
	rig.camera.cull_mask &= ~LAYER_BACK
	for id in ["left", "right"]: main.mirrors.camera_of(id).cull_mask &= ~LAYER_BACK
	_sharpen()
	_glow = StandardMaterial3D.new()
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glow.albedo_color = Color(0.10, 0.50, 0.65, 0.55)
	_hum = AudioStreamPlayer.new()
	_hum.stream = Hum.wave()
	_hum.volume_db = -60.0
	add_child(_hum)
	_new_car()


## The small mirror pictures were made for a flat screen. In a headset they were a blur.
func _sharpen() -> void:
	for id in IDS:
		var v: SubViewport = main.mirrors._views[id]
		var wide := 640 if id == "rear" else 384              # measured by ART on the Mac: no dearer than before
		if v.size.x < wide: v.size = Vector2i(wide, roundi(wide * float(v.size.y) / v.size.x))
		v.msaa_3d = Viewport.MSAA_4X


# --- Which car ------------------------------------------------------------------------------

func _new_car() -> void:
	_drop_all()
	art = main.cockpit.art
	_soft.clear(); _start.clear(); _want.clear(); views.clear(); _touch.clear()
	side = 0; _dip = false
	if art == null:
		kind = ""
		return
	kind = art.kind
	if not all.has(kind): all[kind] = {"mirrors": {}, "own": false, "column": [0.0, 0.0, 0.0], "asked": false}
	for id in IDS:
		var g: Node3D = art.mirror_glass(ART[id])
		_start[id] = g.transform
		var v := View.new()
		v.id = id
		v.size = art.mirror_size(ART[id]) if art.has_method("mirror_size") else art.MIRROR[ART[id]].size
		v.curve = art.MIRROR[ART[id]].radius
		var shell := _node("Shell") as MeshInstance3D
		if shell:
			v.flank = _side_of(shell)
		if art.manual and art.has_method("mirror_view"): v.flank = art.mirror_view().flank
		views[id] = v
	var s: Variant = all[kind].get("seat")
	if s is Array: rig.move_seat(_v3(s) - rig.seat)
	_seat = rig.seat
	if art.has_method("set_column"): _move_column(Vector3.ZERO)        # also brings an older, too low setting back up
	_refit()
	_back_window()
	for t in ["MirrorSwitch/TouchLeft", "MirrorSwitch/TouchOff", "MirrorSwitch/TouchRight", "MirrorPad/TouchUp", "MirrorPad/TouchDown", "MirrorPad/TouchLeft", "MirrorPad/TouchRight"]:
		var n := art.model.get_node_or_null(t) as Node3D
		if n: _touch[t.trim_prefix("Mirror")] = n
	if all[kind].own and all[kind].mirrors.size() == 3:
		for id in IDS: _put(id, _v2(all[kind].mirrors[id]))
	else: set_for_me(false)
	_switch(0)
	_told_car()


## How wide the car is behind the driver, every half metre, from the model itself.
func _side_of(shell: MeshInstance3D) -> PackedVector3Array:
	var wide := {}
	for i in shell.mesh.get_surface_count():
		for p: Vector3 in shell.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			if p.z > 0.25 and p.y > 0.6 and p.y < 1.0: wide[roundi(p.z * 2.0)] = maxf(wide.get(roundi(p.z * 2.0), 0.0), p.x)
	var out := PackedVector3Array()
	for z in wide: out.append(Vector3(wide[z], 0.8, z * 0.5))
	return out


func _node(n: String) -> Node: return art.model.get_node_or_null(n)


## A dark frame with the back window's opening in it, so there is a window to frame.
func _back_window() -> void:
	if _frame: _frame.queue_free()
	_frame = null
	var g := _glass("rear")
	var e: Vector3 = art.eye().origin
	var far := e.distance_to(g.origin)
	var v: RefCounted = views.rear
	var grow: float = (v.window_z - g.origin.z + far) / far
	if art.manual and art.has_method("mirror_view"):          # the cockpit has its own back window for the mirror
		var m: Dictionary = art.mirror_view()
		v.window = m.window; v.window_z = m.window_z
		return
	var s := Vector2(v.size.x * grow * 0.92, v.size.y * grow * 0.86)
	v.window = Rect2(-s.x * 0.5, g.origin.y - 0.02 - s.y * 0.5, s.x, s.y)
	var q := QuadMesh.new(); q.size = Vector2(3.4, 1.8)
	var sh := Shader.new()
	sh.code = "shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
uniform vec2 hole;
void fragment() {
	vec2 p = (UV - 0.5) * vec2(3.4, 1.8);
	vec2 a = abs(p) - hole * 0.5 + 0.05;
	float d = length(max(a, 0.0)) + min(max(a.x, a.y), 0.0) - 0.05;
	if (d < 0.0) discard;
	ALBEDO = mix(vec3(0.012), vec3(0.075, 0.078, 0.085), smoothstep(0.004, 0.022, d)) * (1.0 - 0.45 * smoothstep(0.0, 0.5, p.y + 0.1 + d));
}"
	var mat := ShaderMaterial.new(); mat.shader = sh; mat.set_shader_parameter("hole", s)
	_frame = MeshInstance3D.new()
	_frame.mesh = q; _frame.material_override = mat; _frame.layers = LAYER_BACK
	_frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_frame.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_frame.position = Vector3(0, v.window.get_center().y, v.window_z)
	car.body.add_child(_frame)


# --- Mirrors --------------------------------------------------------------------------------

func _glass(id: String) -> Transform3D:
	return car.body.global_transform.affine_inverse() * (art.mirror_glass(ART[id]) as Node3D).global_transform * Transform3D(soft(id), Vector3.ZERO)


## The automatic's door glass would turn into its fixed housing, so there only the picture turns: mirrors.gd asks for this.
func soft(id: String) -> Basis: return _soft.get(id, Basis.IDENTITY)


## The way the glass faces, in the car's space.
func glass_direction(id: String) -> Vector3: return _glass(id).basis.z.normalized() if art else Vector3.BACK


func _look(id: String) -> RefCounted:
	var v: RefCounted = views[id]
	v.glass = _glass(id).orthonormalized()
	v.eye = rig.eye()
	return v


func good(id: String) -> bool: return art != null and _look(id).good()
func why(id: String) -> String: return _look(id).why_bad() if art else ""
func useful(id: String) -> bool: return why(id) == ""
func advice(id: String) -> String: return _look(id).advice() if art else ""


## Yaw to the car's right and pitch up, in degrees, from the way the car came.
func angles(id: String) -> Vector2: return _v2(all[kind].mirrors.get(id, [0.0, 0.0]))


func limit(id: String) -> Vector2:
	if art and "MIRROR_RANGE" in art and art.has_method("set_mirror"): return art.MIRROR_RANGE[ART[id]]
	return Vector2(30, 20) if id == "rear" else Vector2(14, 12)


func _put(id: String, a: Vector2) -> void:
	var l := limit(id)
	a = a.clamp(-l, l)
	all[kind].mirrors[id] = [a.x, a.y]
	_want[id] = a
	_show(id, a)


func _show(id: String, a: Vector2) -> void:
	if _dip and id != "rear": a.y -= DIP
	var s: Transform3D = _start[id]
	if id != "rear" and not art.manual:
		_soft[id] = s.basis.orthonormalized().inverse() * Basis(Vector3.UP, deg_to_rad(a.x)) * s.basis.orthonormalized() * Basis(Vector3.RIGHT, deg_to_rad(-a.y))
		return
	if art.has_method("set_mirror"):
		art.set_mirror(ART[id], a.x, a.y)
		return
	var g: Node3D = art.mirror_glass(ART[id])
	g.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(a.x)) * s.basis * Basis(Vector3.RIGHT, deg_to_rad(-a.y)), s.origin)


## The angles that are just right from the seat as it is now. Leaves the glass as it was.
func best(id: String) -> Vector2:
	var was := angles(id)
	var l := limit(id)
	var a := Vector2.ZERO
	var dipped := _dip
	_dip = false
	for n in 12:
		_show(id, a)
		var e: Vector2 = _look(id).off()
		if e == Vector2.INF or e.length() < 0.004: break
		_show(id, a + Vector2(0.2, 0)); var ex: Vector2 = (_look(id).off() - e) / 0.2
		_show(id, a + Vector2(0, 0.2)); var ey: Vector2 = (_look(id).off() - e) / 0.2
		var det := ex.x * ey.y - ey.x * ex.y
		if absf(det) < 1e-9: break
		a = (a - Vector2(e.x * ey.y - ey.x * e.y, ex.x * e.y - e.x * ex.y) / det).clamp(-l, l)
	_dip = dipped
	_show(id, was)
	return a


## All three just right for this seat. own = false: they also follow when the seat is moved later.
func set_for_me(tell := true) -> void:
	if art == null: return
	for id in IDS: _put(id, best(id))
	all[kind].own = false
	if tell: _saved("all")


## Parking lessons tip the door mirrors down. The learner's own setting comes back afterwards.
func dip(on: bool) -> void:
	if art == null: return
	_dip = on
	for id in ["left", "right"]: _show(id, angles(id))


# --- Steering column --------------------------------------------------------------------------

func has_column() -> bool: return art != null and art.manual and art.has_method("set_column")
func column() -> Vector3: return _v3(all[kind].column) if art else Vector3.ZERO


func _move_column(d: Vector3) -> void:
	if not has_column(): return
	var c := (column() + d).clamp((art.COLUMN_MIN as Vector3).max(WHEEL_LOW), art.COLUMN_MAX)
	all[kind].column = [c.x, c.y, c.z]
	art.set_column(c.x, c.y, c.z)
	_refit()


## The wheel the hands hold is where the wheel is drawn.
func _refit() -> void:
	var c: Node = main.cockpit
	art.set_wheel_angle(0.0)
	c.pivot.global_transform = (_node("SteeringWheel") as Node3D).global_transform.orthonormalized()
	if "_stalk_home" in c and c.stalk:
		art.set_indicator(0)
		c._stalk_home = c.stalk.transform
	art.set_wheel_angle(rig.grab.angle if rig.origin else 0.0)


# --- Hands --------------------------------------------------------------------------------------

func allowed() -> bool:
	return art != null and car.speed_mph < 0.1 and main.state == main.State.DRIVE and not rig.menu_open


## Called by the rig before the lever and the wheel get the hands. at: hands in the car's space.
## A grip that is used here is set to 0, so nothing else takes it.
func hands(at: Array[Vector3], grips: Array[float], seen: Array[bool], dt: float) -> void:
	if main.cockpit.art != art: _new_car()
	var can := allowed()
	var glow := false
	var to_car: Transform3D = rig.global_transform.affine_inverse()
	for i in 2:
		var grip := _grip(i, grips)
		var squeeze := grip > (Feel.GRAB_OFF if _squeezed[i] else Feel.GRAB_ON)
		_late[i] = 0.0 if squeeze and not _squeezed[i] else _late[i] + dt
		_squeezed[i] = squeeze
		var now := Transform3D((to_car.basis * rig.hands[i].global_basis).orthonormalized(), at[i])
		if held[i] != "":
			if not squeeze or not can or not _follow(i, now, seen[i], dt): _drop(i)
			grips[i] = 0.0
			_off_rim(i)
			continue
		if not can or not seen[i] or rig.grab.held[i] and not (squeeze and _late[i] == 0.0 and _rests(i)) or rig.controls.held[i] != "" or (car.gearbox and car.gearbox.holds(i)): continue
		var item := _near(at[i])
		if item == "rear":
			glow = true
			if not _near_was: rig.pulse(i, 220.0, 0.15, 0.012)
		if item != "" and squeeze and _late[i] < 0.35:
			_off_rim(i)
			_take(i, item, now)
			grips[i] = 0.0
		elif item == "rear" or item == "lever" or asking == "wheel": grips[i] = 0.0
	_near_was = glow
	_light((glow or (asking == "rear" and fmod(Time.get_ticks_msec() / 1000.0, 0.9) < 0.55)) and not held.has("rear"))
	if has_column(): art.set_tilt_lever(1.0 if column_open() else 0.0)
	_fingers(can, seen, dt)


## Hands may rest on the wheel with no button (rest_hold.gd). Then the rig's grip says "holding" for a hand that
## squeezes nothing, so here the real button counts: a resting hand never moves the wheel or a mirror.
func _rests(i: int) -> bool: return "resting" in rig.controls and rig.controls.rest and rig.controls.resting.on[i]


func _grip(i: int, grips: Array[float]) -> float:
	return rig.controls.raw[i] if "resting" in rig.controls and rig.controls.rest and not rig.controls.auto else grips[i]


## This hand is wanted here, so it no longer rests on the wheel.
func _off_rim(i: int, stay_off := false) -> void:
	if not _rests(i) and not (stay_off and "resting" in rig.controls): return
	rig.controls.resting.drop(i)
	rig.grab.let_go_of(i)


## Is the real finger near the switch? A hand on the wheel is drawn on the rim, so rig.fingertip() cannot say.
func _by_switch(i: int) -> bool:
	var glove: Node3D = rig.gloves[i]
	var tip: Vector3 = rig.hands[i].global_transform.orthonormalized() * (glove.global_transform.affine_inverse() * rig.fingertip(i))
	for t in _touch:
		if (_touch[t] as Node3D).global_position.distance_to(tip) < 0.08: return true
	return false


func column_open() -> bool: return held.has("lever") or asking == "wheel"


func _near(p: Vector3) -> String:
	var g := _glass("rear")
	var ends := g.basis.x * 0.10
	if p.distance_to(Geometry3D.get_closest_point_to_segment(p, g.origin - ends, g.origin + ends)) < (EASY if asking == "rear" else REACH): return "rear"
	if not has_column(): return ""
	if column_open() and rig.grab.rim_distance(rig.wheel_pivot.global_transform.affine_inverse() * (car.body.global_transform * p)) < RIM: return "wheel"
	var l := _node("TiltLever/Grip") as Node3D
	if l == null: return ""
	# Between the lever and the rim above it, the rim wins: driving comes first.
	var far: float = (car.body.global_transform.affine_inverse() * l.global_position).distance_to(p)
	if far < LEVER_REACH and far < rig.grab.rim_distance(rig.wheel_pivot.global_transform.affine_inverse() * (car.body.global_transform * p)) - 0.03: return "lever"
	return ""


func _take(i: int, item: String, now: Transform3D) -> void:
	held[i] = item
	_hand[i] = now
	rig.pulse(i, 160.0, 0.7, 0.05)
	main.audio.play("grab")
	var sit := _seat_of(i, item)
	var local := sit.affine_inverse() * now
	if item == "rear":                # the glove goes to the nearest bit of the frame
		var s: Vector2 = views.rear.size * 0.5 + Vector2(0.006, 0.006)
		var p := Vector2(local.origin.x, local.origin.y).clamp(-s, s)
		p.y = -s.y if p.y < 0.01 else s.y
		local.origin = Vector3(p.x, p.y, 0.0)
	elif item == "wheel":
		var p: Vector2 = Vector2(local.origin.x, local.origin.y).normalized() * rig.grab.radius
		local.origin = Vector3(p.x, p.y, 0.0)
	else: local.origin = Vector3.ZERO
	_on[i] = local
	_hold_still(true)


func _seat_of(_i: int, item: String) -> Transform3D:
	var to_car: Transform3D = car.body.global_transform.affine_inverse()
	if item == "rear": return _glass("rear").orthonormalized()
	if item == "wheel": return to_car * rig.wheel_pivot.global_transform
	return to_car * (_node("TiltLever/Grip") as Node3D).global_transform.orthonormalized()


## One frame of a hand that holds something. False when it has let go.
func _follow(i: int, now: Transform3D, seen: bool, dt: float) -> bool:
	if not seen: return true
	var was := _hand[i]
	_hand[i] = now
	var d := now.origin - was.origin
	if d.length() > 0.15: return true                 # a tracking jump, not a hand
	var sit := _seat_of(i, held[i])
	if now.origin.distance_to(sit * _on[i].origin) > LOST: return false
	var turn := (now.basis * was.basis.inverse()).get_euler()
	if turn.length() > 0.6: turn = Vector3.ZERO
	match held[i]:
		"rear":
			# As if holding the frame from the driver's side: pushing it right turns it right, pulling an end turns it that way.
			var joint: Vector3 = art.mirror_joint("Centre") if art.has_method("mirror_joint") else sit.origin
			var r := now.origin - joint
			r.z = maxf(r.z, 0.08)
			var by := r.cross(d) / maxf(r.length_squared(), 0.04)
			var a: Vector2 = _want["rear"] + Vector2(rad_to_deg(by.y + turn.y * WRIST), -rad_to_deg(by.x + turn.x * WRIST)) / float(maxi(held.count("rear"), 1))
			var l := limit("rear")
			_want["rear"] = a.clamp(-l, l)
			if a != _want["rear"] and _tick.distance_to(_want["rear"]) > 0.4: rig.pulse(i, 60.0, 0.5, 0.04); _tick = _want["rear"]
			elif _tick.distance_to(a) > 2.0: rig.pulse(i, 190.0, 0.15, 0.010); _tick = a
		"wheel":
			var n := float(maxi(held.count("wheel"), 1))
			_move_column(Vector3(d.y, d.z, -rad_to_deg(turn.x) * 0.35) / n)
	return true


func _drop(i: int) -> void:
	var what := held[i]
	held[i] = ""
	rig.pulse(i, 110.0, 0.25, 0.025)
	if held.has(what): return
	if what == "rear": all[kind].own = true
	if what != "lever": _saved(what)
	_hold_still(false)


func _drop_all() -> void:
	for i in 2: if held[i] != "": _drop(i)


func holds(i: int) -> bool: return held[i] != ""


## Where to draw the glove, in the world: on the thing, whatever the real hand does.
func glove(i: int) -> Transform3D: return car.body.global_transform * _seat_of(i, held[i]) * _on[i]


# --- The switch on the door ------------------------------------------------------------------

func _fingers(can: bool, seen: Array[bool], dt: float) -> void:
	var push := Vector2.ZERO
	for i in 2:
		var id := ""
		var z := 1.0
		if can and seen[i] and held[i] == "" and (not rig.grab.held[i] or _rests(i)):
			if not _squeezed[i] and _by_switch(i): _off_rim(i, true)       # the rim is close by: it must not pull this hand in
			var tip: Vector3 = rig.fingertip(i)
			var least := FINGER
			for t in _touch:
				var p: Vector3 = (_touch[t] as Node3D).global_transform.orthonormalized().affine_inverse() * tip
				if p.z < -0.05 or p.z > 0.09: continue
				var side_way := Vector2(p.x, p.y).length()
				if side_way < least: least = side_way; id = t; z = p.z
		if id != _finger[i] and not _pushed[i]:
			_finger[i] = id
			_ready_to[i] = false
			if id != "": rig.pulse(i, 220.0, 0.12, 0.012)
		if id == "" or (id != _finger[i]):
			_pushed[i] = false
			_finger[i] = id
			_ready_to[i] = false
			continue
		rig.presence.pointing[i] = true
		if z > 0.010: _ready_to[i] = true
		var was := _pushed[i]
		_pushed[i] = z < (0.008 if was else 0.002) and (was or _ready_to[i])
		if not _pushed[i]: continue
		if not was:
			rig.pulse(i, 200.0, 0.7, 0.03)
			main.audio.play("pick")
			if id.begins_with("Switch"): _switch({"Switch/TouchLeft": -1, "Switch/TouchOff": 0, "Switch/TouchRight": 1}[id])
			elif side == 0: main.say_caption("Pick left or right first")
		if id.begins_with("Pad"): push += {"Pad/TouchUp": Vector2(0, 1), "Pad/TouchDown": Vector2(0, -1), "Pad/TouchLeft": Vector2(-1, 0), "Pad/TouchRight": Vector2(1, 0)}[id]
	if not can and seen.has(true) and art and car.speed_mph >= 0.1 and main.state == main.State.DRIVE: _too_fast(seen, dt)
	if push != Vector2.ZERO: _by_stick = false
	if not _by_stick: drive_motor(push, dt)


## A finger on the switch while rolling: nothing moves, and it says why.
func _too_fast(seen: Array[bool], dt: float) -> void:
	_told -= dt
	if _told > 0.0: return
	for i in 2:
		if not seen[i] or rig.grab.held[i]: continue
		for t in _touch:
			if (_touch[t] as Node3D).global_position.distance_to(rig.fingertip(i)) < 0.02:
				_told = 5.0
				main.say_caption("Stop first, then set mirrors")
				return


func _switch(to: int) -> void:
	side = to
	if art and art.has_method("set_mirror_switch"): art.set_mirror_switch(to)


## The pad is pressed: way is x right, y up.
func drive_motor(way: Vector2, dt: float) -> void:
	way = way.clamp(-Vector2.ONE, Vector2.ONE)
	if way != pad:
		pad = way
		if art and art.has_method("set_mirror_pad"): art.set_mirror_pad(way)
	var id: String = {-1: "left", 1: "right"}.get(side, "")
	var run := way != Vector2.ZERO and id != "" and allowed()
	_pace = move_toward(_pace, 1.0 if run else 0.0, dt / 0.12)
	if run:
		moving = id
		var a: Vector2 = _want[id] + way * MOTOR * _pace * dt
		_put(id, a)
		all[kind].own = true
		_hold_still(true)
		main.mirrors._draw(id)                     # this one every frame, so the picture moves smoothly
	elif moving != "" and _pace <= 0.0:
		var was := moving
		moving = ""
		_saved(was)
		_hold_still(false)
	if _pace > 0.0 and not _hum.playing: _hum.play()
	elif _pace <= 0.0 and _hum.playing: _hum.stop()
	_hum.volume_db = linear_to_db(maxf(_pace, 0.001)) - 26.0
	_hum.pitch_scale = 0.75 + 0.25 * _pace


## Where the finger should go now, for the session's glowing dots.
func touch_point(n: String) -> Node3D: return _touch.get(n)


# --- Keys, pad, left thumbstick --------------------------------------------------------------

## way: x right, y up. Used by the session, for anybody without two controllers.
func nudge(what: String, way: Vector2, dt: float) -> void:
	if way == Vector2.ZERO or not allowed():
		if _by_stick and moving != "": drive_motor(Vector2.ZERO, dt)
		else: _by_stick = false
		return
	match what:
		"rear":
			_put("rear", _want["rear"] + way * KEY_TURN * dt)
			all[kind].own = true
			_later("rear")
		"left", "right":
			var s := -1 if what == "left" else 1
			if side != s: _switch(s)
			_by_stick = true
			drive_motor(way, dt)
		"wheel":
			_move_column(Vector3(way.y, -way.x, 0) * 0.03 * dt)
			_later("wheel")
		"tilt":
			_move_column(Vector3(0, 0, way.y) * 4.0 * dt)
			_later("wheel")
		"seat": rig.move_seat(Vector3(0, way.y, -way.x) * SEAT_STEP * dt)


# --- Every frame ----------------------------------------------------------------------------------

func _process(dt: float) -> void:
	if main == null: return
	if main.cockpit.art != art: _new_car()
	if art == null: return
	if _want.has("rear") and (held.has("rear") or angles("rear").distance_to(_want["rear"]) > 0.01):
		var a := angles("rear").lerp(_want["rear"], 1.0 - exp(-dt / CALM))
		all[kind].mirrors["rear"] = [a.x, a.y]
		_show("rear", a)
		main.mirrors._draw("rear")
	if rig.seat != _seat:
		_seat = rig.seat
		all[kind]["seat"] = [_seat.x, _seat.y, _seat.z]
		if not all[kind].own: set_for_me(false)
		_later("seat")
	if _save_in > 0.0:
		_save_in -= dt
		if _save_in <= 0.0:
			for w in _key: changed.emit(w)
			_key.clear()
			_write()
			_told_car()
	_check -= dt
	if _check <= 0.0: _told_car()


func _later(what: String) -> void:
	_key[what] = true
	_save_in = 0.5


func _saved(what: String) -> void:
	_write()
	_told_car()
	changed.emit(what)


func _told_car() -> void:
	_check = 0.5
	var bad := {}
	for id in IDS:
		var w := why(id) if not _dip or id == "rear" else ""       # tipped down for parking on purpose
		if w != "": bad[id] = w
	if "mirrors_bad" in car: car.mirrors_bad = bad


## Nothing rolls while a hand is on a mirror, and nothing creeps off when it lets go.
func _hold_still(on: bool) -> void:
	if not "adjusting" in car or on == car.adjusting or (not on and (held.count("") < 2 or moving != "")): return
	car.adjusting = on
	if on:
		_was_enabled = car.enabled
		car.enabled = false
	elif _was_enabled and session == null and main.state == main.State.DRIVE:
		car.enabled = true
		car.hold = true


func _light(on: bool) -> void:
	if on == _glowing: return
	_glowing = on
	var house := _node("MirrorCentre/MirrorCentreHousing") as MeshInstance3D
	if house == null: house = _node("MirrorCentre") as MeshInstance3D
	house.material_overlay = _glow if on else null


# --- Menu, session, first time ------------------------------------------------------------------

## Something to ask before this drive? True when it opened a card; `then` goes on afterwards.
func offer(id: String, extra: Dictionary, then: Callable) -> bool:
	if art == null or extra.get("mode") == "comfort" or main._testing() and not main.args.has("offer"): return false
	if kind == "celica" and not all[kind].asked and rig.origin:
		_go_on = then
		main.panel.open("Get comfortable first?", "Seat, wheel and mirrors, about 2 minutes", [{"id": "fit:start", "title": "Yes"}, {"id": "fit:auto_go", "title": "Set them for me"}, {"id": "fit:go", "title": "Skip"}], 3)
		rig.menu_open = true
		return true
	_told_car()
	var bad: Dictionary = car.mirrors_bad if "mirrors_bad" in car else {}
	if bad.is_empty() or _warned or not id.begins_with("rio-"): return false
	_warned = true
	_go_on = then
	var first: String = bad.keys()[0]
	var words: String = bad[first]
	main.panel.open("Check your %s mirror" % {"rear": "middle"}.get(first, first), words.left(1).to_upper() + words.substr(1), [{"id": "fit:auto_go", "title": "Set them for me"}, {"id": "fit:go", "title": "Drive anyway"}], 2)
	rig.menu_open = true
	return true


var _go_on := Callable()

## The Celica, and never done: the menu suggests it first.
func wanted() -> bool: return art != null and (not main._testing() or main.args.has("offer")) and kind == "celica" and not all[kind].asked


## Cards of ours. True when it was one.
func chosen(id: String) -> bool:
	if not id.begins_with("fit:"): return false
	match id.trim_prefix("fit:"):
		"start":
			if art: all[kind].asked = true; _write()
			main.start_level("learn", {"mode": "comfort"})
		"auto_go", "go":
			if art: all[kind].asked = true; _write()
			if id == "fit:auto_go": set_for_me()
			_carry_on()
		_: if session: session.chosen(id.trim_prefix("fit:"))
	return true


func _carry_on() -> void:
	var then := _go_on
	_go_on = Callable()
	if then.is_valid(): then.call()
	else: main._menu()


## After the session: the drive that was about to start, if there was one.
func waiting() -> bool: return _go_on.is_valid()


func new_session() -> Node:
	var s: Node = load("res://setup/comfort.gd").new()
	s.setup = self
	s.game = main
	return s


## Keys and pad go to the session first. True when it used them.
func key(e: InputEvent) -> bool: return session != null and session.key(e)


## Flat screen: where to look now, [yaw, pitch] in degrees, or [].
func looking() -> Array: return session.looking() if session else []


# --- Disk ---------------------------------------------------------------------------------------

static func _v2(a: Variant) -> Vector2: return Vector2(a[0], a[1])
static func _v3(a: Variant) -> Vector3: return Vector3(a[0], a[1], a[2])
static func _numbers(a: Variant, n: int) -> bool: return a is Array and a.size() == n and a.all(func(x): return (x is float or x is int) and is_finite(x) and absf(x) < 90.0)


func _read() -> void:
	all = {}
	if not keep or not FileAccess.file_exists(file): return
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	if not j is Dictionary: return
	for k in j:                                # a damaged part is left out, the rest is kept
		var c: Variant = j[k]
		if not c is Dictionary: continue
		var o := {"mirrors": {}, "own": bool(c.get("own", false)), "column": c.column if _numbers(c.get("column"), 3) else [0.0, 0.0, 0.0], "asked": bool(c.get("asked", false))}
		var m: Variant = c.get("mirrors")
		if m is Dictionary: for id in IDS: if _numbers(m.get(id), 2): o.mirrors[id] = m[id]
		if _numbers(c.get("seat"), 3): o["seat"] = c.seat
		all[k] = o


func _write() -> void:
	if not keep: return
	var f := FileAccess.open(file, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(all))
