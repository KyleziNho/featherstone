class_name ParkMarks
extends Node3D
## Shows a parking lesson: the route on the road (art/park_look.gd), and under the words in the windscreen a bar with
## two marks: white is the steering wheel, amber is where it should be, green when they meet.
## The coach decides everything. When its route changes, the picture glides from the old shape to the new one.

const N := 40                      ## points along one part
const GLIDE := 0.35                ## seconds from the old shape to the new, longer when it moves far
const GLIDE_MOST := 6.0
const WIDE := 1.95                 ## the lane: the car and a little
const TIP := 0.95                  ## metres over the road where the arrow's tip is
const BAR := Vector2(0.46, 0.020)
const AMBER := Color(1.0, 0.76, 0.2)
const GREEN := Color(0.32, 0.9, 0.5)

var coach: ParkingCoach
var hud: Hud
var look: Node3D                   ## art/park_look.gd
var arrow: GuideMark               ## the one thing to look at: high enough to see over the dash
var arrow_back: GuideMark          ## the same place in the mirrors: small and low, or the glass would cut it off
var pts := PackedVector3Array()    ## the part being driven as it is drawn now
var bar: Node3D
var _old := PackedVector3Array()
var _goal := PackedVector3Array()
var _next := PackedVector3Array()
var _t := 1.0
var _time := GLIDE
var _back := false
var _send := false
var _sent := 0.0
var _at0 := 0.0
var _white: MeshInstance3D
var _amber: MeshInstance3D
var _back_bar: Node3D              ## the same words and bar on the back shelf, for a look over the shoulder
var _back_text: Label3D
var _pair: Array = []


func _init(c: ParkingCoach) -> void:
	coach = c
	top_level = true
	look = load("res://art/park_look.gd").new()
	add_child(look)
	arrow = GuideMark.new(1 << 19)
	add_child(arrow)
	arrow_back = GuideMark.new(1 << 17)
	add_child(arrow_back)
	c.bent.connect(_shape)


func _exit_tree() -> void:
	for b in [bar, _back_bar]: if is_instance_valid(b): b.queue_free()


func hush() -> void:
	look.clear()
	pts = PackedVector3Array(); _old = pts; _goal = pts; _t = 1.0
	if bar: bar.visible = false
	if _back_bar: _back_bar.visible = false


## A leg is done: its gate turns green and goes.
func done() -> void:
	if not pts.is_empty(): _show(true)
	look.clear()
	pts = PackedVector3Array()


## The way for the end of the car that leads: the front wheels going forward, the back wheels in reverse, and on to the bumper.
static func lane(a: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array()
	var on := 0.0 if a.back else ParkingGeo.BASE
	for i in N: out.append(ParkingGeo.to_world(ParkingGeo.at(ParkingPlan.along(a, a.len * i / (N - 1.0)), on, 0.0), 0.02))
	for i in 3: out.append(ParkingGeo.to_world(ParkingGeo.at(a.end, on + (-1.0 if a.back else 1.0) * ParkingGeo.TAIL * (i + 1) / 3.0, 0.0), 0.02))
	return out


## Another part: nothing of the old one stays.
func fresh() -> void:
	pts = PackedVector3Array()
	_at0 = 0.0


## Metres along the drawn lane. A bent part keeps what has been driven, so only the road ahead moves.
func gone() -> float: return _at0 + maxf(coach.at, 0.0)


func _shape() -> void:
	if coach.parts.is_empty():
		hush()
		return
	var a: Dictionary = coach.parts[0]
	var to := lane(a)
	var new: bool = pts.is_empty() or a.back != _back
	if new: _at0 = 0.0
	else:
		var from: Vector3 = to[0]
		var behind := PackedVector3Array([pts[0]])
		_at0 = 0.0
		for i in range(1, pts.size()):
			var ahead := to[mini(3, to.size() - 1)] - from
			if (pts[i] - from).dot(ahead) >= 0.0 and pts[i].distance_to(from) < 1.5 or pts[i].distance_to(from) < 0.1: break
			_at0 += pts[i].distance_to(behind[-1])
			behind.append(pts[i])
		_at0 += behind[-1].distance_to(from)
		to = even(behind + to)
	if new: to = even(to)
	_old = to if new else pts
	_goal = to
	_back = a.back
	_t = 1.0 if new else 0.0
	var far := 0.0
	for i in to.size(): far = maxf(far, _old[i].distance_to(to[i]))
	_time = clampf(far * 0.5, GLIDE, GLIDE_MOST)
	_next = lane(coach.parts[1]) if coach.parts.size() > 1 else PackedVector3Array()
	_send = true


## The same line with its points at even distances.
static func even(q: PackedVector3Array) -> PackedVector3Array:
	var all := 0.0
	for i in range(1, q.size()): all += q[i].distance_to(q[i - 1])
	var out := PackedVector3Array()
	var j := 1
	var run := 0.0
	for i in N:
		var s := all * i / (N - 1.0)
		while j < q.size() - 1 and run + q[j].distance_to(q[j - 1]) < s:
			run += q[j].distance_to(q[j - 1])
			j += 1
		out.append(q[j - 1].lerp(q[j], clampf((s - run) / maxf(q[j].distance_to(q[j - 1]), 0.0001), 0.0, 1.0)))
	return out


func _show(good := false) -> void:
	if coach.parts.is_empty(): return
	var level := _much()
	if level < 1:
		look.clear()
		return
	var a: Dictionary = coach.parts[0]
	var parts := [{"pts": pts, "back": a.back, "now": true}]
	if not _next.is_empty(): parts.append({"pts": _next, "back": coach.parts[1].back, "now": false})
	var last: Dictionary = coach.parts[-1]
	var tip := pts[-1]
	var r := {"parts": parts, "width": WIDE, "good": good, "stop": {"at": tip, "way": tip - pts[-2], "width": WIDE + 0.3}, "edges": _edges() if level > 1 else []}
	if level > 1 and coach.leg.kind in ["bay", "kerb", "right"]:
		r.finish = ParkingGeo.car_at(last.end)
		r.target = _target(last.end)
	look.show_route(r, coach.help.call())


func _target(end: Vector3) -> PackedVector3Array:
	var h := ParkingGeo.BAY_W * 0.5
	if coach.leg.kind == "bay": return [ParkingGeo.to_world(Vector2(-h, -5)), ParkingGeo.to_world(Vector2(-h, 0)), ParkingGeo.to_world(Vector2(h, 0)), ParkingGeo.to_world(Vector2(h, -5))]
	var c := ParkingGeo.at(end, ParkingGeo.BASE * 0.5, 0.0)
	var y: float = 0.0 if coach.leg.kind == "kerb" else ParkingGeo.ROAD
	var to := y + (2.3 if y == 0.0 else -2.3)
	return [ParkingGeo.to_world(Vector2(c.x - 2.7, y)), ParkingGeo.to_world(Vector2(c.x + 2.7, y)), ParkingGeo.to_world(Vector2(c.x + 2.7, to)), ParkingGeo.to_world(Vector2(c.x - 2.7, to))]


func _edges() -> Array:
	var line := func(a: Vector2, b: Vector2, kind: String) -> Dictionary: return {"a": ParkingGeo.to_world(a), "b": ParkingGeo.to_world(b), "kind": kind}
	var h := ParkingGeo.BAY_W * 0.5
	var x: float = coach.parts[-1].end.x + ParkingGeo.BASE * 0.5
	match str(coach.leg.kind):
		"bay": return [line.call(Vector2(-h, -5), Vector2(-h, 0), "line"), line.call(Vector2(h, -5), Vector2(h, 0), "line")]
		"kerb": return [line.call(Vector2(x - 5.0, 0.02), Vector2(x + 5.0, 0.02), "kerb")]
		"right", "right-back": return [line.call(Vector2(x - 6.0, ParkingGeo.ROAD - 0.02), Vector2(x + 6.0, ParkingGeo.ROAD - 0.02), "kerb")]
	return []


func _process(dt: float) -> void:
	if coach.car == null: return
	var s: float = coach.help.call() if coach.phase == "drive" and coach.car.enabled else 0.0
	if s <= 0.0 or coach.parts.is_empty():
		look.move(0.0, 0.0)
		_point(0.0)
		if bar: bar.visible = false
		if _back_bar: _back_bar.visible = false
		return
	if _t < 1.0 or _send:
		_t = minf(_t + dt / _time, 1.0)
		var e := smoothstep(0.0, 1.0, _t)
		pts = _goal.duplicate()
		if _t < 1.0: for i in pts.size(): pts[i] = _old[i].lerp(_goal[i], e)
		_sent -= dt
		if _send or _sent <= 0.0 or _t >= 1.0:
			_sent = 0.04
			_show()
		_send = false
	var level := _much()
	if level != _level:                # changed in Settings, in the middle of a lesson
		_level = level
		_show()
	look.move(gone(), s)
	_point(s)
	if level > 1: _wheel()
	elif bar:
		bar.visible = false
		_back_bar.visible = false


## What Settings says. After two corrections that did not do it the route comes by itself: it shows the way out.
func _much() -> int: return maxi(coach.more.call(), 1 if coach.stuck_here() else 0)


var _level := 0
var _spot := Vector2.INF

func _point(s: float) -> void:
	var to := coach.look_here() if s > 0.0 and hud else Vector2.INF
	if to == Vector2.INF:
		arrow.visible = false
		arrow_back.visible = false
		return
	if to != _spot:
		_spot = to
		arrow.put("stop", ParkingGeo.to_world(to), [], TIP)
		arrow_back.put("stop", ParkingGeo.to_world(to), [], 0.04)
	var eye: Vector3 = hud.main.rig.camera.global_position
	arrow.show_to(eye, s if coach.look_ahead() else 0.0, true, 0.45, 0.6)
	var small := 0.30 if coach.leg.kind == "kerb" else 0.42
	arrow_back.show_to(eye, s, true, small, small)


# --- The wheel bar -----------------------------------------------------------------------------------

func _wheel() -> void:
	if hud == null: return
	if bar == null:
		bar = _make_bar()
		hud.add_child(bar)
		bar.position = Vector3(0, -(Hud.HIGH + Hud.GAP) * 0.5, 0.002)
		_back_bar = Node3D.new()
		coach.car.body.add_child(_back_bar)
		var copy := _make_bar()
		_back_bar.add_child(copy)
		_back_text = Label3D.new()
		_back_text.font_size = 72
		_back_text.outline_size = 24
		_back_text.pixel_size = 0.0011
		_back_text.position.y = 0.075
		_back_text.layers = 1 << 19
		_back_text.render_priority = 40
		_back_text.outline_render_priority = 39
		_back_bar.add_child(_back_text)
		_back_bar.scale = Vector3.ONE * 0.8
	var on: bool = coach.cue.get("icon", "") != "gear"
	var near := absf(coach.car.steer - coach.want) < ParkingCoach.WHEEL_IN
	bar.visible = on and hud._plate.visible
	for q in _pair:
		q[0].position.x = coach.car.steer * (BAR.x * 0.5 - 0.02)
		q[1].position.x = coach.want * (BAR.x * 0.5 - 0.02)
		q[1].material_override.set_shader_parameter("col", GREEN if near else AMBER)
	# Behind the seats, where an eye over the shoulder finds it. Only while the car is to go back.
	var eye: Vector3 = hud.main.rig.eye()
	_back_bar.visible = coach.way() < 0 and not coach.cue.is_empty()
	_back_bar.position = Vector3(-0.43, eye.y - 0.06, eye.z + 1.35)      # in the gap between the front seats
	_back_bar.basis = Basis.looking_at(_back_bar.position - eye, Vector3.UP).scaled(Vector3.ONE * 0.8)
	_back_text.text = coach.cue.get("main", "")


func _make_bar() -> Node3D:
	var b := Node3D.new()
	b.add_child(CardPanel.plate(BAR, Color(0.05, 0.07, 0.10, 0.94), BAR.y * 0.5, 35))
	var mid := CardPanel.plate(Vector2(0.003, BAR.y), Color(0.5, 0.56, 0.62), 0.001, 36)
	var amber := CardPanel.plate(Vector2(0.050, BAR.y + 0.012), AMBER, 0.008, 37)
	var white := CardPanel.plate(Vector2(0.018, BAR.y - 0.004), Color.WHITE, 0.008, 38)
	var z := 0.001
	for q in [mid, amber, white]:
		q.position.z = z
		z += 0.001
		b.add_child(q)
	_pair.append([white, amber])
	return b
