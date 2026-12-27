class_name LookMeter
extends RefCounted
## Measures where this player's head points for each mirror and shoulder: it waits for the head to turn the
## right way and hold still, and keeps that angle. The first minute and the headset check both use it.

const STEADY := 0.55              ## seconds of still head

var ahead := Vector2.ZERO
var found := {}                   ## angles from this run, kept only if they make sense together
var _steady := 0.0
var _ref := Vector2.ZERO


func start() -> void: _steady = 0.0


## id: a key of Look.TYPICAL, or "" for straight ahead. True once it has been measured.
func update(id: String, now: Vector2, dt: float) -> bool:
	if now.distance_to(_ref) > 4.0:
		_ref = now
		_steady = 0.0
	_steady += dt
	var from := now - ahead
	var right_way := true
	match id:
		"left": right_way = from.x < -12.0 and from.x > -75.0
		"rear": right_way = from.x < -5.0 and from.x > -45.0
		"right": right_way = from.x > 8.0 and from.x < 65.0
		"shoulder_l": right_way = from.x < -45.0
		"shoulder_r": right_way = from.x > 45.0
	# Wrong way, or an angle no head has for that mirror: keep waiting, never keep the number.
	if not right_way or not Look.plausible(id, now.x, now.y) or _steady <= STEADY: return false
	if id == "": ahead = now
	else:
		var all := found.duplicate()
		all[id] = now
		if id in Look.odd(all): return false         # still at the mirror before it: that is not this one
		found[id] = now
	return true
