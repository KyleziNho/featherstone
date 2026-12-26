class_name DashScreen
extends Control
## The centre screen, drawn at 768 x 432. Three faces: headset status, live fault counter,
## and a sat-nav strip in independent driving. The bottom row is a touch strip of car controls.

const CONTROLS := [["horn", "Horn"], ["wash_front", "Wash"], ["wash_rear", "Rear wash"], ["lights", "Lights"], ["demist_front", "Demist"], ["demist_rear", "Rear demist"], ["window", "Window"]]
const BACK := Color(0.03, 0.05, 0.075)
const INK := Color(0.92, 0.96, 1.0)
const DIM := Color(0.58, 0.67, 0.75)
const TILE := Color(0.10, 0.15, 0.20)
const RED := Color(1.0, 0.42, 0.36)
const AMBER := Color(1.0, 0.76, 0.25)
const STRIP := 82.0

var face := "status"           ## status or test
var status := ""
var counts := {"driving": 0, "serious": 0, "dangerous": 0, "last": ""}
var hide_counts := false       ## exam conditions
var nav := {}                  ## {turn, exit, metres, name}
var strip := false
var lit := {}                  ## controls that are on
var help := "on"               ## the Help button: on, off or exam (always off then)
var near := ""                 ## control a fingertip is about to press. tap, tap! = the screen itself, for the menu
var game := {}                 ## Perfect drive: stars, of, streak, meter (0..1), in place of the three counters
var praise := ""               ## up to three words, for a moment
var streak := 0                ## clean junctions
var streak_paused := false
var lesson := {}               ## parking lesson: title, do, look, note, steer, want. First minute: done, of, gear, skip

var _font: Font


func _ready() -> void:
	size = Vector2(768, 432)
	_font = ThemeDB.fallback_font


func _text(p: Vector2, s: String, px: int, c := INK, w := -1.0, al := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(_font, p, s, al, w, px, c)


func _fit(s: String, px: int, w: float) -> int:
	while px > 18 and _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > w: px -= 2
	return px


func _draw() -> void:
	_face_now()
	if _row() > 0.0: _buttons(_row())
	if near.begins_with("tap"): _menu_lit(near == "tap!")


## Top of the two big buttons, Menu and Help. 0 where there are none.
func _row() -> float: return {"test": 262.0, "lesson": 348.0}.get(face, 0.0)


## What is under a point (0..1 across and down): one of the small controls, "menu", "help" or "".
func at(u: float, v: float) -> String:
	if u < 0.0 or u >= 1.0: return ""
	var y := v * 432.0
	if _row() > 0.0 and y >= _row() and y < _row() + STRIP: return "menu" if u < 0.42 else "help"
	return control_at(u, v) if strip else ""


## How far down a tap on the screen itself counts.
func tap_end() -> float: return (minf(_row() if _row() > 0.0 else 432.0, 432.0 - STRIP if strip else 432.0) - 13.0) / 432.0


## Always there, always the same place. Help says its state in words, colour and shape: a filled tick or an empty ring.
func _buttons(y: float) -> void:
	var m := Rect2(4, y + 3, 768 * 0.42 - 8, STRIP - 10)
	var h := Rect2(768 * 0.42 + 4, y + 3, 768 * 0.58 - 8, STRIP - 10)
	if near == "menu": _plate(m.grow(4), Color(0.30, 0.78, 1.0))
	if near == "help": _plate(h.grow(4), Color(0.30, 0.78, 1.0))
	_plate(m, TILE)
	for i in 3: draw_line(m.position + Vector2(52, 20 + i * 16), m.position + Vector2(94, 20 + i * 16), INK, 7.0)
	_text(m.position + Vector2(116, 51), "Menu", 42)
	var on := help == "on"
	var ink := Color(0.03, 0.08, 0.05) if on else DIM if help == "exam" else INK
	_plate(h, Color(0.50, 0.95, 0.65) if on else TILE)
	var c := h.position + Vector2(64, 36)
	draw_arc(c, 22, 0, TAU, 40, ink, 6.0, true)
	if on: draw_polyline([c + Vector2(-11, 0), c + Vector2(-2, 9), c + Vector2(13, -10)], ink, 7.0, true)
	_text(h.position + Vector2(112, 51), {"on": "Help ON", "off": "Help OFF"}.get(help, "Off in exam mode"), 42 if help != "exam" else 34, ink)


## A finger is about to tap the screen itself: what that does, lit. Yellow and filled while it touches.
func _menu_lit(down: bool) -> void:
	var c := Color(1.0, 0.83, 0.0) if down else Color(0.30, 0.78, 1.0)
	draw_rect(Rect2(Vector2(7, 7), size - Vector2(14, 14)), c, false, 14.0)
	var r := Rect2(224, 120, 320, 130)
	_plate(r, c if down else Color(0.13, 0.46, 0.72))
	var ink := Color(0.05, 0.05, 0.05) if down else INK
	for i in 3: draw_line(Vector2(258, 160 + i * 25), Vector2(318, 160 + i * 25), ink, 9.0)
	_text(Vector2(340, 205), "Menu", 60, ink)


func _face_now() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	if face == "status":
		draw_multiline_string(_font, Vector2(30, 56), status, HORIZONTAL_ALIGNMENT_LEFT, 708, 36, 8, INK)
		return
	if face == "lesson":
		_lesson()
		return
	if face == "first":
		_first()
		return
	var y := 0.0
	if not nav.is_empty():
		_nav(Rect2(16, 14, 736, 124))
		y = 136.0
	if hide_counts:
		_text(Vector2(34, y + 58), "Exam conditions", 46)
		_text(Vector2(34, y + 102), "Faults are shown at the end.", 34, DIM)
	elif not game.is_empty() and nav.is_empty(): _game()
	elif nav.is_empty():
		for i in 3:
			var r := Rect2(16 + i * 248, 12, 240, 146)
			_plate(r, TILE)
			var n := int([counts.driving, counts.serious, counts.dangerous][i])
			var c := INK
			if i == 0: c = RED if n > 15 else AMBER if n > 10 else INK
			elif n > 0: c = RED
			var doubt: bool = i > 0 and n > 0 and int(counts.get("unsure", 0)) >= int(counts.serious) + int(counts.dangerous)      # may not have been theirs
			if doubt: c = AMBER
			_text(r.position + Vector2(0, 84), ("%d/15" % n) if i == 0 else str(n) + ("?" if doubt else ""), 88, c, 240, HORIZONTAL_ALIGNMENT_CENTER)
			_text(r.position + Vector2(0, 130), ["Driving", "Serious", "Dangerous"][i], 36, DIM, 240, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		var s := "Driving %d/15    Serious %d    Dangerous %d" % [counts.driving, counts.serious, counts.dangerous]
		_text(Vector2(28, y + 40), s, _fit(s, 40, 710), RED if counts.serious + counts.dangerous > 0 or counts.driving > 15 else INK)
	if not hide_counts:
		var l := str(counts.last)
		var ly := 188.0 if nav.is_empty() else y + 66.0
		_text(Vector2(28, ly), "Latest" if l != "" and praise == "" and nav.is_empty() else "", 26, DIM)
		if praise != "": _text(Vector2(28, ly + 45), praise, 42, Color(0.50, 0.95, 0.65))
		else: _text(Vector2(28, ly + 45), l if l != "" else "No faults so far", _fit(l, 44, 712), INK if l != "" else DIM)
		if streak > 0 and game.is_empty(): _text(Vector2(340, ly), "Clean junctions: %d%s" % [streak, " (paused)" if streak_paused else ""], 26, DIM if streak_paused else Color(0.50, 0.95, 0.65), 400, HORIZONTAL_ALIGNMENT_RIGHT)
	if strip: _strip()


## Stars so far, things done right in a row, and how much of the next place is done.
func _game() -> void:
	var r := Rect2(16, 12, 360, 100)
	_plate(r, TILE)
	var P := PackedVector2Array()
	for i in 10: P.append(r.position + Vector2(56, 52) + Vector2.from_angle(-PI / 2 + i * TAU / 10) * (34.0 if i % 2 == 0 else 14.0))
	draw_colored_polygon(P, AMBER)
	_text(r.position + Vector2(104, 70), "%d of %d" % [game.stars, game.of] if game.of > 0 else "Stars", 52)
	r = Rect2(392, 12, 360, 100)
	_plate(r, TILE)
	_text(r.position + Vector2(20, 70), "%d in a row" % game.streak, 52, Color(0.50, 0.95, 0.65) if game.streak > 0 else DIM)
	_plate(Rect2(16, 122, 736, 30), TILE)
	if game.meter > 0.02: _plate(Rect2(16, 122, maxf(736.0 * game.meter, 30.0), 30), Color(0.50, 0.95, 0.65))


## The step in words, with a bar showing where the wheel is and where it should be.
func _lesson() -> void:
	_text(Vector2(28, 34), str(lesson.get("title", "")), 26, DIM)
	draw_multiline_string(_font, Vector2(28, 78), str(lesson.get("do", "")), HORIZONTAL_ALIGNMENT_LEFT, 712, 40, 2, INK)
	draw_multiline_string(_font, Vector2(28, 168), str(lesson.get("look", "")), HORIZONTAL_ALIGNMENT_LEFT, 712, 29, 2, DIM)
	var note := str(lesson.get("note", ""))
	_text(Vector2(28, 244), note, _fit(note, 30, 712), AMBER)
	if not lesson.has("steer"): return          # no steering to show in this one
	var bar := Rect2(110, 292, 548, 26)
	_plate(bar, TILE)
	draw_rect(Rect2(bar.get_center().x - 2, 286, 4, 38), DIM)
	_text(Vector2(28, 315), "Left", 28, DIM)
	_text(Vector2(674, 315), "Right", 28, DIM)
	var reach := bar.size.x * 0.5 - 16
	if lesson.get("want") != null:
		var x: float = bar.get_center().x + float(lesson.want) * reach
		draw_colored_polygon([Vector2(x, 291), Vector2(x - 18, 264), Vector2(x + 18, 264)], AMBER)
	draw_circle(Vector2(bar.get_center().x + float(lesson.get("steer", 0.0)) * reach, 305), 16, INK)
	_text(Vector2(0, 341), "Your wheel", 20, DIM, 768, HORIZONTAL_ALIGNMENT_CENTER)


## The first minute: how far along, the gear, and Skip under the last three places of the strip.
func _first() -> void:
	var n := int(lesson.get("of", 1))
	for i in n:
		var c := Vector2(384 + (i - (n - 1) * 0.5) * 92, 62)
		if i < int(lesson.get("done", 0)): draw_circle(c, 24, Color(0.50, 0.95, 0.65))
		elif i == int(lesson.get("done", 0)): draw_arc(c, 22, 0, TAU, 40, INK, 8.0, true)
		else: draw_circle(c, 11, DIM)
	if lesson.has("gate"): _gate()
	else: for i in 4:
		var g: String = ["P", "R", "N", "D"][i]
		var now: bool = g == lesson.get("gear")
		if now: _plate(Rect2(66 + i * 164, 128, 144, 168), Color(0.13, 0.46, 0.72))
		_text(Vector2(66 + i * 164, 254), g, 120, INK if now else DIM, 144, HORIZONTAL_ALIGNMENT_CENTER)
	var w := size.x / CONTROLS.size()
	var r := Rect2(4 * w + 4, size.y - STRIP + 4, 3 * w - 8, STRIP - 10)
	if near in ["demist_front", "demist_rear", "window"]: _plate(r.grow(4), Color(0.30, 0.78, 1.0))
	_plate(r, TILE)
	_text(r.position + Vector2(0, 50), str(lesson.get("skip", "Skip")), 38, INK, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)


## The manual's gears as they lie: white dot = where the stick is, ring = where it should go. The places come
## from the gear lever itself, so they are right for whatever pattern it has.
func _gate() -> void:
	var spot := func(g: int) -> Vector2:
		var s: Vector2 = lesson.slots[g]
		return Vector2(384 + s.x * 2600.0, 212 + s.y * 1250.0)
	var ends := Vector2(384, 384)
	var all: Array = lesson.slots.keys()
	for g in all:
		var p: Vector2 = spot.call(g)
		draw_line(Vector2(p.x, 212), p, DIM, 6.0)
		ends = Vector2(minf(ends.x, p.x), maxf(ends.y, p.x))
	draw_line(Vector2(ends.x, 212), Vector2(ends.y, 212), DIM, 6.0)
	for g in all:
		var p: Vector2 = spot.call(g)
		var now: bool = g == int(lesson.gate)
		draw_circle(p, 32, Color(0.13, 0.46, 0.72) if now else TILE)
		if g == int(lesson.want) and not now: draw_arc(p, 34, 0, TAU, 40, AMBER, 7.0, true)
		_text(p + Vector2(-32, 17), "R" if g < 0 else str(g), 46, INK if now or g == int(lesson.want) else DIM, 64, HORIZONTAL_ALIGNMENT_CENTER)
	if int(lesson.gate) == 0: draw_circle(Vector2(384, 212), 15, INK)


func _plate(r: Rect2, c: Color) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(14)
	draw_style_box(s, r)


func _strip() -> void:
	var w := size.x / CONTROLS.size()
	for i in CONTROLS.size():
		var r := Rect2(i * w + 4, size.y - STRIP + 4, w - 8, STRIP - 10)
		var on: bool = lit.get(CONTROLS[i][0], false)
		if near == CONTROLS[i][0]: _plate(r.grow(4), Color(0.30, 0.78, 1.0))
		_plate(r, Color(0.13, 0.46, 0.72) if on else TILE)
		var words: PackedStringArray = str(CONTROLS[i][1]).split(" ")
		for k in words.size():
			_text(r.position + Vector2(0, 45 + (k - (words.size() - 1) * 0.5) * 27), words[k], 24, INK, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)


## Which control is under a point on the screen (0..1 across, 0..1 down). "" for none.
static func control_at(u: float, v: float) -> String:
	if u < 0.0 or u >= 1.0 or v < 1.0 - STRIP / 432.0 or v > 1.15: return ""
	return CONTROLS[int(u * CONTROLS.size())][0]


func _nav(r: Rect2) -> void:
	_plate(r, Color(0.05, 0.25, 0.42))
	var c := r.position + Vector2(66, 62)
	var turn := str(nav.get("turn", "ahead"))
	var ex := int(nav.get("exit", 0))
	if ex > 0:
		draw_arc(c, 36, 0, TAU, 40, INK, 9.0, true)
		_text(c + Vector2(-30, 17), str(ex), 46, INK, 60, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		var a: float = {"left": -PI / 2, "right": PI / 2}.get(turn, 0.0)
		var d := Vector2(sin(a), -cos(a))
		var n := Vector2(-d.y, d.x)
		if a != 0.0:
			draw_line(c + Vector2(-d.x * 14, 44), c + Vector2(-d.x * 14, -8), INK, 13.0)
			draw_line(c + Vector2(-d.x * 20, -8), c + Vector2(d.x * 12, -8), INK, 13.0)
		else: draw_line(c + Vector2(0, 44), c + Vector2(0, -14), INK, 13.0)
		var tip := c + d * 42 + Vector2(0, -8 if a != 0.0 else 0)
		draw_colored_polygon([tip, tip - d * 34 + n * 26, tip - d * 34 - n * 26], INK)
	var m := float(nav.get("metres", 0.0))
	var yards := m * 1.0936
	var far := "Now" if yards < 20 else "%d yards" % (roundi(yards / 10.0) * 10 if yards < 200 else roundi(yards / 50.0) * 50) if yards < 880 else "%.1f miles" % (yards / 1760.0)
	_text(r.position + Vector2(140, 56), far, 48)
	var name := str(nav.get("name", ""))
	if ex > 0: name = "Exit %d" % ex + (", " + name if name != "" else "")
	_text(r.position + Vector2(140, 104), name, _fit(name, 36, 580), Color(0.80, 0.90, 1.0))
