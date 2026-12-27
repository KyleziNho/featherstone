class_name CardPanel
extends Node3D
## A board of big cards floating past the dash. Chosen by pointing a controller, by keyboard or
## pad, or by mouse. Everything is real geometry in the world, so it is sharp in a headset.

signal chosen(id: String)          ## after the card has been seen to go in, turn green and get its tick
signal picked(id: String)          ## at once, for the sound and the buzz

const LAYER := (1 << 19)
const INK := Color(0.96, 0.97, 0.98)
const DIM := Color(0.66, 0.73, 0.79)
const BASE := Color(0.075, 0.105, 0.14, 0.97)
const CARD := Color(0.13, 0.185, 0.24)
const LIVE := Color(0.13, 0.46, 0.72)
const BOTTOM := 0.235
const LINE := 0.044                ## the letters of a line on an ending, and the least they may shrink to
const LINE_MIN := 0.034
const SHADER := "shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_opaque;
uniform vec4 col : source_color;
uniform vec2 size;
uniform float radius;
void fragment() {
	vec2 p = abs((UV - 0.5) * size) - size * 0.5 + radius;
	float d = length(max(p, 0.0)) - radius;
	ALBEDO = col.rgb;
	ALPHA = col.a * (1.0 - smoothstep(-fwidth(d), fwidth(d), d));
}"

static var _shader: Shader
var cards: Array = []            ## {id, rect, back, off}
var index := 0
var cols := 1
var top := 0.0                    ## how high this page goes, above the panel's own middle
var wide := 0.0
var extra := 0.0                  ## room kept free above the page, for a picture that stands on it
var fit := Callable()             ## puts the page where it can be seen: panel_place.gd
const PICK_TIME := 0.5            ## how long the chosen look shows before it acts
const QUICK_TIME := 0.14          ## the same for a setting, which changes in front of you
const FRESH := 0.15               ## a new page takes no press for this long, so one press never counts twice
var _fire := 0.0
var _pick := -1                   ## the chosen card, while the others are faded
var _age := 0.0
var _push := 0.0


func _init() -> void:
	visible = false


static func plate(size: Vector2, c: Color, radius := 0.02, order := 0) -> MeshInstance3D:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var q := QuadMesh.new()
	q.size = size
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.render_priority = order
	m.set_shader_parameter("col", c)
	m.set_shader_parameter("size", size)
	m.set_shader_parameter("radius", radius)
	var i := MeshInstance3D.new()
	i.mesh = q
	i.material_override = m
	i.layers = LAYER
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return i


static func text(s: String, h: float, c := INK, width := 0.0, left := false) -> Label3D:
	var l := Label3D.new()
	l.text = s
	l.font_size = 72
	l.pixel_size = h / 72.0
	l.modulate = c
	l.outline_size = 0
	l.render_priority = 5
	l.layers = LAYER
	l.double_sided = false
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if width > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.width = width / l.pixel_size
	if left: l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return l


static func wide_of(s: String, h: float) -> float: return ThemeDB.fallback_font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 72).x * h / 72.0


## list: [{id, title, sub, off, tone}]. Also icon (card_icon.gd), hero (the suggested one, right across), small (bottom strip),
## and for settings value, on (bool), step [this one, how many], quick. See card_face.gd.
## rows: [[left, right, colour or null]] of plain text above the cards.
## lines_big: an ending: a very big title and at most two lines under it. foot: small, at the very bottom.
## marks: [left, right] headings: the rows are then big, with a green tick on the left and a red cross on the right.
func open(title: String, sub: String, list: Array, p_cols: int, start := 0, rows_text: Array = [], tone := INK, marks: Array = [], lines_big: Array = [], foot := "") -> void:
	clear()
	cols = p_cols
	var cw := 0.27 if cols >= 4 else 0.27 if cols == 3 and list.any(func(q): return q.has("icon")) else 0.33 if cols == 3 else 0.42 if cols == 2 else 0.90
	var ch := 0.105 if list.size() > 6 or not rows_text.is_empty() or cols == 1 else 0.13
	var gap := 0.018
	var rh := 0.040 if marks.is_empty() else 0.056
	if not marks.is_empty(): rows_text = [[marks[0], marks[1], DIM]] + rows_text
	var pack := CardFace.rows(list, cols, ch)
	var w := maxf(cols * cw + (cols - 1) * gap + 0.08, 0.86)
	var lines := ceili(sub.length() * 0.0145 / (w - 0.10)) if sub != "" else 0
	var head := 0.105 + lines * 0.042 + rows_text.size() * rh + (0.02 if not rows_text.is_empty() else 0.0) + 0.012
	var ending := not lines_big.is_empty()
	var tall := 0.0
	if ending:
		tall = LINE
		while tall > LINE_MIN and lines_big.any(func(s): return wide_of(s, tall) > w - 0.10): tall -= 0.001
		var many := 0
		for s in lines_big: many += ceili(wide_of(s, tall) / (w - 0.10))
		head = 0.150 + many * tall * 1.45 + 0.020
	var foot_lines := 0
	for s in foot.split("\n", false): foot_lines += ceili(wide_of(s, 0.027) / (w - 0.12))
	var h := head + 0.04 + foot_lines * 0.040
	for r in pack: h += r[1] + gap
	var back := plate(Vector2(w, h), BASE, 0.035, 0)
	add_child(back)
	top = h * 0.5
	var tl := text(title, minf(0.088 if ending else 0.052, (w - 0.08) / maxf(title.length() * 0.52, 1.0)), tone)
	tl.position = Vector3(0, top - (0.078 if ending else 0.055), 0.004)
	add_child(tl)
	if ending:
		var at := top - 0.150
		for i in lines_big.size():
			var l := text(lines_big[i], tall, INK, w - 0.08)
			l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
			l.position = Vector3(0, at, 0.004)
			add_child(l)
			at -= ceili(wide_of(lines_big[i], tall) / (w - 0.10)) * tall * 1.45
	if foot != "":
		var f := text(foot, 0.027, DIM, w - 0.10)
		f.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		f.position = Vector3(0, -h * 0.5 + 0.020, 0.004)
		add_child(f)
	var y := top - 0.10
	if sub != "":
		var sl := text(sub, 0.030, DIM, w - 0.10)
		sl.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		sl.position = Vector3(0, y + 0.008, 0.004)
		add_child(sl)
		y -= lines * 0.042
	if not rows_text.is_empty(): y -= 0.012
	for r in rows_text:
		if not marks.is_empty():
			_marked(r, y, w, r != rows_text[0])
			y -= rh
			continue
		var a := text(str(r[0]), 0.026, r[2] if r.size() > 2 and r[2] != null else INK, 0.0, true)
		a.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		a.position = Vector3(-w * 0.5 + 0.045, y, 0.004)
		add_child(a)
		if r.size() > 1:
			var b := text(str(r[1]), 0.026, DIM)
			b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			b.vertical_alignment = VERTICAL_ALIGNMENT_TOP
			b.position = Vector3(w * 0.5 - 0.045, y, 0.004)
			add_child(b)
		y -= rh
	cards.resize(list.size())
	y = top - head
	for r in pack:
		var full := w - 0.08
		var n: int = r[0].size()
		var one := Vector2(full if n == 1 and (list[r[0][0]].get("hero", false) or cols == 1) else minf(cw, 0.29) if list[r[0][0]].get("small", false) else cw, r[1])
		for k in n:
			var i: int = r[0][k]
			var c: Dictionary = list[i]
			var pos := Vector2((k - (n - 1) * 0.5) * (one.x + gap), y - one.y * 0.5)
			var base: Color = CardFace.SUGGESTED if c.get("hero", false) else CARD
			var p := plate(one, base, 0.02, 2)
			p.position = Vector3(pos.x, pos.y, 0.006)
			add_child(p)
			p.add_child(CardFace.edge(one))
			var off: bool = c.get("off", false)
			CardFace.fill(p, c, one, DIM if off else c.get("tone", INK))
			cards[i] = {"id": c.id, "rect": Rect2(pos - one * 0.5, one), "back": p, "off": off, "base": base, "big": not c.get("small", false), "quick": c.get("quick", false)}
		y -= r[1] + gap
	# Boards grow upwards from a fixed bottom edge, so the dash never covers the last row.
	var lift := h * 0.5 - BOTTOM
	for c in get_children(): c.position.y += lift
	top += lift
	for c in cards: c.rect.position.y += lift
	index = clampi(start, 0, maxi(cards.size() - 1, 0))
	_paint()
	wide = w
	extra = 0.0
	visible = true
	if fit.is_valid(): fit.call()


## Two columns of big words, each with a tick or a cross in front.
func _marked(r: Array, y: float, w: float, with_icon: bool) -> void:
	for k in 2:
		if str(r[k]) == "": continue
		var x := -w * 0.5 + 0.05 if k == 0 else 0.02
		var l := text(str(r[k]), 0.034, r[2] if r.size() > 2 else INK, 0.0, true)
		l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		l.position = Vector3(x + (0.05 if with_icon else 0.0), y, 0.004)
		add_child(l)
		if not with_icon: continue
		var i := icon(k == 0)
		i.position = Vector3(x + 0.018, y - 0.024, 0.004)
		add_child(i)


## A tick or a cross, drawn, so it never depends on the font.
static func icon(ok: bool, size := 0.034) -> Node3D:
	var n := Node3D.new()
	var c := Color(0.50, 0.95, 0.65) if ok else Color(1.0, 0.48, 0.40)
	for b in ([[0.5, Vector2(-0.27, -0.13), -45.0], [1.0, Vector2(0.22, 0.04), 45.0]] if ok else [[1.0, Vector2.ZERO, 45.0], [1.0, Vector2.ZERO, -45.0]]):
		var p := plate(Vector2(size * b[0], size * 0.2), c, size * 0.05, 3)
		p.position = Vector3(b[1].x * size, b[1].y * size, 0.0)
		p.rotation_degrees.z = b[2]
		n.add_child(p)
	return n


func clear() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	cards.clear()
	visible = false
	_fire = 0.0
	_push = 0.0
	_pick = -1
	_age = 0.0


func _paint() -> void:
	if _pick >= 0: return
	for i in cards.size():
		var on: bool = i == index
		var m: ShaderMaterial = cards[i].back.material_override
		m.set_shader_parameter("col", LIVE if on and not cards[i].off else Color(0.18, 0.24, 0.30) if on else cards[i].base)
		cards[i].back.position.z = (0.022 if on else 0.006) - (_push if on else 0.0)
		CardFace.edge_as(cards[i].back.get_node("Edge"), cards[i].rect.size, "" if not on or cards[i].off else "push" if _push > 0.004 else "on")


func move(d: Vector2i) -> bool:
	if not visible or cards.is_empty() or pressing(): return false
	# The nearest card that way, whatever the shape of the page.
	var from: Vector2 = cards[index].rect.get_center()
	var best := -1
	var near := 1e9
	for i in cards.size():
		var to: Vector2 = cards[i].rect.get_center() - from
		var along := to.x * d.x - to.y * d.y
		var side := absf(to.y if d.x != 0 else to.x)
		if along < 0.03 or (d.x != 0 and side > 0.03): continue
		var far := along + side * 0.4
		if far < near - 0.001:
			near = far
			best = i
	if best < 0: return false
	index = best
	_paint()
	return true


## However it is pressed, the card goes in, turns green and gets a tick, and the others fade. Then it acts, once.
func press() -> bool:
	if not visible or index >= cards.size() or cards[index].off or pressing() or _age < FRESH: return false
	_pick = index
	_push = 0.0
	_fire = QUICK_TIME if cards[index].quick else PICK_TIME
	for i in cards.size():
		CardFace.edge_as(cards[i].back.get_node("Edge"), cards[i].rect.size, "")
		if i == index: CardFace.choose(cards[i].back, cards[i].rect.size)
		elif not cards[index].quick: CardFace.fade(cards[i].back)
		cards[i].back.position.z = 0.003 if i == index else 0.006
	picked.emit(cards[index].id)
	return true


func pressing() -> bool: return _fire > 0.0


func _process(dt: float) -> void:
	_age += dt
	if _fire <= 0.0: return
	_fire -= dt
	if _fire <= 0.0: chosen.emit(cards[_pick].id)


## The card in line with a fingertip: x = its number or -1, y = metres in front of its face.
func under(tip: Vector3) -> Vector2:
	if not visible: return Vector2(-1, 1)
	var p := global_transform.affine_inverse() * tip
	for i in cards.size():
		if not cards[i].off and cards[i].rect.grow(0.008).has_point(Vector2(p.x, p.y)):
			return Vector2(i, (p.z - 0.022) * global_basis.z.length())
	return Vector2(-1, 1)


## Highlight a card, pushed in by some metres.
func point_to(i: int, depth: float) -> void:
	if pressing(): return
	var push := clampf(depth / maxf(global_basis.z.length(), 0.01), 0.0, 0.020)
	if i == index and is_equal_approx(push, _push): return
	index = i
	_push = push
	_paint()


## True when this ray meets a card. Changes nothing.
func faces(from: Vector3, dir: Vector3) -> bool:
	var inv := global_transform.affine_inverse()
	var o := inv * from
	var d := inv.basis * dir
	if d.z > -0.01 or o.z <= 0.0: return false
	var p := o + d * (-o.z / d.z)
	for c in cards: if c.rect.has_point(Vector2(p.x, p.y)): return true
	return false


## Ray in world space. Returns the hit point on the board, or null; moves the highlight.
func point_at(from: Vector3, dir: Vector3) -> Variant:
	if not visible or pressing(): return null
	var inv := global_transform.affine_inverse()
	var o := inv * from
	var d := inv.basis * dir
	if d.z > -0.01 or o.z <= 0.0: return null
	var p := o + d * (-o.z / d.z)
	var hit := false
	for i in cards.size():
		if cards[i].rect.has_point(Vector2(p.x, p.y)):
			hit = true
			if index != i:
				index = i
				_paint()
	return [global_transform * p, hit]
