class_name MeetingReplay
extends Node3D
## The moment again, from above, on a board in front of the driver. Drawn flat, so the view in the
## headset never moves. The learner always travels to the right. Blue = you. Red = moving, white = stopped.

const SIZE := Vector2i(1000, 440)
const WIDE := 1.02                 ## metres across, before the panel's own scale
const SLOW := 0.7
const HOLD := 1.4                  ## seconds frozen on the moment itself
const BEFORE := 3.5
const AFTER := 5.0

var plan := {}
var frames: Array = []             ## [t, x, s, h, cars [[x, s, turn, v, hl, hw, flash]]]
var marks: Array = []
var moment := 0.0
var at := 0.0
var _hold := 0.0
var _held := false
var _view: SubViewport
var _board: Control
var _quad: MeshInstance3D


func _init() -> void:
	visible = false
	_view = SubViewport.new()
	_view.size = SIZE
	_view.disable_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_board = Control.new()
	_board.size = Vector2(SIZE)
	_board.draw.connect(_paint)
	_view.add_child(_board)
	_quad = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(WIDE, WIDE * SIZE.y / SIZE.x)
	_quad.mesh = q
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = _view.get_texture()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_quad.material_override = m
	_quad.layers = CardPanel.LAYER
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_quad)


func play(p_plan: Dictionary, p_frames: Array, p_marks: Array, p_moment: float) -> void:
	plan = p_plan
	frames = p_frames
	marks = p_marks
	if frames.is_empty(): return
	moment = clampf(p_moment if p_moment >= 0.0 else frames[-1][0] * 0.6, frames[0][0], frames[-1][0])
	_rewind()
	visible = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func stop() -> void:
	visible = false
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _rewind() -> void:
	at = maxf(frames[0][0], moment - BEFORE)
	_hold = 0.0
	_held = false


func _process(dt: float) -> void:
	if not visible or frames.is_empty(): return
	if _hold > 0.0: _hold -= dt
	else:
		at += dt * SLOW
		if not _held and at >= moment:
			_held = true
			_hold = HOLD
		if at > minf(frames[-1][0], moment + AFTER) + 1.0: _rewind()
	_board.queue_redraw()


func frame_at(t: float) -> Array:
	var i := 0
	var j := frames.size() - 1
	while i < j:
		var m := (i + j) / 2
		if frames[m][0] < t: i = m + 1
		else: j = m
	return frames[i]


func _paint() -> void:
	if frames.is_empty(): return
	var now := frame_at(at)
	var key := frame_at(moment)
	# Keep still: one view that holds both cars at the moment that matters.
	var lo: float = key[2] - 16.0
	var hi: float = key[2] + 50.0
	for c in key[4]: if c[1] > key[2] and c[1] < key[2] + 190.0: hi = maxf(hi, c[1] + 10.0)
	var k := minf(SIZE.x / (hi - lo), 15.0)
	var ky := maxf(k, 11.0)                      # a long view is drawn a little wide, so the lanes can still be seen
	var big := clampf(9.0 / k, 1.0, 1.7)        # and the cars that matter a little large
	var mid := Vector2((lo + hi) * 0.5, 0.0)
	var to := func(x: float, s: float) -> Vector2: return Vector2(SIZE.x * 0.5 + (s - mid.x) * k, SIZE.y * 0.52 + x * ky)
	var f := ThemeDB.fallback_font
	_board.draw_rect(Rect2(Vector2.ZERO, SIZE), Color(0.17, 0.25, 0.15))
	var road := Color(0.25, 0.26, 0.28)
	var J := MeetingRoad.TURN
	var H := MeetingRoad.HALF_W
	var box := func(x0: float, s0: float, x1: float, s1: float, c: Color) -> void:
		var a: Vector2 = to.call(x0, s0)
		var b: Vector2 = to.call(x1, s1)
		_board.draw_rect(Rect2(a, b - a), c)
	box.call(-H - 2.0, -40, H + 2.0, 400, Color(0.46, 0.46, 0.45))
	box.call(H, J - MeetingRoad.SIDE_HALF, 60, J + MeetingRoad.SIDE_HALF, road)
	box.call(-H, -40, H, 400, road)
	var s := -40.0
	while s < 394.0:
		if s + 4.0 < J - 4.0 or s > J + 4.0: box.call(-0.08, s, 0.08, s + 4.0, Color(0.85, 0.85, 0.85))
		s += 6.0
	for q in plan.cars: _car(to, Vector2(k, ky), q.x, q.s, 0.0, q.size.x * 0.5, q.size.y * 0.5, Color(0.50, 0.52, 0.55))
	for c in now[4]:
		var on: bool = c[3] > 0.3
		_car(to, Vector2(k, ky), c[0], c[1], PI - c[2], c[4] * big, c[5] * minf(big, 1.2), Color(1.0, 0.36, 0.30) if on else Color(0.95, 0.96, 0.97))
		if c[6]:
			for d in [-0.6, 0.6]: _board.draw_circle(to.call(c[0] + d, c[1] - c[4] - 0.5), 9.0, Color(1.0, 0.95, 0.55))
	_car(to, Vector2(k, ky), now[1], now[2], now[3], Feel.HALF_LENGTH * big, Feel.HALF_WIDTH * minf(big, 1.2), Color(0.25, 0.68, 1.0))
	var me: Vector2 = to.call(now[1], now[2])
	_board.draw_string(f, me + Vector2(-60, 62), "You", HORIZONTAL_ALIGNMENT_CENTER, 120, 34, Color(0.55, 0.84, 1.0))
	# The words for this moment, large, near the top.
	var words := ""
	for m in marks: if m.t <= at + 0.02 and at - m.t < 2.6: words = m.what
	if words != "": _board.draw_string(f, Vector2(0, 62), words, HORIZONTAL_ALIGNMENT_CENTER, SIZE.x, 54, Color.WHITE)
	if _hold > 0.0: _board.draw_rect(Rect2(4, 4, SIZE.x - 8, SIZE.y - 8), Color(1.0, 0.83, 0.0), false, 8.0)


## h = radians to the right of straight up the road.
func _car(to: Callable, k: Vector2, x: float, s: float, h: float, hl: float, hw: float, c: Color) -> void:
	var o: Vector2 = to.call(x, s)
	var f := Vector2(cos(h), sin(h))
	var r := Vector2(-f.y, f.x)
	var p := PackedVector2Array([o + (f * hl - r * hw * 0.8) * k, o + (f * hl + r * hw * 0.8) * k, o + (f * hl * 0.75 + r * hw) * k, o + (-f * hl + r * hw) * k, o + (-f * hl - r * hw) * k, o + (f * hl * 0.75 - r * hw) * k])
	_board.draw_colored_polygon(p, c)
	# Windscreen, to show which way it faces.
	_board.draw_colored_polygon(PackedVector2Array([o + (f * hl * 0.5 - r * hw * 0.75) * k, o + (f * hl * 0.5 + r * hw * 0.75) * k, o + (f * hl * 0.15 + r * hw * 0.8) * k, o + (f * hl * 0.15 - r * hw * 0.8) * k]), Color(0.08, 0.10, 0.13, 0.85))
