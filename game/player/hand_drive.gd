class_name HandDrive
extends RefCounted
## Everything between the controllers and the car's controls, so the rig needs only one call:
## who is steering (hands or thumbstick), the pedals, the feel in the hands and the recording.

var grab := WheelGrab.new()
var recorder: DriveRecorder           ## null = do not record
var thumb := ThumbPedals.new()        ## the right thumbstick is go and brake
var foot := BrakeFoot.new()
var stick_only := false
var sticky := false                   ## squeeze to hold, squeeze again to let go
var on_stick := false                 ## the thumbstick (or keys) steered last, no hand on the wheel since
var _stick_rest := 9.0                ## seconds since the thumbstick was used


## The thumbstick is being used, or was a moment ago.
func thumb_busy(sticks: Array[Vector2]) -> bool:
	return _stick_rest < 1.5 or StickSteer.sideways(sticks[0]) != 0.0


## pos: hands in the wheel's space. grips: what is left for the wheel (0 when a hand is busy elsewhere).
## other: keys or a pad are steering. auto: L1 and R1 do not work, so grips come from being near.
## pulse: func(hand, hz, strength, seconds).
##
## Who steers: a hand that holds and can be seen; else the thumbstick or keys when they are used; else
## a hand that holds but is lost, for a while; else nobody, and the wheel straightens. Whoever takes
## over starts from where the steering is now, so a change never jerks the car.
func update(pos: Array[Vector3], grips: Array[float], raw_grips: Array[float], triggers: Array[float], sticks: Array[Vector2], seen: Array[bool], dt: float, car: PlayerCar, menu_open: bool, pulse: Callable, other := false, auto := false) -> void:
	var input := car.input
	var v := absf(car.speed)
	# The left thumb steers. The right one has the pedals, so it steers only when the left controller is gone.
	var x := 0.0 if menu_open else StickSteer.sideways(sticks[0])
	if x == 0.0 and not menu_open and not seen[0] and not grab.any_held(): x = StickSteer.sideways(sticks[1])
	_stick_rest = 0.0 if x != 0.0 else _stick_rest + dt
	var squeezes: Array[float] = [0.0, 0.0]
	if stick_only or menu_open: grab.let_go()
	else: squeezes = grips
	grab.sticky = sticky and not auto          # without a button there is no second squeeze
	var before := grab.angle
	grab.update(pos, squeezes, seen, dt, v)
	var firm := false
	for i in 2: firm = firm or (grab.held[i] and grab.lost_for(i) < Feel.LOST_STICK)
	if firm: on_stick = false
	elif not menu_open and (x != 0.0 or other):
		on_stick = true
		grab.let_go()                    # hands that cannot be seen do not block the thumbstick
	if stick_only or on_stick:
		input.vr_wheel_live = false
		grab.follow(Feel.steer_to_wheel(car.steer, v))       # the wheel turns by itself
	else:
		input.vr_wheel_live = grab.any_held() or absf(grab.angle) > 0.5 or absf(before) > 0.5
	input.vr_wheel = Feel.wheel_to_steer(grab.angle, v)
	input.vr_stick = x
	if menu_open: thumb.reset()
	else: thumb.update(sticks[1], dt)
	input.vr_go = 0.0 if menu_open else maxf(pedal(triggers[1]), thumb.go)
	input.vr_brake = 0.0 if menu_open else maxf(pedal(triggers[0]), thumb.brake)
	for i in 2:
		if grab.buzz[i] != null and not menu_open: pulse.call(i, grab.buzz[i][0], grab.buzz[i][1], grab.buzz[i][2])
	if recorder and not menu_open: recorder.update(dt, car, grab, raw_grips, triggers, sticks, pos, seen, auto)


static func pedal(x: float) -> float:
	return clampf((x - 0.04) / 0.92, 0.0, 1.0)
