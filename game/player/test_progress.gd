class_name TestProgress
extends Node
## How much of the test is left. Draws nothing: `changed` carries it to whatever shows it. Distance is the real route; the marks are what the
## examiner has really planned for this drive; the minutes are worked out from the road that is left.
## The bar never goes back, except when the learner chooses to go back. Only a finished route fills it.
## An emergency stop is never shown: about 1 test in 7 has one, and nobody says at the start whether this one does.
## (The examiner still pulls you over and explains it first. Only the moment of the signal is a surprise: DT1 6.32.)

## {at: 0 to 1, minutes, words, band: [from, to] by sat-nav or [], marks: [[kind, 0 to 1, state]]}. Empty: show nothing.
signal changed(d: Dictionary)

const PACE := 1.12               ## careful drives took this much longer than the plan speeds, with waits
const TRUST := 240.0             ## seconds of the learner's own driving before their pace counts half
const SLOWED := 0.6              ## someone in front below this share of the plan speed is holding us up
const BEHIND := 2500.0           ## metres: nobody is expected to stay behind the same one for longer than this
const RISE := 45.0               ## held up longer than planned: one minute more at a time, and never sooner than this
const STOP_SECS := {"normal_stop": 30.0, "manoeuvre": 75.0, "emergency": 45.0}
const CELL := 5.0
const LEAP := 60.0               ## a jump further than this must last before it is believed
const SHOW_AT := 700.0           ## the examiner asks "show me" from here on

var main: Node
var marks: Array = []            ## {id, kind, at, state}: todo, now, done or gone (not going to happen)
var fraction := 0.0
var minutes := -1
var _rose := 0.0                 ## seconds since a minute was last added
var words := ""
var length := 0.0
var _coach: Node
var _left := PackedFloat32Array()      ## plan seconds from each cell to the end
var _s := -1.0
var _from := 0.0
var _spent := 0.0
var _planned := 0.0
var _far := 0.0
var _behind := 0.0               ## metres driven behind the slow one in front, and their speed in m/s
var _slow := 0.0
var _free := 0.0                 ## seconds since then
var _wait := 0.0
var _shown := 0


func _init(p_main: Node = null) -> void: main = p_main


## Call after coach.start(). saved: from a test that was carried on.
func begin(coach: Node, saved := {}) -> void:
	_coach = coach if coach and "examiner" in coach and coach.examiner and "events" in coach.examiner else null
	marks = []
	fraction = 0.0
	minutes = -1
	_rose = 0.0
	words = ""
	_s = -1.0
	_spent = 0.0
	_planned = 0.0
	_far = 0.0
	_behind = 0.0
	_shown = -1
	if _coach == null or not "route_line" in main.world:
		_coach = null
		_tell()
		return
	var ex: RefCounted = _coach.examiner
	length = ex.length
	_plan()
	_from = float(main.level.get("from_s", 0.0))
	_s = _from
	fraction = clampf(maxf(_from / length, float(saved.get("fraction", 0.0))), 0.0, 0.99)
	_spent = float(saved.get("spent", 0.0))
	_planned = float(saved.get("planned", 0.0))
	if not saved.is_empty(): _s = float(saved.get("s", _s))
	if ex._show_state != "skip": marks.append({"id": "show", "kind": "show", "at": SHOW_AT / length, "state": "todo"})
	for e in ex.events:
		if e.kind in ["normal_stop", "manoeuvre"]: marks.append({"id": str(e.id), "kind": e.kind, "s": float(e.s), "at": float(e.s) / length, "state": "todo"})
	marks.append({"id": "end", "kind": "end", "at": 1.0, "state": "todo"})
	# Something half done when the test was saved is not asked for again.
	for m in marks: if saved.get("marks", {}).get(m.id, "") in ["now", "gone"]: m.state = "gone"
	_update()


func state() -> Dictionary:
	var st := {}
	for m in marks: st[m.id] = m.state
	return {"fraction": fraction, "spent": _spent, "planned": _planned, "s": _s, "marks": st}


## Looks once more, when nothing moves any longer.
func look() -> void: _update()


func whole() -> bool: return fraction >= 1.0


func _plan() -> void:
	var line: DriveLine = main.world.route_line
	var n := ceili(length / CELL) + 1
	_left.resize(n)
	_left[n - 1] = 0.0
	for i in range(n - 2, -1, -1): _left[i] = _left[i + 1] + CELL / maxf(line.speed(i * CELL), 1.5)


func plan_left(s: float) -> float: return _left[clampi(int(s / CELL), 0, _left.size() - 1)]


## This learner's pace against the plan. Starts at the measured one, and moves to their own as they drive.
func pace() -> float: return clampf((TRUST * PACE + _spent) / (TRUST + _planned), 0.8, 2.0)


func _physics_process(dt: float) -> void:
	if _coach == null or not _coach.running or not main.car.enabled: return
	var ex: RefCounted = _coach.examiner
	if ex.phase == "drive" and not _held() and ex._man.is_empty() and _coach.detectors.stopping.is_empty() and not _coach.detectors.parked: _spent += dt
	var s := float(_coach.last_frame.get("s", -1.0))
	if s >= 0.0:
		# Off the route it holds still. A leap may be the wrong road for a moment.
		if absf(s - _s) < LEAP: _go_to(s, true)
		else:
			_far += dt
			if _far > 2.0: _go_to(s, false)
	if _held():
		_free = 0.0
		var v := maxf(float(_coach.last_frame.lead.v) * 0.44704, 2.0)
		_slow = v if _behind <= 0.0 else lerpf(_slow, v, minf(1.0, dt * 0.2))
		_behind += absf(float(_coach.last_frame.get("v", 0.0))) * dt
	else:
		_free += dt
		if _free > 8.0: _behind = 0.0
	_wait -= dt
	_rose += dt
	if _wait <= 0.0 or ex.phase == "done":
		_wait = 0.25
		_update()


## Stuck behind something slow, like a bicycle. That time is gone, but it says nothing about the road that is left.
func _held() -> bool:
	var f: Dictionary = _coach.last_frame
	var lead: Dictionary = f.get("lead", {})
	if lead.is_empty() or _s < 0.0: return false
	return float(lead.v) * 0.44704 < main.world.route_line.speed(_s) * SLOWED and float(lead.gap) < 10.0 + absf(float(f.get("v", 0.0))) * 3.0


## Behind someone slow: likely for about as long again as it has been already. The seconds that costs.
func _held_up() -> float:
	if _behind <= 0.0: return 0.0
	var far := minf(minf(_behind, BEHIND), length - _s)
	return maxf(0.0, far / _slow - (plan_left(_s) - plan_left(_s + far)) * pace())


func _go_to(s: float, driven: bool) -> void:
	_far = 0.0
	if driven and not _held(): _planned += maxf(0.0, plan_left(_s) - plan_left(s))
	_s = s


func _update() -> void:
	if _coach == null: return
	var ex: RefCounted = _coach.examiner
	for m in marks: m.state = _state(m, ex)
	if ex.phase == "done":
		# Ended early: the bar stays where it got to.
		if _s > length - 75.0:
			fraction = 1.0
			for m in marks: if m.kind == "end": m.state = "done"
			words = "Finished"
		else: words = "Ended here"
	else:
		fraction = maxf(fraction, clampf(_s / length, 0.0, 0.99))
		var secs := plan_left(_s) * pace() + _held_up()
		for e in ex.events:
			if STOP_SECS.has(e.kind) and not ex._said.has(e.id) and float(e.s) > _s - 40.0 and (e.kind != "emergency" or ex.use_emergency): secs += STOP_SECS[e.kind]
		var m := secs / 60.0
		if minutes < 0 or m < minutes - 0.7: minutes = roundi(m)
		elif m > minutes + 0.7 and _rose >= RISE:
			minutes += 1
			_rose = 0.0
		words = "Nearly there" if minutes < 1 else "About %d min left" % minutes
	_tell()


func _state(m: Dictionary, ex: RefCounted) -> String:
	if m.state in ["done", "gone"]: return m.state
	match m.kind:
		"show": return {"asked": "now", "done": "done", "skip": "gone"}.get(ex._show_state, "todo")
		"end": return "todo"
	var said := int(ex._said.get(m.id, 0))
	if said == 9: return "gone"
	if said == 0: return "gone" if _s > m.s + 40.0 else "todo"
	if m.kind == "normal_stop": return "now" if not ex._stop.is_empty() else "done"
	if not ex._man.is_empty(): return "now"
	return "gone" if ex.last.begins_with("Never mind") or ex.out.any(func(x): return x.begins_with("Never mind")) else "done"


## The stretch driven by the sat-nav: from the stop on the left to 700 m from the end. Empty if it will not happen.
func band() -> Array:
	if _coach == null: return []
	for m in marks:
		if m.kind == "normal_stop" and (m.state != "gone" or _coach.examiner._said.has("independent")): return [m.at, maxf(m.at, 1.0 - 700.0 / length)]
	return []


func data() -> Dictionary:
	if _coach == null: return {}
	return {"at": floorf(fraction * 200.0) / 200.0, "minutes": minutes, "words": words, "band": band(), "marks": marks.map(func(m): return [m.kind, m.at, m.state])}


func _tell() -> void:
	var d := data()
	if d.hash() == _shown: return
	_shown = d.hash()
	changed.emit(d)
