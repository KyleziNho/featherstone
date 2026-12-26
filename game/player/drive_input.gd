class_name DriveInput
extends Node
## One place that turns headset controllers, keyboard, Xbox pad or a test robot into
## steer (-1 left .. +1 right), throttle and brake (0..1), and the indicator.

var car: PlayerCar
var steer := 0.0
var throttle := 0.0
var brake := 0.0
var indicator := 0

# Filled in by the VR rig each frame.
var vr_on := false
var vr_go := 0.0
var vr_brake := 0.0
var vr_wheel_live := false      ## a hand is on the wheel, or it is still centring
var vr_wheel := 0.0             ## -1..1 steer at the road wheels, from Feel.wheel_to_steer()
var vr_stick := 0.0             ## -1..1 thumbstick, dead zone already taken off (StickSteer)

var source := "keyboard"
var go_by_hand := false         ## go comes from a headset controller, not from keys, a pad or the robot
var _robot: Variant = null
var _key_steer := 0.0
var _pad_steer := 0.0
var _stick := StickSteer.new()
var _go := 0.0
var _stop := 0.0


func set_robot(d: Variant) -> void:
	_robot = d
	if d == null:
		steer = 0.0; throttle = 0.0; brake = 0.0


func has_robot() -> bool:
	return _robot != null


func robot_owns_indicator() -> bool:
	return _robot != null and _robot.has("indicator")


func reset() -> void:
	steer = 0.0; throttle = 0.0; brake = 0.0; indicator = 0
	_key_steer = 0.0; _pad_steer = 0.0; _stick.reset(); _go = 0.0; _stop = 0.0


## Keys or a pad are steering.
func flat_steer() -> bool:
	return absf(_key_steer) > 0.01 or absf(_pad_steer) > 0.02


func signal_toggle(dir: int) -> void:
	indicator = 0 if indicator == dir else dir


static func _key(a: Key, b: Key = KEY_NONE) -> bool:
	return Input.is_physical_key_pressed(a) or (b != KEY_NONE and Input.is_physical_key_pressed(b))


static func curve_stick(x: float) -> float:
	var m := clampf((absf(x) - Feel.STICK_DEADZONE) / (1.0 - Feel.STICK_DEADZONE), 0.0, 1.0)
	return signf(x) * pow(m, Feel.PAD_EXPO)


func sample(dt: float) -> void:
	var v := absf(car.speed)

	# Keyboard: a held key eases towards a limit that shrinks with speed.
	var dir := float(_key(KEY_D, KEY_RIGHT)) - float(_key(KEY_A, KEY_LEFT))
	var lim := Feel.steer_limit(v, Feel.KEY_LATERAL)
	var want := dir * lim
	var back := absf(want) < absf(_key_steer) or want * _key_steer < 0.0
	_key_steer = move_toward(_key_steer, want, maxf(lim, absf(_key_steer)) / (Feel.KEY_RETURN_TIME if back else Feel.KEY_TURN_TIME) * dt)
	var k_go := Feel.KEY_GO_MAX if _key(KEY_W, KEY_UP) else 0.0
	var k_stop := 1.0 if _key(KEY_SPACE) else (Feel.KEY_BRAKE_MAX if _key(KEY_S, KEY_DOWN) else 0.0)
	_go = move_toward(_go, k_go, dt / (Feel.KEY_GO_TIME if k_go > _go else 0.15))
	_stop = move_toward(_stop, k_stop, dt / (0.12 if k_stop > 0.9 else Feel.KEY_BRAKE_TIME if k_stop > _stop else 0.15))
	if dir != 0.0 or k_go > 0.0 or k_stop > 0.0: source = "keyboard"

	# Pad.
	var p_stick := 0.0
	var p_go := 0.0
	var p_stop := 0.0
	for id in Input.get_connected_joypads():
		var x := Input.get_joy_axis(id, JOY_AXIS_LEFT_X)
		if absf(x) > absf(p_stick): p_stick = x
		p_go = maxf(p_go, Input.get_joy_axis(id, JOY_AXIS_TRIGGER_RIGHT))
		p_stop = maxf(p_stop, Input.get_joy_axis(id, JOY_AXIS_TRIGGER_LEFT))
	if p_go < 0.04: p_go = 0.0
	if p_stop < 0.04: p_stop = 0.0
	_pad_steer = lerpf(_pad_steer, curve_stick(p_stick) * Feel.steer_limit(v, Feel.PAD_LATERAL), 1.0 - exp(-dt / 0.09))
	if absf(p_stick) > 0.3 or p_go > 0.1 or p_stop > 0.1: source = "pad"

	steer = clampf(_key_steer + _pad_steer, -1.0, 1.0)
	throttle = maxf(_go, p_go)
	brake = maxf(_stop, p_stop)

	go_by_hand = vr_on and _robot == null and vr_go > throttle
	if vr_on:
		if vr_wheel_live:
			steer = vr_wheel
			_stick.follow(car.steer)
		else:
			_stick.update(vr_stick, v, dt)
			steer = clampf(steer + _stick.steer, -1.0, 1.0)
		throttle = maxf(throttle, vr_go)
		brake = maxf(brake, vr_brake)
		if vr_go > 0.05 or vr_brake > 0.05 or vr_wheel_live or absf(vr_stick) > 0.3: source = "vr"

	if _robot != null:
		source = "robot"
		steer = clampf(float(_robot.get("steer", 0.0)), -1.0, 1.0)
		throttle = clampf(float(_robot.get("throttle", 0.0)), 0.0, 1.0)
		brake = clampf(float(_robot.get("brake", 0.0)), 0.0, 1.0)
		if _robot.has("indicator"): indicator = int(_robot.indicator)
		if _robot.has("reverse") and not car.gearbox and bool(_robot.reverse) != car.reverse and car.speed_mph < Feel.GEAR_CHANGE_MPH:
			car.reverse = bool(_robot.reverse)
