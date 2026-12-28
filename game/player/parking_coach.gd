class_name ParkingCoach
extends Node
## A parking lesson, driven in one go from start to finish. The car is never moved: when it strays, the route on the
## road bends to where it is now (parking_plan.gd), with a correction if that is what it takes.
## How much is shown: more() = 0 (as it starts) one arrow over the place to look at and the words an instructor uses,
## 1 the route on the road as well, 2 everything: the wheel bar, the bay, where the car will stand, every look.
## Guidance off (help() = 0): the same lesson with no route, no cues and no tips.
## Drawing: park_marks.gd. Words: `lesson`, for the small screen and the windscreen.
##
## Sources: gov.uk "Understanding your driving test result" (what is marked), DVSA examiner guidance DT1 1.27 (what is
## asked: two car lengths, inside the bay, out to the left or right), Highway Code 202 (look all round, mainly through
## the rear window, all round while going back), 159 and 161 (mirrors, signal, blind spot, moving off), 103 (cancel the
## signal). "Look both ways" on the way out of a bay is plain good sense, no rule found. Ours, not from a source: every number here, and 60 cm as close enough to the kerb.

signal say(text: String)               ## not used here: what is asked is told, and shown in a few words
signal tell(text: String)              ## spoken only: the display shows the cue
signal finished(result: Dictionary)
signal lesson(d: Dictionary)           ## for the small screen: {icon, main, next}
signal bent                            ## the route has a new shape

const TITLES := {"reverse-bay": "Reverse into a bay", "parallel": "Parallel park", "forward-bay": "Drive into a bay", "pull-up-right": "Pull up right"}
const STRAY := 0.12                    ## metres off the route before it bends...
const STRAY_H := 3.5                   ## ...or degrees
const AHEAD := 0.9                     ## the wheel cue aims at the route this far on, and a second further when rolling
const BRISK := 1.1                     ## m/s, 2.5 mph: faster than this is too fast to park
const FULL := 0.75                     ## share of full lock that is called full lock
const SOME := 0.20
const LITTLE := 0.40                   ## what "a little" means, with the simple words
const WHEEL_IN := 0.14                 ## the wheel is there
const WHEEL_OUT := 0.30                ## and now it is not
const LOOK_EVERY := 5.0                ## seconds of reversing before another look is asked for
const LOOK_GIVE_UP := 8.0              ## seconds of asking: perhaps the headset cannot tell
const KERB_CLOSE := 0.60
const TRIES := 2                       ## corrections in a row before it says: drive out and start again
const EARLIER := 0.3                   ## metres sooner after each go that failed...
const EARLIEST := 0.9                  ## ...up to this
const PLAN_TIME := 12                  ## ticks a plan takes in a test, about what the other thread needs

var car: PlayerCar
var mirrors: Mirrors
var hud: Hud
var marks: ParkMarks
var in_vr := false
var help := func() -> float: return 1.0
var more := func() -> int: return 0
var id := ""
var phase := "idle"                    ## drive, rest (a leg is done), done, idle
var geo := {}
var leg := {}
var n := 0                             ## which leg
var parts: Array = []                  ## what is still to drive, see ParkingPlan. The first is being driven
var at := 0.0                          ## metres along it
var want := 0.0                        ## where the wheel should be now, -1 to 1
var cue := {}                          ## {main, next, icon}
var share := 0.0                       ## how far through, for the thin line
var touches := 0
var bends := 0                         ## for the tests
var plans := 0
var stuck := 0                         ## searches that found nothing
var step_in_thread := true             ## false in tests: the same answer every time

static var _told_own := false
var _plan: ParkingPlan
var _plans: Array = []
var _job := -1                         ## the search on the other thread
var _wait := 0
var _ready_plans := false
var _still := 0.0
var _off := 0.0
var _off_h := 0.0
var _bend_wait := 0.0
var _search_wait := 0.0
var _wheel_ok := false
var _begun := false                    ## this part has started to roll
var _asked := 0.0                      ## seconds the look has been asked for
var _seen := {}                        ## looks since the last standstill
var _no_look := 0.0                    ## seconds of reversing since the last look round
var _look_cue := 0.0
var _blind := false                    ## reversed without looking first
var _long_blind := false
var _looks_known := false
var _moved := 0.0
var _reversed := 0.0
var _rest := 0.0
var _touch_cue := 0.0
var _touch := ""
var _touch_quiet := 0.0
var _end := {}                         ## how the car stood when the parking itself was done
var _shunts := 0
var _way := 0
var passer: ParkingPasser
var meet := false                      ## this go somebody comes by
var _cut_in := false                   ## drove on when they should have waited
var _none := 0                         ## searches in a row that found nothing
var _out_way := 1                      ## the way with more room, until there is a route again
var _out: Array[String] = []
var _say_wait := 0.0
var _cue_age := 0.0
var _said := {}                        ## words -> when they were last spoken
var _clock := 0.0
var _new := {}
var _new_for := 0.0


func start(level: Dictionary, p_car: PlayerCar, _world: Node) -> void:
	_join_thread()
	car = p_car
	id = str(level.id).trim_prefix("park-")
	geo = ParkingGeo.lesson(id)
	if not car.kerb.is_connected(_on_kerb):
		car.kerb.connect(_on_kerb)
		car.bumped.connect(_on_bump)
	if marks == null:
		marks = ParkMarks.new(self)
		marks.hud = hud
		add_child(marks)
	marks.hush()
	touches = 0; most_tries = 0; _starts = 0; _early = 0.0; bends = 0; plans = 0; stuck = 0; _moved = 0.0; _reversed = 0.0; _blind = false; _long_blind = false; _looks_known = false; _end = {}; _shunts = 0; _way = 0
	_out.clear(); _said.clear(); _say_wait = 0.0; _touch = ""; _touch_cue = 0.0; cue = {}; _new = {}
	if is_instance_valid(passer): passer.queue_free()
	passer = null
	if is_instance_valid(_spare): _spare.queue_free()
	_spare = null
	meet = int(level.get("seed", 0)) % 2 == 0 if _goes == 0 else not meet
	_goes += 1
	_cut_in = false; _met = false; _there = 0.0
	if meet:
		_spare = ParkingPasser.new(car)
		get_parent().add_child(_spare)
	_no_signal = false; _signalled = false; _blind_off = false; _blind_out = false; _emerge = 0.0; _aimed = false; _was_ind = car.indicator; _tell = ""; _tell_wait = false
	car.hold = true          # it stands until a pedal is used. The only time it is held
	if _plans.is_empty() or _plans[0].get_meta("id") != id:
		_plans.clear()
		for l in geo.legs:
			var q := ParkingPlan.new()
			q.set_meta("id", id)
			_plans.append(q)
	_leg(0)


func _exit_tree() -> void:
	_join_thread()
	for q in [passer, _spare]: if is_instance_valid(q): q.queue_free()


func _on_kerb(_s: float) -> void: _touched("kerb")
func _on_bump(_o: Object, _v: float) -> void: _touched("car")


func _touched(what: String) -> void:
	if phase != "drive" or _touch_quiet > 0.0: return
	touches += 1
	_early = minf(_early + EARLIER, EARLIEST)
	_touch_quiet = 1.5
	_touch = what
	if helping():
		_touch_cue = 1.6
		if touches == 1: _line("That was the %s. Never mind, steer away from it and carry on." % ("kerb" if what == "kerb" else "other car"))


func helping() -> bool: return help.call() > 0.0
func simple() -> bool: return more.call() < 2
func stuck_here() -> bool: return _tries >= TRIES


# --- Legs --------------------------------------------------------------------------------------

func _leg(k: int) -> void:
	n = k
	leg = geo.legs[k]
	_plan = _plans[k]
	_plan.set_meta("at", pose().x if leg.get("shift", false) else 0.0)
	parts = []
	at = 0.0
	phase = "drive"
	_swung = false; _whole = -1.0; slid = 0.0; _tries = 0; _again = 0.0
	_still = 0.0; _rest = 0.0; _moved = 0.0; _reversed = 0.0; _emerge = 0.0
	_none = 0
	_plan.margin = ParkingPlan.MARGIN
	_part_begins()
	_out.clear()
	tell.emit(leg.say)
	_asked_for = 6.0
	_say_wait = 1.2 + str(leg.say).length() * 0.06
	if helping():
		_line(leg.tip)
		if not _told_own:
			_told_own = true
			_line("Your instructor's own reference points come first.")
		if simple() and leg.has("taught"): _line("Stop when the arrow shows in your left mirror.")
	if not _as_taught(): _search()


## The way in that is taught, if it can be done from here. Otherwise it is worked out.
func _as_taught() -> bool:
	if not helping() or not leg.has("taught") or _tries > 0 or _reversed > 0.3: return false
	if _plan.library.is_empty(): _plan.setup(leg, geo.cars + geo.around, geo.low, geo.high)
	_plan.wide = geo.wide
	var p := pose()
	var out := []
	for q in ParkingGeo.taught_bay(p, leg.goals[0][0]):
		if _plan.clear(p, q[1], -1.0 if q[0] else 1.0) < 0.0: return false
		out.append(ParkingPlan.part(p, q[1], q[0]))
		p = out[-1].end
	if out.is_empty(): return false
	_take(out)
	return true


func pose() -> Vector3: return ParkingGeo.pose_of(car.global_transform)


func _part_begins() -> void:
	_stopping = false
	_begun = false; _asked = 0.0; _cannot = false; _skip_signal = false; _told_keep = false; _rolled = 0.0; _no_look = 0.0; _look_cue = 0.0; _seen = {}; _wheel_ok = false


## The way the car should go now: -1 back, 1 forward.
func way() -> int:
	if parts.is_empty() and _none > 0: return _out_way
	if parts.is_empty(): return -1 if leg.back and str(leg.kind) != "bay" and str(leg.kind) != "kerb" else 1
	return -1 if parts[0].back else 1


# --- The route -----------------------------------------------------------------------------------

## Only when a go into the space has failed: on the way out, any good way in will do.
func _from_scratch() -> bool: return _tries >= TRIES and not parts.is_empty() and parts[0].back == leg.back


func _search() -> void:
	if _job >= 0 or _wait > 0: return
	plans += 1
	var p := pose()
	var rolling := 0 if absf(car.speed) < 0.15 else -1 if car.speed < 0.0 else 1
	if step_in_thread: _job = WorkerThreadPool.add_task(_find.bind(_plan, leg, geo, p, rolling, _from_scratch()), true, "parking route")
	else:
		_find(_plan, leg, geo, p, rolling, _from_scratch())
		_wait = PLAN_TIME


static func _find(q: ParkingPlan, l: Dictionary, g: Dictionary, p: Vector3, rolling: int, again: bool) -> void:
	if q.library.is_empty(): q.setup(l, g.cars + g.around, g.low, g.high)
	q.wide = g.wide
	q.count_from(q.get_meta("at", 0.0))
	q.begin(p, rolling, again)
	while not q.work(1000): pass
	if again and q.found.is_empty():
		q.begin(p, rolling)
		while not q.work(1000): pass


func _join_thread() -> void:
	if _job >= 0: WorkerThreadPool.wait_for_task_completion(_job)
	_job = -1
	_wait = 0


func _collect() -> void:
	if _job >= 0:
		if not WorkerThreadPool.is_task_completed(_job): return
		WorkerThreadPool.wait_for_task_completion(_job)
		_job = -1
	elif _wait > 0:
		_wait -= 1
		if _wait > 0: return
	else: return
	var found: Array = _plan.found.get("parts", [])
	_none = _none + 1 if found.is_empty() else 0
	_plan.margin = maxf(ParkingPlan.MARGIN - 0.07 * _none, 0.08)
	if found.is_empty():
		stuck += 1
		_out_way = 1 if _plan.gap(ParkingGeo.step(pose(), 0.7, 0.0)) >= _plan.gap(ParkingGeo.step(pose(), -0.7, 0.0)) else -1
		_search_wait = 0.4
		return
	_planned(found)
	# The car has rolled on meanwhile: start from where it is now.
	var p := pose()
	var a: Dictionary = found[0]
	var s := _where(a, p, 0.0)
	if s > a.len - 0.1 and found.size() > 1 or _err(a, s, p) > 0.03:
		var b := _plan.bend(p, a, maxf(a.len - s, 0.3))
		if not b.is_empty(): found = [b] + found.slice(1)
	_take(found)


## Counts corrections: a new plan that turns round more often than the one it replaces.
func _planned(found: Array) -> void:
	if _plan.again:
		_tries = TRIES                 # from now on only whole, calm goes, no more shuffling
		_starts += 1
		_early = minf(_early + EARLIER, EARLIEST)
		_again = 4.0
		if not _said.has("again"): _line("No rush. Drive out a little and start again.")
		_said["again"] = _clock
	elif not parts.is_empty() and found.size() > parts.size(): _tries += 1; _early = minf(_early + EARLIER, EARLIEST); most_tries = maxi(most_tries, _tries)


func _take(p_parts: Array) -> void:
	var same: bool = not parts.is_empty() and not p_parts.is_empty() and parts[0].back == p_parts[0].back
	parts = p_parts
	if not same: marks.fresh()
	if _whole < 0.0: _whole = _togo()
	at = clampf(_where(parts[0], pose(), 0.0), 0.0, parts[0].len) if not parts.is_empty() else 0.0
	if not same:
		var had := _seen
		_part_begins()
		if _moved < 0.3: _seen = had          # looked while the route was still being worked out: that counts
	bent.emit()


## Metres along a part, straight on beyond both ends.
static func _where(a: Dictionary, p: Vector3, s: float) -> float:
	var dir := -1.0 if a.back else 1.0
	for i in 3:
		var q := ParkingPlan.along(a, s)
		s += clampf(((p.x - q.x) * cos(q.z) + (p.y - q.y) * sin(q.z)) * dir, -1.0, 1.0)
	return s


static func _err(a: Dictionary, s: float, p: Vector3) -> float:
	var q := ParkingPlan.along(a, s)
	return Vector2(p.x - q.x, p.y - q.y).length() + absf(angle_difference(p.z, q.z))


func left() -> float: return parts[0].len - at if not parts.is_empty() else 1e9


func _follow(dt: float) -> void:
	_bend_wait -= dt
	_search_wait -= dt
	if parts.is_empty():
		if _search_wait <= 0.0: _search()
		return
	var p := pose()
	var a: Dictionary = parts[0]
	at = _where(a, p, at)
	var q := ParkingPlan.along(a, at)
	_off = Vector2(p.x - q.x, p.y - q.y).length()
	_off_h = absf(rad_to_deg(angle_difference(p.z, q.z)))
	var togo: float = a.len - at
	var rolling := 0 if absf(car.speed) < 0.12 else -1 if car.speed < 0.0 else 1
	var dir := -1 if a.back else 1
	if parts.size() > 1:
		# Stopped by the line, or already going the other way: the next part, from right here.
		var here: bool = _still > 0.12 and togo < 0.9 or simple() and leg.has("taught") and not a.back and _still > 0.5 and togo < 2.2      # stopped as soon as the corner was in the mirror: fine
		if here or (rolling == -dir and togo < 2.5 and _begun):
			if _next_part(p): return
			if togo < 0.15 and _search_wait <= 0.0: _look_again()
	elif _still > 0.6 and togo < 0.3 and not verdict()[0] and _search_wait <= 0.0: _look_again()
	var loose := (1.0 + 1.5 * smoothstep(0.9, 0.3, togo) if parts.size() > 1 else 1.0) * (1.0 + 0.7 * maxf(absf(car.speed) - 0.7, 0.0))
	if parts.size() == 1 and togo < 0.25: return            # as good as there: judged when it stands
	if (_off > STRAY * loose or _off_h > STRAY_H * loose or at < -0.4) and _bend_wait <= 0.0 and absf(car.speed) > 0.05:
		_bend_wait = 0.10
		_bend(p, a, togo)
	elif togo < -0.35 and rolling == dir and parts.size() > 1 and _search_wait <= 0.0: _look_again()


func _look_again() -> void:
	_search_wait = 0.5
	_search()


func _next_part(p: Vector3) -> bool:
	var b: Dictionary = _bent(p, parts[1], parts[1].len)
	if b.is_empty(): return false
	_take([b] + parts.slice(2))
	return true


func _bend(p: Vector3, a: Dictionary, togo: float) -> void:
	if not a.back and parts.size() == 2 and _as_taught():
		bends += 1
		return
	var b := _bent(p, a, togo) if togo > 0.25 else {}
	if b.is_empty() and parts.size() == 1: b = _good_enough(p, a, togo)
	if b.is_empty() and togo > 0.25 and slid < 9.0:          # along a kerb: a little further on
		for on in _plan.slides:
			b = _bent(p, a.merged({"end": ParkingGeo.step(a.end, on * (-1.0 if a.back else 1.0), 0.0)}, true), togo + on)
			if b.is_empty(): continue
			slid += on
			break
	if b.is_empty():
		if _search_wait <= 0.0: _look_again()
		return
	parts[0] = b
	at = 0.0
	bends += 1
	bent.emit()


## Not to the very spot any more, but still inside the lines or close to the kerb, and straight enough: that is parked,
## and nobody has to go out again for it.
func _good_enough(p: Vector3, a: Dictionary, togo: float) -> Dictionary:
	if togo < 0.3: return {}
	var dir := -1.0 if a.back else 1.0
	var r := ParkingPlan.tightest()
	var most := 1e9
	var best := []
	for i in range(-4, 5):
		for share_ in [0.35, 0.65, 1.0]:
			for j in ([0.0] if share_ == 1.0 else [-1.0, -0.5, 0.0, 0.5, 1.0]):
				var segs := [Vector2(togo * share_, i * 0.25 / r), Vector2(togo * (1.0 - share_), j / r)]
				var e := ParkingGeo.step(ParkingGeo.step(p, dir * segs[0].x, segs[0].y), dir * segs[1].x, segs[1].y)
				var lean := absf(angle_difference(e.z, a.end.z))
				var off := absf((e.x - a.end.x) * sin(a.end.z) - (e.y - a.end.y) * cos(a.end.z))
				if lean > 0.10 or off + 2.0 * lean > (0.36 if simple() else 0.32): continue
				var cost := off + 2.0 * lean + 0.02 * (absf(i * 0.25) + absf(j))
				if cost < most:
					most = cost
					best = segs
	if best.is_empty() or _plan.clear(p, best, dir) < 0.0: return {}
	return ParkingPlan.part(p, best, a.back)


## The same part from here. The last bit stays straight for as long as it can.
func _bent(p: Vector3, a: Dictionary, togo: float) -> Dictionary:
	if a.segs.is_empty(): return {}
	var last: Vector2 = a.segs[-1]
	var run := minf(last.x, togo * 0.6) if last.y == 0.0 else 0.0
	var dir := -1.0 if a.back else 1.0
	for share in ([1.0, 0.6, 0.25, 0.0] if run > 0.3 else [0.0]):
		var r: float = run * share
		var b := _plan.bend(p, {"end": ParkingGeo.step(a.end, -dir * r, 0.0), "back": a.back}, togo - r, simple() and togo < 4.5 and absf(angle_difference(p.z, a.end.z)) < 0.40)
		if b.is_empty(): continue
		if r > 0.0 and _plan.clear(b.end, [Vector2(r, 0.0)], dir) < 0.0: continue
		return ParkingPlan.part(p, b.segs + [Vector2(r, 0.0)], a.back)
	return {}


# --- The wheel ------------------------------------------------------------------------------------

static func wheel_for(k: float) -> float: return clampf(-atan(k * Feel.WHEELBASE) / Feel.MAX_ROAD_WHEEL, -1.0, 1.0)


## Aims at the route a little way on, so the mark glides from one lock to the other as the car rolls.
func _aim() -> void:
	if parts.is_empty(): return
	var a: Dictionary = parts[0]
	var p := pose()
	var q := ParkingPlan.along(a, maxf(at, 0.0) + AHEAD + _early + absf(car.speed) * (1.5 if leg.kind in ["right", "rejoin"] else 1.0))
	var d := Vector2(q.x - p.x, q.y - p.y)
	var side := d.y * cos(p.z) - d.x * sin(p.z)
	want = wheel_for(2.0 * side / maxf(d.length_squared(), 0.3))


## The turn that is due: at this place on the route or just past it. Small ones are left to the mark.
func _turn(s: float) -> float:
	var a: Dictionary = parts[0]
	var dir := -1.0 if a.back else 1.0
	var from := 0.0
	for q in a.segs:
		if s < from + q.x - 0.25 and q.x > 0.9: return wheel_for(q.y)
		if s < from + q.x: break
		from += q.x
	return wheel_for(angle_difference(ParkingPlan.along(a, s).z, ParkingPlan.along(a, s + 0.9).z) / 0.9 * dir)


static func turn_words(w: float) -> Array:
	if absf(w) < SOME: return ["Wheel straight", "wheel"]
	var side := "left" if w < 0.0 else "right"
	return ["Full lock " + side, "wheel-%s-2" % side] if absf(w) > FULL else ["A little " + side, "wheel-%s-1" % side]


## One arrow at a time, over what an instructor would say to look at. In lesson metres, or INF for none.
func look_here() -> Vector2:
	if parts.is_empty() or not simple(): return Vector2.INF
	var h := ParkingGeo.BAY_W * 0.5
	var last: bool = parts.size() == 1 and left() < float(parts[0].segs[-1].x) + 0.3 and absf(parts[0].segs[-1].y) < 0.03 if not parts[0].segs.is_empty() else true
	match str(leg.kind):
		"bay":
			if leg.back: return Vector2(-h, -ParkingGeo.BAY_L + 0.1) if last or way() < 0 and absf(cos(pose().z)) < 0.26 else Vector2(-h, 0.0)      # the corner to go round, then the line to run along
			return Vector2.INF if last else Vector2(h, 0.0)
		"kerb":
			var lean := absf(sin(pose().z))
			if way() < 0 and lean > 0.35 and _turn(at + 0.2) > SOME: _swung = true         # the nose now comes in behind the parked car
			if way() > 0 or _swung and lean > 0.2: return Vector2(2.02, 2.0)               # its back corner
			return Vector2(parts[-1].end.x, 0.0) if _swung else Vector2(6.2, 0.0)          # the kerb: comes into the left mirror at about 30 degrees, time to straighten
		"right": return Vector2(parts[-1].end.x - ParkingGeo.BASE * 0.5, ParkingGeo.ROAD)
	return Vector2.INF


## Going back, the kerb and the corner of the bay are for the mirror only: through the windows they would be in front of the car.
func look_ahead() -> bool: return way() > 0 or leg.kind == "kerb" and look_here().y > 1.0


## The words for what the car is doing, once the wheel is right: [main, next, picture].
func _taught_words() -> Array:
	var go := _go_words()
	var next := _then()
	var turning := absf(_turn(at + 0.2)) > FULL
	if _shunts > (1 if leg.back and leg.kind in ["bay", "kerb"] else 0): return [go[0], "Stop" if next == "Stop at the line" else next, go[1]]      # putting it right: plain words
	match str(leg.kind):
		"bay":
			if leg.back and way() > 0: return ["Watch left mirror", "Stop when arrow shows", "mirror"] if turning or absf(cos(pose().z)) < 0.97 else ["Drive past the bay", next, go[1]]
			if not leg.back and not turning and left() > 4.0: return ["Stay wide", next, go[1]]
			if next == "Stop at the line": next = "Stop inside the lines"
		"kerb":
			if way() > 0: return ["Pull up beside it", "Stop when level", go[1]]
			if _turn(at + 0.2) < -SOME: return ["Watch left mirror", next, "mirror"]
			if next == "Stop at the line": next = "Stop by the kerb"
	return [go[0], "Stop" if next == "Stop at the line" else next, go[1]]


## The big turns are done: what is left is to end up straight and in the middle. Which way to turn for that, 0 = hold it
## straight. It looks as far ahead as it takes to hear a word and turn the wheel, so it says "straight" in time.
func _straighten(v: float) -> float:
	var e: Vector3 = parts[0].end
	var p := pose()
	var dir := -1.0 if parts[0].back else 1.0
	var bend_now := -tan(car.steer * Feel.MAX_ROAD_WHEEL) / Feel.WHEELBASE
	var go := maxf(v, 0.0) * 1.0
	var lean := angle_difference(e.z, p.z) + dir * bend_now * go
	var off := (p.y - e.y) * cos(e.z) - (p.x - e.x) * sin(e.z) + dir * go * sin(lean)
	var aim := clampf(-dir * off * 0.45, -0.16, 0.16) * smoothstep(0.7, 2.2, left() - go)
	var need := aim - lean
	var holding := _nudge != 0.0 and signf(need) == _nudge
	if absf(need) < (0.015 if holding else 0.045): _nudge = 0.0
	else: _nudge = signf(need)
	return -_nudge * dir * (LITTLE if absf(need) < 0.17 else 1.0)


var _nudge := 0.0


## Radians still to turn in the arc that is on now or comes next.
func _swing_left() -> float:
	var from := 0.0
	for q in parts[0].segs:
		from += q.x
		if from > at + 0.3 and absf(wheel_for(q.y)) > SOME: return (from - maxf(at, from - q.x)) * absf(q.y)
	return 0.0


## The wheel in three plain steps, as said out loud: straight, a little, full lock. Nobody has to match a mark.
func _simple_wheel(v: float) -> Dictionary:
	var t := _turn(at + (0.15 if v < 0.12 else 0.30 + v * 0.6 + _early))
	if absf(t) < 0.30: t = 0.0
	if _swing_left() < 0.30 and absf(angle_difference(pose().z, parts[0].end.z)) < 0.45: t = _straighten(v)
	var is_full := absf(t) > FULL
	var off := maxf(0.82 - car.steer * signf(t), 0.0) if is_full else absf(car.steer - signf(t) * LITTLE)
	if off < (0.02 if is_full else 0.14): _wheel_ok = true
	elif off > (0.12 if is_full else 0.24): _wheel_ok = false
	if not _wheel_ok:
		var w := turn_words(t)
		return {"main": w[0], "next": _go_words()[0], "icon": w[1]}
	var q := _taught_words()
	return {"main": q[0], "next": q[1], "icon": q[2]}


func _go_words() -> Array:
	if leg.kind in ["right", "rejoin"]: return ["Drive on gently", "ahead"]
	return ["Reverse slowly", "reverse"] if way() < 0 else ["Forward slowly", "ahead"]


## What comes after the turn that is on now.
func _then() -> String:
	var a: Dictionary = parts[0]
	var now: String = turn_words(_turn(at + 0.3))[0]
	var from := 0.0
	for q in a.segs:
		if from > at + 0.3 and q.x > 0.6:
			var w: String = turn_words(wheel_for(q.y))[0]
			if w != now: return w
		from += q.x
	return "Stop at the line"


# --- One cue at a time -------------------------------------------------------------------------------

func _gear_cue() -> Dictionary:
	var back := way() < 0
	if car.gearbox:
		if car.gearbox.missing(back) == "": return {}
		if car.gearbox.gear < 1 if not back else car.gearbox.gear != -1: return {"main": "Reverse gear" if back else "First gear", "next": "Handbrake off" if car.gearbox.handbrake else _go_words()[0], "icon": "gear"}
		return {"main": "Handbrake off", "next": _go_words()[0], "icon": "gear"}
	if car.reverse == back: return {}
	return {"main": "Press %s: %s" % ["Circle" if in_vr else "R", "reverse" if back else "forward"], "next": _go_words()[0], "icon": "gear"}


## Which look is still to come before this part, or "". Looks that cannot be told are asked for, then left.
func _look_due() -> Array:
	if _begun:          # drove off without it: still worth asking for, until they are on their way across
		if leg.kind == "right" and way() > 0 and car.indicator != 1 and not _signalled and not _skip_signal and pose().y < 2.6: return ["Signal right", "Blind spot", "turn-right"]
		return []
	var go: String = _go_words()[0]
	if car.indicator != 0 and not _skip_signal and leg.kind == "right-back": return ["Cancel the signal", "Look all round", "tick"]
	if way() < 0:
		if _cannot: return []
		if simple(): return [] if _seen.has("shoulder_l") or _seen.has("shoulder_r") else ["Look all round", go, "look"]
		if not _seen.has("shoulder_l"): return ["Look all round", "Left shoulder", "shoulder-left"]
		if not _seen.has("shoulder_r"): return ["Look all round", "Right shoulder", "shoulder-right"]
		return []
	if at > 0.7: return []
	match str(leg.get("look", "")):
		"right":          # mirrors, signal, blind spot: Highway Code 159 and 161
			if _across(): return []
			if car.indicator != 1 and not _cannot:
				for q in [["left", "Left mirror"], ["rear", "Middle mirror"], ["right", "Right mirror"]]: if not _seen.has(q[0]): return ["Check mirrors", q[1], "mirror"]
			if car.indicator != 1 and not _skip_signal: return ["Signal right", "Blind spot", "turn-right"]
			if not _cannot and not _seen.has("shoulder_r"): return ["Right blind spot", go, "shoulder-right"]
		"away":           # moving off again, from the right: Highway Code 159
			if _cannot or not _across(): return []
			if not _seen.has("shoulder_r"): return ["Look all round", "Right shoulder", "shoulder-right"]
			if not _seen.has("shoulder_l"): return ["Look all round", "Left shoulder", "shoulder-left"]
		"both":
			if _cannot: return []
			if not (_seen.has("shoulder_r") or _seen.has("right")): return ["Look both ways", "Look right", "look"]
			if not (_seen.has("shoulder_l") or _seen.has("left")): return ["Look both ways", "Look left", "look"]
	return []


## On the right-hand half of the road.
func _across() -> bool: return pose().y > ParkingGeo.ROAD * 0.5


## The end of the car that leads comes out of the bay.
func _emerging() -> bool:
	var c := ParkingGeo.corners(pose())
	var front := maxf(c[1].y, c[2].y); var back := maxf(c[0].y, c[3].y)
	return maxf(front, back) > 1.0          # their eyes are nearly level with the next car's end by now


func _both_seen() -> bool: return (_seen.has("shoulder_r") or _seen.has("right")) and (_seen.has("shoulder_l") or _seen.has("left"))


func _cue_now() -> Dictionary:
	if phase == "rest": return {"main": "Parked" if n == 0 else "Good", "next": str(geo.legs[n + 1].get("go", "Reverse slowly")) if n + 1 < geo.legs.size() else "", "icon": "tick"}
	if parts.is_empty() and _none > 0: return {"main": "Forward a little" if _out_way > 0 else "Back a little", "next": "", "icon": "ahead" if _out_way > 0 else "reverse"}
	if parts.is_empty() and n > 0 and (leg.back or leg.get("look", "") == "away"): return {"main": "Look all round", "next": _go_words()[0], "icon": "look"}
	if parts.is_empty(): return {"main": TITLES[id] if n == 0 else leg.get("go", "Reverse slowly"), "next": "", "icon": id if n == 0 else _go_words()[1]}
	var dir := way()
	var v := car.speed * dir
	var togo := left()
	var go := _go_words()
	if v < -0.25: return {"main": "Stop", "next": go[0], "icon": "stop"}
	# Once it says Stop it means it, until the car stands.
	if v > 0.12 and togo < 0.05 + v * 0.5 + v * v * 0.35 or togo < 0.12: _stopping = true
	elif _still > 0.5 or togo > 2.0: _stopping = false
	if _stopping:
		return {"main": "Stop", "next": ("Reverse slowly" if parts[1].back else "Forward slowly") if parts.size() > 1 else "", "icon": "stop"}
	if passer and passer.matters() and (not _begun or at < 1.5 or passer.room() < 20.0): return {"main": "Wait: car coming", "next": go[0], "icon": "meet"}
	if _touch_cue > 0.0: return {"main": "Kerb touched" if _touch == "kerb" else "Car touched", "next": turn_words(want)[0], "icon": "warn"}
	if _again > 0.0: return {"main": "Out, then start again", "next": go[0], "icon": go[1]}
	var g := _gear_cue()
	if not g.is_empty() and v < 0.3: return g
	var l := _look_due()
	if not l.is_empty(): return {"main": l[0], "next": l[1], "icon": l[2]}
	var off := absf(car.steer - want)
	if off < WHEEL_IN: _wheel_ok = true
	elif off > WHEEL_OUT: _wheel_ok = false
	var turn := turn_words(_turn(at + (0.15 if v < 0.12 else 0.30 + v * 0.3)))
	var brisk := (1.7 if togo < 18.0 else 9.0) if leg.kind in ["right", "rejoin"] else BRISK if _shunts < 4 else 0.75
	if v > brisk: return {"main": "Slow down", "next": turn[0], "icon": "slow"}
	if _emerge > 0.0: return {"main": "Look both ways", "next": turn[0], "icon": "look"}
	if car.indicator != 0 and _over(togo): return {"main": "Cancel the signal", "next": "Stop" if leg.kind == "right" else "", "icon": "tick"}
	if _look_cue > 0.0: return {"main": "Look all round", "next": turn[0], "icon": "look"}
	if simple() and leg.kind in ["bay", "kerb", "aisle"]: return _simple_wheel(v)
	# Standing: first the wheel, then go. Rolling: the turn that is due stays up until the wheel is there.
	if not _wheel_ok: return {"main": turn_words(want)[0] if v < 0.12 else turn[0], "next": go[0], "icon": turn_words(want)[1] if v < 0.12 else turn[1]}
	return {"main": go[0], "next": _then(), "icon": go[1]}


## The change of side is done and the car runs straight: the signal has no more use (Highway Code 103).
func _over(togo: float) -> bool:
	return leg.kind in ["right", "rejoin"] and parts.size() == 1 and togo < 4.0 and _across() == (leg.kind == "right") and absf(sin(pose().z)) < 0.07


func _togo() -> float:
	var all := -at
	for a in parts: all += a.len
	return all if not parts.is_empty() else 0.0 if phase == "rest" else _whole


## Sent off when the learner is about to go across their path: standing at the start of that part.
func _others() -> void:
	var w: Array = geo.passer
	if meet and not _met and n == w[0] and phase == "drive":
		var due := false
		if helping(): due = not parts.is_empty() and parts[0].back == w[1] and not _begun
		else: due = _still > 0.3 and (_moved > 3.0 or not w[1] or n > 0)
		if due:
			_met = true
			passer = _spare
			_spare = null
			passer.go(w[2], w[3], w[4], w[5])
	if passer and not is_instance_valid(passer): passer = null
	if passer and passer.matters():
		_there += get_physics_process_delta_time()          # time to see them, and to stop
		if _there > 2.0 and absf(car.speed) > 0.4 and passer.room() < 14.0: _cut_in = true


func _set_cue(dt: float) -> void:
	_cue_age += dt
	var was := cue
	_pick_cue(dt)
	if cue.hash() != was.hash():
		# One thing a tick: check the words, then the screens, then the voice. All in one took a tenth of a headset frame.
		if not cue.is_empty():
			if not _fits.has(cue): _fits[cue.duplicate()] = DashScreen.wrong(cue) == ""
			if not _fits[cue]: cue = cue.merged({"next": ""}, true)       # the same words twice
		_tell_wait = cue.hash() != was.hash()
	elif _tell_wait:
		_tell_wait = false
		lesson.emit(cue.duplicate())


func _pick_cue(dt: float) -> void:
	_asked_for -= dt
	var c := _cue_now() if helping() else {"main": TITLES[id] if n == 0 else leg.get("go", "Reverse 2 car lengths"), "next": "", "icon": id if n == 0 else "reverse" if leg.back else "ahead"} if _asked_for > 0.0 and phase == "drive" else {}
	if c.get("next", "") == c.get("main", "-"): c.next = ""
	# A new cue must hold for a moment, and the old one be read, except Stop.
	if c.get("main", "") != cue.get("main", ""):
		if c.get("main", "") != _new.get("main", ""): _new_for = 0.0
		_new = c
		_new_for += dt
		if not cue.is_empty() and not c.is_empty() and c.main != "Stop" and (_new_for < 0.12 or _cue_age < 0.7): return
		cue = c
		_cue_age = 0.0
		if not c.is_empty(): _speak_cue(c)
	else:
		_new = {}
		if c.get("next", "") != cue.get("next", "") or c.get("icon", "") != cue.get("icon", ""):
			if _next_was != c.next:
				_next_was = c.next
				_next_for = 0.0
			_next_for += dt
			if _next_for > 0.25: cue = c


## The voice says the same words, but not over and over.
func _speak_cue(c: Dictionary) -> void:
	var stop: bool = c.main == "Stop"
	if stop: _out.clear()
	elif _say_wait > 0.0 or not _out.is_empty() or parts.is_empty(): return
	if _clock - float(_said.get(c.main, -99.0)) < (1.5 if stop else 6.0): return
	_said[c.main] = _clock
	var how := ""
	if c.icon == "gear" and car.gearbox and not _said.has("how " + c.main):          # how, once
		_said["how " + c.main] = _clock
		how = ". " + car.gearbox.missing(way() < 0)
	_tell = c.main + how               # next tick: words on the screen and a voice in one tick cost too much
	_say_wait = 0.9 + (c.main + how).length() * 0.05


func _line(text: String) -> void: _out.append(text)


func repeat_last() -> void:
	if not cue.is_empty(): tell.emit(cue.main)


# --- Every tick -----------------------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if car == null or phase in ["idle", "done"] or not car.enabled: return
	_clock += dt
	_touch_quiet -= dt
	_touch_cue -= dt
	_again -= dt
	_say_wait -= dt
	if _tell != "" and not _tell_wait:
		tell.emit(_tell)
		_tell = ""
	if _say_wait <= 0.0 and not _out.is_empty():
		var t: String = _out.pop_front()
		if helping(): tell.emit(t)
		_say_wait = 1.0 + t.length() * 0.062
	_collect()
	_others()
	var v := absf(car.speed)
	_still = _still + dt if car.speed_mph < 0.25 else 0.0
	_moved += v * dt
	if car.speed < 0.0: _reversed += v * dt
	var now := 0 if v < 0.15 else -1 if car.speed < 0.0 else 1
	if now != 0:
		if _way != 0 and now != _way: _shunts += 1
		_way = now
	_looks(dt, v)
	if phase == "rest":
		_rest += dt
		if _rest > 1.8 or v > 0.2: _leg(n + 1)
	else:
		if helping():
			_follow(dt)
			if phase == "drive": _aim()
		elif not parts.is_empty():
			parts = []
			bent.emit()
		_finish_now()
	if phase == "done": return
	if car.gearbox: car.gearbox.want = way() if helping() else 0
	_set_cue(dt)
	share = (n + clampf(1.0 - _togo() / maxf(_whole, 1.0), 0.0, 1.0)) / geo.legs.size()


func _looks(dt: float, v: float) -> void:
	if car.look_ok: _looks_known = true
	var l := car.look_target
	if l != "": _seen[l] = true
	if l.begins_with("shoulder"): _no_look = 0.0; _look_cue = 0.0
	var back := car.speed < -0.15
	if not parts.is_empty() and not _begun:
		var due := _look_due()
		if due.is_empty() or due[0] + due[1] != _asked_what:
			_asked_what = "" if due.is_empty() else due[0] + due[1]
			_asked = 0.0
		elif v < 0.1 and cue.get("main", "") == due[0]:
			_asked += dt
			if _asked > LOOK_GIVE_UP:
				if "signal" in due[0].to_lower(): _skip_signal = true
				else: _cannot = true
	if back:
		if not _begun and not _was_back and not (_seen.has("shoulder_l") or _seen.has("shoulder_r")): _blind = true
		_no_look += dt
		if simple():                # said once on the way back, not asked again and again. The end still says so
			if _no_look > LOOK_EVERY + 3.0: _long_blind = true
		elif _no_look > LOOK_EVERY and _look_cue <= 0.0 and left() > 1.0: _look_cue = 1.8; _no_look = LOOK_EVERY - 4.0
	if _look_cue > 0.0 and _look_cue <= dt and back: _long_blind = true          # reminded, and still no look
	_look_cue -= dt
	_sides(dt, v)
	if v > 0.15 and (car.speed < 0.0) == (way() < 0):
		_rolled += v * dt
		if back or _rolled > 0.5: _begun = true          # a small roll forward does not skip the looks
	if back and _begun and not _told_keep and helping() and not parts.is_empty() and left() > 2.0:
		_told_keep = true
		_line("Keep looking all round as you go back.")
	if v > 0.15: _was_back = back
	if _still > 0.5 and _was_back: _was_back = false; _seen = {}


## Going across the road, moving off again and coming out of a bay: did they signal and look?
func _sides(dt: float, v: float) -> void:
	if car.indicator != _was_ind:
		_was_ind = car.indicator
		if car.indicator == 1: _seen.erase("shoulder_r")          # the blind spot comes after the signal
	if phase != "drive": return
	if leg.kind == "right" and not _across():
		if car.indicator == 1: _signalled = true
		if not _signalled and car.speed > 0.3 and pose().y > 2.6: _no_signal = true
		if helping() and not _aimed and _begun and at > 3.0:
			_aimed = true
			_line("Aim far ahead, along the kerb.")
	if leg.kind == "rejoin" and _moved < 0.4 and v > 0.15 and not (_seen.has("shoulder_l") and _seen.has("shoulder_r")): _blind_off = true
	if leg.kind == "aisle" and _emerge == 0.0 and v > 0.15 and _emerging():
		_emerge = 2.4
		for k in ["left", "right", "shoulder_l", "shoulder_r"]: _seen.erase(k)
	elif _emerge > 0.0 and v > 0.1:
		_emerge -= dt
		if _both_seen(): _emerge = -1.0
		elif _emerge <= 0.0: _emerge = -1.0; _blind_out = true


var _swung := false
var _spare: ParkingPasser              ## the other car, made and waiting out of sight
var _tell := ""
var _tell_wait := false                ## the cue has changed, the screens come next tick
static var _fits := {}
var _asked_what := ""
var _cannot := false                   ## asked long enough: perhaps the headset cannot tell. Until the next part
var _skip_signal := false
var _told_keep := false
var _was_ind := 0
var _signalled := false
var _no_signal := false
var _aimed := false
var _blind_off := false
var _blind_out := false
var _rolled := 0.0
var _emerge := 0.0                     ## seconds left of "Look both ways" on the way out of a bay, below 0: done
var _was_back := false
var slid := 0.0                        ## metres the finish has moved on along the kerb
var _goes := 0
var _met := false
var _there := 0.0
var _asked_for := 0.0                  ## seconds that what is asked stays in view, also with guidance off
var _early := 0.0                      ## metres the wheel cue comes sooner, for someone who turns late
var _starts := 0                       ## times it was told to start again, for the tests
var _tries := 0                        ## corrections since the start, or since it was told to start again
var most_tries := 0                    ## for the tests
var _again := 0.0                      ## seconds that "start again" is shown
var _whole := 1.0                      ## metres in this leg when it was first planned
var _stopping := false
var _next_was := ""
var _next_for := 0.0


# --- Is it done? ------------------------------------------------------------------------------------------

func _finish_now() -> void:
	if _moved < 1.5: return
	# Handbrake on, or P: the learner says it is finished, as on the test.
	var secured: bool = _still > 1.0 and (car.gearbox.handbrake if car.gearbox else car.gear == "P")
	var ok: bool = verdict()[0]
	if helping():
		if ok and _still > 0.7 and (parts.is_empty() or parts.size() == 1 and (left() < 0.9 or _still > 2.5)): _leg_done()
	elif ok and _still > 2.0 or secured and _reversed + _moved > 4.0: _leg_done()


## "I have parked", from the pause page.
func manoeuvre_done() -> void:
	if phase == "drive": _leg_done()


func _leg_done() -> void:
	_join_thread()
	if leg.kind in ["bay", "kerb", "right"]: _end = {"ok": verdict()[0], "words": verdict()[1]}
	elif leg.kind == "right-back" and not verdict()[0]: _end = {"ok": false, "words": verdict()[1]}
	parts = []
	marks.done()
	_still = 0.0
	if n + 1 < geo.legs.size():
		phase = "rest"
		_rest = 0.0
		return
	phase = "done"
	cue = {}
	lesson.emit({})
	finished.emit(result())


## One line on how it stands, one thing to fix.
func result() -> Dictionary:
	var good: bool = _end.get("ok", verdict()[0]) and touches == 0
	var fix := ""
	if touches > 0: fix = "Next time: more room, so nothing gets touched."
	elif not _end.get("ok", true): fix = "Next time: correct it before you finish."
	elif _cut_in: fix = "Next time: stop and let the other car pass."
	elif _looks_known and _blind: fix = "Next time: look all round before you reverse."
	elif _no_signal: fix = "Next time: signal right before you cross."
	elif _looks_known and _blind_off: fix = "Next time: look all round before you move off."
	elif _looks_known and _long_blind: fix = "Next time: keep looking round as you reverse."
	elif _looks_known and _blind_out: fix = "Next time: look both ways as you come out."
	elif _shunts > {"reverse-bay": 2, "parallel": 1, "forward-bay": 1, "pull-up-right": 2}[id]: fix = "Next time: slower, so it needs fewer goes."
	return {"good": "Parked" if good else "Nearly", "ok": good, "fix": (str(_end.get("words", "")) + " " + fix).strip_edges(), "touches": touches}


## Judged from where the car really is. [ok, words]
func verdict() -> Array:
	var p := pose()
	var c := ParkingGeo.corners(p)
	match str(leg.get("kind", "")):
		"bay":                     # between the side lines. The bumper may hang over the end, the wheels may not
			var mid := (c[0] + c[1] + c[2] + c[3]) * 0.25
			var bay := roundf(mid.x / ParkingGeo.BAY_W) * ParkingGeo.BAY_W
			for q in c: if q.y > 0.1 or q.y < -5.3 or absf(q.x - bay) > ParkingGeo.BAY_W * 0.5 - 0.02: return [false, "Not inside the lines."]
			var lean := absf(rad_to_deg(angle_difference(p.z, PI / 2 if sin(p.z) > 0.0 else -PI / 2)))
			return [true, "Inside the lines and straight." if lean < 3.0 else "Inside the lines, a little crooked."]
		"aisle":
			for q in c: if q.y < 0.3 or q.y > 9.0: return [false, "Not clear of the bays yet."]
			return [absf(cos(p.z)) > 0.94, "Out."]
		"kerb", "right", "right-back":
			var kerb := 0.0 if leg.kind == "kerb" else ParkingGeo.ROAD
			var d := 1e9
			for q in c: d = minf(d, q.y if kerb == 0.0 else kerb - q.y)
			if d < 0.0: return [false, "Over the kerb."]
			var straight := absf(sin(p.z)) < sin(deg_to_rad(5.0))
			if d > KERB_CLOSE or not straight and d > KERB_CLOSE * 0.5: return [false, "%d centimetres from the kerb." % (roundi(d * 20.0) * 5)]
			if not straight: return [false, "Close to the kerb, but not straight."]
			if leg.kind == "kerb":
				var nose := minf(c[1].x, c[2].x)
				if nose < 2.3: return [false, "Too close to the car in front."]
				if maxf(c[0].x, c[3].x) > 2.04 + 4.0 * Feel.HALF_LENGTH + 0.3: return [false, "More than two car lengths back."]
			if leg.kind == "right-back" and _reversed < 6.5: return [false, "Two car lengths, please."]
			return [true, "Straight, %d centimetres from the kerb." % (roundi(d * 20.0) * 5)]
		"rejoin":
			for q in c: if q.y > ParkingGeo.ROAD * 0.5: return [false, "Not back on the left yet."]
			return [absf(sin(p.z)) < 0.12, "Back on the left."]
	return [false, ""]
