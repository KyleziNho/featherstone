class_name ControlPicture
extends RefCounted
## The four things the hands do, drawn on a card: left hand on the left, right hand on the right. One word each.
## Everything else is shown when it is needed.

const ROWS := 6                   ## blank lines the card keeps free for it
const HIGH := 0.09
const BADGE := Color(0.13, 0.46, 0.72)
const RED := Color(0.95, 0.30, 0.26)
const GREEN := Color(0.50, 0.95, 0.65)
const AMBER := Color(1.0, 0.76, 0.25)

## [left hand, right hand], two each. With hands that rest: put the hand there, no button.
static func hands(rest: bool, clutch: bool) -> Array:
	var left := [["Hand" if rest else "L1", "stick", "Gears"], ["L2", "clutch", "Clutch"] if clutch else ["Hand" if rest else "L1", "wheel", "Steer"]]
	return [left, [["Stick", "updown", "Go, brake"], ["o", "handbrake", "Handbrake"]]]


const KEYS := [[[". ,", "stick", "Gears"], ["S", "stop", "Brake"]], [["W", "go", "Go"], ["J", "handbrake", "Handbrake"]]]


static func blank() -> Array:
	var rows := []
	for i in ROWS: rows.append(["", ""])
	return rows


## On an open card that has left room above its buttons.
static func draw(panel: CardPanel, what: Array) -> void:
	var top: float = panel.cards[0].rect.end.y + 0.02
	for side in 2:
		var x := -0.40 if side == 0 else 0.05
		if what != KEYS:
			var head := CardPanel.text(["Left hand", "Right hand"][side], 0.022, CardPanel.DIM, 0.0, true)
			_add(panel, head, Vector3(x, top + 2.0 * HIGH + 0.018, 0.005))
		for i in 2:
			var d: Array = what[side][i]
			var y := top + (1.5 - i) * HIGH
			_add(panel, _badge(d[0]), Vector3(x + 0.045, y, 0.005))
			_add(panel, _icon(d[1]), Vector3(x + 0.135, y, 0.005))
			_add(panel, CardPanel.text(d[2], 0.034, CardPanel.INK, 0.0, true), Vector3(x + 0.185, y, 0.005))


static func _add(to: Node3D, n: Node3D, at: Vector3) -> Node3D:
	n.position = at
	to.add_child(n)
	return n


static func _bar(n: Node3D, size: Vector2, at: Vector2, c: Color, turn := 0.0, round_ := 0.002, order := 3) -> void:
	var p := CardPanel.plate(size, c, round_, order)
	p.rotation_degrees.z = turn
	_add(n, p, Vector3(at.x, at.y, 0.001 * order))


static func _badge(s: String) -> Node3D:
	var n := Node3D.new()
	if s == "o":                 # the Circle button, drawn
		_bar(n, Vector2(0.066, 0.066), Vector2.ZERO, BADGE, 0.0, 0.033, 1)
		_bar(n, Vector2(0.040, 0.040), Vector2.ZERO, RED, 0.0, 0.020, 2)
		_bar(n, Vector2(0.026, 0.026), Vector2.ZERO, BADGE, 0.0, 0.013, 3)
		return n
	_bar(n, Vector2(0.080, 0.060), Vector2.ZERO, BADGE, 0.0, 0.014, 1)
	_add(n, CardPanel.text(s, 0.032 if s.length() < 4 else 0.024), Vector3(0, 0, 0.004))
	return n


static func _icon(what: String) -> Node3D:
	var n := Node3D.new()
	match what:
		"stick":                 # the gate, with the knob in 1st
			for x in [-0.018, 0.0, 0.018]: _bar(n, Vector2(0.005, 0.050), Vector2(x, 0), CardPanel.INK)
			_bar(n, Vector2(0.041, 0.005), Vector2.ZERO, CardPanel.INK)
			_bar(n, Vector2(0.022, 0.022), Vector2(-0.018, 0.024), AMBER, 0.0, 0.011, 4)
		"updown":                # forward is go, back is brake
			for up in [1.0, -1.0]:
				var c := GREEN if up > 0.0 else RED
				var x: float = -0.014 * up
				_bar(n, Vector2(0.008, 0.044), Vector2(x, 0), c)
				for s in [-1.0, 1.0]: _bar(n, Vector2(0.008, 0.020), Vector2(x + s * 0.006, up * 0.016), c, s * up * 45.0)
		"wheel":
			_bar(n, Vector2(0.054, 0.054), Vector2.ZERO, CardPanel.INK, 0.0, 0.027, 2)
			_bar(n, Vector2(0.042, 0.042), Vector2.ZERO, CardPanel.BASE, 0.0, 0.021, 3)
			_bar(n, Vector2(0.044, 0.006), Vector2.ZERO, CardPanel.INK, 0.0, 0.002, 4)
			_bar(n, Vector2(0.006, 0.024), Vector2(0, -0.012), CardPanel.INK, 0.0, 0.002, 4)
		"go", "back":
			var up := 1.0 if what == "go" else -1.0
			var c := GREEN if what == "go" else RED
			_bar(n, Vector2(0.009, 0.050), Vector2.ZERO, c)
			for s in [-1.0, 1.0]: _bar(n, Vector2(0.009, 0.030), Vector2(s * 0.009, up * 0.016), c, s * up * 45.0)
		"stop": _bar(n, Vector2(0.044, 0.044), Vector2.ZERO, RED, 0.0, 0.006)
		"clutch":                # a pedal
			_bar(n, Vector2(0.007, 0.034), Vector2(0, 0.012), CardPanel.INK)
			_bar(n, Vector2(0.040, 0.024), Vector2(0, -0.014), AMBER, 0.0, 0.004, 4)
		"handbrake":             # the lamp on the dash
			_bar(n, Vector2(0.050, 0.050), Vector2.ZERO, RED, 0.0, 0.025)
			_bar(n, Vector2(0.038, 0.038), Vector2.ZERO, CardPanel.BASE, 0.0, 0.019, 4)
			_bar(n, Vector2(0.006, 0.016), Vector2(0, 0.004), RED, 0.0, 0.002, 6)
			_bar(n, Vector2(0.006, 0.006), Vector2(0, -0.010), RED, 0.0, 0.002, 6)
	return n
