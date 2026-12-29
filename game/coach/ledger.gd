extends RefCounted
## The examiner's sheet. Detectors report chances and faults; this decides what is written down.
## - One cause is marked once: faults with the same root close together merge, the worst one stays.
## - Nothing is written until the event has finished and settled.
## - 15 driving faults pass, 16 fail. One serious or dangerous fault fails.
## - Repeats: DVSA gives no number, so that rule is a labelled game estimate.

signal marked(f: Dictionary)
signal warned(f: Dictionary)

const RANK := {"driving": 1, "serious": 2, "dangerous": 3}

var marking := {}
var th := {}                      ## threshold name -> number
var heads := {}                   ## heading id -> entry
var faults: Array = []            ## written down
var chances := {}                 ## heading -> {event: true}
var misses := {}                  ## heading -> {event: true}
var notes := {}                   ## text -> {event: place}: said on the results page without being a fault
var unsure := {}                  ## heading -> {event: why}
var warned_for := {}
var repeated := {}
var car := {"kind": "automatic", "help": "", "mine": {}, "changed": false}
var _wait: Array = []             ## reported, not yet judged
var _serial := 0
var words := {}                   ## "event/root" -> what to show for that fault instead of the general words
var dangers := 0                 ## times something dangerous was reported, written down or not
var _hurt := {}                  ## [heading, event] -> root: every fault seen, also one written down under another heading
var _open := {}                   ## event id -> true while it is still going on


func _init() -> void:
	marking = JSON.parse_string(FileAccess.get_file_as_string("res://coach/marking.json"))
	for k in marking.thresholds: th[k] = float(marking.thresholds[k].v)
	for h in marking.headings: heads[h.id] = h


func open(event: String) -> void: _open[event] = true
func close(event: String) -> void: _open.erase(event)


## Which car, and what the learner does in it. Whatever the help did for even part of the drive is not a full manual test.
func set_car(kind: String, help: String, learner: Dictionary, parts: Dictionary) -> void:
	if car.kind != kind:
		car = {"kind": kind, "help": help, "mine": learner.duplicate(), "changed": false}
	else:
		car.changed = true
		for k in car.mine: car.mine[k] = car.mine[k] and learner.get(k, false)
		if help != car.help: car.help = "%s, then %s" % [car.help, help]
	for h in parts:
		var on: bool = parts[h].any(func(p): return learner.get(p, false))
		heads[h].detect = "partly" if on else "no"
		heads[h].why = heads[h].manual if on else "The car does this for you at this help level."


## What this drive cannot say about a test in a manual car.
func not_judged() -> Array:
	var out: Array = []
	var words := {"clutch": "Clutch and stalling", "gears": "Gears", "handbrake": "Handbrake", "start": "Starting the engine"}
	for k in words: if car.kind != "manual" or not car.mine.get(k, false): out.append(words[k])
	return out


## A chance to show this skill. Counted once per event.
func chance(heading: String, event: String) -> void:
	if not chances.has(heading): chances[heading] = {}
	chances[heading][event] = true


func note(text: String, place: String, event: String) -> void:
	if not notes.has(text): notes[text] = {}
	notes[text][event] = place


## We could not see well enough to judge. Never a fault, and not a chance either.
func couldnt_tell(heading: String, event: String, why: String) -> void:
	if misses.get(heading, {}).has(event): return
	if not unsure.has(heading): unsure[heading] = {}
	unsure[heading][event] = why
	if chances.has(heading): chances[heading].erase(event)


## doubt: why we cannot be certain it was the learner's fault. It is still written down, but it never ends a test,
## and on its own it makes the result "not sure", not a fail.
## at: {t, s, x, y, place}. root says what caused it: the same root near the same time is one fault.
func report(heading: String, kind: String, severity: String, event: String, root: String, at: Dictionary, why := "", doubt := "") -> void:
	assert(heads.has(heading) and heads[heading].detect != "no" and heads[heading].kinds.has(kind), "unknown fault %s/%s" % [heading, kind])
	if severity == "dangerous": dangers += 1
	chance(heading, event)
	_hurt[[heading, event]] = root
	for w in _wait:
		if w.root == root and (w.event == event or absf(at.t - w.t) < th.merge or absf(at.t - w.last) < th.merge):
			w.last = at.t
			if doubt != "" and w.get("sure", true) and w.severity != "driving": return      # a certain one is never made doubtful
			if RANK[severity] > RANK[w.severity]:
				w.merge({"heading": heading, "kind": kind, "severity": severity, "why": why, "doubt": doubt, "sure": doubt == ""}, true)
			elif severity == w.severity and doubt == "": w.merge({"doubt": "", "sure": true}, true)
			return
	# Already written: a continuing cause is not marked again, but it may turn out worse.
	for f in faults:
		if f.root == root and not f.estimate and (f.event == event or at.t - f.last < th.merge):
			f.last = at.t
			if doubt != "" and f.get("sure", true) and f.severity != "driving": return
			if severity == f.severity and doubt == "": f.merge({"doubt": "", "sure": true}, true)
			if RANK[severity] > RANK[f.severity]:
				faults.erase(f)
				_uncount(f)
				_wait.append(_make(heading, kind, severity, event, root, at, why, doubt))
			return
	_wait.append(_make(heading, kind, severity, event, root, at, why, doubt))


func _make(heading: String, kind: String, severity: String, event: String, root: String, at: Dictionary, why: String, doubt := "") -> Dictionary:
	var f := {"heading": heading, "kind": kind, "severity": severity, "event": event, "root": root, "why": why, "estimate": false, "last": at.t, "doubt": doubt, "sure": doubt == ""}
	f.merge(at)
	return f


func tick(t: float) -> void:
	for w in _wait.duplicate():
		if _open.has(w.event) or t - w.last < th.settle: continue
		_wait.erase(w)
		_write(w)


## Nobody was driving since then: what began there is taken back. Older ones stay, they were the learner's.
func forget(since: float) -> void:
	for w in _wait.duplicate():
		if w.t < since: continue
		_wait.erase(w)
		_heal(w)
		couldnt_tell(w.heading, w.event, "Nobody was driving.")


## Not a fault after all, if it has not been written down yet. Something that put another car in danger stays.
func take_back(event: String, root: String) -> void:
	for w in _wait.duplicate(): if w.event == event and w.root == root and w.severity == "driving": _wait.erase(w); _heal(w)


func _heal(w: Dictionary) -> void:
	for k in _hurt.keys(): if k[1] == w.event and _hurt[k] == w.root: _hurt.erase(k)


## For a page with ticks: what was really judged at this junction or roundabout, each once, in the order as taught.
## [{id, name, ok}]. ok = nothing wrong was seen in it. A thing that never came up, or could not be judged, is NOT in the list:
## leave it out on the page too, never show it as a tick or as a cross. The way out ("ring:out") belongs to "ring".
const CHECKS := {"mirrors": ["Mirrors", ["mirrors_signal", "mirrors_direction", "mirrors_speed"]], "signals": ["Signals", ["signals_necessary", "signals_correctly", "signals_timed"]],
	"speed": ["Speed", ["junction_speed"]], "look": ["Look and gap", ["junction_obs"]], "lane": ["Lane", ["position_lane"]], "go": ["No waiting too long", ["progress_hesitation"]]}
func checks(event: String) -> Array:
	var out: Array = []
	for id in CHECKS:
		var seen := false
		var ok := true
		for h in CHECKS[id][1]:
			for e in [event, event + ":out"]:
				if chances.get(h, {}).has(e): seen = true
				if _hurt.has([h, e]): seen = true; ok = false
		if seen: out.append({"id": id, "name": CHECKS[id][0], "ok": ok})
	return out


func finish() -> void:
	_open.clear()
	for w in _wait.duplicate():
		_wait.erase(w)
		_write(w)


func _uncount(f: Dictionary) -> void:
	if misses.has(f.heading): misses[f.heading].erase(f.event)


func _write(f: Dictionary) -> void:
	var kind: Dictionary = heads[f.heading].kinds[f.kind]
	_serial += 1
	f.id = "f%d" % _serial
	f.name = heads[f.heading].name
	f.say = kind.say
	f.show = words.get("%s/%s" % [f.event, f.root], kind.show)
	f.retry_s = maxf(0.0, float(f.get("s", 0.0)) - 200.0)
	faults.append(f)
	if not misses.has(f.heading): misses[f.heading] = {}
	misses[f.heading][f.event] = true
	marked.emit(f)
	_repeat(f)


func _repeat(f: Dictionary) -> void:
	var h: String = f.heading
	var m := 0
	for g in faults: if g.heading == h and g.severity == "driving" and not g.estimate: m += 1
	var n: int = maxi(chances.get(h, {}).size(), m)
	if f.severity != "driving": return
	if m >= int(th.repeat_serious) and float(m) / n >= th.repeat_share and not repeated.has(h):
		repeated[h] = {"missed": m, "of": n}
		var r := f.duplicate()
		r.merge({"severity": "serious", "estimate": true, "sure": false, "doubt": "Repeats are a game estimate.", "root": "repeat:" + h, "id": "f%d" % (_serial + 1000),
			"why": "Missed %d of %d. Game estimate: DVSA gives no fixed number for repeats." % [m, n],
			"say": "That keeps happening. It could be serious.", "show": "Repeated: could be serious"}, true)
		faults.append(r)
		marked.emit(r)
	elif m == int(th.repeat_warn) and not warned_for.has(h):
		warned_for[h] = true
		warned.emit(f)


func count(severity: String) -> int:
	var n := 0
	for f in faults: if f.severity == severity: n += 1
	return n


## Serious or dangerous, and not certain that it was the learner. Repeats are a rule of the game and counted apart.
func doubtful() -> Array: return faults.filter(func(f): return f.severity != "driving" and not f.estimate and not f.get("sure", true))


## The first fault that is certain and bad enough to end a test. {} for none.
func ends_test() -> Dictionary:
	for f in faults: if f.severity != "driving" and f.get("sure", true) and not f.estimate: return f
	return {}


## "pass", "fail", or "unsure" when nothing but doubtful faults stands against a pass.
func verdict() -> String:
	if passed(): return "pass"
	var bad := faults.filter(func(f): return f.severity != "driving")
	return "unsure" if count("driving") <= int(th.pass_max) and doubtful().size() == bad.size() else "fail"


func counters() -> Dictionary:
	return {"driving": count("driving"), "serious": count("serious"), "dangerous": count("dangerous"), "unsure": doubtful().size(), "last": faults[-1].show if faults else ""}


func passed() -> bool:
	return count("driving") <= int(th.pass_max) and count("serious") == 0 and count("dangerous") == 0


## Anything written down, or about to be, for this event or since this time?
func trouble(event: String, since: float) -> bool:
	for g in faults + _wait:
		if not g.estimate and (g.event == event or g.event == event + ":out" or g.t >= since): return true
	return false


func missed(event: String, root: String) -> bool:
	for g in faults + _wait: if g.event == event and g.root == root: return true
	return false


## Everything the results page needs.
func result() -> Dictionary:
	var c := counters()
	var by := []
	var no := []
	var maybe := []
	for h in marking.headings:
		if h.detect == "no":
			no.append({"name": h.name, "why": h.why})
			continue
		var n: int = chances.get(h.id, {}).size()
		var m: int = misses.get(h.id, {}).size()
		var u: int = unsure.get(h.id, {}).size()
		if n > 0 or m > 0: by.append({"id": h.id, "name": h.name, "chances": n, "missed": m, "unsure": u, "detect": h.detect})
		elif u > 0: maybe.append({"name": h.name, "why": unsure[h.id].values()[0]})
		else: maybe.append({"name": h.name, "why": "It did not come up on this drive."})
	var order := faults.duplicate()
	order.sort_custom(func(a, b): return RANK[a.severity] > RANK[b.severity] if a.severity != b.severity else a.t < b.t)
	var ok := passed()
	var why := "Pass: no serious faults, %d driving faults." % c.driving
	if c.dangerous > 0: why = "Fail: a dangerous fault."
	elif c.serious > 0: why = "Fail: a serious fault."
	elif c.driving > int(th.pass_max): why = "Fail: %d driving faults. The limit is 15." % c.driving
	if verdict() == "unsure": why = "Not sure: we cannot tell if a serious fault was yours."
	var best := ""
	var top := 0
	for b in by:
		if b.missed == 0 and b.unsure == 0 and b.chances > top:
			top = b.chances
			best = b.name
	var left := not_judged()
	var full: bool = left.is_empty() and car.help == "real"
	var drove := "Manual car, no help" if full else "Automatic car" if car.kind != "manual" else "Manual car, with help"
	if not full: why += " Not a full manual test."
	var said := []
	for k in notes:
		var at := []
		for p in notes[k].values(): if p != "" and p not in at: at.append(p)
		said.append({"text": k, "places": at})
	return {"notes": said, "car": car.kind, "help": car.help, "drove": drove, "full_manual": full, "not_judged": left, "car_note": "" if full else "The clutch was made easier." if left.is_empty() else "Not judged: %s." % ", ".join(left).to_lower(),
		"passed": ok, "verdict": verdict(), "doubt": str(doubtful()[0].doubt) if verdict() == "unsure" else "", "why": why, "driving": c.driving, "serious": c.serious, "dangerous": c.dangerous,
		"score": clampi(100 - c.driving * 3 - c.serious * 30 - c.dangerous * 50, 0, 100), "stars": 0 if not ok else 3 if c.driving <= 4 else 2 if c.driving <= 9 else 1,
		"good": ("Strongest: " + best) if best != "" else "You finished the drive.", "fix": order[0].say if order else "Nothing to fix. Do it again.",
		"faults": faults.duplicate(true), "worst_first": order.map(func(f): return f.id), "headings": by, "not_tested": no, "couldnt_tell": maybe,
		"repeats": repeated.duplicate(true), "note": marking.note, "repeat_note": marking.repeat_note}


func save_state() -> Dictionary:
	return {"faults": faults, "chances": chances, "misses": misses, "unsure": unsure, "notes": notes, "warned": warned_for, "repeated": repeated, "wait": _wait, "serial": _serial, "car": car}.duplicate(true)


func load_state(d: Dictionary) -> void:
	d = d.duplicate(true)
	faults = d.faults; chances = d.chances; misses = d.misses; unsure = d.unsure; notes = d.get("notes", {})
	car = d.get("car", car)
	warned_for = d.warned; repeated = d.repeated; _wait = d.wait; _serial = int(d.serial)
