class_name DashHands
extends RefCounted
## Fingertips on the centre screen's buttons, and a hand on the middle of the wheel for the horn.

signal pressed(id: String)

var rig: VRRig
var cockpit: Cockpit
var poke: Array[Poke] = [Poke.new(), Poke.new()]
var horn: Array[Poke] = [Poke.new(), Poke.new()]


func update(on: bool) -> void:
	var near := ""
	for i in 2:
		var free: bool = on and rig.tracked(i) and not rig.grab.held[i] and rig.controls.held[i] == ""
		var id := ""
		var z := 1.0
		var middle := 1.0
		if free:
			var tip := rig.fingertip(i)
			if cockpit.screen and cockpit.screen.strip:
				var at := cockpit.on_screen(tip)
				id = DashScreen.control_at(at.x, at.y)
				z = at.z
			var to_wheel := cockpit.pivot.global_transform.affine_inverse()
			for p: Vector3 in [to_wheel * tip, to_wheel * rig.hands[i].global_position]:
				if Vector2(p.x, p.y).length() < 0.06: middle = minf(middle, p.z - 0.03)
		var hit := poke[i].update(id, z)
		if hit == "": hit = horn[i].update("horn" if middle < 1.0 else "", middle)
		if hit != "":
			rig.pulse(i, 200.0, 0.7, 0.03)
			pressed.emit(hit)
		if poke[i].over != "": near = poke[i].over
		rig.controls.poking[i] = poke[i].over != ""
		rig.presence.pointing[i] = poke[i].over != "" or horn[i].over != "" or (id != "" and z < 0.2)
	if cockpit.screen and cockpit.screen.near != near:
		cockpit.screen.near = near
		cockpit.redraw()
