extends Node
## Short gear lessons. Waits for each thing to be DONE, then gives the next. Same signals as the
## parking lessons, so main.gd runs both the same way.
## What is taught, and from where:
##  - clutch down before the car stops; no rolling on with the clutch down: DVSA DT1 annex 6, Highway Code 122
##  - find the bite to move off, no rolling back, no repeated stalls: gov.uk "Understanding your driving test result"
##  - after a stall, do not start in gear with the clutch up: DT1 annex 6 (precautions)
##  - slow first, then the gear that suits the speed: general teaching. The mph numbers are ours, "about".

signal say(text: String)          ## not used: a step is shown and spoken, never captioned
signal tell(text: String)         ## aloud only: the step, and once the why
signal finished(result: Dictionary)
signal lesson(d: Dictionary)      ## {icon, main, next}, at most four words each
signal moved

const ORDER := ["drill", "move", "hill", "stop", "roundabout", "bend", "gears", "bite", "restart"]
const TITLES := {"drill": "One-minute gear drill", "move": "Moving off", "hill": "Hill start", "stop": "Stopping", "roundabout": "Gears for roundabouts", "bend": "Gears for bends",
	"gears": "1, 2, 3 and back", "bite": "Find the bite", "restart": "After a stall"}
const NEEDS_CLUTCH := ["bite", "restart"]
const TURNS := {"drill": 1, "move": 3, "hill": 3, "stop": 2, "roundabout": 3, "bend": 1, "gears": 2, "bite": 4, "restart": 1}

var in_vr := false
var mode := ""
var car: Node3D
var gb: Node
var world: Node
var id := ""
var steps: Array = []
var k := -1
var t := 0.0                    ## s on this step
var held := 0.0
var turn := 0
var stalls := 0
var tips: Array[String] = []
var clean_turns := 0
var _slip := false              ## something to fix in this turn
var _back := 0.0
var _coast := 0.0
var _seen := {}
var _other := false
var _sent := false
var _entry := 0.0
var _bend := Vector2.ZERO
var _done := true
var _s := 0.0
var _calls: Array = []           ## drill: [asked, got, seconds]
var _call := 0
var _left := 0.0
var _pause := 0.0
var _word := ""
var _wait_out := false
var _rng := RandomNumberGenerator.new()
var _waited := false


func start(level: Dictionary, p_car: Node3D, p_world: Node) -> void:
	car = p_car; world = p_world; gb = car.gearbox
	id = str(level.id).trim_prefix("gears-")
	if gb == null:
		finished.emit({"good": "Choose the manual car first", "fix": "Options, Car", "mode": mode})
		return
	for pair in [[gb.stalled, _stalled], [gb.rolled_back, _rolled], [gb.grind, _ground]]:
		if not pair[0].is_connected(pair[1]): pair[0].connect(pair[1])
	_why.clear(); share = 0.0
	_done = false; turn = 0; stalls = 0; clean_turns = 0; tips.clear()
	gb.asked = 99; gb.drill = id == "drill"
	if id == "drill": return _drill_start()
	if id in NEEDS_CLUTCH and gb.settings.help == "gears":
		gb.drive.help = 1            # for this lesson only
	gb.drive.hill_help = id != "hill"
	_turn()


func _exit_tree() -> void:
	if gb and is_instance_valid(gb): gb.apply(); gb.drive.hill_help = true; gb.asked = 99; gb.drill = false


func own_clutch() -> bool: return gb.drive.help != 0


func repeat_last() -> void:
	if k >= 0 and k < steps.size(): tell.emit(steps[k].do)


# --- the steps ------------------------------------------------------------------------------------

## do: at most four words, shown and spoken. note: why or how, spoken once.
func _s_(do: String, until: Callable, note := "", hold := 0.0, icon := "") -> Dictionary: return {"do": do, "until": until, "note": note, "hold": hold, "icon": icon if icon != "" else _icon(do.to_lower())}


static func _icon(w: String) -> String:
	for q in [["look", "look"], ["mirror", "mirror"], ["gear", "lever"], ["neutral", "lever"], ["clutch", "gear"], ["handbrake on", "stop"], ["handbrake", "go"], ["gas", "go"], ["brake", "slow"], ["start", "again"]]: if q[0] in w: return q[1]
	return "ahead"


func _first() -> Array:
	var g := _s_("First gear", func(): return gb.gear == 1, "Left and forward.")
	g["gear"] = 1
	return _down() + [g]


## One action, one step: the screens have room for four short words.
func _down() -> Array: return [_s_("Clutch down", func(): return gb.clutch > 0.9)] if own_clutch() else []


func _off(hill := false) -> Array:
	var gas := 1500.0 if hill else 1150.0
	var l := _first()
	if own_clutch():
		l.append(_s_("A little gas" if not hill else "A bit more gas", func(): return gb.rpm > gas and gb.rpm < 3200.0, "Hold it at about %d on the rev dial." % (2000 if hill else 1500), 0.4))
		l.append(_s_("Clutch up slowly", func(): return gb.drive.grip > (0.09 if hill else 0.05), "Stop at the bite: it trembles and the nose lifts.", 0.35))
	l.append(_s_("Look all round", func(): return not car.look_ok or _seen.has("shoulder_r"), "Right shoulder last.", 0.0 if car.look_ok else 2.0))
	if own_clutch():
		l.append(_s_("Handbrake off", func(): return not gb.handbrake, "Left hand still."))
		l.append(_s_("Clutch slowly up", func(): return gb.clutch < 0.05 and car.speed_mph > (7.0 if id != "hill" else 3.0) and gb.running, "Keep the gas steady."))
	elif hill:
		l.append(_s_("Hold some gas", func(): return gb.drive.grip > 0.1, "The nose lifts.", 0.3))
		l.append(_s_("Handbrake off", func(): return not gb.handbrake and car.speed_mph > 2.0))
	else:
		l.append(_s_("Handbrake off", func(): return not gb.handbrake))
		l.append(_s_("Gentle gas", func(): return car.speed_mph > 8.0))
	return l


func _halt() -> Array:
	var l: Array = [_s_("Check mirrors", func(): return not car.look_ok or _seen.has("rear") or _seen.has("left"), "Behind you, before you slow.")]
	l.append(_s_("Brake gently", func(): return car.speed_mph < 10.0))
	l.append(_s_("Clutch, then stop" if own_clutch() else "Brake to a stop", func(): return car.speed_mph < 0.1, "" if not own_clutch() else "Clutch just before you stop. Earlier is coasting.", 0.0, "stop"))
	l.append(_s_("Handbrake on", func(): return gb.handbrake, "", 0.0, "stop"))
	l.append(_s_("Neutral", func(): return gb.gear == 0, "Stick to the middle."))
	return l


func _build() -> Array:
	match id:
		"move": return _off() + _halt()
		"hill": return _off(true) + [_s_("Keep going", func(): return car.speed_mph > 7.0)]
		"stop": return _off() + [_go(2, 9.0), _s_("Up to about 20", func(): return car.speed_mph > 18.0)] + _halt()
		"gears":
			# Again: it is still rolling, so not from first gear.
			var start: Array = _off() + [_go(2, 9.0)] if car.speed_mph < 5.0 else [_s_("Brake to about 10", func(): return car.speed_mph < 12.0), _s_("Second gear", func(): return gb.gear == 2 and _clutch_up(), "Straight back.")]
			return start + [_go(3, 19.0), _s_("Up to 30", func(): return car.speed_mph > 27.0), _s_("Brake to about 15", func(): return car.speed_mph < 17.0, "Slow first, then the gear."), _s_("Second gear", func(): return gb.gear == 2 and _clutch_up()), _go(3, 19.0)]
		"roundabout": return _off() + [_go(2, 9.0), _go(3, 19.0),
			_s_("Hold about 30", func(): return world.to_line(car) < 100.0, "Roundabout ahead."),
			_s_("Mirrors, then brake", func(): return car.speed_mph < 18.0 or world.to_line(car) < 25.0, "About 15 by the signs."),
			_s_("Second, clutch up", func(): return (gb.gear in [1, 2] and _clutch_up()) or world.to_line(car) < 8.0, "Gear done before the line."),
			_s_("Look right: clear?", func(): return world.to_line(car) < -3.0, "Clear: go. A car: wait. If you stop, first gear.")]
		"bend": return _off() + [_go(2, 9.0), _go(3, 19.0),
			_s_("Hold about 30", func(): return _to_bend() < 45.0, "Right bend ahead."),
			_s_("Brake before bend", func(): return car.speed_mph < _bend_mph() + 1.0 or _to_bend() < 0.0, "About %d here." % roundi(_bend_mph())),
			_s_("Gear in, clutch up", func(): return _to_bend() < 2.0 and _clutch_up(), "Second or third, whichever pulls smoothly. Then turn."),
			_s_("Gentle gas all round", func(): return _to_bend() < -45.0, "No brake, no clutch.")]
		"bite": return _first() + [_s_("Clutch up slowly", func(): return gb.drive.grip > 0.04 and gb.drive.grip < 0.4, "Stop when it trembles."),
			_s_("Hold it there", func(): return gb.drive.grip > 0.03 and gb.drive.grip < 0.45, "This is the bite.", 2.0, "gear"), _s_("Clutch down again", func(): return gb.clutch > 0.9)]
		"restart": return _first() + [_s_("Let the clutch go", func(): return not gb.running, "To stall it, on purpose, this once."), _s_("Handbrake on", func(): return gb.handbrake),
			_s_("Clutch down", func(): return gb.clutch > 0.9), _s_("Neutral", func(): return gb.gear == 0), _s_("Click right stick" if in_vr else "G: start", func(): return gb.running, "That starts the engine.", 0.0, "again")] + _off()
	return []


func _go(g: int, mph: float) -> Dictionary:
	var name_: String = {2: "second", 3: "third"}[g]
	var about := roundi(mph / 5.0) * 5
	var s := _s_("%s gear at %d" % [name_.capitalize(), about] if not own_clutch() else "Clutch, %s gear" % name_, func(): return gb.gear == g and _clutch_up() and car.speed_mph > mph - 4.0,
		("" if not own_clutch() else "At about %d. Gas off first. " % about) + {2: "Straight back.", 3: "Forward, let it centre."}[g])
	s["gear"] = g
	return s


func _clutch_up() -> bool: return gb.drive.grip > 0.8


func _to_bend() -> float: return _bend.y - _s


## About 0.22 g sideways: a calm, passenger-friendly bend. Ours, not official.
func _bend_mph() -> float: return clampf(sqrt(2.2 * _bend.x) * 2.237, 12.0, 28.0)


# --- the lever itself ------------------------------------------------------------------------------

func _drill_start() -> void:
	_rng.randomize()
	_calls.clear(); _call = 0; _left = 60.0; _pause = 1.2; _word = "Gears only"; _wait_out = false
	gb.lever.reset(0); gb.drive.set_gear(0)
	if not gb.gear_changed.is_connected(_drill_got): gb.gear_changed.connect(_drill_got)
	steps = [_s_("Ready", func(): return false)]
	k = 0
	tell.emit("I say a gear, you put it in. The car stays still. Do not look down.")


## Mostly one up or one down, as on the road. Extra 1sts, because that is the one that went wrong.
func _drill_pick() -> int:
	var g: int = gb.gear
	if g <= 0: return 1 if g < 0 or _rng.randf() < 0.75 else [2, -1][_rng.randi() % 2]
	if g == 1: return [2, 2, 2, -1][_rng.randi() % 4]
	if g == 2: return [1, 1, 3, 3, 3][_rng.randi() % 5]
	if g >= 5: return [4, 4, 3][_rng.randi() % 3]
	return [g - 1, g + 1, g + 1 if g == 3 else g - 1, 2][_rng.randi() % 4]


func _drill(dt: float) -> void:
	_left -= dt
	t += dt
	if gb.asked == 99:
		_pause -= dt
		if _pause <= 0.0:
			if _left <= 0.0: return _drill_end()
			_call = _drill_pick()
			t = 0.0
			gb.asked = _call
			tell.emit(_gear_words(_call))
	elif t > 7.0: _drill_mark(0)
	share = 1.0 - _left / 60.0
	_tell(_gear_words(_call) if gb.asked != 99 else _word, "lever" if gb.asked != 99 or _call == 0 or _word == "Gears only" else "tick" if _word == "Yes" else "again")


static func _gear_words(g: int) -> String: return "Reverse" if g < 0 else ["Neutral", "First gear", "Second gear", "Third gear", "Fourth gear", "Fifth gear", "Sixth gear"][g]


func _drill_got(_from: int, to: int) -> void:
	if not _done and id == "drill" and gb.asked != 99: _drill_mark(to)


func _drill_mark(got: int) -> void:
	_calls.append([_call, got, snappedf(t, 0.01)])
	_word = "Yes" if got == _call else "No gear in" if got == 0 else "That was %s" % gb.gear_name(got)
	if got != _call: tell.emit(_word)
	gb.asked = 99
	_pause = 0.6 if got == _call else 1.4


func _drill_end() -> void:
	_done = true
	gb.drill = false
	var n := _calls.size()
	var hits := _calls.filter(func(c): return c[0] == c[1]).size()
	var firsts := _calls.filter(func(c): return c[0] == 1)
	var wrong := {}
	for c in _calls:
		if c[0] != c[1]:
			var key := "Asked for %s, got %s" % [gb.gear_name(c[0]), "nothing" if c[1] == 0 else gb.gear_name(c[1])]
			wrong[key] = int(wrong.get(key, 0)) + 1
	var most := ""
	for w in wrong: if most == "" or wrong[w] > wrong[most]: most = w
	if not car.input.has_robot(): gb.rec.note({"v": 1, "kind": "drill_score", "gate": gb.settings.gate, "calls": _calls})
	gb.lever.reset(0); gb.drive.set_gear(0)
	gb.save()
	finished.emit({"mode": mode, "lesson": id, "clean": hits, "turns": n, "stalls": 0, "good": "%d of %d right. 1st: %d of %d" % [hits, n, firsts.filter(func(c): return c[1] == 1).size(), firsts.size()],
		"fix": most if most != "" else "In your own car, look at the knob: reverse may be somewhere else."})


# --- running ---------------------------------------------------------------------------------------

func _turn() -> void:
	_slip = false; _sent = false; _coast = 0.0; _entry = 0.0; _waited = false
	if turn > 0 or id == "restart":
		if id in ["hill", "roundabout"]:
			car.reset_to(world.spawn(""))
			moved.emit()
	_other = id == "roundabout" and turn % 2 == 1
	if id == "bend": _bend = world.bend_ahead(40.0); _bend.y += 40.0
	steps = _build()
	k = -1
	_next()


func _next() -> void:
	k += 1
	t = 0.0; held = 0.0; _seen.clear()
	if k >= steps.size():
		_end_turn()
		return
	gb.asked = steps[k].get("gear", 99)
	_aloud(steps[k])


## What to do every time; why only the first time in this lesson.
func _aloud(s: Dictionary) -> void:
	var why: String = s.note if not _why.has(s.note) else ""
	_why[s.note] = true
	tell.emit(s.do + (". " + why if why != "" else ""))


var _why := {}
var share := 0.0                 ## how much of the lesson is done, 0 to 1


func _tell(main: String, icon := "lever", next := "") -> void: lesson.emit({"icon": icon, "main": main, "next": next})


func _physics_process(dt: float) -> void:
	if _done or car == null or not car.enabled or gb == null: return
	if gb.checking():
		_tell(gb.check_main(), "hand")
		_checked = true
		return
	if _checked:
		_checked = false
		tell.emit(steps[k].do)
	if id == "drill": return _drill(dt)
	t += dt
	if car.look_target != "": _seen[car.look_target] = true
	if id == "bend": _s = world.locate(car.global_position).x
	_judge(dt)
	if _done: return
	# After a stall, start this go again from the beginning.
	if not gb.running and not _on_purpose(): return _recover()
	var s: Dictionary = steps[k]
	if s.until.call():
		held += dt
		if held >= s.hold: _next()
	else: held = 0.0
	if not _done and k < steps.size():
		share = (turn + float(k) / steps.size()) / TURNS[id]
		_tell(steps[k].do, steps[k].icon, _after())


## The step after this one, unless it would only say the same again.
func _after() -> String:
	if k + 1 >= steps.size(): return ""
	var next: String = steps[k + 1].do
	return next if DashScreen.wrong({"icon": "", "main": steps[k].do, "next": next}) == "" else ""


var _fixing := false
var _checked := false
func _recover() -> void:
	if not _fixing:
		_fixing = true
		tell.emit("Stalled. Take your time." if stalls != 4 else "Tricky one. Settings has an easier clutch.")
	if not gb.handbrake: _tell("Handbrake on", "stop", "Clutch down")
	elif gb.clutch < 0.8 and own_clutch(): _tell("Clutch down", "gear", "Start the engine")
	else: _tell("Click right stick" if in_vr else "G: start", "again")
	if gb.running: return


func _judge(dt: float) -> void:
	if gb.running and _fixing:
		_fixing = false
		if car.speed_mph < 1.0:
			steps = _build(); k = -1; _next()
			return
	if own_clutch() and gb.gear != 0 and gb.clutch > 0.6 and car.speed_mph > 6.0: _coast += dt
	else: _coast = 0.0
	if _coast > 3.0: _tip("Clutch down for a long time: that is coasting. Leave it up until about 10 mph")
	if id == "roundabout":
		var d: float = world.to_line(car)
		if _other and not _sent and d < 22.0: _sent = true; world.send_other()
		if d < 6.0 and _entry == 0.0:
			_entry = car.speed_mph
			if _entry > 20.0: _tip("%d mph at the line. Brake earlier, about 15" % roundi(_entry))
			elif gb.gear > 2: _tip("Still in %s at the line. 2nd is usual here" % gb.gear_name(gb.gear))
		if d < 8.0 and d > 0.0 and car.speed_mph < 0.5: _waited = true
		if d < 0.0 and d > -4.0 and world.other_near(): _tip("A car was coming from the right. Wait for it")
	if id == "bend" and _to_bend() < 0.0 and _to_bend() > -40.0:
		if _entry == 0.0:
			_entry = car.speed_mph
			if _entry > _bend_mph() + 4.0: _tip("%d mph into the bend. Aim for about %d" % [roundi(_entry), roundi(_bend_mph())])
		if gb.gear == 0 or (own_clutch() and gb.clutch > 0.5): _tip("Clutch or neutral in the bend. Finish the gear before you turn")


func _tip(text: String) -> void:
	_slip = true
	if tips.has(text): return
	if text.begins_with("A car was"): tips.push_front(text)      # the one that matters most is shown first
	else: tips.append(text)


## "After a stall" stalls it itself, and that part ends when the engine runs again.
func _on_purpose() -> bool: return id == "restart" and k < steps.size() and not steps.slice(0, k).any(func(q): return q.icon == "again")


func _stalled(_i: Dictionary) -> void:
	if _done or _on_purpose(): return
	stalls += 1
	_tip("It stalled. " + ("Clutch down before you stop" if car.speed_mph > 1.0 and car.brake > 0.1 else "A little more gas, and pause at the bite"))


func _rolled(m: float) -> void:
	if not _done and id == "hill" and m > 0.05: _tip("Rolled back %.1f m. Wait for the bite before the handbrake comes off" % m)


func _ground(_g: int) -> void:
	if not _done: _tip("Clutch right down before the lever moves" if own_clutch() else "Slow down before that gear")


func _end_turn() -> void:
	if not _slip: clean_turns += 1
	turn += 1
	if turn < TURNS[id]:
		tell.emit("Good. Again" if not _slip else tips[-1])
		_turn()
		return
	_done = true
	var level: String = gb.settings.help
	var r := {"mode": mode, "lesson": id, "clean": clean_turns, "turns": turn, "stalls": stalls,
		"good": "All %d clean" % turn if clean_turns == turn and turn > 1 else "Clean" if clean_turns == turn else "%d of %d clean" % [clean_turns, turn] if clean_turns > 0 else "Finished it",
		"fix": tips[0] if not tips.is_empty() else "Triggers cannot teach your foot the bite. Your real car does that." if own_clutch() else "In your real car, clutch down for every change."}
	# Ready for more: this level's moving off, hill start and stopping all done clean.
	var stats: Dictionary = gb.settings.get("clean", {})
	if clean_turns == turn: stats[level + ":" + id] = true
	gb.settings["clean"] = stats
	gb.save()
	if ["move", "hill", "stop"].all(func(x): return stats.has(level + ":" + x)): r["next_help"] = {"gears": "helped", "helped": "real"}.get(level, "")
	finished.emit(r)
