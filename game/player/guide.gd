class_name Guide
extends Node
## "Perfect drive": a practice route with everything a good drive needs shown at the moment it is needed, and stars
## for what was really done. guide_plan.gd says what and where, guide_show.gd draws, this decides and counts.
##
##   What counts as done comes from the examiner's own record (coach.detectors.seen, .act, last_frame), never a second test.
##   Showing is one thing, counting another: with Help off everything is still counted, so a clean drive with no help is the goal.
##   Never says "go". People and traffic decide that, and the learner.
##   In a marked mock test it stays off until the learner presses Help, and then the result says "with help".

signal cue_changed(cue: Dictionary)          ## for tests: {} = nothing shown

const ROUTE := "rio-10"
const MS := 0.44704
enum { WAIT, OPEN, DONE, MISSED, SKIPPED }
const GRACE := 3.0                ## a look this long before the cue still counts, so nobody is asked twice
const LATE := 2.0                 ## once a place goes well, its cues come this much later...
const LATER := 2                  ## ...after this many good goes in a row
const GONE := 4                   ## and not at all after this many
const NONE := {}                  ## so nothing new is made each frame just to look something up
const NO := []
const NO_NEED := {"v": 99.0, "at": 0.0}

var main: Node
var show: GuideShow
var plan: GuidePlan
var route := ""
var on := false                   ## there is a plan for this drive
var guided := false               ## this is a Perfect drive, not a mock test
var cue := {}                     ## the one thing being asked for now
var state := PackedByteArray()
var since := PackedFloat32Array() ## when each step opened
var stars := {}                   ## place id -> 0 to 3, this drive
var streak := 0
var best := 0
var early: Array = []             ## [seconds from opening to due] for the test
var log_: Array = []              ## [t, s, what, step id] for the test and the log file
var speed_to_be := 0.0            ## m/s, about: what the mark on the speedometer shows
var want_gear := 0
var _coach: Node
var _first := 0
var _place := 0
var _nose := 0.0
var _v := 0.0
var _t := 0.0
var _up := 0.0
var _shown := true
var _dyn: Array = []              ## moving off, or pulling up: steps that wait for each other
var _dyn_kind := ""
var _dyn_t := 0.0
var _gear_for := 0.0
var _gear_was := 0
var _over_for := 0.0
var _pop := 0.0
var _faults := {}                 ## place id -> worst severity there
var _miss := {}                   ## place id -> [step tags missed]
var _to := 0.0
var _cue_t := 0.0
var drawn := false                ## something of ours is on show
var _people_t := -99.0
var _people_last := -99.0
var _asked := PackedByteArray()  ## 1 = its cue has been on show
var _last_gear := 1
var _mirror_t := -99.0
var _tell := ""                 ## said once when it is quiet
var _tell_for := 0.0
var _lane_read := 0.0
var _look_t := -99.0            ## the last look, and the speed then
var _look_v := 0.0
var _rider := {"id": "rider", "act": "note", "words": "", "side": 0, "zones": [], "icon": "rider"}
var _rider_id := -1
var _rider_t := 0.0             ## how long we have been behind that cyclist
var _rider_gap := 1e9
var _rider_v := 0.0
var _rider_out := false         ## moved out to pass
var _meet_t := -99.0
var _said := ""
var _said_icon := ""
var _last_stars := 0
const STARS_ := ["", "1 star", "2 stars", "3 stars"]
var _out_t := -99.0             ## when the last junction was left behind
var _look_cue := {"id": "mirror", "act": "mirror", "words": "Mirror", "side": 0, "zones": ["rear"], "icon": "mirror", "t": 0.0}
var _ended := false
var _over_cue := {"id": "over", "act": "note", "words": "Ease off: limit %d", "side": 0, "zones": [], "icon": "slow"}
var _gear_cue := {"id": "gear", "act": "gear", "words": "", "side": 0, "zones": [], "icon": "gear"}
var _people := {"id": "people", "act": "note", "words": "People: be ready", "side": 0, "zones": [], "icon": "warn"}
var _meet := {"id": "meet", "act": "note", "words": "Give way: oncoming", "side": 0, "zones": [], "icon": "meet"}
var _crawl := {"id": "crawl", "act": "note", "words": "", "side": 0, "zones": [], "icon": "ahead"}


func setup(game: Node) -> void:
	main = game
	name = "Guide"
	process_physics_priority = 5          # after the examiner has looked at this moment
	main.help_changed.connect(_help)


## What is kept between drives: {at, places: {id: {best, good}}, streak}
func saved() -> Dictionary:
	if not main.settings.get("guide") is Dictionary: main.settings.guide = {"at": 0.0, "places": {}, "streak": 0}
	return main.settings.guide


static func is_guide(level: Dictionary) -> bool: return level.get("mode") == "guide"


## A Perfect drive for start_level: no questions, no show-me, no emergency stop.
static func how(from := 0.0, to := 0.0) -> Dictionary:
	var d := {"mode": "guide", "controls": [], "emergency": false}
	if from > 0.0: d.from_s = from
	if to > 0.0: d.to_s = to
	return d


## From the Practise page: straight in, where they left off.
func start() -> void:
	var at := float(saved().get("at", 0.0))
	main.start_level(ROUTE, how(at if at > 300.0 else 0.0))


## Every time a drive starts, whatever it is. Call after coach.start().
func begin(coach: Node) -> void:
	_coach = coach
	on = false
	guided = is_guide(main.level)
	_ended = false
	cue = {}
	if show:
		show.hush()
		_say("", "")
	if main.cockpit.screen: main.cockpit.screen.game = {}
	var test: bool = main.is_test() and coach != null and "detectors" in coach
	var whole: bool = test and not guided and not main.level.has("from_s")
	# A marked test starts with help off, and says so on the button. Everything else has the learner's own choice back.
	if whole and not main.level.has("resume"):
		if not main.settings.has("help_was"): main.settings.help_was = main.settings.help
		main.set_help(false)
	elif not whole and main.settings.has("help_was"):
		var was: bool = main.settings.help_was
		main.settings.erase("help_was")
		main.set_help(was)
	if guided: main.set_help(true)
	_shown = main.help_on()
	main.rewards.helped = main.rewards.helped or (whole and _shown)
	if not test or not route_ok(str(main.level.id)): return
	if plan == null or route != str(main.level.id) or plan.line != main.world.route_line:
		route = str(main.level.id)
		plan = GuidePlan.build(main.world, coach.detectors.events)
		if show == null:
			show = GuideShow.new()
			add_child(show)
			show.setup(main)
		show.begin(plan)
	else: show.place()
	if not coach.fault.is_connected(_fault): coach.fault.connect(_fault)
	state.resize(plan.steps.size())
	state.fill(WAIT)
	since.resize(plan.steps.size())
	since.fill(-99.0)
	_asked.resize(plan.steps.size())
	_asked.fill(0)
	stars = {}
	_faults = {}
	_miss = {}
	early = []
	log_ = []
	streak = 0
	best = 0
	_first = 0
	_place = 0
	_pop = 0.0
	_dyn = []
	_dyn_kind = ""
	var from := float(main.level.get("from_s", main.level.get("resume", NONE).get("s", 0.0)))
	_nose = from
	_to = float(main.level.get("to_s", 0.0))
	while _place < plan.places.size() and from > 20.0 and float(plan.places[_place].line) < from + 45.0: _place += 1
	for i in state.size(): if float(plan.steps[i].due) < from + 2.0 or _before(plan.steps[i].place): state[i] = SKIPPED
	if guided:
		# This is about the road. Reversing has its own lessons, and nobody is asked to follow a sat-nav.
		var ex: Object = coach.examiner
		for e in coach.detectors.events: if e.kind == "manoeuvre": ex._said[e.id] = 1
		ex._said["independent"] = 1
		# The cues say it when it is due. A tip on top would be two things to read at once.
		for h in coach.hotspots.spots: coach.hotspots._said[h.id] = true
	on = true
	_dash()


static func route_ok(id: String) -> bool: return GuidePlan.ROUTES.has(id)


func _before(id: String) -> bool:
	for i in _place: if plan.places[i].id == id: return true
	return false


func _help(is_on: bool) -> void:
	_shown = is_on
	if is_on and main.state == main.State.DRIVE and main.is_test() and not guided and not main.level.has("from_s"): main.rewards.helped = true
	if on and not is_on: _hide()


func _hide() -> void:
	drawn = false
	if not cue.is_empty():
		cue = {}
		cue_changed.emit(cue)
	show.hush()
	_say("", "")
	_stalk(0)


# --- Every tick --------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if not on or _ended: return
	if main.state != main.State.DRIVE or not is_instance_valid(_coach) or not _coach.running or not main.car.enabled or _coach.examiner.phase != "drive":
		if drawn: _hide()
		return
	var f: Dictionary = _coach.last_frame
	if not f.has("s"):
		if drawn: _hide()                   # off the route: the examiner says the way back
		return
	_t = _coach.detectors.t
	_nose = f.s
	_v = absf(f.v)
	_up = float(f.get("slope", 0.0))
	_behind_rider(f, dt)
	if _coach.detectors.seen.get("any", -99.0) != _look_t:
		_look_t = _coach.detectors.seen.get("any", -99.0)
		_look_v = _v
	_moment(f)
	_steps(f)
	_gears(dt)
	_places()
	_speed()
	_pop -= dt
	if _shown and _coach.exam == false: _draw_all(f, dt)
	if _to > 0.0 and _nose > _to and guided: end()


## Opens, closes and judges the steps near the car.
func _steps(f: Dictionary) -> void:
	var n := plan.steps.size()
	while _first < n and (state[_first] >= DONE or state[_first] == WAIT and plan.steps[_first].act == "gear") and plan.steps[_first].due < _nose - 5.0: _first += 1
	var i := _first
	while i < n:
		var st: Dictionary = plan.steps[i]
		if st.due - _nose > 340.0: break
		if state[i] == WAIT and (_nose >= plan.opens(st, _v, _up) or st.act == "signal" and st.wait >= 0 and state[st.wait] == DONE and _nose > st.floor and st.at - _nose < 130.0 and _t - since[st.wait] > 3.0): _open(i, st, f)
		if state[i] == OPEN:
			if _is_done(st, since[i], f): _close(i, st, DONE)
			elif _nose > st.due: _close(i, st, _verdict(st, since[i], f))
		i += 1


func _open(i: int, st: Dictionary, f: Dictionary) -> void:
	# The signal waits for the mirrors, but not for ever.
	if st.wait >= 0 and state[st.wait] <= OPEN and st.act == "signal" and (st.due - _nose) > maxf(_v, 2.0) * 1.2: return
	if _nose < plan.opens(st, _v, _up) and not (st.act == "signal" and state[st.wait] == DONE): return
	if st.act == "gear" and (not main.manual.on() or (_v > st.v + 1.6 and _nose < st.due)): return
	since[i] = _t
	state[i] = OPEN
	early.append([st.id, (st.due - _nose) / maxf(_v, 1.0)])
	if st.act == "look" and st.at - _nose > 20.0 and _slowing_for(st.place): state[i] = WAIT; early.pop_back(); return     # one thing at a time: speed first
	# Nothing to slow for, nothing to switch off, nobody to overtake: never asked.
	if st.tag == "zigzag" and float(f.get("lead", NONE).get("gap", 99.0)) > 25.0: _close(i, st, SKIPPED); return
	if st.act == "slow" and _v < st.v + 1.0: _close(i, st, SKIPPED)
	elif st.act == "off" and (int(f.get("ind", 0)) == 0 or _next_signal() == int(f.get("ind", 0))): _close(i, st, SKIPPED)


func _next_signal() -> int:
	for i in range(_first, mini(_first + 14, plan.steps.size())):
		var st: Dictionary = plan.steps[i]
		if st.act == "signal" and st.at > _nose and st.at - _nose < 110.0: return st.side
	return 0


func _saw(zone: String, from: float) -> bool: return _coach.detectors.seen.get(zone, -99.0) >= from


func _is_done(st: Dictionary, from: float, f: Dictionary) -> bool:
	match st.act:
		"mirror":
			for z in st.zones: if not _saw(z, from - GRACE): return false
			return true
		"look":
			# The examiner's own window: from 30 m before the line.
			var j: Dictionary = _coach.detectors.act.get(st.place, NONE)
			var t30: float = j.get("t30", -1.0)
			for z in st.zones: if not _saw(z, t30 if t30 >= 0.0 else from): return false
			return true
		"signal": return int(f.get("ind", 0)) == st.side
		"off": return int(f.get("ind", 0)) == 0
		"slow": return _v <= st.v + 0.9
		"gear": return main.car.gearbox != null and main.car.gearbox.gear == st.gear
		"note": return false
	return false


## Time is up. The examiner takes any one mirror in the last 6 seconds, so that is not a miss.
## Nor is a thing they were never shown because something else mattered more.
func _verdict(st: Dictionary, from: float, f: Dictionary) -> int:
	var how := _judge(st, from, f)
	return SKIPPED if how == MISSED and _shown and _asked[st.i] == 0 and fade(st.place) == 0.0 and not _coach.exam else how


func _judge(st: Dictionary, from: float, _f: Dictionary) -> int:
	match st.act:
		"mirror": return DONE if _saw("any", minf(from - GRACE, _t - float(_coach.detectors.th.mirror_before))) else MISSED
		"slow": return DONE if _v < st.v + 2.2 else MISSED
		"gear":
			var ok: Vector2i = main.car.gearbox.drive.sensible(_v) if main.car.gearbox else Vector2i(0, 9)
			var g: int = main.car.gearbox.gear if main.car.gearbox else 1
			return SKIPPED if g >= ok.x and g <= ok.y or _v < 1.5 else MISSED
		"note", "off": return SKIPPED
	return MISSED


func _close(i: int, st: Dictionary, how: int) -> void:
	state[i] = how
	_note(["", "", "done", "missed", "not needed"][how], st.id)
	if not st.scored or how == SKIPPED: return
	_count(st.place, st.tag, how == DONE)
	if how == DONE and _shown and not cue.is_empty() and cue.get("id") == st.id: _praise(st)


func _count(place: String, tag: String, ok: bool) -> void:
	if ok:
		streak += 1
		best = maxi(best, streak)
	else:
		streak = 0
		if not _miss.has(place): _miss[place] = []
		_miss[place].append(tag)
	_dash()


## A tick beside the mirror, and the soft chime of rewards.gd, at most one every two seconds.
func _praise(st: Dictionary) -> void:
	if st.act == "mirror" and st.zones.size() > 0: show.tick(st.zones[-1])
	if main.rewards._wait <= 0.0:
		main.rewards._wait = Rewards.QUIET
		main.rewards._play(main.rewards._chimes, "chime")


func _note(what: String, id: String) -> void:
	log_.append([_t, _nose, what, id])


# --- Moving off and pulling up --------------------------------------------------------

func _moment(f: Dictionary) -> void:
	var det: Object = _coach.detectors
	var kind := "off" if det.parked else "stop" if not det.stopping.is_empty() else ""
	if kind != _dyn_kind:
		if _dyn_kind == "off" and _dyn.size() > 0: _finish_dyn("moveoff", f)
		if _dyn_kind == "stop" and _dyn.size() > 0: _finish_dyn("pullup", f)
		_dyn_kind = kind
		_dyn_t = _t
		_dyn = []
		if kind == "off":
			if main.manual.on(): _dyn.append(_dstep("gear", "1st gear" if main.car.gearbox == null or main.car.gearbox.settings.help == "gears" else "Clutch down, 1st gear", {"icon": "gear"}))
			_dyn.append(_dstep("mirror", "Mirrors, all round", {"zones": ["left", "rear", "right"], "icon": "mirror"}))
			_dyn.append(_dstep("signal", "Signal right", {"side": 1, "icon": "turn-right"}))
			_dyn.append(_dstep("blind", "Right shoulder", {"zones": ["shoulder_r"], "icon": "shoulder-right", "to": 1}))
		elif kind == "stop":
			_dyn.append(_dstep("mirror", "Mirrors: left", {"zones": ["rear", "left"], "icon": "mirror"}))
			_dyn.append(_dstep("signal", "Signal left", {"side": -1, "icon": "turn-left"}))
			_dyn.append(_dstep("slow", "Stop by the kerb", {"icon": "pull-left"}))
	for q in _dyn:
		if q.state == DONE:
			# A shoulder check is only good for a few seconds. Still here? Look again.
			if q.act == "blind" and _v < 0.3 and _t - det.seen.get("shoulder_r", -99.0) > 6.0: q.state = OPEN; q.t = _t
			if q.act == "signal" and _v < 0.3 and int(f.get("ind", 0)) != q.side and kind == "off": q.state = OPEN; q.t = _t
			continue
		if q.state == WAIT:
			q.state = OPEN
			q.t = _t
		if q.act == "signal" and kind == "off" and int(f.get("near", 0)) <= 0 and int(f.get("ind", 0)) == 0:
			q.state = WAIT            # nobody to tell. The examiner asks for one only when there is
			continue
		var ok := false
		match q.act:
			"gear": ok = main.car.gearbox != null and main.car.gearbox.gear == 1
			"mirror", "blind":
				ok = true
				for z in q.zones: if not _saw(z, maxf(q.t - GRACE, _dyn_t - 1.0)): ok = false
			"signal": ok = int(f.get("ind", 0)) == q.side
			"slow": ok = _v < 0.3
		if not ok: break              # one at a time, in order
		q.state = DONE
		_note("done", kind + "/" + q.act)
		if _shown and not cue.is_empty() and cue.id == q.id: _praise(q)


func _dstep(act: String, words: String, d: Dictionary) -> Dictionary:
	var q := {"id": "now/" + act, "act": act, "words": words, "zones": [], "side": 0, "state": WAIT, "t": _t, "icon": "note", "to": 0}
	q.merge(d, true)
	return q


## Moved off, or pulled up: what was done of it.
func _finish_dyn(kind: String, _f: Dictionary) -> void:
	var id := "%s@%d" % [kind, int(_nose)]
	var done := 0
	var all := 0
	for q in _dyn:
		if q.act == "gear" or q.state == WAIT and q.act == "signal": continue
		all += 1
		if q.state == DONE: done += 1
		_count(id, q.act, q.state == DONE)
	_give(id, done, all)


# --- Gear and speed -----------------------------------------------------------------

func _gears(dt: float) -> void:
	want_gear = 0
	if not main.manual.on() or main.car.gearbox == null: return
	var g: int = main.car.gearbox.gear
	if g > 0: _last_gear = g
	elif g == 0 and _v > 1.0: g = _last_gear        # on the way from one gear to the next
	var mph := _v / MS
	if g < 0 or _dyn_kind == "off" and _v < 0.5: return
	var w := GuidePlan.gear_for(mph, g, _up)
	var slow := _slowing()
	if mph < 2.0: w = 1 if g > 1 else g
	elif mph > GuidePlan.FIRST: w = maxi(w, mini(g, 2))
	if mph < 2.0: pass
	elif not slow.is_empty():
		# Brakes to slow, then one change into the gear for the new speed.
		w = maxi(GuidePlan.gear_down(slow.v / MS), GuidePlan.gear_for(mph, g, _up))
		if w > g: w = g + 1 if g == 1 and mph > 15.0 else g      # never left screaming in 1st
	elif g > 0 and w > g:
		w = g + 1                     # up through them one at a time
		if _slow_soon() and not (g == 1 and mph > 14.0): w = g
	var j: Dictionary = _coach.detectors._junction()
	if not j.is_empty() and j.crossed and w != g and mph > 6.0: w = g        # both hands for the turn
	want_gear = w
	_gear_for = _gear_for + dt if w == _gear_was and w != g and w > 0 else 0.0
	_gear_was = w


## The slowing-down step in progress, or {}.
func _slowing() -> Dictionary:
	for i in range(_first, mini(_first + 16, plan.steps.size())):
		if plan.steps[i].act == "slow" and state[i] == OPEN: return plan.steps[i]
	return {}


## Slowing for this place, or about to.
func _slowing_for(place: String) -> bool:
	for i in range(_first, mini(_first + 16, plan.steps.size())):
		var st: Dictionary = plan.steps[i]
		if st.act == "slow" and st.place == place and st.v < _v - 1.0 and state[i] <= OPEN and _nose > plan.opens(st, _v, _up) - _v * 1.5: return true
	return false


## A place to slow for in the next few seconds: not the time to change up.
func _slow_soon() -> bool:
	for i in range(_first, mini(_first + 20, plan.steps.size())):
		var st: Dictionary = plan.steps[i]
		if st.act == "slow" and st.at > _nose and st.v < _v - 1.0: return _nose > plan.opens(st, _v, _up) - _v * 3.0
	return false


## About the speed to be at: what the route calls sensible, never over the limit, or what we are slowing to.
func _speed() -> void:
	var s := _nose - GuidePlan.NOSE
	var u := minf(plan.line.speed(s), plan.line.speed(s + _v * 1.2))
	var cap := 99.0
	for i in range(_first, mini(_first + 20, plan.steps.size())):
		var st: Dictionary = plan.steps[i]
		if st.act != "slow" or st.at < _nose: continue
		if state[i] == WAIT:       # keep the speed up until it is time to brake
			if _nose > st.from and not _crossed(): u = maxf(u, st.was)          # not in the middle of a roundabout
		elif state[i] == OPEN: cap = st.v
		else: cap = sqrt(st.v * st.v + 2.0 * GuidePlan.EASY * maxf(0.0, st.at - _nose - _v))      # down to it early: do not speed up again
		break
	speed_to_be = minf(minf(u, cap), plan.limit_at(_nose) * MS)
	# Behind a cyclist: their speed, two seconds back, until there is room to pass.
	if _rider_gap < 1e8 and not _rider_out: speed_to_be = minf(speed_to_be, sqrt(pow(_rider_v + 0.6, 2.0) + 2.0 * 1.1 * maxf(0.0, _rider_gap - 4.0 - _rider_v * 2.0)))


## The nearest cyclist ahead on our side of the road.
func _behind_rider(f: Dictionary, dt: float) -> void:
	_rider_gap = 1e9
	for r in f.get("riders", NO):
		if r.kind != "cycle" or r.way != "same" or r.ahead < 0.0 or r.gap > 45.0 or absf(r.side) > 4.5 or r.gap > _rider_gap: continue
		_rider_gap = maxf(0.0, r.gap)
		_rider_v = r.v * MS
		_rider_out = r.side < -2.2 and r.gap < 20.0      # they are well to our left: we are passing
		if r.id != _rider_id:
			_rider_id = r.id
			_rider_t = 0.0
	if _rider_gap > 1e8: return
	_rider_t += dt


func _crossed() -> bool: return _coach.detectors._junction().get("crossed", false)


## Does the road ask for a little less speed in the next few seconds, too little for a step of its own? A mirror first all the same.
func _easing() -> bool:
	var at := _nose - GuidePlan.NOSE
	for k in 4: if plan.line.speed(at + _v * (1.0 + k)) < _v - 1.2: return true
	return false


## Is there a line to give way at before this far ahead? Then that comes first.
func _line_before(far: float) -> bool:
	for e in _coach.detectors.events:
		var d := float(e.get("sLine", -1.0)) - _nose
		if d > far: break
		if d > -1.0 and (e.kind == "roundabout" or str(e.get("control", "")) in ["giveway", "stop"]): return true
	return false


# --- Places and stars ----------------------------------------------------------------

func _fault(f: Dictionary) -> void:
	if not on: return
	var at := float(f.get("s", _nose))
	for p in plan.places:
		if at < p.from - 5.0 or at > p.to + 25.0: continue
		if _faults.get(p.id, "") in ["serious", "dangerous"]: continue
		_faults[p.id] = f.severity


func _places() -> void:
	while _place < plan.places.size() and _nose > plan.places[_place].to + 14.0:
		var p: Dictionary = plan.places[_place]
		_place += 1
		var all := 0
		var done := 0
		for i in state.size():
			var st: Dictionary = plan.steps[i]
			if st.place != p.id or not st.scored: continue
			if state[i] == OPEN: _close(i, st, _verdict(st, since[i], _coach.last_frame))
			if state[i] == DONE: done += 1
			if state[i] in [DONE, MISSED]: all += 1
		if all > 0: _give(p.id, done, all)
		if plan.ask.has(p.id) and _shown and not saved().get("asked", {}).has(p.id):
			if not saved().has("asked"): saved().asked = {}
			saved().asked[p.id] = 1            # once, ever
			_tell = plan.ask[p.id]
			_tell_for = 5.0
		if str(p.id).begins_with("turn") or str(p.id).begins_with("round"): _out_t = _t
		# Where to carry on another day: never close to the next place.
		if _place >= plan.places.size() or plan.places[_place].line - p.to > 130.0: saved().at = p.to


## 3 stars: all of it. 2: three quarters. 1: half. A driving fault there leaves at most 1, anything worse none.
static func stars_for(done: int, all: int, fault := "") -> int:
	if fault in ["serious", "dangerous"] or all == 0: return 0
	var k := float(done) / all
	var n := 3 if done == all else 2 if k >= 0.75 else 1 if k >= 0.5 else 0
	return mini(n, 1) if fault == "driving" else n


func _give(id: String, done: int, all: int) -> void:
	var n := stars_for(done, all, _faults.get(id, ""))
	stars[id] = n
	_note("stars %d (%d of %d)" % [n, done, all], id)
	main._note("guide %s: %d stars, %d of %d %s" % [id, n, done, all, _miss.get(id, [])])
	var key := id.get_slice("@", 0) if id.begins_with("moveoff") or id.begins_with("pullup") else id
	var all_saved: Dictionary = saved().places
	var q: Dictionary = all_saved.get(key, {"best": 0, "good": 0})
	q.best = maxi(int(q.best), n)
	q.good = int(q.good) + 1 if n == 3 else 0          # one slip and the help is back
	all_saved[key] = q
	saved().streak = maxi(int(saved().get("streak", 0)), best)
	if n > 0 and _shown and not _coach.exam:
		_pop = 1.6
		_last_stars = n
		if n == 3 and main.rewards._wait <= 0.0:
			main.rewards._wait = Rewards.QUIET
			main.rewards._play(main.rewards._warm, "warm")
	_dash()


## How many good goes in a row at this place.
func good(id: String) -> int: return int(saved().places.get(id, NONE).get("good", 0))


## Seconds a cue is held back here, or -1 = not shown any more.
func fade(id: String) -> float:
	var n := good(id)
	return -1.0 if n >= GONE else LATE if n >= LATER else 0.0


func _dash() -> void:
	var sc: DashScreen = main.cockpit.screen
	if sc == null or _coach.exam or not guided: return
	var id: String = plan.places[_place].id if _place < plan.places.size() else ""
	var all := 0
	var done := 0
	for i in range(_first, mini(_first + 24, state.size())):
		if plan.steps[i].place != id or not plan.steps[i].scored: continue
		all += 1
		if state[i] == DONE: done += 1
	var total := 0
	for k in stars: total += stars[k]
	sc.game = {"stars": total, "of": stars.size() * 3, "streak": streak, "meter": float(done) / maxi(all, 1)}
	main.cockpit.redraw()


# --- What is shown --------------------------------------------------------------------------

## A mirror comes before any braking. True while one is due and there is time for it.
func _mirror_first() -> bool:
	if _v < 6.0 or _t - float(_coach.detectors.seen.get("any", -99.0)) < 3.0: return false
	if _t - _mirror_t > 7.0:
		_mirror_t = _t
		_look_cue.t = _t + GRACE
	return _t - _mirror_t < 1.6


func _choose(f: Dictionary, dt: float) -> Dictionary:
	# People first, then someone coming, then the limit. Said for a moment, then what is to be done.
	for k in f.get("peds", NONE):
		if f.peds[k] in ["waiting", "crossing"]:
			for q in _coach.detectors.events:
				if str(q.id) == k and (q.kind == "turn" or str(q.get("type", "")) == "zebra") and float(q.sLine) - _nose < 45.0 and float(q.sLine) - _nose > -8.0 and str(q.get("control", "")) != "signals":
					if _t - _people_last > 1.0: _people_t = _t
					_people_last = _t
					if _t - _people_t < 2.5: return _look_cue if _mirror_first() else _people
	var m: Dictionary = f.get("meet", NONE)
	var waits: bool = not m.is_empty() and m.priority == "other" and not m.entered and m.dist < 45.0
	if waits and not m.clear and not m.oncoming.is_empty() and not _line_before(m.dist): _meet_t = _t
	if waits and _t - _meet_t < 1.2: return _look_cue if m.dist > _v * 3.5 and _mirror_first() else _meet        # it stays a moment, so it does not blink
	# Highway Code 163: at least 1.5 m, and wait behind when that is not possible. Never told to pass.
	if _rider_gap < 45.0 and not _rider_out and (_rider_t < 5.0 or _rider_t > 9.0 and _rider_t < 12.5):
		if _rider_t < 5.0 and _mirror_first(): return _look_cue
		_rider.words = "Cyclist: hang back" if _rider_t < 5.0 else "To pass: mirrors, 1.5 m"
		return _rider
	var lim := plan.limit_at(_nose)
	_over_for = _over_for + dt if _v / MS > lim + 1.5 and lim > 0 else 0.0
	if _over_for > 0.8:
		_over_cue.words = _limit_words(lim)
		return _over_cue
	for q in _dyn: if q.state == OPEN: return q if fade("moveoff" if _dyn_kind == "off" else "pullup") >= 0.0 else {}
	var pick := {}
	var least := 1e9
	for i in range(_first, mini(_first + 24, state.size())):
		if state[i] != OPEN: continue
		var st: Dictionary = plan.steps[i]
		if st.act == "gear": continue
		var back := fade(st.place)
		if back < 0.0 or _t - since[i] < back: continue
		var left: float = (st.due - _nose) / maxf(_v, 1.0)
		if st.act == "slow": left = 1.6 if _need(st) < 2.2 else 0.0
		elif st.act == "look" and st.at - _nose < 22.0: left = minf(left, 1.5)      # while there is still time to act on it, and to read it
		elif st.act == "signal" and left < 2.0: left = -1.0       # soon too late for it, and it takes no time
		elif st.tag == "lane":            # said once, long enough to read, when no direction is up
			if main.hud.has("turn"): continue
			left = 0.5 if st == cue else 1.7
		elif st.act == "note" or st.act == "off": left += 50.0
		if left < least:
			least = left
			pick = st
	# The one that is up stays up, unless the other cannot wait.
	if cue.has("i") and state[cue.i] == OPEN and not pick.is_empty() and pick != cue and least > 1.0 and cue.act != "note" and _t - _cue_t < 1.5: pick = cue
	if pick.get("act") == "slow" and _need(pick) < 2.6 and _mirror_first(): return _look_cue
	if want_gear == 2 and _last_gear == 1 and _v > 15.0 * MS and _gear_for > 0.3 and _need(pick if pick.get("act") == "slow" else NO_NEED) < 2.0:
		_gear_cue.words = _gear_words(2, 1)
		return _gear_cue
	if not pick.is_empty() and pick.act != "note": return pick
	if want_gear > 0 and _gear_for > 0.5 and main.car.gearbox.gear != want_gear:
		var g := _last_gear
		_gear_cue.words = _gear_words(want_gear, g)
		return _gear_cue
	if not pick.is_empty(): return pick
	# Behind someone slowing down, or no mirror for a long while.
	var last: float = _coach.detectors.seen.get("any", -99.0)
	var faster: bool = _v > _look_v + 4.5 and _v > 10.0          # a good deal faster than at the last look
	var l: Dictionary = f.get("lead", NONE)
	var closing: bool = not l.is_empty() and (l.v < _v / MS - 1.5 and l.gap < _v * 7.0 or l.gap < _v * 1.8) and _v > 6.0
	# On a new road: who is behind now?
	var new_road: bool = _t - _out_t < 5.0 and _t - _out_t > 0.5
	if _v > 4.0 and _t - last > (3.0 if closing or new_road or faster or _easing() else 15.0) or cue.get("id") == "mirror" and _t - last > 0.3 and _t - _cue_t < 4.0:
		if cue.get("id") != "mirror": _look_cue.t = _t + GRACE
		return _look_cue
	if float(_coach.detectors.hold.get("crawl", 0.0)) > 4.0 and _rider_gap > 1e8 and l.is_empty() and speed_to_be < 41.0 * MS:
		_crawl.words = "About %d here" % round_speed_down(speed_to_be)
		return _crawl
	return {}


static func round_speed_down(v: float) -> int: return int(v / MS / 5.0 + 0.4) * 5


var _limit_cache := {}
func _limit_words(lim: int) -> String:
	if not _limit_cache.has(lim): _limit_cache[lim] = "Ease off: limit %d" % lim
	return _limit_cache[lim]


func _gear_words(w: int, g: int) -> String:
	var k := w * 10 + (1 if w > g else 0)
	if not _limit_cache.has(k * 1000): _limit_cache[k * 1000] = ("Up to %s" if w > g and g > 0 else "Down to %s" if g > 0 else "%s gear") % ["1st", "2nd", "3rd", "4th", "5th"][w - 1]
	return _limit_cache[k * 1000]


## The gear to arrive in goes with the slowing: near the line the display makes way for the road, and there is no time to read.
func _with_gear(st: Dictionary) -> String:
	if not main.manual.on(): return st.words
	var g := GuidePlan.gear_down(st.v / MS)
	if g >= _last_gear or not str(st.words).begins_with("Slow to about") and not str(st.words).begins_with("Bend"): return st.words
	var k: int = 100000 + st.i * 10 + g
	if not _limit_cache.has(k): _limit_cache[k] = "%s, then %s" % [str(st.words).replace("Slow to about", "About"), ["1st", "2nd", "3rd", "4th", "5th"][g - 1]]
	return _limit_cache[k]


## Braking still needed for this one, m/s2.
func _need(st: Dictionary) -> float: return maxf(0.0, _v * _v - st.v * st.v) / (2.0 * maxf(st.at - _nose, 1.0))


func _draw_all(f: Dictionary, dt: float) -> void:
	drawn = true
	var was: Variant = cue.get("id")
	var words: Variant = cue.get("words")
	cue = _choose(f, dt)
	if cue.has("i"): _asked[cue.i] = 1
	if cue.get("tag") == "lane":
		_lane_read = _lane_read + dt if cue.id == was else 0.0
		if _lane_read > 2.4: _close(cue.i, cue, SKIPPED)
	if main.panel.visible:
		show.hush()
		_say("", "")
		return
	if cue.get("id") != was or cue.get("words") != words:
		_note("cue", str(cue.get("id", "-")))
		_cue_t = _t
		cue_changed.emit(cue)
		_stalk(cue.side if cue.get("act") == "signal" else 0)
	if not cue.is_empty():
		_say(_with_gear(cue) if cue.act == "slow" and cue.has("i") else cue.words, cue.icon if cue.has("icon") else _icon_of(cue))
		_pop = 0.0
	elif _pop > 0.0: _say(STARS_[_last_stars], "star")
	elif _tell_for > 0.0:
		_say(_tell, "how")
		_tell_for -= dt
	else: _say("", "")
	show.fade_tick(dt)
	var from: float = cue.get("t", since[cue.i] if cue.has("i") else _t) - GRACE if not cue.is_empty() else 0.0
	var zones: Array = cue.get("zones", NO)
	for z in show.rings: show.mirror(z, cue.get("act") == "mirror" and z in zones and not _saw(z, from))
	show.look_to(1, "R" in zones or "shoulder_r" in zones)
	show.look_to(-1, "L" in zones)
	show.follow(dt)
	show.gate_ring(want_gear if want_gear > 0 and main.car.gearbox and main.car.gearbox.gear != want_gear else 1 if cue.get("id") == "now/gear" else 0)
	show.speed_mark(speed_to_be / MS if _dyn_kind != "off" else 0.0)
	# The road: the line to wait at, and where the slowing starts at this speed.
	var line := 1e9
	var see := 1.0
	for e in _coach.detectors.events:
		var at := float(e.get("sLine", -1.0))
		if at < _nose - 0.5: continue
		if at > _nose + 90.0: break
		if e.kind == "roundabout" or str(e.get("control", "")) in ["giveway", "stop"] or e.has("stop_id") and f.get("signals", NONE).get(str(e.stop_id), "green") != "green" or e.kind == "crossing" and f.get("peds", NONE).get(e.id, "none") in ["waiting", "crossing"]:
			line = at
			# Where the stop line is a guess, no spot on the road is shown: the light and the car in front decide.
			if str(e.get("stop_id", "")).contains(GuidePlan.GUESSED_LINE): see = clampf((at - _nose - 25.0) / 10.0, 0.0, 1.0)
			break
	var a := 0.0
	var b := 0.0
	for i in range(_first, mini(_first + 24, state.size())):
		var st: Dictionary = plan.steps[i]
		if st.act != "slow" or state[i] > OPEN or st.v > _v - 1.0 or fade(st.place) < 0.0: continue
		b = st.at
		a = st.at - GuidePlan.brake_room(_v, st.v, _up)
		break
	show.road(_nose - GuidePlan.NOSE, line, a, b, see if _dyn_kind != "off" or _v > 0.5 else 0.6)


## THE one place where words of a cue go to the screen.
func _say(words: String, icon: String) -> void:
	if words == _said and icon == _said_icon: return
	_said = words
	_said_icon = icon
	if words == "": main.hud.drop("guide")
	else: main.hud.show_cue("guide", words, icon, 0.0)


static func _icon_of(st: Dictionary) -> String:
	match st.act:
		"mirror": return "mirror"
		"look": return "look"
		"signal": return "turn-left" if st.side < 0 else "turn-right"
		"slow": return "slow"
		"off": return "tick"
		"note" when st.get("tag") == "lane": return "road"
	return "warn"


func _stalk(side: int) -> void:
	if show: show.stalk_to(side)
	var c: Object = main.rig.controls
	if c == null:
		main.cockpit.glow("stalk", side != 0)
		return
	if side != 0: c.hint = "stalk"
	elif c.hint == "stalk": c.hint = ""


# --- The end ----------------------------------------------------------------------------------

## Finished, or as far as they wanted to go.
func end() -> void:
	if _ended: return
	_ended = true
	_hide()
	_coach.finish_now()


## The place to practise next: fewest stars, the first of them.
func worst() -> Dictionary:
	var out := {}
	for p in plan.places:
		if stars.has(p.id) and stars[p.id] < 3 and (out.is_empty() or stars[p.id] < stars[out.id]): out = p
	return out


const DO := {"mirror": "Mirrors sooner", "mirror_out": "Left mirror before the exit", "signal": "Signal sooner", "signal_out": "Signal left to come off", "slow": "Slow down sooner", "gear": "Lower gear for the turn",
	"look_r": "Look right before the line", "look_l": "Look left before the line", "look": "Look both sides at a zebra", "blind": "Shoulder check, then move"}


func advice(id: String) -> String:
	if _faults.has(id):
		for f in _coach.ledger.faults:
			if str(f.get("place", "")) != "" and _at_place(id, float(f.s)): return TestOver.advice(f)
	for tag in _miss.get(id, []):
		for k in [tag, str(tag).rstrip("0123456789")]: if DO.has(k): return DO[k]
	return "Once more, all of it"


func _at_place(id: String, s: float) -> bool:
	for p in plan.places: if p.id == id: return s > p.from - 5.0 and s < p.to + 25.0
	return false


## True when this drive was a Perfect drive, and its page is up in place of the report.
func finish() -> bool:
	if not guided or not on: return false
	_hide()
	_ended = true
	if _nose > plan.line.L - 120.0: saved().at = 0.0
	if not main._testing(): main._save()
	main.get_tree().create_timer(1.2).timeout.connect(func(): if main.state == main.State.RESULT: page())
	return true


func page() -> void:
	main._hide_caption()
	main.rig.menu_open = true
	main.state = main.State.RESULT
	var total := 0
	for k in stars: total += stars[k]
	var w := worst()
	var c: Dictionary = _coach.ledger.counters()
	var rows := [["Best streak", str(best)], ["Faults", "%d driving, %d serious" % [int(c.driving), int(c.serious) + int(c.dangerous)]]]
	var list := []
	if w.is_empty(): list.append({"id": "guide_all", "title": "Again", "icon": "again", "hero": true})
	else:
		rows.append(["Practise: " + advice(w.id), "", Rewards.GREEN])
		list.append({"id": "guide_again", "title": "Try that junction again", "sub": w.name, "icon": "again", "hero": true})
		list.append({"id": "guide_all", "title": "Whole route", "icon": "road"})
	list.append({"id": "guide_stars:0", "title": "Every star", "icon": "report"})
	list.append(Menus.small("menu", "Menu", "menu"))
	for p in plan.places: if plan.ask.has(p.id) and stars.has(p.id): rows.append([p.name + ": " + str(plan.ask[p.id]).to_lower(), "", CardPanel.DIM])
	rows.append(["Gears, speeds and most lanes are about right, not checked.", "", CardPanel.DIM])
	main.panel.open("%d of %d stars" % [total, stars.size() * 3], "Practice route, not an official one", list, 2, 0, rows, Rewards.GREEN)


func star_page(n: int) -> void:
	var ids := []
	for id in stars: ids.append(id)
	var rows := []
	for id in ids.slice(n * 8, n * 8 + 8):
		var title: String = {"moveoff": "Moving off", "pullup": "Pulling up"}.get(str(id).get_slice("@", 0), "")
		for p in plan.places: if p.id == id: title = p.name
		rows.append([title, "%d of 3" % stars[id], Rewards.GREEN if stars[id] == 3 else null])
	var list := []
	if ids.size() > n * 8 + 8: list.append({"id": "guide_stars:%d" % (n + 1), "title": "More"})
	list.append({"id": "guide_page", "title": "Back"})
	main.panel.open("Every star", "", list, 2, 0, rows)


## Cards of these pages. True when it was one of them.
func chosen(id: String) -> bool:
	if id.begins_with("guide_stars:"):
		star_page(int(id.get_slice(":", 1)))
		return true
	match id:
		"guide": start()
		"guide_all": main.start_level(ROUTE, how())
		"guide_page": page()
		"guide_again":
			var w := worst()
			main.start_level(ROUTE, how(w.line - 230.0 if w.line > 300.0 else 0.0, float(w.to) + 60.0))
		_: return false
	return true
