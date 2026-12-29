class_name CardFace
extends RefCounted
## What is on one card: picture, one to three words, the value of a setting. And how a picked card looks.
## Told apart without seeing colour too, and never with anything drawn over the words:
##   under the hand   stands out, a little lighter, thin light edge
##   pressed          goes in with the finger
##   chosen           goes in, bright, every other card steps back

const EDGE := Color(0.72, 0.86, 1.0)
const CHOSEN := Color(0.09, 0.45, 0.82)
const SUGGESTED := CardPanel.LIVE
const NOW := Color(0.16, 0.26, 0.38)            ## the tab whose page is open
const ACCENT := Color(0.42, 0.72, 1.0)
const ON := Color(0.50, 0.95, 0.65)
const FADE := 0.35               ## how much is left of the cards that were not chosen


## Rows of cards: the suggested one across the top, small ones in a strip at the bottom. [[item numbers], height] each.
static func rows(list: Array, cols: int, plain: float) -> Array:
	var out := []
	var small := []
	var now := []
	for i in list.size():
		if list[i].get("hero", false): out.append([[i], 0.150])
		elif list[i].get("small", false): small.append(i)
		else:
			now.append(i)
			if now.size() == cols:
				out.append([now, 0.0])
				now = []
	if not now.is_empty(): out.append([now, 0.0])
	for r in out:
		if r[1] > 0.0: continue
		var pics: bool = r[0].any(func(i): return list[i].has("icon"))
		r[1] = plain if not pics else 0.185 if cols >= 3 else 0.150
	if not small.is_empty(): out.append([small, 0.078])
	return out


static func fill(p: MeshInstance3D, c: Dictionary, size: Vector2, ink: Color) -> void:
	var title := str(c.title)
	var sub := str(c.get("sub", ""))
	if c.get("small", false):
		var x := 0.0
		if c.has("icon"):
			x = 0.026
			_put(p, CardIcon.make(c.icon, 0.034, ink), Vector3(-size.x * 0.5 + 0.038, 0, 0.004))
		_put(p, CardPanel.text(title, _fit(title, 0.033, size.x - 0.02 - x * 1.7), ink), Vector3(x, 0, 0.004))
		return
	var words := size.x - 0.03
	var mid := 0.0
	var big := 0.030
	if c.has("icon"):
		big = 0.038
		if size.x > size.y * 1.9:        # picture on the left, words beside it
			var pic := size.y * 0.72
			_put(p, CardIcon.make(c.icon, pic, ink), Vector3(-size.x * 0.5 + pic * 0.5 + 0.028, 0, 0.004))
			words = size.x - pic - 0.07
			mid = pic * 0.5 + 0.018
		else:                            # picture above the words
			_put(p, CardIcon.make(c.icon, size.y * 0.50, ink), Vector3(0, size.y * 0.15, 0.004))
			_put(p, CardPanel.text(title, _fit(title, 0.034, words), ink), Vector3(0, -size.y * 0.30, 0.004))
			return
	if c.get("hero", false): big = 0.050
	if c.has("value"):
		_put(p, CardPanel.text(title, _fit(title, 0.034, words), CardPanel.DIM), Vector3(mid, size.y * 0.24, 0.004))
		_value(p, c, mid, words, -size.y * 0.17)
		return
	var lift := size.y * (0.17 if c.get("hero", false) else 0.16)
	_put(p, CardPanel.text(title, _letters(title, big, words) if c.has("icon") else big, ink, words), Vector3(mid, lift if sub != "" else 0.0, 0.004))
	if sub != "": _put(p, CardPanel.text(sub, _fit(sub, 0.032, words) if c.has("icon") else 0.027, CardPanel.INK if c.get("hero", false) else CardPanel.DIM, words), Vector3(mid, -lift * 1.25, 0.004))


## A switch for on or off, or dots for one of a few, with the choice in words beside it.
static func _value(p: MeshInstance3D, c: Dictionary, mid: float, words: float, y: float) -> void:
	var now := str(c.value)
	var on: bool = c.get("on", true)
	var tone := ON if on else CardPanel.DIM
	if c.has("step"):
		_put(p, CardPanel.text(now, _fit(now, 0.036, words), tone), Vector3(mid, y + 0.012, 0.004))
		for i in int(c.step[1]):
			var here: bool = i == int(c.step[0])
			var d := CardPanel.plate(Vector2.ONE * (0.017 if here else 0.010), tone if here else Color(0.38, 0.45, 0.52), 0.0085 if here else 0.005, 4)
			_put(p, d, Vector3(mid + (i - (int(c.step[1]) - 1) * 0.5) * 0.026, y - 0.024, 0.004))
		return
	_put(p, CardPanel.plate(Vector2(0.084, 0.042), Color(0.05, 0.45, 0.31) if on else Color(0.30, 0.35, 0.41), 0.021, 3), Vector3(mid - 0.050, y, 0.004))
	_put(p, CardPanel.plate(Vector2(0.034, 0.034), Color.WHITE if on else Color(0.62, 0.68, 0.74), 0.017, 4), Vector3(mid - 0.050 + (0.021 if on else -0.021), y, 0.005))
	_put(p, CardPanel.text(now, 0.036, tone), Vector3(mid + 0.050, y, 0.004))


static func _put(p: Node3D, n: Node3D, at: Vector3) -> void:
	n.position = at
	p.add_child(n)


## Two words may take two lines, one word must fit as it is: it was cut in "Roundabouts".
static func _letters(s: String, big: float, wide: float) -> float:
	var h := maxf(_fit(s, big, wide), 0.0255)
	if not " " in s: h = minf(h, h * wide * 0.97 / CardPanel.wide_of(s, h))
	return h


static func _fit(s: String, h: float, wide: float) -> float: return minf(h, wide / maxf(s.length() * 0.52, 1.0))


static func edge(size: Vector2) -> MeshInstance3D:
	var e := CardPanel.plate(size + Vector2.ONE * 0.012, EDGE, 0.026, 1)
	e.name = "Edge"
	e.position.z = -0.001
	e.visible = false
	return e


static func edge_as(e: MeshInstance3D, size: Vector2, on: bool) -> void:
	e.visible = on
	if not on: return
	var s := size + Vector2.ONE * 0.007
	(e.mesh as QuadMesh).size = s
	var m: ShaderMaterial = e.material_override
	m.set_shader_parameter("size", s)
	m.set_shader_parameter("radius", 0.0215)


## A card a little lighter than it was.
static func lit(c: Color) -> Color: return Color(c.lerp(Color(0.55, 0.75, 1.0), 0.17), 1.0)


static func fade(p: MeshInstance3D) -> void:
	for n in p.find_children("*", "", true, false): _dim(n)

static func _dim(n: Node) -> void:
	if n is Label3D: n.modulate.a = FADE
	elif n is MeshInstance3D and n.material_override is ShaderMaterial:
		var c: Color = n.material_override.get_shader_parameter("col")
		n.material_override.set_shader_parameter("col", Color(c, c.a * FADE))
	elif n is MeshInstance3D and n.material_override is StandardMaterial3D: n.material_override.albedo_color.a = FADE


# --- The faces of ui/board.gd ------------------------------------------------------------------

## The colour a card has when nobody is near it.
static func ground(c: Dictionary) -> Color:
	if c.look == "tab": return NOW if c.get("now", false) else CardPanel.RAIL
	return CardPanel.LIVE if c.look == "main" else CardPanel.CARD


static func face(p: MeshInstance3D, c: Dictionary, size: Vector2) -> void:
	var off: bool = c.get("off", false)
	var ink: Color = Color(CardPanel.DIM, 0.55) if off else c.get("tone", CardPanel.INK)
	var dim: Color = Color(CardPanel.DIM, 0.55) if off else CardPanel.INK if c.look == "main" else CardPanel.DIM
	var left := -size.x * 0.5
	var title := str(c.title)
	var sub := str(c.get("sub", ""))
	match c.look:
		"tab":
			if c.get("now", false): _put(p, CardPanel.plate(Vector2(0.007, size.y * 0.52), ACCENT, 0.0035, 3), Vector3(left + 0.012, 0, 0.002))
			_put(p, CardIcon.make(c.icon, 0.034, ink), Vector3(left + 0.037, 0, 0.003))
			var tag := str(c.get("tag", ""))
			_words(p, title, 0.031, ink, Vector2(left + 0.061, 0.014 if tag != "" else 0.0), size.x - 0.064, c.get("now", false))
			if tag != "": _words(p, tag, Board.SMALL, dim, Vector2(left + 0.061, -0.021), size.x - 0.064)
		"tile":
			var pad := 0.018
			var names := _in_two(title, 0.033, size.x - pad * 2.0)
			var tall := (0.032 if sub != "" else 0.0) + 0.036 * names.size()            # the words at the bottom
			var room := size.y - tall - pad * 1.7
			var pic := minf(room, c.get("pic", 0.15))
			_put(p, CardIcon.make(c.icon, pic, ink), Vector3(left + pad + pic * 0.5, size.y * 0.5 - pad * 0.9 - room * 0.5, 0.003))
			var y := -size.y * 0.5 + pad * 0.8 + 0.012
			if sub != "":
				_words(p, sub, Board.SMALL, ON if c.get("on", false) and not off else dim, Vector2(left + pad, y), size.x - pad * 2.0)
				y += 0.035
			for i in names.size(): _words(p, names[-1 - i], 0.033, ink, Vector2(left + pad, y + i * 0.036), size.x - pad * 2.0, true)
			var corner := Vector2(size.x * 0.5 - pad, size.y * 0.5 - pad)
			if c.has("step"): _dots(p, c, corner, off)
			elif c.has("on"): _switch(p, c.on and not off, corner)
			elif c.get("next", false): _pill(p, "Next", corner)
			elif c.get("done", false):
				if str(c.icon).begins_with("rb:"): _put(p, CardPanel.plate(Vector2.ONE * 0.044, CardPanel.BASE, 0.022, 5), Vector3(corner.x - 0.015, corner.y - 0.015, 0.0035))
				_put(p, CardIcon.make("tick", 0.030, ON, 6), Vector3(corner.x - 0.015, corner.y - 0.015, 0.004))
			elif c.get("failed", false): _put(p, CardIcon.make("quit", 0.028, Color(1.0, 0.48, 0.40)), Vector3(corner.x - 0.014, corner.y - 0.014, 0.003))
		"row":
			_put(p, CardPanel.plate(Vector2.ONE * 0.020, c.get("dot", CardPanel.DIM), 0.010, 3), Vector3(left + 0.034, 0, 0.003))
			var end := CardPanel.wide_of(sub, Board.SMALL)
			_words(p, title, 0.031, ink, Vector2(left + 0.062, 0), size.x - 0.062 - end - 0.05)
			_words(p, sub, Board.SMALL, dim, Vector2(size.x * 0.5 - 0.024 - end, 0), end + 0.01)
		_:                                # "main", "button"
			var pic := minf(size.y * 0.50, 0.062)
			var x := left + 0.028 + pic + 0.024
			if c.has("mark"): _put(p, CardIcon.make(c.mark, 0.030, ink), Vector3(size.x * 0.5 - 0.034, size.y * 0.15, 0.003))
			if c.has("icon"): _put(p, CardIcon.make(c.icon, pic, ink), Vector3(left + 0.028 + pic * 0.5, 0, 0.003))
			else: x = left + 0.028
			var h := 0.040 if c.look == "main" else 0.032
			var room := size.x * 0.5 - x - 0.016
			var names := _in_two(title, h, room) if c.look == "button" else [title]
			for i in names.size(): _words(p, names[i], h, ink, Vector2(x, size.y * 0.15 if sub != "" else (names.size() - 1) * 0.018 - i * 0.036), room, true)
			if sub != "": _words(p, sub, 0.029, dim, Vector2(x, -size.y * 0.20), size.x * 0.5 - x - 0.02)


## A long name in two lines rather than in small letters.
static func _in_two(s: String, h: float, wide: float) -> Array:
	if not " " in s or CardPanel.wide_of(s, h) * 1.04 <= wide: return [s]
	var best := []
	var least := 1e9
	var words := s.split(" ")
	for i in range(1, words.size()):
		var two := [" ".join(words.slice(0, i)), " ".join(words.slice(i))]
		var w := maxf(CardPanel.wide_of(two[0], h), CardPanel.wide_of(two[1], h))
		if w < least:
			least = w
			best = two
	return best


## One line from the left, as big as asked for or as big as fits.
static func _words(p: Node3D, s: String, h: float, c: Color, at: Vector2, wide: float, strong := false) -> void:
	var l := CardPanel.text(s, h, c, 0.0, true)
	if strong: l.font = CardPanel.bold()
	_put(p, l, Vector3(at.x, at.y, 0.003))
	stand(l, wide)


## Smaller when it would be too wide, measured with its own letters. For words of one line.
static func stand(l: Label3D, wide: float) -> void:
	if l.autowrap_mode != TextServer.AUTOWRAP_OFF: return
	var f: Font = l.font if l.font else ThemeDB.fallback_font
	var w := f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.font_size).x * l.pixel_size
	if w > wide: l.pixel_size *= wide / w


static func _pill(p: Node3D, s: String, corner: Vector2) -> void:
	var w := CardPanel.wide_of(s, Board.SMALL) + 0.026
	var at := Vector3(corner.x - w * 0.5, corner.y - 0.018, 0.003)
	_put(p, CardPanel.plate(Vector2(w, 0.040), CardPanel.LIVE, 0.020, 5), at + Vector3(0, 0, 0.0005))
	var l := CardPanel.text(s, Board.SMALL)
	l.render_priority = 6            # over a photo as well
	_put(p, l, at + Vector3(0, 0, 0.001))


static func _switch(p: Node3D, on: bool, corner: Vector2) -> void:
	var at := Vector3(corner.x - 0.035, corner.y - 0.019, 0.003)
	_put(p, CardPanel.plate(Vector2(0.070, 0.038), Color(0.05, 0.50, 0.34) if on else Color(0.28, 0.33, 0.39), 0.019, 3), at)
	_put(p, CardPanel.plate(Vector2(0.030, 0.030), Color.WHITE if on else Color(0.62, 0.68, 0.74), 0.015, 4), at + Vector3(0.016 if on else -0.016, 0, 0.001))


static func _dots(p: Node3D, c: Dictionary, corner: Vector2, off: bool) -> void:
	var n := int(c.step[1])
	for i in n:
		var here: bool = i == int(c.step[0]) and not off
		_put(p, CardPanel.plate(Vector2.ONE * (0.018 if here else 0.011), ACCENT if here else Color(0.34, 0.40, 0.47), 0.009 if here else 0.0055, 3), Vector3(corner.x - 0.012 - (n - 1 - i) * 0.026, corner.y - 0.016, 0.003))
