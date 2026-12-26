extends Node
## "Get comfortable": seat, wheel, gear stick, middle mirror, left, right. One thing at a time, parked, nothing marked.
## Runs as a coach, like the headset check: start_level("learn", {"mode": "comfort"}).
## A picture of the mirror set well is live: the same place seen in a perfectly set glass.

signal say(text: String)
signal finished(result: Dictionary)
signal moved(step: String)

const STEPS := ["seat", "wheel", "stick", "rear", "left", "right"]
const SCALE := 0.30
const FAR := 0.60
const KNOCK := {"rear": Vector2(10, -5), "left": Vector2(-7, 6), "right": Vector2(7, 6)}     ## as if somebody else drove it last
const GREEN := Color(0.50, 0.95, 0.65)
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
var game: Node
var car: Node3D
var rig: Node3D
var world: Node
var order: Array = []
var k := -1
var done := false
var fresh := true                ## the mirrors were never set by hand
var _panel_home := Transform3D.IDENTITY
var _board: Node3D
var _hint: Label3D
var _tick: Node3D
var _view: SubViewport
var _cam: Camera3D
var _mat: ShaderMaterial
var _best := Vector2.ZERO
var _frames := 0
var _good_for := 0.0
var _was_good := false
var _touched := false
var _squeeze := 0.0
var _dots: Array = []
var _follower: Node3D
var _t := 0.0


func start(_level: Dictionary, p_car: Node3D, p_world: Node) -> void:
	car = p_car; world = p_world; rig = game.rig
	if setup.session != self: _panel_home = game.panel.transform
	setup.session = self
	done = false; k = -1
	order = STEPS.filter(func(s): return (s != "seat" or rig.origin != null) and (s != "wheel" or setup.has_column()) and (s != "stick" or (car.gearbox != null and rig.origin != null)))
	if setup.art == null: order = []
	fresh = setup.art != null and not setup.all[setup.kind].own
	car.enabled = false
	_someone_behind()
	next.call_deferred()


func _exit_tree() -> void:
	_leave()


func _leave() -> void:
	if setup.session != self: return
	setup.session = null
	setup.asking = ""
	if car.gearbox and "placing" in car.gearbox: car.gearbox.placing = false
	if setup.art:
		setup._drop_all()
		for id in setup.IDS:                    # never leave one knocked out of place
			if fresh and not setup.good(id): setup._put(id, setup.best(id))
		setup._switch(0)
		setup._saved("all")
	_clear()
	if is_instance_valid(_follower): _follower.queue_free()
	game.panel.transform = _panel_home
	if rig.hints: rig.hints.only = []
	game._place_ui()


func step() -> String: return order[k] if k >= 0 and k < order.size() else ""


func next() -> void:
	if done: return
	_clear()
	if car.gearbox and "placing" in car.gearbox: car.gearbox.placing = false
	if step() in setup.IDS and not setup.good(step()) and fresh: setup._put(step(), setup.best(step()))
	k += 1
	_good_for = 0.0; _was_good = false; _touched = false; _squeeze = 0.0; _t = 0.0
	if k >= order.size(): return _end()
	var s := step()
	setup.asking = s
	if s == "stick": car.gearbox.placing = true
	if s in setup.IDS:
		if fresh: setup._put(s, setup.angles(s) + KNOCK[s])
		_best = setup.best(s)
		_make_board(s)
		if s != "rear":
			setup._switch(0)
			_make_dots()
	_card()
	game.voice.speak(_words(s)[0])          # aloud only: the words are on the card already
	moved.emit(s)


func _end() -> void:
	done = true
	var drive: bool = setup.waiting()
	_leave()
	finished.emit({"good": "All set", "fix": "Saved. Your mirrors stay like this in every drive.", "cards": [{"id": "fit:go", "title": "Start the drive"}, {"id": "menu", "title": "Menu"}] if drive else [{"id": "mock", "title": "Mock test"}, {"id": "menu", "title": "Menu"}]})


func chosen(id: String) -> void:
	match id:
		"next": next()
		"auto":
			setup._move_column(-setup.column())
			setup.set_for_me()
			fresh = false
			k = order.size() - 1
			next()
		"closer": rig.move_seat(Vector3(0, 0, -0.03))
		"further": rig.move_seat(Vector3(0, 0, 0.03))
		"higher": rig.move_seat(Vector3(0, 0.02, 0))
		"lower": rig.move_seat(Vector3(0, -0.02, 0))


# --- Words ------------------------------------------------------------------------------------

## [what to do, at most six words; what it should look like]
func _words(s: String) -> Array:
	var hands := by_hand()
	var switch: bool = hands and setup.touch_point("Pad/TouchUp") != null
	match s:
		"seat": return ["Can you see and reach everything?", "Sit back in your real chair first" if hands else "Arrows move the seat"]
		"wheel": return ["Squeeze L1, move the wheel" if hands else "Move the wheel", "Up, down, closer, further" if hands else "Arrows move it, Shift and arrows tilt"]
		"stick": return ["Rest your hand on the stick", "Then squeeze L1. The stick stays put"]
		"rear": return ["Squeeze L1. Turn the mirror." if hands else "Arrows turn the mirror", "Frame the whole back window"]
	return [("Switch to %s. Press the pad." % s) if switch else "Left thumbstick turns the glass" if hands else "Arrows turn the %s mirror" % s, "Thin strip of car, horizon halfway"]


func by_hand() -> bool: return rig.origin != null and not rig.no_controllers()


func _card() -> void:
	var s := step()
	var w := _words(s)
	var list := [{"id": "fit:next", "title": "Skip"}, {"id": "fit:auto", "title": "Set them for me"}]
	if s == "seat": list = [{"id": "fit:next", "title": "Next"}, {"id": "fit:auto", "title": "Set them for me"}, {"id": "fit:closer", "title": "Closer"}, {"id": "fit:further", "title": "Further"}, {"id": "fit:higher", "title": "Higher"}, {"id": "fit:lower", "title": "Lower"}]
	game.panel.open(w[0], "%s   %d of %d" % [w[1], k + 1, order.size()], list, 2)
	var a := _place(s)
	game.panel.transform = _facing(a.card, FAR, SCALE)
	_was_good = false
	# The small labels by the hands: this step's button, not the pedals.
	if rig.hints: rig.hints.only = {"rear": ["L1  Hold", "R1  Hold"], "wheel": ["L1  Hold", "R1  Hold"], "stick": ["L1  Hold", ""]}.get(s, ["", ""])


func _put_title(i: int, text: String) -> void:
	if i >= game.panel.cards.size(): return
	for c in game.panel.cards[i].back.get_children(): if c is Label3D: c.text = text; return


# --- Where things float: yaw right and pitch up from the driver's eye, in degrees --------------------

func _place(s: String) -> Dictionary:
	if s in setup.IDS:
		var g: Vector2 = _seen_at(setup._glass(s).origin)
		match s:
			"rear": return {"look": Vector2(g.x + 4, -10), "board": Vector2(g.x, g.y - 15), "card": Vector2(g.x, -28)}
			"left": return {"look": Vector2(g.x + 13, -14), "board": Vector2(g.x + 23, g.y - 7), "card": Vector2(g.x + 23, g.y - 25)}
			"right": return {"look": Vector2(g.x - 22, -9), "board": Vector2(g.x - 25, g.y + 8), "card": Vector2(g.x - 52, g.y + 5)}
	return {"look": Vector2(-14, -12), "card": Vector2(-30, -12)}


func _seen_at(p: Vector3) -> Vector2:
	var d: Vector3 = (p - rig.eye()).normalized()
	return Vector2(rad_to_deg(atan2(d.x, -d.z)), rad_to_deg(asin(d.y)))


func _facing(a: Vector2, far: float, size: float) -> Transform3D:
	var way := Basis(Vector3.UP, deg_to_rad(-a.x)) * Basis(Vector3.RIGHT, deg_to_rad(a.y)) * Vector3.FORWARD
	return Transform3D(Basis.looking_at(way, Vector3.UP).scaled(Vector3.ONE * size), rig.eye() + way * far)


## Flat screen: [yaw to the left, pitch] for the camera.
func looking() -> Array:
	var a: Vector2 = _place(step()).look
	return [-a.x, a.y]


# --- The picture beside the mirror ---------------------------------------------------------------

func _make_board(s: String) -> void:
	var size: Vector2 = setup.views[s].size
	_view = SubViewport.new()
	_view.size = Vector2i(512, roundi(512.0 * size.y / size.x))
	_view.msaa_3d = Viewport.MSAA_2X
	_view.positional_shadow_atlas_size = 0
	_view.use_xr = false
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cam.cull_mask = game.mirrors.camera_of(s).cull_mask
	_cam.current = true
	_view.add_child(_cam)
	_board = Node3D.new()
	car.body.add_child(_board)
	_board.transform = _facing(_place(s).board, FAR - 0.02, 1.0)
	var pic := size * (1.0 if s == "rear" else 1.1)
	var back := CardPanel.plate(Vector2(pic.x + 0.024, pic.y + 0.072), CardPanel.BASE, 0.014, 0)
	_board.add_child(back)
	var q := MeshInstance3D.new()
	var m := QuadMesh.new(); m.size = pic; q.mesh = m
	var sh := Shader.new(); sh.code = PICTURE
	var mat := ShaderMaterial.new(); _mat = mat; mat.shader = sh; mat.render_priority = 2
	mat.set_shader_parameter("view", _view.get_texture())
	mat.set_shader_parameter("size", pic)
	mat.set_shader_parameter("inner", {"left": 1.0, "right": -1.0}.get(s, 0.0))
	mat.set_shader_parameter("strip", setup.View.STRIP)
	q.material_override = mat; q.layers = CardPanel.LAYER
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.position = Vector3(0, 0, 0.003)
	_board.add_child(q)
	var top := CardPanel.text("Make it look like this", 0.0135, CardPanel.DIM)
	top.position = Vector3(0, pic.y * 0.5 + 0.018, 0.004)
	_board.add_child(top)
	_hint = CardPanel.text("", 0.0165, Color(1.0, 0.80, 0.36))
	_hint.position = Vector3(0, -pic.y * 0.5 - 0.018, 0.004)
	_board.add_child(_hint)
	_tick = CardPanel.icon(true, 0.024)
	_tick.position = Vector3(-0.040, -pic.y * 0.5 - 0.018, 0.005)
	_tick.visible = false
	_board.add_child(_tick)
	_frames = 0


func _draw_picture() -> void:
	var s := step()
	var was: Vector2 = setup.angles(s)
	setup._show(s, _best)
	game.mirrors.aim(s, _cam)
	setup._show(s, was)
	if "HEADROOM" in setup.art and _cam.environment: _mat.set_shader_parameter("gain", setup.art.HEADROOM)      # stored darker, as in cockpit.gd
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE


## Soft rings on the switch: first the side, then the way the glass has to go.
func _make_dots() -> void:
	for n in 1:
		var d := CardPanel.plate(Vector2(0.026, 0.026), Color(0.35, 0.90, 1.0, 0.75), 0.013, 3)
		d.visible = false
		car.body.add_child(d)
		_dots.append(d)


func _move_dots() -> void:
	if _dots.is_empty(): return
	var s := step()
	var want: int = -1 if s == "left" else 1
	var n: String = "Switch/TouchLeft" if want < 0 else "Switch/TouchRight"
	if setup.side == want:
		var a: String = setup.advice(s)
		n = "" if a == "" else "Pad/TouchUp" if a.begins_with("Up") else "Pad/TouchDown" if a.begins_with("Down") else "Pad/TouchLeft" if a.ends_with("left") else "Pad/TouchRight"
	var at: Node3D = setup.touch_point(n)
	_dots[0].visible = at != null and by_hand() and not setup.good(s) and fmod(_t, 0.9) < 0.6
	if at: _dots[0].global_transform = at.global_transform.orthonormalized() * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.0015))


func _clear() -> void:
	for d in _dots: d.queue_free()
	_dots.clear()
	if _board: _board.queue_free()
	if _view: _view.queue_free()
	_board = null; _view = null; _hint = null; _tick = null


## A car waiting behind, so the mirrors have something to show.
func _someone_behind() -> void:
	if is_instance_valid(_follower): _follower.queue_free()
	_follower = load("res://art/art.gd").vehicle("hatchback", Color(0.16, 0.30, 0.55))
	world.add_child(_follower)
	_follower.global_transform = car.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 0, 13.0))


# --- Every frame ---------------------------------------------------------------------------------------

func _process(dt: float) -> void:
	if done or setup == null or setup.session != self: return
	if game.state != game.State.DRIVE:
		if game.panel.transform != _panel_home: game.panel.transform = _panel_home; game._place_ui()
		if _board: _board.visible = false
		return
	if k < 0: return
	if not game.panel.visible: _card()             # back from the pause card
	if _board: _board.visible = true
	_t += dt
	car.enabled = false
	setup.nudge(_nudging(), _way(), dt)
	var s := step()
	if s in setup.IDS:
		_frames += 1
		if _frames % 8 == 1: _draw_picture()
		_move_dots()
		var a: String = setup.advice(s)
		_good_for = _good_for + dt if a == "" else 0.0
		_hint.text = a if _good_for < 0.25 else "Good"
		_hint.modulate = Color(1.0, 0.80, 0.36) if _good_for < 0.25 else GREEN
		_tick.visible = _good_for >= 0.25
		_told(_good_for >= 0.25)
	elif s == "wheel":
		if setup.held.has("wheel") or _way() != Vector2.ZERO: _touched = true
		_told(_touched and not setup.held.has("wheel"))
	elif s == "stick" and not _touched:
		_squeeze = _squeeze + dt if rig.grip(0) > 0.5 and rig.tracked(0) else 0.0
		if _squeeze > 0.4:
			car.gearbox.land_here()              # only the grab area learns; the stick stays where it is
			if "told" in game.settings and not game.settings.told.has("did:place"): game.settings.told.append("did:place"); game._save()
			_touched = true
			rig.pulse(0, 180.0, 0.7, 0.06)
			_told(true)


func _told(good: bool) -> void:
	if good == _was_good: return
	_was_good = good
	_put_title(0, "Next" if good else "Skip")
	if good:
		game.audio.play("good")
		if rig.origin: rig.pulse_both(180.0, 0.35, 0.04)


# --- Keys, pad, left thumbstick --------------------------------------------------------------------------

func _nudging() -> String: return "tilt" if step() == "wheel" and Input.is_physical_key_pressed(KEY_SHIFT) else step()


func _way() -> Vector2:
	var w := Vector2(float(Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_LEFT)), float(Input.is_physical_key_pressed(KEY_UP)) - float(Input.is_physical_key_pressed(KEY_DOWN)))
	for id in Input.get_connected_joypads():
		w += Vector2(float(Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_RIGHT)) - float(Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_LEFT)), float(Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_UP)) - float(Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_DOWN)))
	if rig.origin and step() != "stick":
		var t: Vector2 = rig.stick(0)
		if t.length() > 0.3: w += t
	return w.clamp(-Vector2.ONE, Vector2.ONE)


## Arrows and the d-pad move the mirror; W A S D, or LB and RB, pick a card; Enter or A presses it.
func key(e: InputEvent) -> bool:
	if done or game.state != game.State.DRIVE: return false
	if e is InputEventKey: return e.physical_keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]
	if e is InputEventJoypadButton:
		if e.pressed and e.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
			game.panel.move(Vector2i(-1 if e.button_index == JOY_BUTTON_LEFT_SHOULDER else 1, 0))
			return true
		return e.button_index in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN]
	return false
