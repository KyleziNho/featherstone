class_name MenuHands
extends RefCounted
## Choosing a card with either hand: poke it with a fingertip, or point and pull that hand's trigger.

var rig: VRRig
var panel: CardPanel
var dot: MeshInstance3D
var beam: MeshInstance3D
var aim := 1                     ## hand that shows the beam
var used := false                ## something has been chosen by hand
var poke: Array[Poke] = [Poke.new(), Poke.new()]
var _down: Array[bool] = [true, true]        ## a trigger already held when a card opens is no press
var _nav_ready := true


func setup(p_rig: VRRig, p_panel: CardPanel, p_dot: MeshInstance3D, p_beam: MeshInstance3D) -> void:
	rig = p_rig; panel = p_panel; dot = p_dot; beam = p_beam


func update(dt: float) -> void:
	dot.visible = false
	beam.visible = false
	var pull: Array[bool] = [false, false]
	for i in 2:
		var t := rig.trigger(i)
		pull[i] = t > 0.5 and not _down[i]
		_down[i] = t > (0.3 if _down[i] else 0.5)
	if not panel.visible or panel.pressing(): return
	var touching := false
	for i in 2:
		if not rig.tracked(i):
			poke[i].update("", 1.0)
			continue
		var at := panel.under(rig.fingertip(i))
		var was := poke[i].over
		var hit := poke[i].update("" if at.x < 0.0 else str(int(at.x)), at.y)
		if poke[i].over == "": continue
		touching = true
		aim = i
		panel.point_to(int(poke[i].over), poke[i].depth)
		if poke[i].over != was: rig.pulse(i, 220.0, 0.15, 0.012)
		if hit != "" or pull[i]:
			_press(i)
			return
	if not touching:
		panel.point_to(panel.index, 0.0)
		for i in 2:
			if pull[i] and rig.tracked(i):
				aim = i
				if _hit(i): _press(i)
				else: rig.pulse(i, 60.0, 0.3, 0.03)
				if panel.pressing(): return
		_beam()
	_sticks(dt)


func _press(i: int) -> void:
	if not panel.press(): return
	used = true
	rig.pulse(i, 180.0, 0.8, 0.05)


func _hit(i: int) -> bool:
	var r := rig.pointer(i)
	var spot: Variant = panel.point_at(r[0], r[1])
	return spot != null and spot[1]


func _beam() -> void:
	if not rig.tracked(aim): aim = 1 - aim          # a lost controller points nowhere
	if not rig.tracked(aim): return
	var r := rig.pointer(aim)
	if rig.tracked(1 - aim) and not panel.faces(r[0], r[1]):
		var o := rig.pointer(1 - aim)
		if panel.faces(o[0], o[1]):
			aim = 1 - aim
			r = o
	var was := panel.index
	var end: Vector3 = r[0] + r[1] * 1.0
	var spot: Variant = panel.point_at(r[0], r[1])
	if spot:
		end = spot[0]
		dot.visible = true
		dot.global_transform = Transform3D(panel.global_basis, end + panel.global_basis.z.normalized() * 0.012)
	if panel.index != was: rig.pulse(aim, 220.0, 0.15, 0.012)
	beam.visible = true
	var long: float = maxf(r[0].distance_to(end), 0.01)
	var way: Vector3 = (end - r[0]) / long if long > 0.011 else r[1]
	beam.global_transform = Transform3D(Basis.looking_at(way, Vector3.UP) * Basis.from_scale(Vector3(1, 1, long)), (r[0] + end) * 0.5)


## Right stick also moves the highlight; left stick slides the seat.
func _sticks(dt: float) -> void:
	var st := rig.stick(1)
	if st.length() < 0.4: _nav_ready = true
	elif _nav_ready and st.length() > 0.7:
		_nav_ready = false
		panel.move(Vector2i(signi(roundi(st.x)), 0) if absf(st.x) > absf(st.y) else Vector2i(0, -signi(roundi(st.y))))
	var seat := rig.stick(0)
	if seat.length() > 0.25 and not panel.cards.is_empty() and panel.cards[0].id == "seat_f": rig.move_seat(Vector3(0, 0, -seat.y) * dt * 0.15 + Vector3(0, seat.x, 0) * dt * 0.12)
