class_name DashHands
extends RefCounted
## Fingertips on the centre screen: its row of buttons, or a tap anywhere else for the menu (screen_tap.gd). And a hand on the middle of the wheel for the horn.

signal pressed(id: String)

var rig: VRRig
var cockpit: Cockpit
var poke: Array[Poke] = [Poke.new(), Poke.new()]
var horn: Array[Poke] = [Poke.new(), Poke.new()]


var tap: Array[ScreenTap] = [ScreenTap.new(), ScreenTap.new()]


func update(on: bool, dt := 1.0 / 90.0) -> void:
	var near := ""
	for i in 2:
		var free: bool = on and rig.tracked(i) and not rig.grab.held[i] and rig.controls.held[i] == ""
		var id := ""
		var z := 1.0
		var face := false
		var middle := 1.0
		if free:
			var tip := rig.fingertip(i)
			if cockpit.screen:
				var at := cockpit.on_screen(tip)
				id = cockpit.screen.at(at.x, at.y)
				z = at.z
				# A straight finger reaches further than a bent one: pointing over the whole face, or it would bend and
				# straighten at the edge of every button.
				if cockpit.screen.strip and at.x > -0.15 and at.x < 1.15 and at.y > -0.15 and at.y < 1.15: face = true
			var to_wheel := cockpit.pivot.global_transform.affine_inverse()
			for p: Vector3 in [to_wheel * tip, to_wheel * rig.hands[i].global_position]:
				if Vector2(p.x, p.y).length() < 0.06: middle = minf(middle, p.z - 0.03)
		var hit := poke[i].update(id, z)
		horn[i].update("horn" if middle < 1.0 else "", middle)
		if _honk(i, cockpit.pivot.global_transform.affine_inverse() * rig.hands[i].global_position, middle, dt) and hit == "": hit = "horn"
		if _tapped(i, free, dt): hit = "menu"
		if tap[i].near and near == "": near = "tap!" if tap[i].touching else "tap"
		if hit != "":
			rig.pulse(i, 200.0, 0.7, 0.03)
			pressed.emit(hit)
		if poke[i].over != "": near = poke[i].over
		rig.presence.pointing[i] = poke[i].over != "" or horn[i].over != "" or (face and z < 0.2 and z > Poke.DEEP) or tap[i].near or tap[i].close
	if near == "tap!" and cockpit.screen and cockpit.screen.near != near:
		for i in 2: if tap[i].touching: rig.pulse(i, 220.0, 0.35, 0.02)
	if cockpit.screen and cockpit.screen.near != near:
		cockpit.screen.near = near
		cockpit.redraw()


## The horn wants a push straight at the middle that stops there. A hand that only crosses it, on the way to
## the stalk, the lever under the wheel or the other side, moves sideways or goes on, and makes no sound.
const HONK_STRAIGHT := 0.80      ## share of the movement that goes towards the wheel
const HONK_MOVE := 0.012         ## metres it must have come in the last 0.15 s
const HONK_SLIDE := 0.018        ## metres sideways that make it a crossing
const HONK_DEEP := 0.070         ## metres further in after touching it: it was going somewhere else
const HONK_STILL := 0.10         ## metres a second: slower than this is stopped
const HONK_REST := 0.10          ## seconds it has to stay
var _trail: Array = [[], []]
var _on := [-1.0, -1.0]          ## seconds on the horn, -1 = not on it
var _spot: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _armed := [false, false]

## p: the controller in the wheel's own space, z towards the driver. z: how far the hand is in front of the horn, 1 = not over it.
func _honk(i: int, p: Vector3, z: float, dt: float) -> bool:
	for q in _trail[i]: q[0] += dt
	_trail[i] = _trail[i].filter(func(q): return q[0] < 0.15)
	_trail[i].append([0.0, p])
	if z > Poke.NEAR or z < -0.20: _on[i] = -1.0; _armed[i] = false; return false
	if _on[i] >= 0.0:
		_on[i] += dt
		if Vector2(p.x - _spot[i].x, p.y - _spot[i].y).length() > HONK_SLIDE or _spot[i].z - p.z > HONK_DEEP: _on[i] = -1.0; return false
		# Stopped, or already on its way back out. A hand still going in or across is not done yet.
		var ago: Array = _trail[i].filter(func(q): return q[0] <= 0.06)[0]
		var pace: float = p.distance_to(ago[1]) / maxf(ago[0], dt)
		if z < Poke.ARM and (_on[i] < HONK_REST or pace > HONK_STILL): return false
		_on[i] = -1.0
		return true
	if z > Poke.ARM: _armed[i] = true
	elif z < Poke.FIRE and _armed[i]:
		_armed[i] = false
		var way: Vector3 = p - _trail[i][0][1]
		if way.length() > HONK_MOVE and -way.z > way.length() * HONK_STRAIGHT: _on[i] = 0.0; _spot[i] = p
	return false


## The screen itself, touched on purpose, or pointed at from close by when standing still.
func _tapped(i: int, free: bool, dt: float) -> bool:
	if cockpit.screen == null or cockpit.glass == null: return false
	var end: float = cockpit.screen.tap_end()
	var open := free and rig.grip(i) < 0.5
	var inv := rig.car.body.global_transform.affine_inverse()
	var tip := rig.fingertip(i) if free else Vector3.ZERO
	var hand: Vector3 = inv * rig.hands[i].global_position
	if tap[i].update(hand, cockpit.on_screen(rig.hands[i].global_position).z, cockpit.on_screen(tip) if free else Vector3(-1, -1, 1), open, end, dt): return true
	var was := tap[i].near
	var r: Array = rig.pointer(i) if free else [Vector3.ZERO, Vector3.FORWARD]
	var box: Node = rig.car.gearbox
	var lever: Vector3 = cockpit.knob()
	if box and box._root: lever = inv * box._root.global_transform * Vector3(box.lever.pos.x, box.Model.LEN, box.lever.pos.y)
	var hit := tap[i].point(hand, cockpit.screen_ray(r[0], r[1]) if open else Vector3(-1, -1, -1), open, rig.car.speed_mph < 0.5, end, lever, rig.trigger(i), dt)
	tap[i].near = tap[i].near or was
	return hit