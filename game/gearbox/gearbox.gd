extends Node
## The manual car. One node, made only when manual is chosen: see CONNECT.md.
## car.gearbox stays null in the automatic.

signal stalled(info: Dictionary)            ## {speed_mph, moving_off, slope}
signal restarted(info: Dictionary)          ## {in_gear, clutch_down, handbrake}
signal gear_changed(from: int, to: int)
signal grind(gear: int)
signal rolled_back(metres: float)
signal wrong_gear(kind: String, gear: int)  ## too_high, too_low, over_rev
signal handbrake_drive(seconds: float)
signal hint(text: String)                   ## a few words, for the dash or voice

const Drive := preload("res://gearbox/drivetrain.gd")
const Lever := preload("res://gearbox/gear_lever.gd")
const Model := preload("res://gearbox/stick_model.gd")
const Sounds := preload("res://gearbox/gear_sounds.gd")
const FILE := "user://gearbox.json"
const HELP := ["gears", "helped", "real"]
const LUG_RPM := 1100.0
const HIGH_RPM := 5500.0
const MPH := 2.23694

## help: gears (clutch works itself, cannot stall), helped (wide bite), real.
## pedals, only for helped and real in VR:
##   "left_foot": L2 clutch, R2 go, right thumbstick pulled back = brake
##   "keep_brake": L2 brake, R2 go, left thumbstick pulled back = clutch
## usb: {clutch/brake/go: {device, axis, rest, full}}; used whenever it is set.
## gate: "5r" = 1 3 5 over 2 4 R; "6" = the old six-speed, R left of 1st with a lift.
var settings := {"help": "gears", "pedals": "left_foot", "gate": "5r", "lift_for_reverse": true, "usb": {}}

var drive := Drive.new()
var lever := Lever.new()
var car: Node3D
var rig: Node3D
var cockpit: Node3D
var sounds: Node3D
var model: Node3D
var clutch := 0.0                ## pedal 0..1, 1 = down
var handbrake := true: set = set_handbrake
var rpm: float: get = _get_rpm
var gear: int: get = _get_gear
var load: float: get = _get_load
var running: bool: get = _get_running

var _stick: Node3D               ## GearLever
var _brake_node: Node3D
var _root: Node3D                ## fixed frame at the lever's pivot
var _rest := {}
var _coast := 0.0
var _change := 9.0
var _rolled := 0.0
var _lug := 0.0
var _high := 0.0
var _hb := 0.0
var _hb_pose := 1.0
var _hb_hold := false
var _hb_press := false
var _hb_y := 0.0
var _still := 9.0
var _said := {}
var _auto_start := 0.0
var _rig_ran := -999
var _flick := false
var _slope := 0.0
var _buzz := 0.0
var _wrong := ""
var _last_gear := 0
var _vr_clutch := -1.0
var _axes := {}

## L2 is the brake in one level and the clutch in the others. A change never happens while moving:
## the game stops the car, swaps the controls, and waits for a press of each before driving.
var _map := "l2_brake"           ## what the triggers and sticks do NOW
var _check: Array = []           ## [[which, words], ...] still to press
var _check_on := false
var _check_down := false
var _check_say := 0.0


func _get_rpm() -> float: return drive.rpm
func _get_gear() -> int: return lever.gear
func _get_load() -> float: return drive.load
func _get_running() -> bool: return drive.running


static func saved() -> Dictionary:
	if not FileAccess.file_exists(FILE): return {}
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return j if j is Dictionary else {}


## rig and cockpit may be null (tests).
func attach(p_car: Node3D, p_rig: Node3D = null, p_cockpit: Node3D = null, use_saved := true) -> void:
	name = "Gearbox"
	car = p_car; rig = p_rig; cockpit = p_cockpit
	if use_saved: settings.merge(saved(), true)
	car.set("gearbox", self)
	sounds = Sounds.new()
	add_child(sounds)
	car.add_child(self)
	lever.allow = _allow
	lever.may_reverse = reverse_open
	lever.moved_to.connect(_moved)
	lever.grinding.connect(_ground)
	lever.click.connect(func(k: float): _pulse(150.0, 0.25 + 0.6 * k, 0.012 + 0.02 * k))
	lever.locked.connect(_locked)
	drive.stalled.connect(_stalled)
	drive.restarted.connect(func(): restarted.emit({"in_gear": gear != 0, "clutch_down": clutch > 0.8, "handbrake": handbrake}))
	if cockpit: _dress()
	apply()
	reset()


## Back to the automatic.
func detach() -> void:
	if car: car.set("gearbox", null)
	if model: model.queue_free()
	if _root: _root.queue_free()
	var old := _art_node("Selector")
	if old: old.visible = true
	queue_free()


func apply() -> void:
	drive.help = maxi(HELP.find(settings.help), 0) as Drive.Help
	lever.need_lift = settings.lift_for_reverse
	var six: bool = str(settings.gate) == "6"
	if six != lever.six and lever.gear in [-1, 6]: lever.reset(0); drive.set_gear(0)
	lever.six = six
	_show_gate()


func set_help(h: String) -> void:
	settings.help = h
	apply()
	save()


func save() -> void:
	if car and car.input.has_robot(): return
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(settings))


## New start or retry: neutral, handbrake on, engine running.
func reset() -> void:
	drive.reset(); lever.reset(0)
	clutch = 0.0; handbrake = true
	if _check_on: _check_down = false
	_coast = 0.0; _rolled = 0.0; _lug = 0.0; _high = 0.0; _hb = 0.0; _still = 9.0; _wrong = ""; _last_gear = 0
	if car: car.reverse = false


func say(text: String) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_said.get(text, -99999)) < 6000: return
	_said[text] = now
	hint.emit(text)


func _pulse(freq: float, amp: float, secs: float) -> void:
	if rig and lever.held: rig.pulse(0, freq, clampf(amp, 0.0, 1.0), secs)


# --- called by the car, once per physics tick -------------------------------------------------

## After input.sample(): reads the clutch, and lever moves from keys, pad or a robot.
func before(dt: float) -> void:
	var input: Node = car.input
	var robot: Variant = input.get("_robot")
	if robot != null:
		if robot.has("handbrake"): handbrake = bool(robot.handbrake)
		if robot.has("gear") and int(robot.gear) != gear and not lever.busy(): lever.send(int(robot.gear))
		clutch = clampf(float(robot.get("clutch", 0.0)), 0.0, 1.0)
	else:
		var want := 1.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 0.0
		_pad()
		for id in Input.get_connected_joypads():
			if Input.is_joy_button_pressed(id, JOY_BUTTON_X): want = 1.0
		var slow := 1.5 if drive.help == Drive.Help.REAL else 0.9     # a key cannot feel for the bite
		var keyed := move_toward(clutch, want, dt / (0.12 if want > clutch else slow))
		if input.vr_on and _vr_clutch >= 0.0: keyed = maxf(_vr_clutch, want)
		var usb := _usb()
		if usb.has("clutch"): keyed = usb.clutch
		if usb.has("brake"): input.brake = maxf(input.brake, usb.brake)
		if usb.has("go"): input.throttle = maxf(input.throttle, usb.go)
		# Helped: a clutch let go in a snap still comes up in about half a second.
		if drive.help == Drive.Help.HELPED and keyed < clutch: keyed = maxf(keyed, clutch - 2.2 * dt)
		clutch = keyed
		_check_controls(dt, input)
	if Engine.get_physics_frames() - _rig_ran > 30: lever.update(dt, Vector3.ONE * 9.0, 0.0, false)
	# "helped" restarts itself once the clutch is right down.
	if not running and drive.help == Drive.Help.HELPED and clutch > 0.9:
		_auto_start += dt
		if _auto_start > 0.6:
			_auto_start = -9.0
			start()
	else: _auto_start = 0.0


## Instead of the automatic's own sums. brake: m/s2 from the foot brake. pitch: + = nose up.
func step(dt: float, v: float, brake: float, pitch: float) -> float:
	if not car.enabled: return move_toward(v, 0.0, 8.0 * dt)
	if _check_on: return move_toward(v, 0.0, 3.5 * dt)
	_slope = -9.81 * sin(pitch)
	drive.gear = lever.gear
	drive.clutch = clutch
	drive.handbrake = handbrake
	var to: float = drive.step(dt, v, car.throttle, brake, _slope)
	car.reverse = gear == -1
	_watch(dt, to)
	return to


func wanted_map() -> String:
	return "l2_brake" if drive.help == Drive.Help.GEARS or settings.usb.has("clutch") else str(settings.pedals)


## True while the car is held for the controls check. The lessons wait for it.
func checking() -> bool: return _check_on or (_needs_check() and car.enabled)
func check_text() -> String: return "Stopping: the controls are changing" if _check.is_empty() else str(_check[0][1])
func _needs_check() -> bool: return car.input.vr_on and not car.input.has_robot() and wanted_map() != _map


func _check_controls(dt: float, input: Node) -> void:
	if not car.enabled: return
	if _check_on and not _check.is_empty() and wanted_map() != _map: _check.clear()      # changed again half way
	if not _check_on:
		if not _needs_check(): return
		_check_on = true
		_check.clear()
		_check_say = 0.0
	_check_say -= dt
	if _check_say <= 0.0:
		_check_say = 6.0
		hint.emit(check_text())
	if _check.is_empty():
		if car.speed_mph > 0.1: return
		if wanted_map() == _map: _check_on = false; return
		_map = wanted_map()                 # standing still: only now do the controls change
		lever.reset(0); drive.reset(); handbrake = true; _last_gear = 0
		_check_down = true                  # let go of everything first
		_check = {
			"l2_brake": [["brake", "L2 is the BRAKE now. Squeeze it"], ["go", "R2 is go. Squeeze it"]],
			"left_foot": [["clutch", "L2 is the CLUTCH now. Squeeze it"], ["brake", "BRAKE: pull the right stick back"], ["go", "R2 is go. Squeeze it"]],
			"keep_brake": [["clutch", "CLUTCH: pull the left stick back"], ["brake", "L2 is still the BRAKE. Squeeze it"], ["go", "R2 is go. Squeeze it"]],
		}[_map]
		_check_say = 0.0
		return
	var at := {"clutch": maxf(_vr_clutch, 0.0), "brake": input.vr_brake, "go": input.vr_go}
	if _check_down:
		if at.values().max() < 0.15: _check_down = false
		return
	var which: String = _check[0][0]
	if at[which] > 0.7:
		_check.pop_front()
		_check_down = true
		_check_say = 0.0
		sounds.play("in")
		if rig: rig.pulse(1 if which == "go" or (which == "brake" and _map == "left_foot") else 0, 200.0, 0.5, 0.05)
		if _check.is_empty():
			_check_on = false
			hint.emit("Good. Handbrake is on, lever in neutral")


# --- what the driver does ----------------------------------------------------------------------

func start() -> void:
	if running: return
	# Real cars let you: it lurches, and DVSA lists it as a fault. The easier levels stop you.
	if clutch < 0.8 and gear != 0 and drive.help != Drive.Help.REAL:
		say("Clutch down first")
		return
	sounds.play("start")
	drive.start()


func toggle_handbrake() -> void: handbrake = not handbrake


func set_handbrake(on: bool) -> void:
	if on != handbrake and sounds and sounds.is_inside_tree(): sounds.play("ratchet" if on else "out")
	handbrake = on


## From keys or pad. Up and down one place, as the lever would go.
func shift(by: int) -> void: lever.send(clampi(gear + by, 0, lever.top_gear))


func _unhandled_key_input(e: InputEvent) -> void:
	if not e.pressed or e.echo or car == null or not car.enabled: return
	var k := (e as InputEventKey).physical_keycode
	match k:
		KEY_PERIOD: shift(1)
		KEY_COMMA: shift(-1)
		KEY_N, KEY_KP_0: lever.send(0)
		KEY_B: lever.send(-1)
		KEY_J: toggle_handbrake()
		KEY_G: start()
		KEY_KP_1, KEY_KP_2, KEY_KP_3, KEY_KP_4, KEY_KP_5, KEY_KP_6:
			if k - KEY_KP_0 <= lever.top_gear: lever.send(k - KEY_KP_0)


## Pad: the right stick is the gate. Up-left 1st, down-left 2nd, up 3rd, down 4th, up-right 5th, down-right R.
func _pad() -> void:
	for id in Input.get_connected_joypads():
		if settings.usb.values().any(func(a): return int(a.device) == id): continue
		var s := Vector2(Input.get_joy_axis(id, JOY_AXIS_RIGHT_X), Input.get_joy_axis(id, JOY_AXIS_RIGHT_Y))
		if s.length() < 0.45: _flick = false
		elif s.length() > 0.8 and absf(s.y) > 0.35 and not _flick:
			_flick = true
			lever.send(lever.gear_at(roundi(clampf(s.x * 1.4, -1.0, 1.0)), s.y < 0.0))
		if Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_DOWN): lever.send(-1)
		if Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_UP): lever.send(0)
		if Input.is_joy_button_pressed(id, JOY_BUTTON_RIGHT_STICK) and not running: start()


func _usb() -> Dictionary:
	var out := {}
	for k in settings.usb:
		var a: Dictionary = settings.usb[k]
		if not Input.get_connected_joypads().has(int(a.device)): continue
		out[k] = clampf(remap(Input.get_joy_axis(int(a.device), int(a.axis)), a.rest, a.full, -0.03, 1.03), 0.0, 1.0)
	return out


## USB pedals: call with true, then every frame while the learner presses ONE pedal right down and
## lets go. Returns {device, axis, rest, full} when it knows; store it in settings.usb["clutch"] etc.
func learn_pedal(begin := false) -> Dictionary:
	for id in Input.get_connected_joypads():
		for a in 8:
			var key := Vector2i(id, a)
			var x := Input.get_joy_axis(id, a)
			if begin or not _axes.has(key): _axes[key] = [x, x]
			if absf(x - _axes[key][0]) > absf(_axes[key][1] - _axes[key][0]): _axes[key][1] = x
			if absf(_axes[key][1] - _axes[key][0]) > 0.7 and absf(x - _axes[key][0]) < 0.1:
				return {"device": id, "axis": a, "rest": _axes[key][0], "full": _axes[key][1]}
	return {}


# --- called by the VR rig, once per frame ------------------------------------------------------

## Before the steering wheel looks at the hands. Takes the left hand if it is on the lever or handbrake.
func vr_hands(p_rig: Node3D, grips: Array[float], dt: float) -> void:
	rig = p_rig
	if _root == null: return
	_rig_ran = Engine.get_physics_frames()
	var hand: Vector3 = _root.global_transform.affine_inverse() * (rig.hands[0] as Node3D).global_position
	hand.y -= Model.LEN
	var free: bool = not rig.grab.held[0]
	if not lever.held and free: _hand_on_brake(grips[0], rig.tracked(0), hand)
	lever.likely = _guess()
	lever.update(dt, hand, grips[0] if free and not _hb_hold else 0.0, rig.tracked(0))
	if model: model.glow(lever.glow and free)
	if holds(0) or (lever.glow and free): grips[0] = 0.0          # this hand is not for the wheel
	# The bite: a fine tremble in the left hand, the only feel a trigger can give.
	_buzz -= dt
	if _buzz <= 0.0 and running and drive.help != Drive.Help.GEARS and drive.slip > 0.1 and drive.grip > 0.04:
		_buzz = 0.05
		rig.pulse(0, 45.0, clampf(0.08 + drive.grip * 0.5, 0.0, 0.4), 0.04)


func _hand_on_brake(grip: float, seen: bool, from_knob: Vector3) -> void:
	var g: Node3D = _brake_node.get_node_or_null("GripHandbrake") if _brake_node else null
	if g == null: return
	var p: Vector3 = _root.global_transform.affine_inverse() * rig.hands[0].global_position
	var d := p.distance_to(_root.global_transform.affine_inverse() * g.global_position)
	var squeeze := grip > (0.35 if _hb_press else 0.55)
	if squeeze and not _hb_press and seen and d < 0.12 and d < (from_knob - Vector3(lever.pos.x, 0, lever.pos.y)).length():
		_hb_hold = true
		_hb_y = p.y
	_hb_press = squeeze
	if not squeeze: _hb_hold = false
	if _hb_hold and seen:
		if p.y > _hb_y + 0.035 and not handbrake: handbrake = true; _hb_y = p.y; rig.pulse(0, 180.0, 0.6, 0.05)
		elif p.y < _hb_y - 0.025 and handbrake: handbrake = false; _hb_y = p.y; rig.pulse(0, 120.0, 0.4, 0.04)


## After the rig has filled in its pedals. In "gears" help nothing changes: L2 brake, R2 go.
func vr_pedals(p_rig: Node3D) -> void:
	if _map == "l2_brake":
		_vr_clutch = -1.0
		return
	if p_rig.menu_open: return
	var input: Node = car.input
	if _map == "keep_brake":
		_vr_clutch = _back(p_rig.stick(0).y)
		input.vr_stick = p_rig.stick(1).x
	else:
		_vr_clutch = clampf((p_rig.trigger(0) - 0.04) / 0.92, 0.0, 1.0)
		input.vr_brake = _back(p_rig.stick(1).y)
		input.vr_stick = p_rig.stick(0).x


static func _back(y: float) -> float:
	return pow(clampf((-y - 0.12) / 0.83, 0.0, 1.0), 1.2)


func holds(i: int) -> bool: return i == 0 and (lever.held or _hb_hold)


## Where to draw the left glove while it holds the lever or handbrake.
func glove_transform() -> Transform3D:
	if _hb_hold:
		var g: Transform3D = (_brake_node.get_node("GripHandbrake") as Node3D).global_transform.orthonormalized()
		return g * Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0))
	return _stick.global_transform.orthonormalized() * Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3(0, Model.LEN + 0.03, 0.01))


# --- what happens -------------------------------------------------------------------------------

## The gear most likely wanted next, from the engine: high means up, low means down. The lever only
## uses it to settle a close call, because a hand in the air cannot feel the gate.
func _guess() -> int:
	if absf(car.speed) < 0.45: return 1
	var g: int = lever.gear if lever.gear > 0 else _last_gear
	if g < 1: return 0
	var r: float = Drive.S.rpm_at(g, car.speed)
	return mini(g + 1, lever.top_gear) if r > 1800.0 else maxi(g - 1, 1) if r < 1500.0 else 0


## Reverse is shut unless the car has all but stopped: about 1 mph.
func reverse_open() -> bool: return car == null or absf(car.speed) < 0.45


func _locked(why: String) -> void:
	_pulse(60.0, 0.4, 0.08)
	say("Lift your hand for reverse" if why == "lift" else "Stop first for reverse")


func _allow(g: int) -> bool:
	var v: float = car.speed if car else 0.0
	if drive.help != Drive.Help.GEARS and running and drive.hold_at(clutch) > 0.12:
		say("Clutch down first")
		return false
	if g == 1 and v < -1.5:
		say("Stop first")
		return false
	if drive.help != Drive.Help.REAL and drive.too_fast_for(g, v):
		say("Too fast for %s" % gear_name(g))
		return false
	return true


static func gear_name(g: int) -> String: return ["reverse", "neutral", "1st", "2nd", "3rd", "4th", "5th", "6th"][g + 1]


func _ground(g: int) -> void:
	sounds.play("grind")
	_pulse(38.0, 0.9, 0.16)
	grind.emit(g)


func _moved(g: int) -> void:
	drive.set_gear(g)
	sounds.play("in" if g != 0 else "out")
	if g == 0:
		_change = 0.0
		return
	if _last_gear != g: gear_changed.emit(_last_gear, g)
	_last_gear = g
	_wrong = ""
	_lug = 0.0; _high = 0.0
	if drive.too_fast_for(g, car.speed): _bad("over_rev")


func _bad(kind: String) -> void:
	if _wrong == kind: return
	_wrong = kind
	wrong_gear.emit(kind, gear)
	say({"too_high": "Engine struggling: change down", "too_low": "Engine loud: change up", "over_rev": "Too low a gear for this speed"}[kind])


func _stalled() -> void:
	sounds.play("stall")
	if rig: rig.pulse_both(30.0, 1.0, 0.18)
	stalled.emit({"speed_mph": car.speed_mph, "moving_off": _still < 3.0, "slope": rad_to_deg(asin(clampf(-_slope / 9.81, -1.0, 1.0)))})
	say("Stalled. Clutch right down" if drive.help == Drive.Help.HELPED else "Stalled. Clutch down, then start")


func _watch(dt: float, v: float) -> void:
	var mph := absf(v) * MPH
	_still = 0.0 if absf(v) < 0.05 else _still + dt
	_change += dt
	var open: bool = gear == 0 or (drive.help != Drive.Help.GEARS and drive.hold_at(clutch) < 0.1)
	_coast = _coast + dt if open and mph > 5.0 else 0.0
	# Rolling the wrong way: against the gear, or backwards out of gear.
	if v * (-1.0 if gear == -1 else 1.0) < -0.02: _rolled += absf(v) * dt
	elif _rolled > 0.0:
		if _rolled > 0.03: rolled_back.emit(_rolled)
		_rolled = 0.0
	_lug = _lug + dt if drive.lugging and gear > 1 else 0.0
	if _lug > 0.8: _bad("too_high")
	_high = _high + dt if rpm > HIGH_RPM and gear > 0 and gear < lever.top_gear and drive.grip > 0.5 else 0.0
	if _high > 1.5: _bad("too_low")
	if handbrake and mph > 2.0:
		_hb += dt
		if _hb > 0.5: say("Handbrake is on")
	elif _hb > 0.0:
		if _hb > 0.7: handbrake_drive.emit(_hb)
		_hb = 0.0


## For the examiner, once a tick. Agreed with EXAMINER; see game/coach/INPUTS.md.
func coach_frame() -> Dictionary:
	var g: bool = drive.help == Drive.Help.GEARS
	return {"help": settings.help, "gear": gear, "rpm": rpm, "clutch": clutch, "handbrake": handbrake, "running": running,
		"coasting": maxf(_coast - 2.0, 0.0), "rolled": _rolled, "lugging": _lug, "sensible": Drive.sensible(car.speed, lever.top_gear),
		"learner": {"clutch": not g, "gears": true, "handbrake": true, "start": drive.help == Drive.Help.REAL},
		"hill_hold": g and drive.hill_help and gear != 0, "lug_rpm": LUG_RPM, "high_rpm": HIGH_RPM, "gears": lever.top_gear}


# --- what you see -------------------------------------------------------------------------------

func _art_node(n: String) -> Node3D:
	var art: Variant = cockpit.get("art") if cockpit else null
	return art.model.get_node_or_null(n) if art and art.get("model") else null


func _dress() -> void:
	_stick = _art_node("GearLever")
	_brake_node = _art_node("Handbrake")
	if _stick == null:
		model = Model.new()
		model.name = "PlainLever"
		cockpit.add_child(model)
		model.build(lever.pattern())
		_stick = model.lever
		_brake_node = model.brake
		var old := _art_node("Selector")
		if old: old.visible = false
	for n in [_stick, _brake_node]: if n: _rest[n] = n.transform
	_root = Node3D.new()
	_root.name = "GearGate"
	_stick.get_parent().add_child(_root)
	_root.transform = _stick.transform
	_show_gate()


## The pattern on the knob always matches the gate in use.
func _show_gate() -> void:
	var art: Variant = cockpit.get("art") if cockpit else null
	if art and art.has_method("set_gate"): art.set_gate("6" if lever.six else "5r")
	if model: model.pattern.text = lever.pattern()


## For the dash: R, N, 1 to 6, or ! when stalled.
func gear_text() -> String:
	if not running: return "!"
	return "R" if gear == -1 else "N" if gear == 0 else str(gear)


func _process(dt: float) -> void:
	if _stick == null: return
	var art: Variant = cockpit.get("art")
	_hb_pose = lerpf(_hb_pose, 1.0 if handbrake else 0.0, 1.0 - exp(-dt * 14.0))
	if art and art.has_method("set_lever"):
		art.set_lever(lever.pos.x, lever.pos.y)
		art.set_revs(rpm)
		art.set_pedals(clutch if drive.help != Drive.Help.GEARS else 1.0 - drive.grip, car.brake, car.throttle)
		art.set_handbrake(_hb_pose)
		return
	_stick.transform = _rest[_stick] * Transform3D(Basis(Quaternion(Vector3.UP, Vector3(lever.pos.x, Model.LEN, lever.pos.y).normalized())), Vector3.ZERO)
	if _brake_node: _brake_node.transform = _rest[_brake_node] * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(28.0) * _hb_pose), Vector3.ZERO)
