extends RefCounted
## Builds the examiner's view of one moment from the car and the world. See INPUTS.md.
## Anything a side has not built yet is simply left out, which means "couldn't tell".

var car: Node3D
var world: Node
var _t := 0.0
var _kerb := 0.0
var _bump := {}


func setup(c: Node3D, w: Node) -> void:
	car = c
	world = w
	_t = 0.0
	if car.has_signal("kerb") and not car.is_connected("kerb", _on_kerb): car.connect("kerb", _on_kerb)
	if car.has_signal("bumped") and not car.is_connected("bumped", _on_bump): car.connect("bumped", _on_bump)


func _on_kerb(k: float) -> void: _kerb = maxf(_kerb, k)

func _on_bump(other: Object, speed: float) -> void:
	var kind := "solid"
	if other is Node:
		if other.is_in_group("parked"): kind = "parked"
		elif other.is_in_group("traffic"): kind = "vehicle"
		elif other.is_in_group("pedestrian"): kind = "person"
	_bump = {"kind": kind, "speed": speed}
	if other is Node and other.has_meta("car_id"): _bump.id = other.get_meta("car_id")


func frame(dt: float) -> Dictionary:
	_t += dt
	var p := car.global_position
	var fw := -car.global_transform.basis.z
	var f := {"t": _t, "dt": dt, "x": p.x, "y": -p.z, "dir": atan2(fw.x, -fw.z), "v": car.speed, "accel": car.accel * (-1.0 if car.speed < 0.0 else 1.0),
		"lat_accel": car.lateral_accel, "steer": car.steer, "brake": car.brake, "throttle": car.throttle, "reverse": car.reverse, "ind": car.indicator, "look": car.look_target}
	if "head_yaw" in car: f.yaw = car.head_yaw
	f.look_ok = car.look_ok if "look_ok" in car else false
	if "hands" in car: f.hands = car.hands
	if world and world.has_method("coach_frame"): f.merge(world.coach_frame(car), true)
	if world and not f.has("limit") and world.has_method("road_at"): f.limit = int(world.road_at(p.x, -p.z, p.y).get("limit", 0))
	if not f.has("place") and world and world.has_method("road_at") and int(_t * 2.0) != int((_t - dt) * 2.0): _place = str(world.road_at(p.x, -p.z, p.y).get("name", ""))
	if not f.has("place"): f.place = _place
	if _kerb > 0.0: f.kerb = _kerb
	if not _bump.is_empty(): f.bump = _bump
	_kerb = 0.0
	_bump = {}
	return f

var _place := ""
