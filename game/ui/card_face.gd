class_name CardFace
extends RefCounted
## What is on one card: picture, one to three words, the value of a setting. And how a picked card looks.
## Three looks that differ in shape as well as colour, so they can be told apart without seeing colour:
##   highlighted  blue, lifted, thin white edge
##   pressed      pushed in, thick yellow edge
##   chosen       pushed in, green, big white tick, every other card faded

const EDGE := Color(1, 1, 1)
const PUSH := Color(1.0, 0.90, 0.25)
const CHOSEN := Color(0.0, 0.50, 0.34)
const SUGGESTED := Color(0.10, 0.28, 0.42)
const ON := Color(0.50, 0.95, 0.65)
const FADE := 0.16               ## how much is left of the cards that were not chosen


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


static func edge_as(e: MeshInstance3D, size: Vector2, look: String) -> void:
	e.visible = look in ["on", "push"]
	if not e.visible: return
	var s := size + Vector2.ONE * (0.024 if look == "push" else 0.010)
	(e.mesh as QuadMesh).size = s
	var m: ShaderMaterial = e.material_override
	m.set_shader_parameter("size", s)
	m.set_shader_parameter("col", PUSH if look == "push" else EDGE)


static func choose(p: MeshInstance3D, size: Vector2) -> void:
	(p.material_override as ShaderMaterial).set_shader_parameter("col", CHOSEN)
	var t := CardIcon.make("tick", minf(size.y * 0.62, 0.095), Color.WHITE, 8)
	t.name = "Tick"
	_put(p, t, Vector3(size.x * 0.5 - minf(size.y * 0.42, 0.065), 0.0 if size.x > size.y * 1.9 else size.y * 0.28, 0.006))


static func fade(p: MeshInstance3D) -> void:
	_dim(p)
	for n in p.find_children("*", "", true, false): _dim(n)

static func _dim(n: Node) -> void:
	if n is Label3D: n.modulate.a = FADE
	elif n is MeshInstance3D and n.material_override is ShaderMaterial:
		var c: Color = n.material_override.get_shader_parameter("col")
		n.material_override.set_shader_parameter("col", Color(c, c.a * FADE))
	elif n is MeshInstance3D and n.material_override is StandardMaterial3D: n.material_override.albedo_color.a = FADE
