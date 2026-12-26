class_name HandControls
extends RefCounted
## Reach, it glows, squeeze, it moves: the gear selector, the indicator stalk and the washer stalk.
## Buttons, the light dial and the window switch are pressed with a fingertip: dash_hands.gd.
## The steering wheel is in wheel_grab.gd; this only decides which a hand is near.
## Items are "wheel", "selector", "stalk" and "wiper". Positions are in the car's space.

signal grabbed(item: String, hand: int)
signal released(item: String, hand: int)
signal moved(item: String, value: Variant)       ## selector: "P" "R" "N" "D". stalk: -1, 0, 1
                                                 ## wiper: 1 pulled towards you, -1 pushed away
signal noted(text: String)                       ## for the log
signal refused(item: String)                     ## R, P or D asked for while rolling

const GEARS := ["P", "R", "N", "D"]
const SELECTOR_REACH := 0.12
const STALK_REACH := 0.075
const STALK_BIAS := 0.030        ## the rim is right in front of the stalk, so a doubtful hand gets the wheel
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
var _done: Array[int] = [0, 0]               ## which way the washer stalk has already been worked in this pull
var _was_wheel: Array[bool] = [false, false]
var _t := 0.0
var rest := false                ## a hand resting on the wheel or the gear stick holds it, no button needed
var resting := RestHold.new()
var raw: Array[float] = [0.0, 0.0]           ## what the grip buttons really say
var knob := Vector3.INF          ## the manual's gear stick, in the car's space: it wants the left hand too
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
		near[i] = _pick(i, at[i], on_rim[i], use_wheel) if seen[i] and not grab.held[i] and not _busy[i] else ""
		if near[i] != "" and near[i] != "wheel" and squeeze and _since[i] < LATE and held[1 - i] != near[i]:
			_take(i, at[i])
			grips[i] = 0.0
		elif _busy[i]: grips[i] = 0.0


## Call after the wheel has been updated: tells listeners about the wheel, and sets the glow.
func finish() -> void:
	if cockpit == null: return
	for i in 2:
		if grab.held[i] != _was_wheel[i]:
			_was_wheel[i] = grab.held[i]
			if grab.held[i]: grabbed.emit("wheel", i)
			else: released.emit("wheel", i)
	var blink := fmod(_t, 0.9) < 0.55
	for item in ["wheel", "selector", "stalk", "wiper"]:
		var on: bool = not holding(item) and (not hint_only or hint == item) and (near[0] == item and not grab.held[0] or near[1] == item and not grab.held[1] or (hint == item and blink))
		cockpit.glow(item, on)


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
			if seen[i] and (grab.rim_distance(on_rim[i]) < 0.10 if not rest else not grab.held[i] and _pick(i, at[i], on_rim[i], use_wheel) in ["selector", "stalk", "wiper"]):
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
		var far := grab.rim_distance(on_rim[i]) if item == "wheel" else at[i].distance_to(cockpit.knob()) if item == "selector" else at[i].distance_to(_place_of(item)) if item in ["stalk", "wiper"] else 9.0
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
	resting.aims = [left.map(func(p): return to_wheel * p), LAP.slice(1).map(func(p): return to_wheel * p)]


## A hand at rest on the rim counts as holding it. The stalk and the automatic's lever still want a squeeze:
## a fresh one beside them takes the hand off the rim.
func _rest_hands(at: Array[Vector3], on_rim: Array[Vector3], grips: Array[float], seen: Array[bool], dt: float, use_wheel: bool) -> void:
	for i in 2:
		var firm := grips[i] > (Feel.GRAB_OFF if _firm[i] else Feel.GRAB_ON)
		var fresh := firm and not _firm[i]
		_firm[i] = firm
		var item := _pick(i, at[i], on_rim[i], use_wheel) if seen[i] else ""
		if fresh and resting.on[i] and item in ["selector", "stalk", "wiper"]:
			resting.leave(i, grab)
			grab.let_go_of(i)
			_squeezed[i] = false             # it counts as a new squeeze
		var far := at[i].distance_to(knob) if i == 0 and seen[i] else 9.0
		var to_stick := far < AT_KNOB and far < 0.8 * grab.rim_distance(on_rim[i])
		if to_stick and not firm and resting.on[i]:
			resting.leave(i, grab)
			grab.let_go_of(i)
		grab.firm[i] = firm
		if held[i] != "" or not use_wheel and not grab.held[i]: resting.drop(i)
		elif resting.update(i, on_rim[i], seen[i], firm, not _busy[i] and not poking[i] and not to_stick and item in ["", "wheel"], grab, dt): grips[i] = maxf(grips[i], 1.0 if resting.on[i] else 0.0)
		grab.ease[i] = resting.ease[i]


func _pick(i: int, p: Vector3, w: Vector3, use_wheel: bool) -> String:
	if cockpit.selector and p.distance_to(cockpit.knob()) < SELECTOR_REACH + (0.01 if near[i] == "selector" else 0.0): return "selector"
	var rim := grab.rim_distance(w)
	if cockpit.stalk:
		var d := p.distance_to(Geometry3D.get_closest_point_to_segment(p, cockpit.stalk_point(0.45), cockpit.stalk_point(1.2)))
		if d < STALK_REACH and d + (STALK_BIAS if near[i] != "stalk" else STALK_BIAS * 0.6) < rim: return "stalk"
	if cockpit.wiper:
		var d := p.distance_to(Geometry3D.get_closest_point_to_segment(p, cockpit.wiper_point(0.45), cockpit.wiper_point(1.4)))
		if d < STALK_REACH and d + (STALK_BIAS if near[i] != "wiper" else STALK_BIAS * 0.6) < rim: return "wiper"
	return "wheel" if use_wheel and rim < Feel.GRAB_REACH else ""


## Where a held control is, to tell when the hand has gone.
func _place_of(item: String) -> Vector3:
	return cockpit.knob() if item == "selector" else cockpit.wiper_point(1.0) if item == "wiper" else cockpit.stalk_point(0.8)


func _value(item: String) -> int:
	if item == "wiper": return 0
	return GEARS.find(car.gear) if item == "selector" else car.input.indicator


## Hand position along the way the control moves.
func _along(item: String, p: Vector3) -> float:
	return p.z / PLACE if item == "selector" else p.dot(cockpit.wiper_pull() if item == "wiper" else cockpit.stalk_up()) / FLICK


func _take(i: int, p: Vector3) -> void:
	held[i] = near[i]
	near[i] = ""
	_lost[i] = 0.0
	_refused = 0
	_done[i] = 0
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
	_busy[i] = _squeezed[i]
	if item == "selector":
		cockpit.lever_at = -1.0
		# Pushed at R or P on the move: spring back, so nobody is left rolling in neutral.
		if _refused != 0 and car.gear == "N" and _before != "P" and car.set_gear(_before): moved.emit(item, car.gear)
	elif item == "stalk": cockpit.stalk_free = true
	elif item == "wiper": cockpit.wiper_at = 0.0
	released.emit(item, i)


func _hold(i: int, p: Vector3, squeeze: bool, seen: bool, dt: float) -> void:
	var item := held[i]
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
	if p.distance_to(_place_of(item)) > BREAK:
		_release(i)
		return
	if _value(item) != _seen_value[i]:       # changed by a button, or cancelled itself
		_rebase(i, p, _value(item))
	var at := _start_at[i] + _along(item, p) - _start[i]
	if item == "selector": _slide(i, clampf(at, 0.0, 3.0))
	elif item == "wiper": _tug(i, clampf(at, -1.0, 1.0))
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


## The washer stalk is sprung: once each time it is pulled or pushed, and it must come back before the next.
func _tug(i: int, at: float) -> void:
	cockpit.wiper_at = at
	if absf(at) < 0.3: _done[i] = 0
	elif absf(at) > 0.7 and _done[i] != signi(roundi(at)):
		_done[i] = signi(roundi(at))
		pulse.call(i, 190.0, 0.7, 0.03)
		moved.emit("wiper", _done[i])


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
