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


## The manual car, if this is one. Signals become part of the next tick.
func _manual() -> Dictionary:
	var b: Variant = car.get("gearbox")
	if not b is Object or not b.has_method("coach_frame"): return {}
	if b != _box:
		_box = b
		if b.has_signal("stalled"): b.connect("stalled", func(d: Dictionary): _once.stall = d)
		if b.has_signal("restarted"): b.connect("restarted", func(d: Dictionary): _once.start = d)
	var g: Dictionary = b.coach_frame().duplicate()
	if g.is_empty(): return {}
	if not g.has("learner"):        # until the gearbox says so itself
		var clutch: bool = str(g.get("help", "")) != "gears"
		g.learner = {"clutch": clutch, "gears": true, "handbrake": clutch, "start": clutch}
	if b.has_method("checking") and b.checking(): g.checking = true      # the game holds the car and asks for each pedal
	g.merge(_once, true)
	_once.clear()
	return g

var _box: Object
var _once := {}

func _on_kerb(k: float) -> void: _kerb = maxf(_kerb, k)

func _on_bump(other: Object, speed: float) -> void:
	var kind := "solid"
	if other is Node:
		if other.is_in_group("parked"): kind = "parked"
		elif other.is_in_group("traffic"): kind = "vehicle"
		elif other.is_in_group("pedestrian"): kind = "person"
	_bump = {"kind": kind, "speed": speed}
	if other is Node and other.has_meta("car_id"):
		_bump.id = other.get_meta("car_id")
		var traffic = world.get("traffic") if world else null
		if traffic: for c in traffic.cars: if c.id == _bump.id: _bump.still = absf(c.v) < 0.3


func frame(dt: float) -> Dictionary:
	_t += dt
	var p := car.global_position
	var fw := -car.global_transform.basis.z
	var f := {"t": _t, "dt": dt, "x": p.x, "y": -p.z, "dir": atan2(fw.x, -fw.z), "v": car.speed, "accel": car.accel * (-1.0 if car.speed < 0.0 else 1.0),
		"lat_accel": car.lateral_accel, "steer": car.steer, "brake": car.brake, "throttle": car.throttle, "reverse": car.reverse, "ind": car.indicator, "look": car.look_target}
	if "head_yaw" in car: f.yaw = car.head_yaw
	if "head_pitch" in car: f.pitch = car.head_pitch
	var g := _manual()
	if not g.is_empty(): f.manual = g
	f.look_ok = car.look_ok if "look_ok" in car else false
	if "hands" in car: f.hands = car.hands
	if "mirrors_bad" in car: f.mirrors_bad = car.mirrors_bad
	if car.get("adjusting"): f.adjusting = true
	if world and world.has_method("coach_frame"): f.merge(world.coach_frame(car), true)
	if f.get("manual", {}).get("checking", false) or f.has("adjusting"): f.blocked = true      # not the learner's stop
	if world and not f.has("limit") and world.has_method("road_at"): f.limit = int(world.road_at(p.x, -p.z, p.y).get("limit", 0))
	if not f.has("place") and world and world.has_method("road_at") and int(_t * 2.0) != int((_t - dt) * 2.0): _place = str(world.road_at(p.x, -p.z, p.y).get("name", ""))
	if not f.has("place"): f.place = _place
	if _kerb > 0.0: f.kerb = _kerb
	if not _bump.is_empty(): f.bump = _bump
	_kerb = 0.0
	_bump = {}
	return f

var _place := ""
