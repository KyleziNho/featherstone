class_name ManualGearbox
extends "res://gearbox/gearbox.gd"
## The Mac's manual gearbox, fitted to this headset: the left glove on the lever, one lever only, staying still
## after a pause, and driving on when the LEFT controller drops out, which it often does.
## Left one gone: Cross is the next gear, the right thumbstick clicked in is a lower one. Go and brake stay on that stick.

signal speak(text: String)       ## like hint, but also said aloud

const WARN := 1.5                ## seconds without the left controller before it says so
const SPARE := 1.0               ## and before the right thumbstick changes gear
const EVERY := 4.5
const REST_NEAR := 0.030         ## hand this close to the shape of the knob (touch_areas.gd)...
const REST_SLOW := 0.22          ## ...and this slow, m/s...
const REST_FOR := 0.18           ## ...for this long takes it, with no button
const LIFTING := 0.012           ## going up from the knob: the lever waits, so leaving never pulls it out of gear
const LIFTED := 0.060            ## and here the hand has left. In their own changes it rose 1 to 4 cm, leaving 5 to 10
const PAST := 0.085              ## the hand has gone on this far without the lever
const LATE := 0.4                ## a squeeze this long before arriving at the lever still counts
const ASK := 0.6                 ## seconds of go in neutral before it asks for a gear
const SLIDE := 4.0               ## and before the lever goes over by itself, so nobody is ever stuck
const LOST_WORDS := ["Left controller lost. Press PS", "Right stick back: brake", "Cross: next gear", "Click right stick: lower gear"]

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
var _off_was := Vector2.ZERO
var _unjudged := 0.0             ## seconds for which nothing about gears is held against the learner
var _resting := false            ## after a pause or a card: stands still until a pedal is used
var _squeezed := false
var _since := 9.0
var _open_first := false         ## just let go of the lever: open the hand before the wheel
var _was_on := false
var _dwell := 0.0
var _auto_on := false
var _kept := 0.0                 ## brake that was on when the left controller vanished
var _resting_on := false         ## the hand rests on the knob, no button
var _rest_t := 0.0
var _rest_open := true           ## has left since the last time, so it may take it again
var _was_firm := false
var _hand_was := Vector3.ZERO
var _hand_v := Vector3.ZERO
var _height := 0.0               ## of the hand while it works the lever, slowly followed
const DIP_FOR := 0.25            ## a quick change: the hand all but stopped on the knob this short a time ago...
const DIP_GO := 0.014            ## ...and now goes the way the lever goes, not up or past. That takes it as well
var _dip := Vector3.INF          ## where it stopped
var _dip_ago := 9.0
var _from := Vector3.INF         ## the lever is taken from there, so none of the movement is lost
var _wait_at := Vector2.INF      ## where the lever waits while the hand goes up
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
	if rig and rig.controls:
		rig.controls.knob = Vector3.INF
		rig.controls.knob_far = Callable()
	if rig and rig.gloves.size() > 0: rig.gloves[0].visible = true
	super()


func reset() -> void:
	super()
	_resting = false; _ask = 0.0; _kept = 0.0


func save() -> void: if kept: super()


# --- Standing still ---------------------------------------------------------------------------

## Like P in the automatic: after a pause or a card nothing moves until a pedal, the lever or the handbrake is used.
func rest() -> void: _resting = true


func parked() -> bool: return _resting or (handbrake and gear == 0 and car.speed_mph < 0.1)


func toggle_handbrake() -> void:
	_resting = false
	super()
	if rig and rig.hints: rig.hints.use("handbrake")
	if not taught: hint.emit("Handbrake on" if handbrake else "Handbrake off")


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
	if not back and gear < 1: return "Press Cross: 1st" if gone() else "Push left, then forward: 1st" if vr else "Press full stop: 1st"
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
	c.knob = rig.global_transform.affine_inverse() * (_root.global_transform * Vector3(lever.pos.x, Model.LEN, lever.pos.y))
	if not c.knob_far.is_valid(): c.knob_far = func() -> float: return lever.far(_root.global_transform.affine_inverse() * rig.hands[0].global_position - Vector3(0, Model.LEN, 0)) if _root else 9.0
	var to_root := _root.global_transform.affine_inverse()
	var hand: Vector3 = to_root * rig.hands[0].global_position
	var knob := Vector3(lever.pos.x, Model.LEN, lever.pos.y)
	var far := lever.far(hand - Vector3(0, Model.LEN, 0))          # to where this hand comes down, not only to the knob
	var grip := grips[0]
	var elsewhere: bool = rig.grab.held[0] or c.held[0] != "" or c.resting.on[0]
	if c.rest:
		lever.toggle = false
		grip = _rest_on_knob(hand, far, c.raw[0], rig.tracked(0) and not elsewhere, dt)
	elif c.auto: grip = _hold_by_being_there(hand - knob, far, dt)
	var squeeze := grip > (Feel.GRAB_OFF if _squeezed else Feel.GRAB_ON)
	_since = 0.0 if squeeze and not _squeezed else _since + dt
	_squeezed = squeeze
	if not squeeze: _open_first = false
	var busy: bool = elsewhere
	var on_brake: Node3D = _brake_node.get_node_or_null("GripHandbrake") if _brake_node else null
	var brake_far := hand.distance_to(to_root * on_brake.global_position) if on_brake else 9.0
	# Between the lever and the wheel, the nearer one gets the hand.
	var rim: float = rig.grab.rim_distance(rig.wheel_pivot.global_transform.affine_inverse() * rig.hands[0].global_position)
	var a: TouchAreas = rig.areas
	var ours: bool = not busy and minf(a.margin("lever", far), a.margin("brake", brake_far)) < a.margin("wheel", rim)
	var by_hand: bool = settings.stick == "hand"
	var near: bool = ours and rig.tracked(0) and (by_hand and far < TouchAreas.SIZE.lever[1] or brake_far < a.reach("brake"))
	var mine: Array[float] = [grip, 0.0]
	if holds(0):
		if lost > HandControls.LOST:
			mine[0] = 0.0
			if lever.toggle: lever.held = false          # pressed-once grip: nothing else would let it go
	elif not ours or _open_first or (squeeze and not _resting_on and _since > LATE and far > 0.06): mine[0] = 0.0
	# The handbrake is nearer the rim than the knob is, so the base would give that hand to the wheel.
	if not lever.held and not busy and not _resting_on: _hand_on_brake(mine[0], rig.tracked(0), hand - Vector3(0, Model.LEN, 0))
	if lever.held and _wait_at != Vector2.INF: lever._off = _wait_at - _lever_hand(hand)
	var at_take := lever.pos
	super(p_rig, mine, dt)
	if _from != Vector3.INF and lever.held: lever._off = at_take - _lever_hand(_from)
	_from = Vector3.INF
	if not lever.held: _wait_at = Vector2.INF
	var on := holds(0)
	if on: grips[0] = 0.0
	elif _was_on:
		_open_first = squeeze and not _resting_on
		c.released.emit("lever", 0)
	if on and not _was_on:
		c.grabbed.emit("lever", 0)
		_resting = false
	_was_on = on
	if near or _open_first: grips[0] = 0.0
	lit = not on and near and a.margin("lever", far) < a.margin("brake", brake_far)
	if lit: a.near("lever")
	elif not on and near: a.near("brake")
	_warnings(dt)


## The hand as the lever sees it (gear_lever.gd update).
func _lever_hand(h: Vector3) -> Vector2: return Vector2(h.x - lever.lean * h.z, h.z) * Vector2(1.0, Lever.GAIN)


## A hand that rests on the knob has it, with no button. A hand going up from it is leaving: the lever waits where it
## is, then is let go. Squeezing is a firm hold as before, and opening the hand after that lets go at once.
func _rest_on_knob(hand: Vector3, far: float, squeeze: float, free: bool, dt: float) -> float:
	if lost > 0.0:
		_hand_v = Vector3.ZERO
		_hand_was = hand
		return 1.0 if _resting_on and lever.held else squeeze
	var v := (hand - _hand_was) / maxf(dt, 0.001)
	_hand_was = hand
	if v.length() < 12.0: _hand_v = _hand_v.lerp(v, 1.0 - exp(-dt / 0.035))
	var firm := squeeze > (Feel.GRAB_OFF if _was_firm else Feel.GRAB_ON)
	if firm:
		_was_firm = true
		_resting_on = false
		_wait_at = Vector2.INF
		return squeeze
	if _was_firm:
		_was_firm = false
		_rest_open = false
		return 0.0
	if not lever.held:
		_resting_on = false
		var near := rig.areas.shown("lever") + REST_NEAR
		if far > near + 0.02: _rest_open = true
		var may: bool = free and _rest_open and not _hb_hold and settings.stick == "hand" and not placing
		var still: bool = may and far < near and _hand_v.length() < REST_SLOW
		_rest_t = _rest_t + dt if still else 0.0
		_dip_ago = 0.0 if still else _dip_ago + dt
		if still: _dip = hand
		var quick := may and _changing_at_once(hand)
		if _rest_t <= REST_FOR and not quick: return squeeze
		if quick: _from = _dip
		_dip_ago = 9.0
		_rest_t = 0.0
		_resting_on = true
		_height = _dip.y
		_wait_at = Vector2.INF
		return 1.0
	if not _resting_on: return squeeze
	var rise := hand.y - _height
	var flat := Vector2(_hand_v.x, _hand_v.z).length()
	var going_up: bool = rise > LIFTING and _hand_v.y > 0.08 and _hand_v.y > 0.35 * flat
	if going_up or rise > 0.035 and _wait_at != Vector2.INF:
		if _wait_at == Vector2.INF: _wait_at = lever.pos
	elif _wait_at != Vector2.INF:                     # not leaving after all: the lever catches the hand up
		_wait_at = _wait_at.move_toward(_lever_hand(hand) + _off_was, 0.8 * dt)
		if _wait_at.distance_to(_lever_hand(hand) + _off_was) < 0.002: _wait_at = Vector2.INF
	if _wait_at == Vector2.INF:
		_off_was = lever._off
		_height = lerpf(_height, hand.y, 1.0 - exp(-dt / 0.4))
	var past := (_lever_hand(hand) + _off_was).distance_to(lever.pos)
	if rise > LIFTED or past > PAST and _hand_v.length() > 0.3:
		_resting_on = false
		_rest_open = false
		return 0.0
	return 1.0


## The hand touched down and pulls or pushes the lever straight away, along the way it can go from here.
func _changing_at_once(hand: Vector3) -> bool:
	if _dip_ago <= 0.0 or _dip_ago > DIP_FOR or _dip == Vector3.INF: return false
	var d := hand - _dip
	if absf(d.z) < DIP_GO or absf(d.z) < 2.0 * absf(d.y) or absf(d.z) < 1.2 * absf(d.x): return false
	if absf(_hand_v.z) < 2.0 * _hand_v.y or absf(_hand_v.z) < 1.2 * absf(_hand_v.x): return false      # off to the wheel
	return absf(lever.pos.y) > 0.01 and signf(d.z) != signf(lever.pos.y)       # from neutral a hand must rest first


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
	if rig and rig.gloves.size() > 0: rig.gloves[0].visible = not (shown and shown.hand.visible)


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
	if _map == "left_foot": input.vr_brake = p_rig.drive.thumb.brake       # L2 is the clutch: the same thumb as in every car
	if _map != "l2_brake":           # the foot stays where it was on the clutch too
		if there: _kept_clutch = _vr_clutch
		else: _vr_clutch = _kept_clutch
		return
	# A foot that was on the brake stays on it until go is pressed: losing L2 must not let the car run on.
	if lost <= 0.0 or p_rig.trigger(0) > 0.03: _kept = input.vr_brake
	elif input.vr_go > 0.1: _kept = 0.0
	else: input.vr_brake = maxf(input.vr_brake, _kept)


## Cross: right signal, or the next gear while the left controller is off. True when it was used for the gear.
func cross() -> bool:
	if not gone(): return false
	next_gear()
	return true


## The controls check says it for the thumb. A trigger still passes it too.
func check_text() -> String:
	return {"L2 is the BRAKE now. Squeeze it": "BRAKE: pull the right stick back", "R2 is go. Squeeze it": "GO: push the right stick forward"}.get(super(), super())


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
	rig.hints.always = ["", "Stick back  Brake\nCross  Next gear"]
	# On the move the brake matters most, so that comes first.
	var words: String = LOST_WORDS[[1, 0, 2, 3][_warned % 4] if car.speed_mph > 2.0 else _warned % 4]
	if _warned < 3: speak.emit(words)
	else: hint.emit(words)
	if _warned < 2: rig.pulse_both(90.0, 0.8, 0.15)
	_warned += 1
