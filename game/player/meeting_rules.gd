class_name MeetingRules
extends RefCounted
## Judges one go at the parked cars. It judges the decision with what could be seen at that moment,
## not how it happened to turn out.
##
## WHAT THE SOURCES SAY (read on gov.uk, 26 December 2026)
## Highway Code, general rules: https://www.gov.uk/guidance/the-highway-code/general-rules-techniques-and-advice-for-all-drivers-and-riders-103-to-158
##  - Before rule 103: "The rules in The Highway Code do not give you the right of way in any circumstance, but they
##    advise you when you should give way to others. Always give way if it can help to avoid an incident."
##  - 110: "Only flash your headlights to let other road users know that you are there. Do not flash your headlights
##    to convey any other message or intimidate other road users."
##  - 111: "Never assume that flashing headlights is a signal inviting you to proceed. Use your own judgement and proceed carefully."
##  - 126: "Drive at a speed that will allow you to stop well within the distance you can see to be clear."
##  - 152: "You should drive slowly and carefully on streets where there are likely to be pedestrians, cyclists and parked cars."
##    ... "Look out for ... vehicles moving off, car doors opening ... children running out from between parked cars"
##  - 155 is about SINGLE-TRACK roads only ("pull into a passing place on your left"). It is not a rule for parked cars,
##    so tucking into a gap here is advice.
## Highway Code, using the road: https://www.gov.uk/guidance/the-highway-code/using-the-road-159-to-203
##  - 163: "give way to oncoming vehicles before passing parked vehicles or other obstructions on your side of the road"
##    and "use your mirrors, signal when it is safe to do so ... and then start to move out"
##  - 179: "Well before you turn right you should use your mirrors to make sure you know the position and movement of
##    traffic behind you, give a right-turn signal, take up a position just left of the middle of the road ..."
##  - 180: "Wait until there is a safe gap between you and any oncoming vehicle. ... Do not cut the corner."
## DVSA examiner guidance DT1, 11: https://www.gov.uk/guidance/guidance-for-driving-examiners-carrying-out-driving-tests-dt1/11-guide-to-assessment-and-marking
##  - Judgement: "If there is an obstruction on your side or not enough room for two vehicles to pass safely, the vehicle
##    should be prepared to wait and let the approaching vehicles through. When turning right, other vehicles should not
##    have to stop, slow down or swerve to allow the vehicle to complete its turn."
##    Meeting, driving fault: "Late reaction when meeting approaching vehicles."
##    Meeting, serious: "Placing other drivers at risk by driving forward when they should have clearly given way."
##  - Undue hesitation, driving: "Lack of judgement, not proceeding when it is safe and correct to do so."
##    Serious: "Stopping and waiting when it is safe and reasonable to proceed." Slowing down for "narrow residential
##    streets or busy high streets ... should not be considered as a fault".
##  - Clearance: "Plenty of room should be allowed when passing stationary vehicles ... a door may open".
##
## WHAT THEY DO NOT SAY: how many seconds is too long to wait, how far back to hold, how much time to have in hand, or
## when a stopped car has really let you go. Every number below is ours. The learner is told to ask their instructor.
##
## Lists on those pages are run together here with commas.
##
## The record `meet` has the keys and meaning of game/coach/INPUTS.md `meeting`. by "player" means: they could see it,
## could stop, and should have waited.

const REACT := 1.0                 ## seconds allowed to react...
const SEE := 0.7                   ## ...after this long to notice that a car has started to move
const EASY := 3.5                  ## m/s2, a firm but normal stop
const SPARE := 1.5                 ## seconds in hand that make it clear. 0 to this = either was fine
const ENTRY := 2.0                 ## the choice is over this far before the first parked car
const SWING := 8.0                 ## metres after a parked car for my middle to be back on the left
const IDLE := 6.0                  ## seconds waiting with nothing there
const IDLE_WAIT := 9.0             ## the same with someone waiting for you
const BLOCK := 5.0                 ## seconds stopped in the narrow part while they wait: as in traffic.gd
const FAST := 8.0                  ## m/s, 18 mph: not slowing for a car coming at me in the narrow part
const SURE := 2.5                  ## seconds they must have stood still before waiting counts
const HARD := 3.5                  ## m/s2 they must brake: the examiner's `conflict_serious`
const LATE := 4.5                  ## m/s2 I brake to give way: the examiner's `meet_late`

## Shown on the card: [words, how bad]. Never a certain test result.
const ERR := {
	"touch": ["You touched a car.", "Could be serious."],
	"went": ["It was already moving.", "Could be serious."],
	"forced": ["They had to brake hard.", "Could be serious."],
	"raced": ["Slow down, never race.", "Could be serious."],
	"squeezed": ["No room for two.", "Could be serious."],
	"stopped": ["You blocked their way.", "Could be serious."],
	"crossed": ["They were too close to turn.", "Could be serious."],
	"close": ["Too close to parked cars.", "Could be serious."],
	"mirror": ["Mirrors before you turn.", "Could be serious."],
	"signal": ["No right signal.", "Could be serious."],
	"waited": ["It was clear. Go sooner.", "Could be marked."],
	"late": ["Brake earlier.", "Could be marked."],
	"corner": ["Don't cut the corner.", "Could be marked."],
}
const ORDER := ["touch", "forced", "raced", "went", "squeezed", "stopped", "crossed", "close", "signal", "mirror", "waited", "late", "corner"]

var plan := {}
var meet := {}
var meets: Array = []              ## one record for each stretch of parked cars, when it is over
var errors := {}                   ## id: when
var goods := {}
var tips := {}
var either := false
var clear := true                  ## clear to go now
var marks: Array = []              ## [{t, what}] for the replay
var moment := -1.0                 ## the time worth showing again
var entered: Array[bool] = []
var idle := 0.0
var longest := 0.0
var started := false
var _t := 0.0
var _car := {}                     ## what I know of each driver
var _blk: Array = []
var _row_from := -1.0             ## since when someone has been coming through the whole row
var _row_could := false            ## and I could still have waited for them before the first car
var _blocking := 0.0
var _acc := 0.0
var _old_v := 0.0
var _side_gap := 9.0
var _top := 0.0
var _swung := -1.0
var _mirror := -99.0               ## clock of the last look back
var _sig := -1.0
var _sig_on := -99.0               ## last time it was on: it can cancel itself just before the turn
var _sig_s := 0.0
var _turned := false
var _over := false
var _see_tick := 0


static func travel(v: float, d: float, a: float, cap: float) -> float:
	if d <= 0.0: return 0.0
	v = minf(v, cap)
	var run := (cap * cap - v * v) / (2.0 * a)
	if run >= d: return (sqrt(v * v + 2.0 * a * d) - v) / a
	return (cap - v) / a + (d - run) / cap


func setup(p: Dictionary) -> void:
	plan = p
	for b in plan.blocks:
		entered.append(false)
		_blk.append({"could": false, "why": "", "by": "", "clear_in": true, "held": false, "held_id": -1, "seen": false, "from": -1.0, "v": 0.0, "low": 99.0, "over_at": false, "leap": false})


func fail(id: String) -> void:
	if errors.has(id): return
	errors[id] = _t
	mark("You blocked it" if id == "stopped" else "Here")


func mark(what: String) -> void: marks.append({"t": _t, "what": what})


## The stretch I am in or coming to. blocks.size() = past them all.
func block(me: Dictionary) -> int:
	for i in plan.blocks.size(): if me.tail < plan.blocks[i].y: return i
	return plan.blocks.size()


func tick(dt: float, t: float, me: Dictionary, cars: Array) -> void:
	_t = t
	_acc = lerpf(_acc, (me.v - _old_v) / dt, 1.0 - exp(-dt / 0.1))
	_old_v = me.v
	if me.v > 1.5: started = true
	if me.look in ["rear", "right", "shoulder_r"]: _mirror = t
	_see_tick += 1
	for c in cars:
		if not _car.has(c.id): _car[c.id] = {"vis": 0.0, "mov": 0.0, "still": 0.0, "sees": false, "past": false}
		var k: Dictionary = _car[c.id]
		if (_see_tick + c.id) % 6 == 0 or _see_tick < 3: k.sees = sees(me, c, cars)
		k.vis = k.vis + dt if k.sees else 0.0
		k.mov = k.mov + dt if c.v > 0.3 else 0.0
		k.still = k.still + dt if absf(c.v) < 0.05 else 0.0
		k.past = c.nose() + 1.0 < me.tail
	if plan.side < 0: _mine(dt, me, cars)
	else: _theirs(dt, me, cars)
	if plan.kind == "turn" and me.tail > plan.blocks[-1].y: _junction(dt, me, cars)
	_wait(dt, me, cars)
	_room(me, cars)


## Can the driver see any part of that car? Vans and moving cars hide things, parked cars are low enough to see over.
func sees(me: Dictionary, c: MeetingDriver, cars: Array) -> bool:
	var eye := Vector2(me.x + 0.35, me.s + 0.1)
	var hide: Array = []
	for q in plan.cars:
		if q.kind == "van": hide.append(Rect2(q.x - q.size.y * 0.5, q.s - q.size.x * 0.5, q.size.y, q.size.x))
	for o in cars: if o != c: hide.append(Rect2(o.x - o.hw, o.s - o.hl, o.hw * 2.0, o.hl * 2.0))
	for p in [Vector2(c.x - c.hw + 0.1, c.nose()), Vector2(c.x, c.nose()), Vector2(c.x + c.hw - 0.1, c.nose())]:
		var open := true
		for h in hide:
			if _cuts(eye, p, h): open = false; break
		if open: return true
	return false


static func _cuts(a: Vector2, b: Vector2, r: Rect2) -> bool:
	var p := [r.position, r.position + Vector2(r.size.x, 0), r.end, r.position + Vector2(0, r.size.y)]
	for i in 4: if Geometry2D.segment_intersects_segment(a, b, p[i], p[(i + 1) % 4]) != null: return true
	return false


## Seconds in hand at a place: when they get there, less when I am through and out of the way.
func margin(me: Dictionary, c: MeetingDriver, k: Dictionary, out_s: float) -> float:
	if k.past: return 99.0
	var way: float = c.nose() - (out_s + 3.0)
	if c.mode == "back": return 99.0             # they are making room for me: following them up is fine
	if c.mode == "yield": return 99.0 if way > -4.0 else -1.0
	if c.v < 0.3: return 99.0 if way > -4.0 else -1.0
	var mine := travel(me.v, out_s - me.s, 1.7, clampf(me.v, 8.0, 11.0))
	return travel(c.v, way, 1.3, maxf(c.cruise, c.v)) - mine


## Parked cars on my side: I give way.
func _mine(dt: float, me: Dictionary, cars: Array) -> void:
	var now := block(me)
	clear = true
	# Still out over the middle at speed, close to a car that has been coming for long enough to react to.
	if entered[0] and me.v > FAST and me.xmax > 0.3 and me.s < plan.blocks[-1].y + SWING:
		for c in cars:
			var gap: float = c.nose() - me.nose
			if gap > 0.0 and gap < 12.0 and c.mode == "go" and _car[c.id].vis > 0.5 and _car[c.id].mov > SEE + REACT: fail("raced")
	if now >= plan.blocks.size():
		_close(plan.blocks.size())
		meet = {}
		return
	_close(now)
	var any_total := 99.0
	for i in range(now, plan.blocks.size()):
		var b: Vector2 = plan.blocks[i]
		var w: Dictionary = _blk[i]
		var low := 99.0
		var who: MeetingDriver = null
		for c in cars:
			var k: Dictionary = _car[c.id]
			if k.past: continue
			var m := margin(me, c, k, b.y + SWING)
			if m < low: low = m; who = c
			any_total = minf(any_total, m)
		var k: Dictionary = _car[who.id] if who else {}
		var told: bool = who != null and k.vis > 0.5 and (k.mov > SEE or who.v < 0.3)
		var bad := low < 0.0 and told
		if bad and w.from < 0.0:
			w.from = _t
			w.v = me.v
			w.over_at = me.xmax > 0.1
			w.seen = true
			if not entered[i] and i == now: mark("It moves" if plan.kind in ["starts", "committed", "flash"] else "It comes")
			if moment < 0.0: moment = _t
		elif not bad and low > SPARE and not entered[i]: w.from = -1.0
		if not entered[i]:
			if bad:
				if b.x - ENTRY - me.nose >= me.v * REACT + me.v * me.v / (2.0 * EASY): w.could = true
				w.low = minf(w.low, me.v)
			elif low > SPARE: w.could = false
			if i == now and low < SPARE: clear = false
			if me.nose > b.x + 1.0 or (me.nose > b.x - ENTRY and me.xmax > -0.2):
				entered[i] = true
				w.clear_in = low >= 0.0
				mark("You go")
				if moment < 0.0: moment = _t
				if bad and w.could:
					w.by = "player"
					w.why = "went"
					fail("went")
					moment = _t
				elif low < SPARE and told and low >= 0.0: either = true
				# Clear only as far as the gap, with someone already on the way.
				elif i + 1 < plan.blocks.size() and who:
					for c in cars:
						if _car[c.id].mov > SEE and _car[c.id].vis > 0.5 and margin(me, c, _car[c.id], plan.blocks[-1].y + SWING) < 0.0: w.leap = true
			elif bad and me.v < 0.3 and who.stand > 1.5 and me.xmax > -0.2:
				# Standing before the row, but too far out for them to get by.
				w.held = true
				w.held_id = who.id
				if w.could and not w.over_at:
					w.by = "player"
					w.why = "stopped"
					fail("stopped")
				else: tips["left"] = "Stop earlier, further left."
			elif bad and w.could and started and me.v < 1.5 and me.xmax < 0.1 and b.x - me.nose < 40.0: goods["held"] = _t
		elif i == now:
			if low < 0.0 and who and who.v > 0.3: _committed(me, who, w)
			if who and who.must > 1.5: w.held = true; w.held_id = who.id
		if who and entered[i] and who.must >= HARD and who.v > 2.0 and w.by == "player": fail("forced")
		if i == now:
			meet = {"id": "meet%d" % i, "pin": i + 1, "priority": "other", "dist": b.x - ENTRY - me.nose, "entered": entered[i], "clear": low >= SPARE, "clear_in": w.clear_in, "seen": w.seen,
				"could_wait": w.could, "held": w.held, "held_id": w.held_id, "by": w.by if w.by != "" else "other" if w.held else "", "why": w.why, "oncoming": {"id": who.id, "gap": who.nose() - me.nose, "v": who.v * Feel.MPH, "yield": who.mode != "go"} if who else {}}
	# Went when it was clear, then stood in the narrow part with someone waiting to come: the traffic's rule too.
	var kept: bool = entered[now] and me.v < 0.3 and me.xmax > -0.2 and clear and cars.any(func(c): return c.mode == "wait" and not _car[c.id].past)
	_blocking = _blocking + dt if kept else 0.0
	if _blocking > BLOCK:
		_blk[now].held = true
		_blk[now].by = "player"
		_blk[now].why = "stopped"
		if moment < 0.0 or not errors.has("stopped"): moment = _t - 2.0
		fail("stopped")
	# Set off for the gap with someone already coming, and never got there: they had to stop for me.
	if entered[now] and _blk[now].leap and _row_could and _blk[now].by == "" and cars.any(func(c): return c.mode == "go" and c.stand > 1.0):
		_blk[now].by = "player"
		_blk[now].why = "went"
		_blk[now].held = true
		fail("went")
	if any_total > 0.0: _row_could = false
	elif not entered[0] and _row_from > 0.0 and plan.blocks[0].x - ENTRY - me.nose >= me.v * REACT + me.v * me.v / (2.0 * EASY): _row_could = true
	if any_total > 0.0: _row_from = -1.0
	elif _row_from < 0.0 and cars.any(func(c): return not _car[c.id].past and _car[c.id].mov > SEE and _car[c.id].vis > 0.5): _row_from = _t
	if _row_from > 0.0 and not entered[now] and me.xmax < 0.1:
		var left: float = plan.blocks[now].x - me.nose
		# Braked hard to give way, though it had been in sight for a while.
		if -_acc > LATE and me.v > 1.0 and _t - _row_from > 2.0 and left < 30.0: fail("late")
		if now == 0 and me.v < 1.5 and started and left < 40.0: goods["held"] = _t
	if now > 0 and not entered[now] and any_total < 0.0 and me.xmax < 0.35:
		if me.v < 1.5: goods["tucked"] = _t


func _close(upto: int) -> void:
	while meets.size() < upto:
		var i := meets.size()
		var w: Dictionary = _blk[i]
		meets.append({"id": "meet%d" % i, "priority": "other" if plan.side < 0 else "player", "entered": true, "clear_in": w.clear_in, "seen": w.seen, "could_wait": w.could, "held": w.held, "held_id": w.held_id, "by": w.by if w.by != "" else "other" if w.held else "", "why": w.why})


## Already in, and someone comes. Slowing is right, speeding up is not.
func _committed(me: Dictionary, c: MeetingDriver, w: Dictionary) -> void:
	if w.from < 0.0: return
	var since: float = _t - w.from
	w.low = minf(w.low, me.v)
	if errors.is_empty() and (me.v < 2.0 or me.v < w.v * 0.6): goods["slowed"] = _t
	if since < REACT + 0.5: return
	var near: float = c.nose() - me.nose
	if near < 0.0: return
	if (me.v > w.v + 1.3 and me.v > 4.5 and near < 60.0) or (me.v > 4.5 and near < 10.0): fail("raced")


## Parked cars on their side: they give way, but I must still be able to stop.
func _theirs(dt: float, me: Dictionary, cars: Array) -> void:
	var now := block(me)
	clear = true
	_close(mini(now, plan.blocks.size()))
	if now >= plan.blocks.size():
		meet = {}
		return
	if me.nose > plan.blocks[now].x: entered[now] = true
	var w: Dictionary = _blk[0]
	var who: MeetingDriver = null
	for c in cars:
		var k: Dictionary = _car[c.id]
		if k.past: continue
		who = c
		# Coming out round their parked cars instead of stopping.
		var coming: bool = c.mode == "go" and c.v > 0.3 and k.mov > SEE and k.vis > 0.5 and c.nose() > plan.blocks[0].x - 9.0 and c.nose() < plan.blocks[-1].y + 14.0
		if coming or (c.v < 0.3 and c.x < 0.9): clear = false
		if not coming: continue
		if w.from < 0.0:
			w.from = _t
			w.v = me.v
			w.seen = true
			mark("It comes")
			moment = _t
		if me.v < 1.5: goods["gave"] = _t
		elif me.v < w.v * 0.6: goods["slowed"] = _t
		if _t - w.from > REACT + 0.8 and me.v > 4.5 and c.nose() - me.nose < 9.0 + me.v and me.nose > plan.blocks[0].x - 9.0 and c.nose() > me.nose:
			fail("raced")
	if moment < 0.0 and me.nose > plan.blocks[0].x - 10.0:
		moment = _t
		mark("Your priority")
	meet = {"id": "meet%d" % now, "pin": now + 1, "priority": "player", "dist": plan.blocks[now].x - ENTRY - me.nose, "entered": entered[now], "clear": clear, "clear_in": true, "seen": w.seen, "could_wait": true, "held": false, "held_id": -1,
		"by": "", "why": "", "oncoming": {"id": who.id, "gap": who.nose() - me.nose, "v": who.v * Feel.MPH, "yield": who.mode == "wait"} if who else {}}


## Waiting with nothing to wait for. A few careful seconds are never marked.
func _wait(dt: float, me: Dictionary, cars: Array) -> void:
	var need := IDLE
	var open := clear and (started or _t > 20.0)
	for c in cars:
		var k: Dictionary = _car[c.id]
		if k.past: continue
		if c.v > 0.05 or c.mode == "back": open = false          # let it go by first
		elif c.v > -0.05:
			need = IDLE_WAIT
			if k.still < SURE: open = false
	if me.x > 2.5: open = false
	if me.v < 1.3 and open:
		idle += dt
		longest = maxf(longest, idle)
		if idle > need:
			if not errors.has("waited"): moment = _t - 2.0
			fail("waited")
	elif me.v > 1.3 or not open: idle = 0.0


## Room left beside parked cars, and beside anyone coming the other way.
func _room(me: Dictionary, cars: Array) -> void:
	if me.v < 0.5: return
	if plan.side < 0:
		for q in plan.cars:
			if absf(q.s - me.s) > 6.0: continue
			var g := ParkingGeo.gap(me.box, PackedVector2Array([Vector2(q.x - q.size.y * 0.5, q.s - q.size.x * 0.5), Vector2(q.x + q.size.y * 0.5, q.s - q.size.x * 0.5), Vector2(q.x + q.size.y * 0.5, q.s + q.size.x * 0.5), Vector2(q.x - q.size.y * 0.5, q.s + q.size.x * 0.5)]))
			_side_gap = minf(_side_gap, g)
			if g < 0.25 and me.v > 3.0: fail("close")
			elif g < 0.6 and me.v > 6.7: tips["door"] = "Leave room for car doors."
		if block(me) < plan.blocks.size() and entered[block(me)]: _top = maxf(_top, me.v)
	for c in cars:
		if c.v < 0.5 or me.v < 2.0 or absf(c.s - me.s) > 4.0 or me.s > plan.blocks[-1].y + 4.0 or me.s < plan.blocks[0].x: continue
		if ParkingGeo.gap(me.box, c.corners()) < 0.35: fail("squeezed")


## The right turn afterwards.
func _junction(dt: float, me: Dictionary, cars: Array) -> void:
	var J := MeetingRoad.TURN
	if me.ind == 1: _sig_on = _t
	if me.ind == 1 and _sig < 0.0:
		_sig = _t
		_sig_s = me.nose
		goods["signal"] = _t
	elif _t - _sig_on > 6.0 and not _turned: _sig = -1.0
	var low := 99.0
	var told := false
	for c in cars:
		var k: Dictionary = _car[c.id]
		if k.past or c.v < 0.3: continue
		if c.s < J - 6.0: continue
		# From the middle of the road to clear of their lane is about nine metres.
		var there := travel(c.v, c.nose() - (J + 4.0), 1.0, maxf(c.v, c.cruise))
		var m := there - travel(me.v, 9.5 - maxf(0.0, me.x), 1.6, maxf(5.0, minf(me.v, 7.0)))
		if m < low: low = m; told = k.vis > 0.5 and k.mov > SEE
	if not _turned:
		clear = low >= SPARE
		if me.nose < J - 14.0: clear = true if me.v > 1.3 else low >= SPARE
		if me.nose > J - 9.0 and me.nose < J - 1.0:
			if me.xmax < -1.05: tips["middle"] = "Sit nearer the middle."
			elif me.xmax > 0.35 and absf(me.h) < 0.12: tips["over"] = "Stay left of the middle."
		if low < 0.5 and me.v < 0.5 and me.nose > J - 14.0: goods["gave"] = _t
		if me.nose > J - 12.0 and me.h > 0.1 and me.xmax > 0.35:
			_turned = true
			mark("You turn")
			moment = _t
			if low < 0.0 and told: fail("crossed")
			elif low < SPARE and told: either = true
			if _sig < 0.0: fail("signal")
			elif J - _sig_s < 18.0 and _t - _sig < 3.0: tips["signal"] = "Signal a little sooner."
			if me.look_ok and (_mirror < 0.0 or (_t if _sig < 0.0 else _sig) - _mirror > 8.0): fail("mirror")
			elif me.look_ok: goods["mirror"] = _t
	else:
		clear = true
		if me.x > 2.6 and not _over:
			_over = true
			if me.s < J - 0.4: fail("corner")
		for c in cars: if c.must >= HARD and c.v > 2.0 and told and errors.has("crossed"): fail("forced")


func touched(moving_car: bool, me: Dictionary) -> void:
	if moving_car and me.v < 0.3: return       # stood still: not theirs to answer for
	fail("touch")
	moment = _t


## {good, fix, verdict: good / either / error, id}. One thing that went well, one to fix.
func verdict(missed := "") -> Dictionary:
	var worst := ""
	for id in ORDER: if errors.has(id): worst = id; break
	var good := "Good try."
	if goods.has("tucked"): good = "Neat tuck into the gap."
	elif goods.has("held"): good = "You held back. Well judged."
	elif goods.has("gave"): good = "You gave way safely."
	elif goods.has("slowed"): good = "You slowed in good time."
	elif plan.kind == "turn" and goods.has("mirror") and goods.has("signal"): good = "Mirrors, then signal. Good."
	elif worst != "touch" and plan.side < 0 and _side_gap > 0.6 and _side_gap < 9.0: good = "Good room past the cars."
	elif plan.kind == "turn" and goods.has("signal"): good = "Good signal."
	if worst != "":
		return {"good": good, "fix": " ".join(ERR[worst]), "verdict": "error", "id": worst, "severity": ERR[worst][1]}
	if missed != "": return {"good": good, "fix": missed, "verdict": "either", "id": "missed", "severity": ""}
	if _blk.any(func(w): return w.leap): return {"good": "That worked.", "fix": "Holding back is simpler.", "verdict": "either", "id": "leap", "severity": ""}
	if either: return {"good": "Either was fine.", "fix": "A close one. Ask your instructor.", "verdict": "either", "id": "either", "severity": ""}
	if longest < 3.0 and plan.kind in ["clear", "waits", "flash"] and not goods.has("held"):
		good = {"clear": "Clear, so you went.", "waits": "It waited, so you went.", "flash": "You judged it, not the flash."}[plan.kind]
	elif plan.kind == "theirs" and not goods.has("gave") and not goods.has("slowed"): good = "Your priority, used well."
	elif plan.kind == "hidden" and goods.has("held"): good = "You looked for the second car."
	var fix := "Nothing to fix."
	if not tips.is_empty(): fix = tips.values()[0]
	elif _top > 11.5: fix = "Slower past parked cars."
	return {"good": good, "fix": fix, "verdict": "good", "id": "", "severity": ""}
