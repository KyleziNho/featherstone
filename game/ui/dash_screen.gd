class_name DashScreen
extends Control
## The small screen in the dash, drawn at 768 x 432. ONE thing, big, with a picture; under it, smaller, what comes next.
##
##   put({"icon": "wheel-left-2", "main": "Full lock left", "next": "reverse slowly"})   nothing else is taken
##       icon   a CardIcon picture, or ""       main   at most 4 words       next   at most 4 words, or ""
##   put({})          nothing to say: the clock, as in any car
##   share = 0.4      how far through: a thin line along the edge. Below 0 = no line
##   strip = true     the car controls to touch, only while the examiner asks for one
##
## The words are the windscreen's and the voice's own (main.gd `step`). wrong() says what is wrong with a line, and
## test/small_screen.gd fails on it. Letters never shrink: if it does not fit, use fewer words.

const CONTROLS := ["horn", "wash_front", "wash_rear", "lights", "demist_front", "demist_rear", "window"]
const WORDS := 4
const BIG := 84                 ## letter size. In the Celica the capitals are 1.2 degrees high or more
const NEXT := 56                ## and 0.8
const BACK := Color(0.03, 0.05, 0.075)
const INK := Color(0.94, 0.97, 1.0)
const DIM := Color(0.62, 0.70, 0.78)
const TILE := Color(0.10, 0.15, 0.20)
const LIVE := Color(0.13, 0.46, 0.72)
const NEAR := Color(0.30, 0.78, 1.0)
const STRIP := 104.0
const PIC := Rect2(30, 74, 190, 190)
const TEXT := Rect2(244, 58, 500, 224)      ## two lines at most
const NEXT_AT := 356.0

var now := {}                   ## {icon, main, next}
var share := -1.0
var strip := false
var lit := {}                   ## controls that are on
var near := ""                  ## control a fingertip is about to press. tap, tap! = the screen itself, for the menu
var face := ""                  ## not used: only until the tutorial stops setting it
var _clock := ""


func _ready() -> void: size = Vector2(768, 432)


static func _font() -> Font: return ThemeDB.fallback_font
static func _wide(s: String, px: int) -> float: return _font().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


## True when it changed something, so the caller knows to draw again.
func put(d: Dictionary) -> bool:
	if now.hash() == d.hash(): return false
	now = d.duplicate()
	return true


## The time has moved on. True when it shows.
func tick() -> bool:
	var t := Time.get_time_dict_from_system()
	var was := _clock
	_clock = "%d:%02d" % [t.hour, t.minute]
	return was != _clock and now.is_empty()


## "" when this may go on the screen, otherwise what is wrong with it.
static func wrong(d: Dictionary) -> String:
	if d.is_empty(): return ""
	for k in d: if not k in ["icon", "main", "next"]: return "only icon, main and next, not " + str(k)
	var main_ := str(d.get("main", ""))
	var next := str(d.get("next", ""))
	if main_ == "": return "no main words"
	if str(d.get("icon", "")) != "" and not CardIcon.has(str(d.icon)): return "no such picture: " + str(d.icon)
	if words(main_).size() > WORDS: return "main has more than 4 words: " + main_
	if words(next).size() > WORDS: return "next has more than 4 words: " + next
	if lines(main_, str(d.get("icon", "")) != "").is_empty(): return "does not fit: " + main_
	if next != "" and _wide(_next(next), NEXT) > 700.0: return "does not fit: " + next
	var a := words(main_)
	var b := words(next)
	var same := b.filter(func(w): return w in a).size()
	if same > 0 and same * 2 >= mini(a.size(), b.size()): return "says it twice: %s / %s" % [main_, next]
	return ""


static func words(s: String) -> Array: return Array(s.to_lower().replace(",", "").replace(":", "").replace(".", "").replace("?", "").split(" ", false))


static func _next(s: String) -> String: return "Next: " + s


## One line, or two of about the same length. [] = too long.
static func lines(s: String, pic: bool) -> Array:
	var room := TEXT.size.x if pic else 700.0
	if _wide(s, BIG) <= room: return [s]
	if ", " in s and _wide(s.get_slice(", ", 0), BIG) <= room and _wide(s.get_slice(", ", 1), BIG) <= room: return [s.get_slice(", ", 0), s.get_slice(", ", 1)]
	var w := s.split(" ", false)
	var best := []
	var least := 1e9
	for i in range(1, w.size()):
		var a := " ".join(w.slice(0, i))
		var b := " ".join(w.slice(i))
		var most := maxf(_wide(a, BIG), _wide(b, BIG))
		if most <= room and most < least:
			least = most
			best = [a, b]
	return best


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	_menu_mark(near.begins_with("tap"))
	if strip: _strip()
	elif now.is_empty(): _big([_clock], Rect2(0, 100, 768, 224), HORIZONTAL_ALIGNMENT_CENTER, DIM)
	else: _face()
	if share >= 0.0:
		draw_rect(Rect2(0, 422, 768, 10), TILE)
		draw_rect(Rect2(0, 422, 768 * clampf(share, 0.0, 1.0), 10), NEAR)
	if near.begins_with("tap"): draw_rect(Rect2(Vector2(8, 8), size - Vector2(16, 16)), INK if near == "tap!" else NEAR, false, 14.0)


func _face() -> void:
	var icon := str(now.get("icon", ""))
	var pic := icon != "" and CardIcon.has(icon)
	if pic: picture(icon, PIC, INK)
	var l := lines(str(now.main), pic)
	if l.is_empty(): l = [str(now.main)]
	_big(l, TEXT if pic else Rect2(34, 58, 700, 224), HORIZONTAL_ALIGNMENT_LEFT, INK)
	if str(now.get("next", "")) != "": draw_string(_font(), Vector2(34, NEXT_AT), _next(str(now.next)), HORIZONTAL_ALIGNMENT_LEFT, -1, NEXT, DIM)


func _big(l: Array, r: Rect2, al: HorizontalAlignment, c: Color) -> void:
	for i in l.size():
		draw_string(_font(), Vector2(r.position.x, r.get_center().y + BIG * 0.36 + (i - (l.size() - 1) * 0.5) * BIG * 1.16), l[i], al, r.size.x, BIG, c)


## Three small lines in the corner: a tap anywhere on the screen opens the menu.
func _menu_mark(on: bool) -> void:
	for i in 3: draw_line(Vector2(700, 26 + i * 13), Vector2(738, 26 + i * 13), INK if on else DIM, 5.0)


## A CardIcon picture, on this flat screen.
func picture(id: String, r: Rect2, c: Color) -> void:
	var p := CardIcon.shape(id, c)
	if p.v.is_empty(): return
	var at := PackedVector2Array()
	for q in p.v: at.append(r.get_center() + Vector2(q.x, -q.y) * r.size)
	var idx := PackedInt32Array(range(at.size()))
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, at, p.col)


func _plate(r: Rect2, c: Color) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(14)
	draw_style_box(s, r)


## The controls as their own pictures, in two rows so that each is big enough to see and to hit.
func _strip() -> void:
	for i in CONTROLS.size():
		var r := _tile(i)
		if near == CONTROLS[i]: _plate(r.grow(5), NEAR)
		_plate(r, LIVE if lit.get(CONTROLS[i], false) else TILE)
		picture(CONTROLS[i], Rect2(r.get_center() - Vector2(55, 55), Vector2(110, 110)), INK)


static func _tile(i: int) -> Rect2: return Rect2(28 + (i % 4) * 180, 74 + (i / 4) * 170, 170, 160)


## What is under a point (0..1 across and down): one of the controls, or "".
func at(u: float, v: float) -> String:
	if not strip: return ""
	for i in CONTROLS.size(): if _tile(i).has_point(Vector2(u * 768.0, v * 432.0)): return CONTROLS[i]
	return ""


## How far down a tap on the screen itself counts. With the controls up, only the strip above them.
func tap_end() -> float: return 66.0 / 432.0 if strip else 1.0
