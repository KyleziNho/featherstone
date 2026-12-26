class_name StickSteer
extends RefCounted
## Thumbstick steering that is meant to be comfortable. Pushing up or down never steers, full
## stick asks for the same sideways push at any speed, and it eases in and out at an even pace.

var steer := 0.0
var _goal := 0.0


func reset() -> void:
	follow(0.0)


## Something else is steering. Stay with it, so that taking over starts from there.
func follow(now: float) -> void:
	steer = now
	_goal = now


## Sideways part of the stick, -1 to 1. The dead zone is round, and grows towards straight up and
## down: in the first headset drive the thumb was often pushed up and leaned over by accident.
static func sideways(s: Vector2) -> float:
	if s.length() < Feel.STICK_DEADZONE: return 0.0
	var dead := Feel.STICK_DEADZONE + Feel.STICK_SLOPE * absf(s.y)
	return signf(s.x) * clampf((absf(s.x) - dead) / (0.97 - dead), 0.0, 1.0)


## The stick being used: whichever is pushed further sideways.
static func pick(left: Vector2, right: Vector2) -> float:
	var a := sideways(left)
	var b := sideways(right)
	return a if absf(a) >= absf(b) else b


func update(x: float, v: float, dt: float) -> float:
	var lim := Feel.steer_limit(v, Feel.STICK_LATERAL)
	var want := signf(x) * pow(absf(x), Feel.STICK_EXPO) * lim
	var back := absf(want) < absf(_goal) or want * _goal < 0.0
	_goal = move_toward(_goal, want, maxf(lim, absf(_goal)) / (Feel.STICK_BACK_TIME if back else Feel.STICK_IN_TIME) * dt)
	steer = lerpf(steer, _goal, 1.0 - exp(-dt / Feel.STICK_SMOOTH))
	return steer
