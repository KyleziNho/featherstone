class_name CardPanel
extends Node3D
## A board of big cards floating past the dash. Chosen by pointing a controller, by keyboard or
## pad, or by mouse. Everything is real geometry in the world, so it is sharp in a headset.

signal chosen(id: String)

const LAYER := (1 << 19)
const INK := Color(0.96, 0.97, 0.98)
const DIM := Color(0.66, 0.73, 0.79)
const BASE := Color(0.075, 0.105, 0.14, 0.97)
const CARD := Color(0.13, 0.185, 0.24)
const LIVE := Color(0.13, 0.46, 0.72)
const BOTTOM := 0.235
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
const PRESS_TIME := 0.09          ## how long a card stays pushed in before it acts
var _fire := 0.0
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


## list: [{id, title, sub, off, tone}]. rows: [[left, right, colour or null]] of plain text above the cards.
## marks: [left, right] headings: the rows are then big, with a green tick on the left and a red cross on the right.
func open(title: String, sub: String, list: Array, p_cols: int, start := 0, rows_text: Array = [], tone := INK, marks: Array = []) -> void:
	clear()
	cols = p_cols
	var cw := 0.27 if cols >= 4 else 0.33 if cols == 3 else 0.42 if cols == 2 else 0.90
	var ch := 0.105 if list.size() > 6 or not rows_text.is_empty() or cols == 1 else 0.13
	var gap := 0.018
	var rh := 0.040 if marks.is_empty() else 0.056
	if not marks.is_empty(): rows_text = [[marks[0], marks[1], DIM]] + rows_text
	var rows := ceili(float(list.size()) / cols)
	var w := maxf(cols * cw + (cols - 1) * gap + 0.08, 0.86)
	var lines := ceili(sub.length() * 0.0145 / (w - 0.10)) if sub != "" else 0
	var head := 0.105 + lines * 0.042 + rows_text.size() * rh + (0.02 if not rows_text.is_empty() else 0.0) + 0.012
	var h := head + rows * (ch + gap) + 0.04
	var back := plate(Vector2(w, h), BASE, 0.035, 0)
	add_child(back)
	var top := h * 0.5
	var tl := text(title, minf(0.052, (w - 0.08) / maxf(title.length() * 0.52, 1.0)), tone)
	tl.position = Vector3(0, top - 0.055, 0.004)
	add_child(tl)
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
	for i in list.size():
		var c: Dictionary = list[i]
		var col := i % cols
		var row := i / cols
		var n := mini(cols, list.size() - row * cols)
		var pos := Vector2((col - (n - 1) * 0.5) * (cw + gap), top - head - ch * 0.5 - row * (ch + gap))
		var p := plate(Vector2(cw, ch), CARD, 0.02, 1)
		p.position = Vector3(pos.x, pos.y, 0.006)
		add_child(p)
		var off: bool = c.get("off", false)
		var has_sub: bool = c.get("sub", "") != ""
		var tt := text(c.title, 0.030, DIM if off else c.get("tone", INK), cw - 0.03)
		tt.position = Vector3(0, 0.021 if has_sub else 0.0, 0.004)
		p.add_child(tt)
		if has_sub:
			var ss := text(c.sub, 0.022, DIM, cw - 0.03)
			ss.position = Vector3(0, -0.024, 0.004)
			p.add_child(ss)
		cards.append({"id": c.id, "rect": Rect2(pos - Vector2(cw, ch) * 0.5, Vector2(cw, ch)), "back": p, "off": off})
	# Boards grow upwards from a fixed bottom edge, so the dash never covers the last row.
	var lift := h * 0.5 - BOTTOM
	for c in get_children(): c.position.y += lift
	for c in cards: c.rect.position.y += lift
	index = clampi(start, 0, maxi(cards.size() - 1, 0))
	_paint()
	visible = true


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


func _paint() -> void:
	for i in cards.size():
		var on: bool = i == index
		var m: ShaderMaterial = cards[i].back.material_override
		m.set_shader_parameter("col", LIVE if on and not cards[i].off else Color(0.18, 0.24, 0.30) if on else CARD)
		cards[i].back.position.z = (0.022 if on else 0.006) - (_push if on else 0.0)


func move(d: Vector2i) -> bool:
	if not visible or cards.is_empty(): return false
	var n := index + d.x + d.y * cols
	if d.y != 0 and n >= cards.size() and index / cols < (cards.size() - 1) / cols: n = cards.size() - 1
	if n < 0 or n >= cards.size(): return false
	index = n
	_paint()
	return true


func press() -> bool:
	if not visible or index >= cards.size() or cards[index].off: return false
	chosen.emit(cards[index].id)
	return true


## A press by hand: the card goes in and lights up first, then acts.
func press_soft() -> void:
	if not visible or index >= cards.size() or cards[index].off or _fire > 0.0: return
	_fire = PRESS_TIME
	_push = 0.020
	_paint()
	(cards[index].back.material_override as ShaderMaterial).set_shader_parameter("col", Color(0.30, 0.78, 1.0))


func pressing() -> bool: return _fire > 0.0


func _process(dt: float) -> void:
	if _fire <= 0.0: return
	_fire -= dt
	if _fire <= 0.0:
		_push = 0.0
		_paint()
		press()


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
	if not visible: return null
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
