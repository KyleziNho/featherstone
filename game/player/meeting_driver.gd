class_name MeetingDriver
extends RefCounted
## One oncoming driver in the parked-cars practice. Drives towards - s on their own left (x above 0).
## Their choices are scripted, but they always look: they brake for the learner in good time, never
## drive into someone who has stopped, and back out of a stand-off so nobody waits for ever.

const LANE := 1.5
const PULLED_IN := 1.85            ## tight to their own kerb, to give a learner more room
const PATIENT := 3.0               ## seconds nose to nose before they back up
const REVERSE := 2.5
const ROOM := 7.0                  ## metres they leave in front of a learner, so there is space to pull back in

var id := 0
var kind := "hatchback"
var s := 0.0
var x := LANE
var v := 0.0                       ## + = towards the learner
var a := 0.0
var turn := 0.0                    ## radians off straight, for the look of it
var hl := 2.04
var hw := 0.88
var cruise := 9.5
var patience := 12.0
var mode := "wait"                 ## wait, go, back, yield (stopped after backing, letting the learner clear)
var flash := 0.0                   ## seconds of flashing left
var stand := 0.0                   ## seconds stopped because of the learner
var must := 0.0                    ## m/s2 the learner makes them brake now
var worst := 0.0                   ## the most so far
var began := -1.0                  ## clock when they last set off
var body: PhysicsBody3D
var _art: Node3D
var _back_to := 0.0
var _free := 0.0
var _glow: Array = []
var _lit := false


func setup(d: Dictionary, n: int) -> MeetingDriver:
	id = n
	kind = d.kind
	s = d.s
	cruise = d.cruise
	patience = d.patience
	var z: Vector2 = MeetingRoad.SIZE[kind]
	hl = z.x * 0.5
	hw = z.y * 0.5
	body = MeetingRoad.vehicle(kind, d.colour, true)
	_art = body.get_node_or_null("Art")
	if _art:
		for i in [-0.62, 0.62]:
			var g := CardPanel.plate(Vector2(0.62, 0.62), Color(1.0, 0.98, 0.9, 0.95), 0.31, 3)
			g.layers = 1
			g.position = Vector3(i, 0.72, -hl - 0.06)
			g.rotation.y = PI
			g.visible = false
			body.add_child(g)
			_glow.append(g)
	put(true)
	return self


func nose() -> float: return s - hl
func corners() -> PackedVector2Array: return [Vector2(x - hw, s - hl), Vector2(x + hw, s - hl), Vector2(x + hw, s + hl), Vector2(x - hw, s + hl)]


func go(clock: float) -> void:
	if mode != "wait": return
	mode = "go"
	began = clock


## Where they mean to be across the road at a point along it.
func path(at: float, plan: Dictionary) -> float:
	if plan.side < 0: return LANE
	# The parked cars are on their side, so they have to come out round them.
	var out: float = smoothstep(plan.blocks[-1].y + 11.0, plan.blocks[-1].y + 2.0, at) * smoothstep(plan.blocks[0].x - 9.0, plan.blocks[0].x - 1.0, at)
	return lerpf(LANE, -0.85, out)


func tick(dt: float, clock: float, me: Dictionary, others: Array, plan: Dictionary) -> void:
	var room := 1e9
	var closing := 0.0
	must = 0.0
	var ahead: bool = me.s < s
	var near: float = nose() - me.nose
	var px := path(me.s, plan)
	if plan.side < 0 and near < 35.0 and ahead: px = PULLED_IN
	var in_way: bool = ahead and me.xmax > px - hw - 0.28 and me.xmin < px + hw + 0.28
	if in_way:
		room = near
		closing = maxf(0.0, me.v * cos(me.h))
		if v > 0.2:
			# Both slow down, so this driver has their share of the room.
			var share: float = room * v / (v + closing + 0.1)
			must = v * v / (2.0 * maxf(share - 0.8, 0.15))
	worst = maxf(worst, must)
	var gap_want := ROOM + maxf(0.0, v * 1.2 + v * (v + closing) / (2.0 * sqrt(1.5 * 2.5)))
	for o in others:
		if o == self or o.s > s: continue
		var g: float = s - hl - o.s - o.hl
		if g < room:
			room = g
			gap_want = 2.5 + maxf(0.0, v * 1.3 + v * (v - o.v) / (2.0 * sqrt(1.5 * 2.5)))
	_free = _free + dt if not in_way else 0.0
	var free := 1.0 - pow(maxf(v, 0.0) / cruise, 4.0)
	match mode:
		"wait":
			a = -3.0
			if me.s > s - 1.0: go(clock)          # the learner has gone by
		"go":
			a = 1.5 * (free - pow(gap_want / maxf(room, 0.3), 2.0)) if room < 1e8 else 1.5 * free
			if room < 2.0: a = minf(a, -4.0)
			if in_way and v < 0.1 and near < 16.0:
				stand += dt
				if stand > PATIENT:
					for o in others: if o.s > s and o.s - s < 45.0: o._back(plan, me, (o.s - o.hl) - (s - hl))
					_back(plan, me, 0.0)
			else: stand = maxf(0.0, stand - dt * 0.5)
		"back":
			var left := _back_to - s
			a = 0.0
			if left < 0.1:
				v = 0.0
				mode = "yield"
				stand = 0.0
				_free = 0.0
			else: v = move_toward(v, -minf(REVERSE, sqrt(left * 1.2) + 0.15), 1.2 * dt)
		"yield":
			a = -3.0
			stand += dt
			if _free > 0.8 or me.s > s: mode = "go"
			elif in_way and stand > PATIENT * 2.0 and nose() < plan.blocks[-1].y + 14.0: _back(plan, me, 0.0)      # still no way past: further back
	if mode != "back":
		a = clampf(a, -8.0, 1.5)
		v = maxf(0.0, v + a * dt)
		if v < 0.05 and a < 0.0: v = 0.0
	s -= v * dt
	var old := x
	var to := path(s, plan)
	if plan.side < 0 and ahead and near < 35.0: to = PULLED_IN
	x = move_toward(x, to, absf(v) * dt * 0.22)
	turn = lerpf(turn, clampf((x - old) / maxf(absf(v) * dt, 1e-4) * signf(v), -0.3, 0.3) if absf(v) > 0.3 else 0.0, 1.0 - exp(-dt * 5.0))
	flash = maxf(0.0, flash - dt)
	put(false, dt)


## Back to where the learner can get by: the next gap behind them, or clear of the row. off: keeps a following car clear.
func _back(plan: Dictionary, me: Dictionary, off: float) -> void:
	var to: float = plan.blocks[-1].y + 15.0
	# With the parked cars on their own side a gap does not help: they would still be out in the road.
	for i in plan.blocks.size() - 1 if plan.side < 0 else 0:
		var room_from: float = plan.blocks[i].y
		var room_to: float = plan.blocks[i + 1].x
		if room_from > me.nose - 1.0 and room_to - 4.0 > nose():
			to = room_to - 4.0
			break
	to += hl + off
	if to < s + 0.5: to = s + (4.0 if plan.side > 0 else 0.0) + 0.2
	_back_to = to
	mode = "back"
	stand = 0.0


func put(first: bool, dt := 0.0) -> void:
	if body == null: return
	body.transform = MeetingRoad.place(x, s, PI - turn)
	if first and body.is_inside_tree(): body.reset_physics_interpolation()
	if _art == null: return
	_art.roll(v * dt, 0.0)
	_art.set_brake(mode != "back" and (a < -0.6 or v < 0.05))
	_art.set_reverse(mode == "back")
	var on := flash > 0.0 and fmod(flash, 0.44) > 0.2
	if on != _lit or first:
		_lit = on
		_art.set_headlights(on)
		for g in _glow: g.visible = on
