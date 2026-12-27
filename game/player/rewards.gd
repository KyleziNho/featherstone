class_name Rewards
extends Node
## Sounds and buzzes for good driving, what the display in the windscreen should say, and the first page of the report.
## The examiner decides (its `good` signal, from the same test as the marking); this only shows it.
## With Guidance off, and in a mock test, it is silent. The coach keeps the totals in `goods` either way.

signal praised(words: String, icon: String, kind: String)       ## show for about PraisePop.SHOW seconds, until praise_over
signal praise_over
signal faulted(words: String, severity: String, sure: bool)     ## practice only. sure = false: may not have been the learner

const GREEN := Color(0.50, 0.95, 0.65)
const QUIET := 2.0               ## seconds between chimes, so they do not become noise
const EVERYDAY := ["mirror", "junction", "blind_spot", "look_round", "gear_change"]      ## a chime at once; words only now and then

var main: Node
var helped := false              ## only from a test saved by an older game, which let help on in a test: the result says so
var paused := false              ## a fault pauses the streak, the next clean junction carries it on
var glance := Glance.new()       ## for the log and for which hand to buzz, never to judge
var _coach: Node
var _chimes: Array = []
var _warm: Array = []
var _last := {}
var _wait := 0.0
var pop := PraisePop.new()
var moments := GoodMoments.new()
var progress: TestProgress
var _t := -99.0
var _rng := RandomNumberGenerator.new()


func setup(p_main: Node) -> void:
	main = p_main
	process_physics_priority = -5         # knows where the head is before the examiner judges this moment
	_rng.randomize()
	pop.allowed = on
	pop.busy = _busy
	pop.during = _during
	pop.popped.connect(_popped)
	pop.over.connect(praise_over.emit)
	progress = TestProgress.new(main)
	for c in [pop, moments, progress]: add_child(c)
	for n in [[659.3, 880.0], [587.3, 784.0], [698.5, 932.3], [784.0, 1046.5]]: _chimes.append(_player(_notes(n, 0.10, 0.42, 9.0), -23.0))
	for n in [[392.0, 493.9, 587.3], [349.2, 440.0, 523.3], [440.0, 554.4, 659.3]]: _warm.append(_player(_notes(n, 0.05, 1.0, 4.5), -21.0))
	glance.left_zone.connect(func(z: String, secs: float): if secs > 0.05: main._note("glance %s %.2f s" % [z, secs], true))


## Call after coach.start(). saved: from a test that was carried on.
func begin(coach: Node, saved := {}) -> void:
	_coach = coach if coach and "goods" in coach else null
	paused = saved.get("paused", false)
	helped = saved.get("helped", false)
	glance.clear()
	_t = -99.0
	pop.clear()
	moments.begin(_coach)
	progress.begin(_coach, saved.get("progress", {}))
	if _coach:
		if not _coach.good.is_connected(_good): _coach.good.connect(_good)
		if not _coach.fault.is_connected(_fault): _coach.fault.connect(_fault)


func on() -> bool: return is_instance_valid(_coach) and main.help_on()


func state() -> Dictionary: return {"paused": paused, "helped": helped, "progress": progress.state()}


## Junctions and roundabouts with nothing marked, by the examiner's own count.
func streak() -> int:
	return int(_coach.goods.get("clean_junction", 0)) + int(_coach.goods.get("clean_roundabout", 0)) if is_instance_valid(_coach) else 0


func _fault(f: Dictionary) -> void:
	if on(): faulted.emit(str(f.get("show", "")), str(f.get("severity", "")), bool(f.get("sure", true)))
	paused = true                # what was earned stays
	pop.fault()


func _physics_process(dt: float) -> void:
	if not is_instance_valid(_coach) or not main.car.enabled: return
	_t += dt
	var z: String = main.car.look_target
	if main.car.look_ok: glance.update(_t, dt, [z] if z != "" else [])
	else: glance.clear()


func _process(dt: float) -> void:
	_wait -= dt
	if is_instance_valid(_coach) and main.car.enabled: pop.tick(dt)


func _good(kind: String, id: String) -> void:
	main._note("good %s %s" % [kind, id])
	if kind.begins_with("clean_"): paused = false
	if kind in EVERYDAY: _chime(kind)
	# The lane could not be judged there, so do not praise the whole roundabout.
	if not (kind == "clean_roundabout" and _coach.ledger.unsure.get("position_lane", {}).has(id)): pop.offer(kind, id)


## Praise waits until the junction or the manoeuvre is behind them.
func _during() -> bool:
	var ex: RefCounted = _coach.examiner
	var det: RefCounted = _coach.detectors
	return det.act.values().any(func(j): return j.t60 >= 0.0) or not det.man.is_empty() or (ex and not ex._man.is_empty())


## Not while the examiner is speaking, something is happening, or a fault may be on its way.
func _busy() -> bool:
	if main._cap_left > 0.0 or main.panel.visible: return true
	var ex: RefCounted = _coach.examiner
	if ex and (not ex.out.is_empty() or ex._quiet > 0.0): return true
	var det: RefCounted = _coach.detectors
	return det.t - det._haz_t < 2.0 or not det.estop.is_empty() or not det._conf.is_empty() or det.t - det._meet_t < 1.0 or not _coach.ledger._wait.is_empty()


## The mirror or shoulder looked at last, only to know which hand to buzz.
func side_of(kind: String) -> String:
	var side := ""
	var latest := _t - 8.0
	for z in (["shoulder_l", "shoulder_r"] if kind == "blind_spot" else ["left", "rear", "right"]):
		var v := glance.find(z, latest, _t)
		if v.is_empty(): continue
		latest = v.to
		side = {"shoulder_l": "left", "shoulder_r": "right"}.get(z, z)
	return side


func _chime(kind: String) -> void:
	if not on() or _wait > 0.0: return
	_wait = QUIET
	_play(_chimes, "chime")
	var side := side_of(kind) if kind in ["mirror", "blind_spot"] else ""
	if side in ["left", "right"]: main.rig.pulse(0 if side == "left" else 1, 160.0, 0.25, 0.04)
	else: main.rig.pulse_both(160.0, 0.18, 0.03)
	if not main.rig.active: main._pad_rumble(0.12, 0.05)


func _popped(kind: String, icon: String, words: String) -> void:
	main._note("pop %s: %s" % [kind, words])
	if kind not in EVERYDAY:
		_wait = QUIET
		_play(_warm, "warm")
		if not main.rig.active: main._pad_rumble(0.12, 0.05)
		else: main.rig.pulse_both(160.0, 0.18, 0.03)
	praised.emit(words, icon, kind)


# --- Sound -----------------------------------------------------------

func _player(w: AudioStreamWAV, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = w
	p.volume_db = db
	add_child(p)
	return p


static func _notes(notes: Array, gap: float, secs: float, fall: float) -> AudioStreamWAV:
	var s := PackedFloat32Array()
	s.resize(int(CarAudio.RATE * secs))
	for i in s.size():
		var t := float(i) / CarAudio.RATE
		for k in notes.size():
			var u := t - k * gap
			if u > 0.0: s[i] += (sin(TAU * notes[k] * u) + 0.25 * sin(TAU * notes[k] * 2.0 * u)) * minf(u / 0.008, 1.0) * exp(-u * fall) * 0.25
		s[i] *= minf((secs - t) / 0.05, 1.0)
	return CarAudio._wav(s, false)


## A different one each time, a little higher or lower.
func _play(list: Array, kind: String) -> void:
	var i := _rng.randi_range(0, list.size() - 1)
	if i == _last.get(kind, -1): i = (i + 1) % list.size()
	_last[kind] = i
	list[i].pitch_scale = _rng.randf_range(0.98, 1.02)
	list[i].play()


# --- First page of the report ----------------------------------------------------

## What went well, best first, from the examiner's own totals. Never speed.
static func good_things(r: Dictionary) -> Array:
	var w: Dictionary = r.get("goods", {})
	var out := []
	for q in [["clean_roundabout", "%d clean roundabout%s"], ["clean_junction", "%d clean junction%s"], ["lane", "Right lane at %d roundabout%s"], ["corner", "%d bend%s at a good speed"], ["slowed", "Slowed in good time, %d time%s"], ["gave_way", "Gave way well, %d time%s"], ["rider", "Gave %d rider%s room"], ["hazard", "%d hazard%s spotted in time"],
			["hill_start", "%d good hill start%s"], ["gear_change", "%d smooth gear change%s"], ["blind_spot", "%d blind spot check%s"], ["junction", "Looked properly at %d junction%s"], ["mirror", "%d mirror check%s in time"], ["look_round", "Looked round before reversing"]]:
		var n := int(w.get(q[0], 0))
		if n > 0: out.append(q[1] % [n, "" if n == 1 else "s"] if "%" in q[1] else q[1])
	if out.is_empty():
		var best := {}
		for h in r.get("headings", []):
			if h.get("detect") != "yes" or h.missed > 0 or h.get("unsure", 0) > 0 or h.id in ["speed", "junction_speed", "progress_speed"]: continue
			if best.is_empty() or h.chances > best.chances: best = h
		if not best.is_empty(): out.append("No faults: " + str(best.name).to_lower())
	return out

## A pass is only a pass if the report says which car it was and what was not judged.
static func passed(r: Dictionary) -> bool: return r.get("passed", false) and str(r.get("drove", "")) != "" and r.has("car_note")


static func verdict(r: Dictionary) -> String:
	if r.get("verdict", "") == "unfinished": return "Not finished"
	if passed(r): return "Pass"
	if r.get("passed", false): return "Not a full result"
	return "Not sure" if r.get("verdict", "") == "unsure" else "Fail"


## The two lines under the result: the count, then the one thing to work on. worst: the first of the faults, or {}.
## What was not judged is said here only when it changes the result: a pass without the clutch is not a manual pass.
static func lines(r: Dictionary, worst: Dictionary) -> Array:
	if r.get("verdict", "") == "unfinished":
		var far: Array = r.get("km", [])
		return (["%.1f of %.1f km" % far] if far.size() == 2 else []) + [_so_far(r)]
	var out := [_count(r) if verdict(r) != "Not sure" else "One fault we are not sure of"]
	var but := changes(r)
	if but != "": out[0] += ". " + but
	var show := str(worst.get("show", worst.get("name", "")))
	if show != "": out.append("Work on: " + show.left(1).to_lower() + show.substr(1))
	elif passed(r) and good_things(r) != []: out.append(good_things(r)[0])
	return out


static func _so_far(r: Dictionary) -> String:
	var bad := [int(r.get("serious", 0)), int(r.get("dangerous", 0))]
	var n: int = int(r.get("driving", 0)) + bad[0] + bad[1]
	if n == 0: return "No faults so far"
	return ("1 fault so far" if n == 1 else "%d faults so far" % n) + (", %d serious" % bad[0] if bad[0] else "") + (", %d dangerous" % bad[1] if bad[1] else "")


static func _count(r: Dictionary) -> String:
	var out := []
	for k in ["dangerous", "serious"]: if int(r.get(k, 0)) > 0: out.append("%d %s" % [int(r[k]), k])
	var n := int(r.get("driving", 0))
	if n > 0: out.append("%d driving" % n)
	if out.is_empty(): return "No faults"
	return ", ".join(out) + (" fault" if out.size() == 1 and out[0].begins_with("1 ") else " faults")


## Why this pass is less than a pass in a real manual test, in three words. "" when it is not, or when it is no pass anyway.
static func changes(r: Dictionary) -> String:
	if not r.get("passed", false): return ""
	if str(r.get("drove", "")) == "" or not r.has("car_note"): return "Car not recorded"
	if r.get("with_help", false): return "Guidance was on"
	if str(r.drove).begins_with("Automatic"): return "Automatic car"
	var note := str(r.car_note).to_lower()
	return "" if note == "" else "Clutch not marked" if "clutch" in note and note.begins_with("not judged") else "Clutch made easier" if "clutch" in note else "Not all marked"


## Small, under the list of faults: everything this marking leaves out, and one thing it could not check on this drive.
static func left_out(r: Dictionary) -> String:
	var out := "Not every fault is checked."
	var note := str(r.get("car_note", ""))
	if note.begins_with("Not judged: "): note = "Not marked: " + note.trim_prefix("Not judged: ")
	if note != "": out += " " + note
	var notes: Array = r.get("notes", [])
	return out if notes.is_empty() else "%s\n%s" % [out, str(notes[0].text).get_slice(". ", 0).trim_suffix(".") + "."]


static func _wrapped(text: String, tone: Color) -> Array:
	var rows := []
	var line := ""
	for word in text.split(" ", false):
		if line.length() + word.length() > 56:
			rows.append([line, "", tone])
			line = "   "
		line += ("" if line.strip_edges() == "" else " ") + word
	if line.strip_edges() != "": rows.append([line, "", tone])
	return rows
