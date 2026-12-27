class_name SpareBrake
extends RefCounted
## What happens when one controller is off. The brake is L2, so with no left controller there was no brake
## at all: in the first headset drive the car reached 72 mph and nothing said why.
##
## With the left one gone, the RIGHT thumbstick pulled straight back is the brake. It cannot go on by
## accident: the left one must be out of sight and silent, the stick must have been let go first, and it
## must be pulled well back, not sideways, for a moment. Pushing up or steering with it never brakes.
## From a standstill the car does not move until that brake (or a key or pad) has been used once.

const SILENT := 5.0              ## seconds with no button from a controller that is also out of sight: off
const DEAD := 20.0               ## out of sight and silent this long, or never seen: do not move off without a brake
const SOON := 1.0                ## the spare brake is ready this soon after the left one goes
const ON := 0.6                  ## stick this far back...
const HOLD := 0.12               ## ...for this long
const OFF := 0.4
const ASIDE := 0.6               ## share of sideways allowed

var off: Array[bool] = [false, false]
var pull := 0.0                  ## the spare brake pedal, 0 to 1
var known := false               ## another brake than L2 has been used since the left one went
var waiting := false             ## held at a standstill until it has
var _silent: Array[float] = [1e6, 1e6]
var _life: Array[float] = [1e6, 1e6]         ## seconds since it was seen or pressed; never = very long
var _ready := false
var _t := 0.0


## A button on this controller was pressed, so it is on.
func touched(i: int) -> void:
	_silent[i] = 0.0
	_life[i] = 0.0


## Left is off and right is not: L2 is missing.
func no_brake() -> bool: return off[0] and not off[1]


## Call after the pedals have been read.
func update(rig: VRRig, dt: float) -> void:
	for i in 2:
		_silent[i] += dt
		_life[i] = 0.0 if rig.tracked(i) else _life[i] + dt
		if rig.trigger(i) > 0.03 or rig.grip(i) > 0.03 or rig.stick(i).length() > 0.25: touched(i)
		off[i] = rig.presence.asleep[i] and _silent[i] > SILENT
	if not off[0]: known = false
	_stick(rig, dt)
	waiting = false
	if rig.menu_open: return
	var input := rig.input
	input.vr_brake = maxf(input.vr_brake, pull)
	if not no_brake(): return
	if pull > 0.0 or rig.drive.thumb.braked or _flat_pedal(): known = true
	if known or _life[0] < DEAD or not rig.car.enabled or rig.car.speed_mph > 0.5: return
	waiting = true
	input.vr_go = 0.0
	if rig.car.gear != "P": input.vr_brake = maxf(input.vr_brake, 0.5)


func _stick(rig: VRRig, dt: float) -> void:
	var s := rig.stick(1)
	if rig.menu_open or rig.tracked(0) or rig.presence.lost_for[0] < SOON or _silent[0] < SOON:
		_ready = false
		_t = 0.0
		pull = 0.0
		return
	if s.length() < 0.3: _ready = true
	if pull > 0.0: _t = HOLD if -s.y > OFF else 0.0
	else: _t = _t + dt if _ready and -s.y > ON and absf(s.x) < ASIDE * -s.y else 0.0
	pull = clampf(remap(-s.y, OFF, 1.0, 0.15, 0.75), 0.15, 0.75) if _t >= HOLD else 0.0


## Keys or a pad are working the pedals: they have a brake of their own.
static func _flat_pedal() -> bool:
	for k in [KEY_W, KEY_UP, KEY_S, KEY_DOWN]: if Input.is_physical_key_pressed(k): return true
	for id in Input.get_connected_joypads():
		if Input.get_joy_axis(id, JOY_AXIS_TRIGGER_RIGHT) > 0.3 or Input.get_joy_axis(id, JOY_AXIS_TRIGGER_LEFT) > 0.3: return true
	return false
