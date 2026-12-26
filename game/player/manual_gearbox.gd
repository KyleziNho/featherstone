class_name ManualGearbox
extends "res://gearbox/gearbox.gd"
## The Mac's manual gearbox, fitted to this headset: the left glove on the lever, one lever only, staying still
## after a pause, and driving on when the LEFT controller drops out, which it often does.
## Left one gone: the right thumbstick pulled back brakes, pushed up is the next gear, clicked in is a lower gear.

signal speak(text: String)       ## like hint, but also said aloud

const WARN := 1.5                ## seconds without the left controller before it says so
const SPARE := 1.0               ## and before the right thumbstick changes gear
const EVERY := 4.5
const UP := 0.7                  ## thumbstick this far up...
const UP_FOR := 0.10             ## ...for this long is one gear
const LATE := 0.4                ## a squeeze this long before arriving at the lever still counts
const ASK := 0.6                 ## seconds of go in neutral before it asks for a gear
const SLIDE := 4.0               ## and before the lever goes over by itself, so nobody is ever stuck
const LOST_WORDS := ["Left controller lost. Press PS", "Right stick back: brake", "Right stick up: next gear", "Click right stick: lower gear"]

var lost := 0.0                  ## seconds since the left controller could last be seen
var quiet := false               ## exam conditions: no tips, only what you need to go on driving
var taught := false              ## a gear lesson is running and says what to do itself
var kept := true                 ## settings go to disk
var want := 1                    ## the way a lesson wants to go: 1 forward, -1 reverse, 0 = the driver decides
var tips := true                 ## practice: says "Change down". Never in a marked test
var labour := 0.0                ## 0 to 1: flat out and still losing speed, or lugging. The sound follows it
var _slow_for := 0.0
var _said_down := false
var _was_v := 0.0
var _eased := false              ## the clutch works itself only because the left controller is gone
var _was_help := 0
var _kept_clutch := 0.0
var _unjudged := 0.0             ## seconds for which nothing about gears is held against the learner
var _resting := false            ## after a pause or a card: stands still until a pedal is used
var _squeezed := false
var _since := 9.0
var _open_first := false         ## just let go of the lever: open the hand before the wheel
var _was_on := false
var _dwell := 0.0
var _auto_on := false
var _kept := 0.0                 ## brake that was on when the left controller vanished
var _up := 0.0
var _up_ready := false
var _warn := 0.0
var _warned := 0
var _ask := 0.0
var _selector: Node3D
var lit := false                 ## the lever is lit up


func attach(p_car: Node3D, p_rig: Node3D = null, p_cockpit: Node3D = null, use_saved := true) -> void:
	super(p_car, p_rig, p_cockpit, use_saved)
	# The examiner hears of a stall or a start only when both hands were there.
	for c in drive.restarted.get_connections(): drive.restarted.disconnect(c.callable)
	drive.restarted.connect(func():
		if _unjudged <= 0.0: restarted.emit({"in_gear": gear != 0, "clutch_down": clutch > 0.8, "handbrake": handbrake}))
	car.set_gear("D")
	if cockpit:                          # only one lever: hands cannot find the automatic's any more
		_selector = cockpit.selector
		cockpit.selector = null


func detach() -> void:
	if cockpit: cockpit.selector = _selector
	if rig and rig.gloves.size() > 0: rig.gloves[0].visible = true
	super()


func reset() -> void:
	super()
	_resting = false; _ask = 0.0; _kept = 0.0


func save() -> void: if kept: super()


## The stick stands where it is built, whatever was saved: the learner does not want it moved to the hand.
func apply() -> void:
	settings.place = [0.0, 0.0, 0.0]
	super()


func options() -> Array: return super().filter(func(o): return o.id != "place")


# --- Standing still ---------------------------------------------------------------------------

## Like P in the automatic: after a pause or a card nothing moves until a pedal, the lever or the handbrake is used.
func rest() -> void: _resting = true


func parked() -> bool: return _resting or (handbrake and gear == 0 and car.speed_mph < 0.1)


func toggle_handbrake() -> void:
	_resting = false
	super()
	if rig and rig.hints: rig.hints.use("handbrake")
	hint.emit("Handbrake on" if handbrake else "Handbrake off")


func _moved(g: int) -> void:
	_resting = false
	super(g)


func before(dt: float) -> void:
	super(dt)
	var i: Node = car.input
	if _resting:
		if i.throttle > 0.05 or i.brake > 0.1: _resting = false
		else: i.brake = 0.6
	_prompt(dt)


## Go is pressed but nothing can happen: say what is missing. With "clutch works itself" the lever
## goes over by itself in the end.
func _prompt(dt: float) -> void:
	var go: float = car.input.throttle
	if taught or checking() or car.input.has_robot() or not car.enabled or go < 0.1 or (gear == 0 and car.speed_mph > 1.0) or not running or drive.help != Drive.Help.GEARS:
		_ask = 0.0
		return
	if gear != 0 and not handbrake:
		_ask = 0.0
		return
	var was := _ask
	_ask += dt
	if was < ASK and _ask >= ASK:
		if gear != 0: speak.emit("Handbrake off: press Circle" if car.input.vr_on else "Handbrake off")
		else: speak.emit("Lever to 1st" if want > 0 else missing(true) if want < 0 else "Pick a gear first")
	if _ask < SLIDE: return
	_ask = 0.0
	if gear != 0: toggle_handbrake()
	elif want != 0: lever.send(want)


## What is still to do before the car can go this way, in a few words. "" = nothing.
func missing(back: bool) -> String:
	var vr: bool = car.input.vr_on
	if back and gear != -1: return "Click right stick until R" if gone() else reverse_words() if vr else "Press B: reverse"
	if not back and gear < 1: return "Push right stick up: 1st" if gone() else "Push left, then forward: 1st" if vr else "Press full stop: 1st"
	if handbrake: return "Press Circle: handbrake off" if vr else "Press J: handbrake off"
	return ""


## How to put this lever in reverse. From the lever itself, so it stays right whichever gate it has.
func reverse_words() -> String:
	var s: Vector2 = lever.slot(-1)
	return ("Lift, push " if lever.six and lever.need_lift else "Push ") + ("left" if s.x < 0.0 else "right") + (", then forward: R" if s.y < 0.0 else ", then back: R")


## The car was put back for another go. The gear and handbrake stay as they were if they suit the way it goes now.
func put_back(g: int, brake_on: bool, back: bool) -> void:
	if g == 0 or (g < 0) != back or not running: return
	lever.reset(g)
	_last_gear = g
	handbrake = brake_on
	car.reverse = back
	rest()


## In exam conditions the car keeps quiet, as a real one does.
func say(text: String) -> void:
	if quiet and not (text.begins_with("Stalled") or text.begins_with("Stop first")): return
	if text == "Handbrake is on" and _ask > 0.0: return          # _prompt says how to take it off
	if text == "Engine struggling: change down": return           # _strain says it, in practice only
	super(text)


func _watch(dt: float, v: float) -> void:
	super(dt, v)
	_strain(dt, v)


## Too high a gear for the hill or the speed: foot down, engine holding, and the car still gets slower. Only when
## a lower gear would really help: not out of breath already, and not too fast for it.
func _strain(dt: float, v: float) -> void:
	var gaining := (absf(v) - absf(_was_v)) / maxf(dt, 0.001)
	_was_v = v
	var lower: bool = gear > 1 and Drive.S.rpm_at(gear - 1, v) < 5000.0
	var hard: bool = lower and running and drive.grip > 0.5 and car.throttle > 0.5 and car.brake < 0.05 and not handbrake and (drive.lugging or gaining < -0.03)
	_slow_for = _slow_for + dt if hard else maxf(_slow_for - 3.0 * dt, 0.0)
	labour = move_toward(labour, 1.0 if _slow_for > 0.4 else 0.0, dt / 0.5)
	if _slow_for <= 0.0: _said_down = false
	if _slow_for > 1.2:
		_slow_for = 1.2
		if tips and not quiet and not _said_down: hint.emit("Change down")
		_said_down = true


# --- Hands --------------------------------------------------------------------------------------

func vr_hands(p_rig: Node3D, grips: Array[float], dt: float) -> void:
	rig = p_rig
	if _root == null: return
	var c: HandControls = rig.controls
	lost = 0.0 if rig.tracked(0) else lost + dt
	var to_root := _root.global_transform.affine_inverse()
	var hand: Vector3 = to_root * rig.hands[0].global_position
	var knob := Vector3(lever.pos.x, Model.LEN, lever.pos.y)
	var far := lever.far(hand - Vector3(0, Model.LEN, 0))          # to where this hand comes down, not only to the knob
	var grip := grips[0]
	if c.auto: grip = _hold_by_being_there(hand - knob, far, dt)
	var squeeze := grip > (Feel.GRAB_OFF if _squeezed else Feel.GRAB_ON)
	_since = 0.0 if squeeze and not _squeezed else _since + dt
	_squeezed = squeeze
	if not squeeze: _open_first = false
	var busy: bool = rig.grab.held[0] or c.held[0] != ""
	var on_brake: Node3D = _brake_node.get_node_or_null("GripHandbrake") if _brake_node else null
	var brake_far := hand.distance_to(to_root * on_brake.global_position) if on_brake else 9.0
	# Between the lever and the wheel, the nearer one gets the hand.
	var rim: float = rig.grab.rim_distance(rig.wheel_pivot.global_transform.affine_inverse() * rig.hands[0].global_position)
	var a: TouchAreas = rig.areas
	var ours: bool = not busy and minf(a.margin("lever", far), a.margin("brake", brake_far)) < a.margin("wheel", rim)
	var by_hand: bool = settings.stick == "hand" and not placing
	var near: bool = ours and rig.tracked(0) and (by_hand and far < TouchAreas.SIZE.lever[1] or brake_far < TouchAreas.SIZE.brake[1])
	var mine: Array[float] = [grip, 0.0]
	if holds(0):
		if lost > HandControls.LOST:
			mine[0] = 0.0
			if lever.toggle: lever.held = false          # pressed-once grip: nothing else would let it go
	elif not ours or _open_first or (squeeze and _since > LATE and far > 0.06): mine[0] = 0.0
	# The handbrake is nearer the rim than the knob is, so the base would give that hand to the wheel.
	if not lever.held and not busy: _hand_on_brake(mine[0], rig.tracked(0), hand - Vector3(0, Model.LEN, 0))
	super(p_rig, mine, dt)
	var on := holds(0)
	if on: grips[0] = 0.0
	elif _was_on:
		_open_first = squeeze
		c.released.emit("lever", 0)
	if on and not _was_on:
		c.grabbed.emit("lever", 0)
		_resting = false
	_was_on = on
	if near or _open_first or placing: grips[0] = 0.0
	lit = not on and near and a.margin("lever", far) < a.margin("brake", brake_far)
	if lit: a.near("lever")
	elif not on and near: a.near("brake")
	_warnings(dt)


## No L1 in this session: a hand resting on the knob takes it, a hand moved away lets go.
func _hold_by_being_there(off: Vector3, far: float, dt: float) -> float:
	if lost > 0.0: return 1.0 if _auto_on else 0.0
	if _auto_on: _auto_on = off.y < 0.10 and far < Lever.LOSE
	else:
		_dwell = _dwell + dt if far < 0.07 else 0.0
		if _dwell > HandControls.AUTO_DWELL:
			_auto_on = true
			_dwell = 0.0
	return 1.0 if _auto_on else 0.0


## On the knob gear_hand.gd draws the hand, so the plain glove goes away meanwhile.
func _process(dt: float) -> void:
	super(dt)
	if rig and rig.gloves.size() > 0: rig.gloves[0].visible = not (shown and shown.hand.visible and rig.presence._k[0] > 0.6)


## Palm down over the knob, or closed round the handbrake.
func glove_transform() -> Transform3D:
	if _hb_hold:
		var grip_at: Node3D = _brake_node.get_node("GripHandbrake")
		var g: Transform3D = grip_at.global_transform.orthonormalized()
		var back := -grip_at.position.normalized() if grip_at.position.x == 0.0 else Vector3.BACK      # along the handle
		return g * Transform3D(Basis(Vector3.RIGHT.cross(back), Vector3.RIGHT, back), Vector3(0, 0.004, 0))
	return _stick.global_transform.orthonormalized() * Transform3D(Basis(Vector3.DOWN, Vector3.BACK, Vector3.LEFT), Vector3(0, Model.LEN + 0.012, 0.012))


# --- The left controller is gone ------------------------------------------------------------------

## Nothing that a lost controller caused is a fault: the examiner is told nothing about gears until it is back.
func coach_frame() -> Dictionary: return {} if _unjudged > 0.0 else super()


func _stalled() -> void:
	if _unjudged <= 0.0:
		super()
		return
	sounds.play("stall")
	say("Click the right stick to start")


## With the clutch on L2 and L2 gone, the clutch works itself. The right hand keeps its brake and go, so nothing
## it holds changes job. Once L2 is back the car stops and shows the controls again, as for any change.
func _ease(gone_now: bool) -> void:
	if gone_now and not _eased and _map != "l2_brake":
		_eased = true
		_was_help = drive.help
		drive.help = Drive.Help.GEARS
		_map = "l2_brake"
		_check.clear(); _check_on = false
		clutch = 0.0
		if not running: drive.start()
	elif _eased and lost <= 0.0:
		_eased = false
		drive.help = _was_help as Drive.Help

func gone() -> bool: return rig != null and lost > SPARE and rig.spare._silent[0] > SPARE


func vr_pedals(p_rig: Node3D) -> void:
	var there: bool = lost <= 0.0 or p_rig.trigger(0) > 0.03
	if lost > 0.3 and not there: _unjudged = 3.0
	else: _unjudged = maxf(_unjudged - get_process_delta_time(), 0.0)
	if not p_rig.menu_open: _ease(lost > 2.0 and gone())
	super(p_rig)
	if p_rig.menu_open: return
	var input: DriveInput = car.input
	if _map != "l2_brake":           # the foot stays where it was on the clutch too
		if there: _kept_clutch = _vr_clutch
		else: _vr_clutch = _kept_clutch
		return
	# A foot that was on the brake stays on it until go is pressed: losing L2 must not let the car run on.
	if lost <= 0.0 or p_rig.trigger(0) > 0.03: _kept = input.vr_brake
	elif input.vr_go > 0.1: _kept = 0.0
	else: input.vr_brake = maxf(input.vr_brake, _kept)
	_spare_lever(p_rig, get_process_delta_time())


func _spare_lever(p_rig: Node3D, dt: float) -> void:
	var s: Vector2 = p_rig.stick(1)
	if not gone():
		_up = 0.0
		_up_ready = false
		return
	if s.length() < 0.3: _up_ready = true
	_up = _up + dt if _up_ready and s.y > UP and absf(s.x) < 0.5 * s.y else 0.0
	if _up < UP_FOR: return
	_up_ready = false
	_up = 0.0
	next_gear()


## The right thumbstick was clicked in. True when that meant something to the car.
func right_click() -> bool:
	if not running:
		start()
		return true
	if not gone(): return false
	lower_gear()
	return true


func next_gear() -> void:
	var g := gear
	var to := g + 1 if g > 0 else 1
	if g == 0 and car.speed_mph > 3.0: to = Drive.sensible(car.speed).x       # it dropped out of gear on the move
	_send(mini(to, lever.top_gear))


## Down to 1st on the move. Standing still: neutral, then reverse.
func lower_gear() -> void:
	if gear > 1 or car.speed_mph < 1.0: _send(maxi(gear - 1, -1))
	elif gear == 1: say("Stop first")


func _send(g: int) -> void:
	if g == gear or lever.held: return
	lever.send(g)
	rig.pulse(1, 190.0, 0.7, 0.03)


func _warnings(dt: float) -> void:
	if lost < WARN or not rig.tracked(1) and rig.presence.asleep[1]:
		if _warned > 0 and lost <= 0.0:
			hint.emit("Left controller back")
			rig.hints.always = ["", ""]
			_warned = 0
			_warn = 0.0
		return
	_warn -= dt
	if _warn > 0.0: return
	_warn = EVERY
	rig.hints.always = ["", "Stick back  Brake\nStick up  Gear"]
	# On the move the brake matters most, so that comes first.
	var words: String = LOST_WORDS[[1, 0, 2, 3][_warned % 4] if car.speed_mph > 2.0 else _warned % 4]
	if _warned < 3: speak.emit(words)
	else: hint.emit(words)
	if _warned < 2: rig.pulse_both(90.0, 0.8, 0.15)
	_warned += 1
