class_name WheelGrab
extends RefCounted
## Turns hand movement round a steering wheel into a wheel angle. Pure maths, so it can be
## tested without a headset. Hand positions are in the wheel's own space: x right, y up in the
## face of the wheel, z towards the driver. Angle is in degrees, + = clockwise = right.

var angle := 0.0
var radius := 0.185
var held: Array[bool] = [false, false]
var just_grabbed: Array[bool] = [false, false]
var _last: Array[float] = [0.0, 0.0]
var _squeezed: Array[bool] = [false, false]


func any_held() -> bool:
	return held[0] or held[1]


func reset() -> void:
	angle = 0.0
	held = [false, false]


static func clock(p: Vector3) -> float:
	return rad_to_deg(atan2(p.x, p.y))      # 0 at the top, + clockwise


## Distance from the hand to the nearest part of the rim.
func rim_distance(p: Vector3) -> float:
	return Vector2(Vector2(p.x, p.y).length() - radius, p.z).length()


func update(hands: Array[Vector3], grips: Array[float], tracked: Array[bool], dt: float, speed: float) -> float:
	var sum := 0.0
	var weight := 0.0
	for i in 2:
		just_grabbed[i] = false
		var squeeze := grips[i] > (Feel.GRAB_OFF if _squeezed[i] else Feel.GRAB_ON)
		var pressed := squeeze and not _squeezed[i]
		_squeezed[i] = squeeze
		var p := hands[i]
		if not tracked[i]:
			if not squeeze: held[i] = false
			_last[i] = NAN            # pick the angle up again when tracking returns
			continue
		var near := rim_distance(p)
		if held[i] and (not squeeze or near > Feel.GRAB_BREAK):
			held[i] = false
		# A hand already squeezing that slides on to the rim also takes hold.
		if not held[i] and squeeze and near < (Feel.GRAB_REACH if pressed else 0.05):
			held[i] = true
			just_grabbed[i] = true
			_last[i] = clock(p)
			continue
		if not held[i]:
			continue
		var now := clock(p)
		if is_nan(_last[i]):
			_last[i] = now
			continue
		var d := wrapf(now - _last[i], -180.0, 180.0)
		_last[i] = now
		# Near the hub a small wobble is a big angle, so it counts for less.
		var w := clampf((Vector2(p.x, p.y).length() - 0.04) / 0.08, 0.0, 1.0)
		# The hand that is moving is the one steering; a resting hand lets the rim slide.
		var lead := w * (0.05 + minf(absf(d), 10.0))
		sum += d * w * lead
		weight += lead
	if any_held():
		if weight > 0.0:
			angle += clampf(sum / weight, -60.0, 60.0)
	else:
		var rate := minf(Feel.WHEEL_RETURN_BASE * clampf(speed, 0.0, 1.0) + Feel.WHEEL_RETURN_SPEED * speed, Feel.WHEEL_RETURN_MAX)
		rate *= clampf(absf(angle) / 25.0, 0.08, 1.0)
		angle = move_toward(angle, 0.0, rate * dt)
	angle = clampf(angle, -Feel.WHEEL_LOCK_DEG, Feel.WHEEL_LOCK_DEG)
	return angle
