class_name HandControls
extends RefCounted
## Reach, it glows, squeeze, it moves: the gear selector and the indicator stalk.
## The steering wheel is in wheel_grab.gd; this only decides which of the three a hand is near.
## Items are "wheel", "selector" and "stalk". Positions are in the car's space.

signal grabbed(item: String, hand: int)
signal released(item: String, hand: int)
signal moved(item: String, value: Variant)       ## selector: "P" "R" "N" "D". stalk: -1, 0, 1
signal noted(text: String)                       ## for the log
signal refused(item: String)                     ## R, P or D asked for while rolling

const GEARS := ["P", "R", "N", "D"]
## How near is near, and who wins, is in touch_areas.gd: the rim is right in front of the stalk, so a doubtful hand gets the wheel.
const STICKS := 0.012            ## a hand that was already nearest to the stalk stays there
const BREAK := 0.25              ## a hand this far away has let go
const PLACE := 0.022             ## metres of hand for each gear place
const CLICK := 0.6               ## share of the way to the next place where it clicks over
const FLICK := 0.025             ## metres up or down for a full push of the stalk
const LATE := 0.3                ## a squeeze this long before arriving still counts
const AUTO_AFTER := 3.0          ## seconds at the wheel with no grip button ever, then hands hold by themselves
const AUTO_DWELL := 0.3
const AUTO_BREAK := 0.13
const LOST := 0.6                ## seconds without tracking before a held control is let go

var car: PlayerCar
var areas: TouchAreas
const WIDE := 0.045              ## a hand further than this from the rim took it by a near miss
## A squeeze near the rim is the wheel, unless something else is asked for. Closer to the stalk than to the rim, a clear push up or down
## while the wheel has not been turned yet makes it the stalk after all.
const PUSH := 0.018              ## metres up or down...
const PUSH_REACH := 0.055        ## ...by a hand this close to the stalk...
const PUSH_FOR := 0.5            ## ...this soon...
const SWERVE := 0.055            ## ...and no further than this: then it was steering, and it gets the wheel back
var _maybe: Array[float] = [0.0, 0.0]        ## seconds left in which it may still be the stalk
var _from: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _pushed: Array[bool] = [false, false]
var _back: Array[bool] = [false, false]      ## it gets the wheel back in the middle of a swerve: at once
var _was := 0                    ## the indicator before the push
var _at: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _rim_at: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var cockpit: Cockpit
var grab: WheelGrab
var pulse := func(_hand: int, _freq: float, _amp: float, _secs: float): pass
var held: Array[String] = ["", ""]
var near: Array[String] = ["", ""]
var hint_only := false             ## a lesson is running: light only what it asks for
var hint := ""                   ## item that blinks until this is cleared, for prompts and lessons

var _squeezed: Array[bool] = [false, false]
var _since: Array[float] = [9.0, 9.0]
var _busy: Array[bool] = [false, false]      ## just lost a control: open the hand before the wheel
var _lost: Array[float] = [0.0, 0.0]
var _start: Array[float] = [0.0, 0.0]
var _start_at: Array[float] = [0.0, 0.0]
var _seen_value: Array[int] = [0, 0]
var _before := "D"               ## gear when the selector was taken
var _refused := 0                ## direction being refused, so it buzzes once
var _was_wheel: Array[bool] = [false, false]
var _t := 0.0
var rest := not "--hands=squeeze" in OS.get_cmdline_user_args()      ## a hand resting on the wheel or the gear stick holds it, no button needed. The other way is only for tests
var resting := RestHold.new()
var raw: Array[float] = [0.0, 0.0]           ## what the grip buttons really say
var knob := Vector3.INF          ## the manual's gear stick, in the car's space: it wants the left hand too
var knob_far := Callable()       ## from a hand to it, as the stick itself measures: where this arm comes down counts
const LAP := [Vector3(0.28, 0.60, 0.0), Vector3(0.44, 0.60, 0.0), Vector3(0.68, 0.70, -0.20)]      ## left, right, and the right door
const AT_KNOB := 0.10
var poking: Array[bool] = [false, false]      ## a finger is on the centre screen: that hand is not resting on the rim
var _firm: Array[bool] = [false, false]
var auto := false                ## no grip button in this session: a hand on a control holds it
var _grip_seen: Array[bool] = [false, false]
var _at_wheel := 0.0
var _auto_t: Array[float] = [0.0, 0.0]
var _auto_on: Array[bool] = [false, false]


func _init(p_car: PlayerCar, p_grab: WheelGrab) -> void:
	car = p_car
	grab = p_grab


func holding(item: String) -> bool:
	if item == "wheel": return grab.any_held()
	return held[0] == item or held[1] == item


## at: hands in the car's space. on_rim: the same in the wheel's space. grips is changed: a hand
## that is on another control has none left for the wheel.
func update(at: Array[Vector3], on_rim: Array[Vector3], grips: Array[float], seen: Array[bool], dt: float, use_wheel := true) -> void:
	_t += dt
	_at = at.duplicate(); _rim_at = on_rim.duplicate()
	if cockpit == null: return
	for i in 2:
		var squeeze := grips[i] > (Feel.GRAB_OFF if _squeezed[i] else Feel.GRAB_ON)
		_since[i] = 0.0 if squeeze and not _squeezed[i] else _since[i] + dt
		_squeezed[i] = squeeze
		if not squeeze: _busy[i] = false
		if held[i] != "":
			_hold(i, at[i], squeeze, seen[i], dt)
			grips[i] = 0.0
			continue
		if _maybe[i] > 0.0 and _to_stalk(i, at[i], seen[i], dt):
			grips[i] = 0.0
			continue
		near[i] = _pick(i, at[i], on_rim[i], use_wheel) if seen[i] and not grab.held[i] and not _busy[i] else ""
		if near[i] in ["selector", "stalk"] and squeeze and _since[i] < LATE and held[1 - i] != near[i]:
			_take(i, at[i])
			grips[i] = 0.0
		elif _busy[i]: grips[i] = 0.0


## Call after the wheel has been updated: tells listeners about the wheel, and sets the glow.
func finish() -> void:
	if cockpit == null: return
	for i in 2:
		if grab.held[i] != _was_wheel[i]:
			_was_wheel[i] = grab.held[i]
			if grab.held[i]:
				# Not really on the rim, and close to the stalk or the lever under the wheel: they may have been meant.
				# A hand that only rests is not in doubt here: rest_hold.gd has already decided, and lets go by itself.
				if areas and not _back[i] and not (resting.on[i] and not grab.firm[i]):
					var rim: float = grab.rim_distance(_rim_at[i])
					var stalk: float = areas.far("stalk", _at[i])
					var other := minf(stalk, areas.far("tilt", _at[i]))
					# On the rim itself: only when the other hand is steering and the wheel is quiet. Never in the middle of a turn.
					var spare_hand: bool = grab.held[1 - i] and not grab.just_grabbed[1 - i] and grab.calm > 0.5 and other < 0.18
					if rim > WIDE or other < rim or spare_hand: grab.slack[i] = WheelGrab.SLACK_FOR
					_maybe[i] = PUSH_FOR if stalk < minf(rim, PUSH_REACH) and not areas.asked.has("wheel") else 0.0
					_from[i] = _at[i]
				grabbed.emit("wheel", i)
				_back[i] = false
			else: released.emit("wheel", i)
	var blink := fmod(_t, 0.9) < 0.55
	for item in ["wheel", "selector", "stalk"]:
		var could: bool = item == "stalk" and areas != null and [0, 1].any(func(i): return near[i] == "wheel" and not grab.held[i] and areas.far("stalk", _at[i]) < minf(grab.rim_distance(_rim_at[i]), PUSH_REACH))
		var on: bool = not holding(item) and (not hint_only or hint == item) and (could or near[0] == item and not grab.held[0] or near[1] == item and not grab.held[1] or (hint == item and blink))
		cockpit.glow(item, on)


## True while the only right answer to a doubtful squeeze is the wheel: nobody asked for something else.
func _wheel_first() -> bool:
	return areas != null and hint in ["", "wheel"] and areas.asked.keys().all(func(x): return x == "wheel")


## A hand that holds the wheel, but began on the stalk, and now pushes it.
func _to_stalk(i: int, p: Vector3, seen: bool, dt: float) -> bool:
	_maybe[i] -= dt
	if not grab.held[i] or not seen or cockpit.stalk == null or held[1 - i] == "stalk": _maybe[i] = 0.0; return false
	var gone := p - _from[i]
	var up := gone.dot(cockpit.stalk_up())
	if absf(up) < PUSH: return false
	_maybe[i] = 0.0
	if absf(up) < gone.length() * 0.85: return false
	_was = car.input.indicator
	grab.let_go_of(i)
	near[i] = "stalk"
	_take(i, _from[i])
	_pushed[i] = true
	_hold(i, p, true, true, dt)
	return true


## Stands in for L1 and R1 when they never arrive: holding is being there, letting go is moving away.
func fallback(at: Array[Vector3], on_rim: Array[Vector3], grips: Array[float], seen: Array[bool], dt: float, use_wheel := true) -> void:
	if cockpit == null: return
	raw = grips.duplicate()
	for i in 2:
		if grips[i] > 0.3 and not _grip_seen[i]:
			_grip_seen[i] = true
			noted.emit("grip button works: %s %.2f" % [HandPresence.NAMES[i], grips[i]])
			if auto: noted.emit("holding by itself is off again")
			auto = false
	grab.soft = rest
	if rest: _rest_hands(at, on_rim, grips, seen, dt, use_wheel)
	if _grip_seen[0] or _grip_seen[1]: return
	if not auto:
		for i in 2:
			# Hands that rest never need the button on the wheel, so there its absence says nothing.
			if seen[i] and (grab.rim_distance(on_rim[i]) < 0.10 if not rest else not grab.held[i] and _pick(i, at[i], on_rim[i], use_wheel) in ["selector", "stalk"]):
				_at_wheel += dt
				break
		if _at_wheel < AUTO_AFTER: return
		auto = true
		noted.emit("no grip button in %.0f s at the wheel: hands now hold by themselves" % AUTO_AFTER)
	for i in 2:
		if rest and resting.on[i]: continue
		if not seen[i]:
			grips[i] = 1.0 if _auto_on[i] else 0.0
			continue
		var item := held[i] if held[i] != "" else "wheel" if grab.held[i] else _pick(i, at[i], on_rim[i], use_wheel)
		var far := grab.rim_distance(on_rim[i]) if item == "wheel" else at[i].distance_to(cockpit.knob()) if item == "selector" else at[i].distance_to(cockpit.stalk_point(0.8)) if item == "stalk" else 9.0
		if item == "wheel" and (rest or not use_wheel): far = 9.0          # the thumbstick is steering: it wins over a hand that is only near
		if _auto_on[i]: _auto_on[i] = far < AUTO_BREAK
		else:
			_auto_t[i] = _auto_t[i] + dt if far < 0.075 else 0.0
			if _auto_t[i] > AUTO_DWELL:
				_auto_on[i] = true
				_auto_t[i] = 0.0
		grips[i] = 1.0 if _auto_on[i] else 0.0


func let_go() -> void:
	for i in 2: if held[i] != "": _release(i)
	near = ["", ""]
	resting.reset()


## What a hand on the wheel may set off for: the stick, the screen, the stalk, the lap or the door.
func aim_at(to_wheel: Transform3D) -> void:
	if not rest or cockpit == null: return
	var left: Array = [LAP[0], cockpit.stalk_point(1.0)]
	if knob.is_finite(): left.append(knob)
	elif cockpit.selector: left.append(cockpit.knob())
	if cockpit.glass: left.append(cockpit.global_transform.affine_inverse() * cockpit.glass.global_position)
	for id in ["brake", "rear"]:
		var l := areas.line(id) if areas else []
		if not l.is_empty(): left.append((l[0] + l[1]) * 0.5)
	resting.aims = [left.map(func(p): return to_wheel * p), LAP.slice(1).map(func(p): return to_wheel * p)]


## A hand at rest on the rim counts as holding it. The stalk and the automatic's lever still want a squeeze:
## a fresh one beside them takes the hand off the rim.
func _rest_hands(at: Array[Vector3], on_rim: Array[Vector3], grips: Array[float], seen: Array[bool], dt: float, use_wheel: bool) -> void:
	for i in 2:
		var firm := grips[i] > (Feel.GRAB_OFF if _firm[i] else Feel.GRAB_ON)
		var fresh := firm and not _firm[i]
		_firm[i] = firm
		var item := _pick(i, at[i], on_rim[i], use_wheel) if seen[i] else ""
		if fresh and resting.on[i] and item in ["selector", "stalk"]:
			resting.leave(i, grab)
			grab.let_go_of(i)
			_squeezed[i] = false             # it counts as a new squeeze
		var far: float = knob_far.call() if i == 0 and seen[i] and knob_far.is_valid() else 9.0
		var to_stick := far < AT_KNOB and _margin("lever", far) < _margin("wheel", grab.rim_distance(on_rim[i]))
		if to_stick and not firm and resting.on[i]:
			resting.leave(i, grab)
			grab.let_go_of(i)
		grab.firm[i] = firm
		if car.adjusting and resting.on[i] and not firm:      # a mirror or the wheel itself is being moved (game/setup)
			resting.leave(i, grab)
			grab.let_go_of(i)
		if held[i] != "" or not use_wheel and not grab.held[i]: resting.drop(i)
		elif resting.update(i, on_rim[i], seen[i], firm, not _busy[i] and not poking[i] and not car.adjusting and not to_stick and (not seen[i] or _pick(i, at[i], on_rim[i], use_wheel, true) in ["", "wheel"]), grab, dt): grips[i] = maxf(grips[i], 1.0 if resting.on[i] else 0.0)
		grab.ease[i] = resting.ease[i]


## strict: only what is really nearest, for a hand that has not squeezed anything.
func _pick(i: int, p: Vector3, w: Vector3, use_wheel: bool, strict := false) -> String:
	if cockpit.selector and p.distance_to(cockpit.knob()) < _reach("selector") + (0.01 if near[i] == "selector" else 0.0): return "selector"
	var rim := grab.rim_distance(w)
	if cockpit.stalk and not (use_wheel and not strict and _wheel_first() and rim < Feel.GRAB_REACH):
		var d := p.distance_to(Geometry3D.get_closest_point_to_segment(p, cockpit.stalk_point(0.45), cockpit.stalk_point(1.2)))
		if d < _reach("stalk") and _margin("stalk", d) - (STICKS if near[i] == "stalk" else 0.0) < _margin("wheel", rim): return "stalk"
	return "wheel" if use_wheel and rim < Feel.GRAB_REACH else ""


func _reach(id: String) -> float: return areas.reach(id) if areas else float(TouchAreas.SIZE[id][1])
func _margin(id: String, far: float) -> float: return areas.margin(id, far) if areas else far - float(TouchAreas.SIZE[id][0])


func _value(item: String) -> int:
	return GEARS.find(car.gear) if item == "selector" else car.input.indicator


## Hand position along the way the control moves.
func _along(item: String, p: Vector3) -> float:
	return p.z / PLACE if item == "selector" else p.dot(cockpit.stalk_up()) / FLICK


func _take(i: int, p: Vector3) -> void:
	held[i] = near[i]
	near[i] = ""
	_lost[i] = 0.0
	_refused = 0
	if held[i] == "selector": _before = car.gear
	_rebase(i, p, _value(held[i]))
	pulse.call(i, 160.0, 0.5, 0.04)
	grabbed.emit(held[i], i)


func _rebase(i: int, p: Vector3, at: float) -> void:
	_start[i] = _along(held[i], p)
	_start_at[i] = at
	_seen_value[i] = _value(held[i])


func _release(i: int) -> void:
	var item := held[i]
	held[i] = ""
	_pushed[i] = false
	_busy[i] = _squeezed[i]
	if item == "selector":
		cockpit.lever_at = -1.0
		# Pushed at R or P on the move: spring back, so nobody is left rolling in neutral.
		if _refused != 0 and car.gear == "N" and _before != "P" and car.set_gear(_before): moved.emit(item, car.gear)
	else: cockpit.stalk_free = true
	released.emit(item, i)


func _hold(i: int, p: Vector3, squeeze: bool, seen: bool, dt: float) -> void:
	var item := held[i]
	if _pushed[i] and squeeze and seen and p.distance_to(_from[i]) > SWERVE:
		_release(i)
		_busy[i] = false
		_back[i] = true
		grab.again(i)
		car.input.indicator = _was
		return
	if not squeeze:
		_release(i)
		return
	if not seen:
		_lost[i] += dt
		if _lost[i] > LOST: _release(i)
		return
	if _lost[i] > 0.0:               # back again, maybe somewhere else: carry on from here
		_lost[i] = 0.0
		_rebase(i, p, cockpit.lever_at if item == "selector" and cockpit.lever_at >= 0.0 else float(_value(item)))
	if p.distance_to(cockpit.knob() if item == "selector" else cockpit.stalk_point(0.8)) > BREAK:
		_release(i)
		return
	if _value(item) != _seen_value[i]:       # changed by a button, or cancelled itself
		_rebase(i, p, _value(item))
	var at := _start_at[i] + _along(item, p) - _start[i]
	if item == "selector": _slide(i, clampf(at, 0.0, 3.0))
	else: _flick(i, clampf(at, -1.0, 1.0))


func _slide(i: int, at: float) -> void:
	var now := _value("selector")
	var want := now
	while at > want + CLICK: want += 1
	while at < want - CLICK: want -= 1
	var dir := signi(want - now)
	if dir == 0 and absf(at - now) < 0.3: _refused = 0
	while now != want:
		if not car.set_gear(GEARS[now + dir]):
			if _refused != dir:
				_refused = dir
				pulse.call(i, 45.0, 1.0, 0.18)
				refused.emit("selector")
			break
		now += dir
		_refused = 0
		pulse.call(i, 190.0, 0.7, 0.025)
		moved.emit("selector", GEARS[now])
	_seen_value[i] = now
	# It hangs back a little before each click, like a real detent.
	cockpit.lever_at = now + clampf(at - now, -CLICK, CLICK) * 0.65


func _flick(i: int, at: float) -> void:
	var now := car.input.indicator
	var want := now
	if at > 0.6: want = 1            # a stalk on the left of the wheel: up is right, down is left
	elif at < -0.6: want = -1
	elif absf(at) < 0.3: want = 0
	if want != now:
		car.input.indicator = want
		pulse.call(i, 190.0, 0.6, 0.025)
		moved.emit("stalk", want)
	_seen_value[i] = want
	cockpit.stalk_free = false
	cockpit.stalk_at = at
