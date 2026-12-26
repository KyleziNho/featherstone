class_name DashHands
extends RefCounted
## Fingertips on the car's buttons, a hand on the middle of the wheel for the horn, and the washer
## stalk, which is taken hold of (hand_controls.gd). Only a hand that holds nothing else can press.
## A press is a push: the hand goes in, not sideways, as the finger meets the face. A hand on its way to the rim,
## the lever or a stalk brushes past and nothing happens. The horn also wants a moment's hold, or in and out again.

const SLOW := 0.30               ## metres a second sideways: this slow is a careful press, whatever the direction
const FAST := 0.60               ## and this fast never is one
const LEAN := 1.3                ## sideways speed allowed for each bit of inward speed
const HORN_SLOW := 0.20          ## the horn is stricter: hands cross the wheel all the time
const HORN_LEAN := 0.9
const INWARD := 0.10             ## a finger already on the button presses it once the hand pushes this fast
const REACHING := 0.05           ## metres in front of a button
const HORN_HOLD := 0.08          ## seconds
const HORN_DEEP := 0.06          ## further in than this so soon is a hand passing through

signal pressed(id: String)

var rig: VRRig
var cockpit: Cockpit
var poke: Array[Poke] = [Poke.new(), Poke.new()]
var horn: Array[Poke] = [Poke.new(), Poke.new()]
var _was: Array[Vector3] = [Vector3.INF, Vector3.INF]      ## each hand in the car's space, last frame
var _speed: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]  ## and how it moves, smoothed
var _late: Array[String] = ["", ""]                        ## button touched but not pushed yet
var _hold: Array[float] = [-1.0, -1.0]                     ## seconds the horn has been pushed, below 0 = not

## After rig and cockpit are set.
func setup(p_rig: VRRig, p_cockpit: Cockpit) -> void:
	rig = p_rig
	cockpit = p_cockpit
	rig.controls.moved.connect(_worked)


func _worked(item: String, v: Variant) -> void:
	if item == "wiper": pressed.emit("wash_front" if v > 0 else "wash_rear")


## How the hand moves, from the hand itself: the fingertip also moves when the finger straightens.
func _track(i: int, to_car: Transform3D, seen: bool, dt: float) -> void:
	var p: Vector3 = to_car * rig.hands[i].global_position if seen else Vector3.INF
	if seen and _was[i] != Vector3.INF and dt > 0.0: _speed[i] = _speed[i].lerp((p - _was[i]) / dt, 1.0 - exp(-dt / 0.03))
	else: _speed[i] = Vector3.ZERO
	_was[i] = p


## Is this hand pushing against a face that looks along `out` (car's space), rather than sweeping over it?
func _pushing(i: int, out: Vector3, lean := LEAN, slow := SLOW) -> bool:
	var push := -_speed[i].dot(out)
	return (_speed[i] + out * push).length() <= minf(maxf(slow, push * lean), FAST)


## The horn: pushed, and still there a moment later or already let go. True once per push.
func _horn(i: int, middle: float, out: Vector3, dt: float) -> bool:
	var hit := horn[i].update("horn" if middle < 1.0 else "", middle) != ""
	if hit: _hold[i] = 0.0 if _pushing(i, out, HORN_LEAN, HORN_SLOW) else -1.0
	elif _hold[i] >= 0.0:
		_hold[i] += dt
		if horn[i].over == "" or middle < -HORN_DEEP or not (_pushing(i, out, HORN_LEAN * 1.5, HORN_SLOW) or _pushing(i, -out, HORN_LEAN * 1.5, HORN_SLOW)): _hold[i] = -1.0
		elif _hold[i] >= HORN_HOLD or middle > Poke.FIRE:
			_hold[i] = -1.0
			return true
	return false


## Where the first finger of the real hand ends, in the world.
func _real_tip(i: int) -> Vector3:
	var t := rig.hands[i].global_transform
	return t.origin + t.basis.orthonormalized() * (StalkTouch.FINGER * Vector3(1 if i == 0 else -1, 1, 1))


## A hand that only rests on the wheel, with its finger going for a button close by (the light dial), has left the wheel.
## The glove is still drawn on the rim, so this looks at the real hand.
func _reach(i: int, to_car: Transform3D) -> void:
	var id: String = cockpit.controls.touch(to_car * _real_tip(i), "")
	if id == "" or cockpit.controls.touch_z > REACHING: return
	var out: Vector3 = cockpit.controls.spots[id].t.basis.z
	if -_speed[i].dot(out) < INWARD or not _pushing(i, out): return
	rig.controls.resting.leave(i, rig.grab)
	rig.grab.let_go_of(i)


func update(on: bool) -> void:
	var dt := rig.get_process_delta_time()
	var near := ""
	var car := cockpit.controls
	car.clear_near()
	var to_car := cockpit.global_transform.affine_inverse()
	var to_wheel := cockpit.pivot.global_transform.affine_inverse()
	for i in 2:
		var held: String = "" if rig.grab.held[i] else rig.controls.held[i]
		if on and held == "wiper": car.over("wash_front", 0.0)
		_track(i, to_car, on and rig.tracked(i), dt)
		if on and rig.tracked(i) and rig.grab.held[i] and rig.controls.resting.on[i] and not rig.grab.firm[i]: _reach(i, to_car)
		var free: bool = on and rig.tracked(i) and not rig.grab.held[i] and held == ""
		var id := ""
		var z := 1.0
		var middle := 1.0
		if free:
			var tip := rig.fingertip(i) if rig.presence.settled(i) else _real_tip(i)      # the glove is still sliding off the rim
			var here := to_car * tip
			if cockpit.screen and cockpit.screen.face == "first":
				var at := cockpit.on_screen(tip)
				id = DashScreen.button_at(at.x, at.y)
				z = at.z
			if id == "":
				id = car.touch(here, poke[i].over)
				if id != "": z = car.touch_z
			car.warm_up(here)
			if rig.controls.near[i] == "wiper": car.over("wash_front", 0.0)
			var q := to_wheel * tip
			if Vector2(q.x, q.y).length() < 0.06: middle = q.z - 0.03
			q = to_wheel * rig.hands[i].global_position
			if Vector2(q.x, q.y).length() < 0.06: middle = minf(middle, q.z - 0.03)
		var hit := poke[i].update(id, z)
		if car.spots.has(hit) and not _pushing(i, car.spots[hit].t.basis.z):
			_late[i] = hit
			hit = ""
		elif _late[i] != "":
			if poke[i].over != _late[i] or z > Poke.ARM: _late[i] = ""
			elif z < Poke.FIRE and -_speed[i].dot(car.spots[_late[i]].t.basis.z) > INWARD and _pushing(i, car.spots[_late[i]].t.basis.z):
				hit = _late[i]
				_late[i] = ""
		if _horn(i, middle, cockpit.pivot.basis.z, dt) and hit == "": hit = "horn"
		if hit != "":
			rig.pulse(i, 200.0, 0.7, 0.03)
			pressed.emit(hit)
		if horn[i].over != "": car.over("horn", 0.0)
		if poke[i].over != "":
			near = poke[i].over
			if near != "skip": car.over(near, poke[i].depth)
		rig.controls.poking[i] = poke[i].over != ""
		rig.presence.pointing[i] = poke[i].over != "" or horn[i].over != "" or (id != "" and z > -0.02 and z < CarControls.CLOSE)
	if cockpit.screen and cockpit.screen.near != near and (near == "skip" or cockpit.screen.near == "skip"):
		cockpit.screen.near = near
		cockpit.redraw()