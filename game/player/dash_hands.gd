class_name DashHands
extends RefCounted
## Fingertips on the car's buttons, a hand on the middle of the wheel for the horn, and the washer
## stalk, which is taken hold of (hand_controls.gd). Only a hand that holds nothing else can press.

signal pressed(id: String)

var rig: VRRig
var cockpit: Cockpit
var poke: Array[Poke] = [Poke.new(), Poke.new()]
var horn: Array[Poke] = [Poke.new(), Poke.new()]


## After rig and cockpit are set.
func setup(p_rig: VRRig, p_cockpit: Cockpit) -> void:
	rig = p_rig
	cockpit = p_cockpit
	rig.controls.moved.connect(_worked)


func _worked(item: String, v: Variant) -> void:
	if item == "wiper": pressed.emit("wash_front" if v > 0 else "wash_rear")


func update(on: bool) -> void:
	var near := ""
	var car := cockpit.controls
	car.clear_near()
	var to_car := cockpit.global_transform.affine_inverse()
	var to_wheel := cockpit.pivot.global_transform.affine_inverse()
	for i in 2:
		var held: String = "" if rig.grab.held[i] else rig.controls.held[i]
		if on and held == "wiper": car.over("wash_front", 0.0)
		var free: bool = on and rig.tracked(i) and not rig.grab.held[i] and held == ""
		var id := ""
		var z := 1.0
		var middle := 1.0
		if free:
			var tip := rig.fingertip(i)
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
		if hit == "": hit = horn[i].update("horn" if middle < 1.0 else "", middle)
		if hit != "":
			rig.pulse(i, 200.0, 0.7, 0.03)
			pressed.emit(hit)
		if horn[i].over != "": car.over("horn", 0.0)
		if poke[i].over != "":
			near = poke[i].over
			if near != "skip": car.over(near, poke[i].depth)
		rig.presence.pointing[i] = poke[i].over != "" or horn[i].over != "" or (id != "" and z > -0.02 and z < CarControls.CLOSE)
	if cockpit.screen and cockpit.screen.near != near and (near == "skip" or cockpit.screen.near == "skip"):
		cockpit.screen.near = near
		cockpit.redraw()