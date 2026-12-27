class_name ParkingPasser
extends AnimatableBody3D
## One other driver who comes by just as the learner is about to move across them. Every other go, so it is worth looking.
## Drives in a straight line at a car park or side street speed, brakes for anything in the way, and waits. It never hits anyone.

const LONG := 2.05
const WIDE := 0.89
const BRAKE := 2.5
const MID := ParkingGeo.BASE * 0.5
const GAP := 5.0                   ## metres it stops short
const PATIENCE := 3.0              ## seconds it waits, then backs off and gives the learner the road

var v := 0.0
var want := 4.0
var heading := 0.0                 ## as in ParkingGeo
var at := Vector2.ZERO             ## its middle, lesson frame
var gone := false
var car: PlayerCar
var _end := 0.0
var _waited := 0.0
var _leaving := false
var yielded := false               ## it has stopped for the learner: now it waits until they are out of the way
var _clear := 0.0


## Built when the lesson loads, because making a car takes longer than a frame. Out of sight until go().
func _init(p_car: PlayerCar) -> void:
	car = p_car
	collision_mask = 0
	collision_layer = 0
	sync_to_physics = false
	visible = false
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = Vector3(1.76, 1.3, 4.08)
	c.shape = s
	c.position.y = 0.85
	add_child(c)
	add_child(Art.vehicle("hatchback", Color(0.75, 0.76, 0.78)))


func _ready() -> void: set_physics_process(false)


## y: what it drives along, east: which way, from: metres before the learner's middle.
func go(y: float, east: bool, from: float, speed: float) -> void:
	want = speed
	v = speed
	heading = 0.0 if east else PI
	at = Vector2(car.global_position.x - (from if east else -from), y)
	_end = 60.0
	collision_layer = 4
	visible = true
	set_physics_process(true)
	_place()


func _place() -> void:
	transform = Transform3D(Basis(Vector3.UP, heading - PI / 2), ParkingGeo.to_world(at))


## Metres from its nose to the learner's car if that is in its way, or a lot.
func room(more := 0.45) -> float:
	var dir := cos(heading)
	var near := 1e9
	for q in ParkingGeo.corners(ParkingGeo.pose_of(car.global_transform)):
		if absf(q.y - at.y) > WIDE + more: continue
		var ahead := (q.x - at.x) * dir - LONG
		if ahead > -LONG * 2.0: near = minf(near, ahead)
	return near


## Metres until its tail has cleared the learner's car. Below zero: gone by.
func to_go() -> float: return (car.global_position.x - at.x) * cos(heading) + LONG + 2.6


## Coming, moving and close enough to wait for.
func matters() -> bool: return not gone and not _leaving and not yielded and v > 0.4 and to_go() > 0.0 and to_go() < 7.0 + v * 6.0


func _physics_process(dt: float) -> void:
	if not car.enabled: return
	var stop := room() - GAP
	var safe := sqrt(maxf(2.0 * BRAKE * stop, 0.0))
	_waited = _waited + dt if v < 0.2 else 0.0
	if _waited > 0.4 and room() < 30.0: yielded = true
	_clear = _clear + dt if room(1.0) > 60.0 else 0.0
	if yielded and _clear < 1.5: safe = 0.0
	if _waited > PATIENCE and room() < GAP - 1.0 and to_go() > LONG + 2.6: _leaving = true       # nose to nose, not already going by
	if _leaving:
		v = move_toward(v, -3.0, 1.5 * dt)
		if absf(car.global_position.x - at.x) > 45.0: queue_free()
	else: v = move_toward(v, minf(want, safe), (4.5 if safe < v else 1.2) * dt)
	# Never into the learner's car, and never pushing it: side by side and very near, it stands still.
	var next := ParkingGeo.corners(Vector3(at.x + cos(heading) * v * dt - MID * cos(heading), at.y, heading))
	var them := ParkingGeo.corners(ParkingGeo.pose_of(car.global_transform))
	var near := ParkingGeo.gap(next, them)
	if near < 0.15 and near <= ParkingGeo.gap(ParkingGeo.corners(Vector3(at.x - MID * cos(heading), at.y, heading)), them) - 0.0001: v = 0.0
	at.x += cos(heading) * v * dt
	_place()
	if to_go() < -_end:
		gone = true
		queue_free()
