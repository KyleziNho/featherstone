extends Node
## Short gear lessons. Waits for each thing to be DONE, then gives the next. Same signals as the
## parking lessons, so main.gd runs both the same way.
## What is taught, and from where:
##  - clutch down before the car stops; no rolling on with the clutch down: DVSA DT1 annex 6, Highway Code 122
##  - find the bite to move off, no rolling back, no repeated stalls: gov.uk "Understanding your driving test result"
##  - after a stall, do not start in gear with the clutch up: DT1 annex 6 (precautions)
##  - slow first, then the gear that suits the speed: general teaching. The mph numbers are ours, "about".

signal say(text: String)
signal finished(result: Dictionary)
signal lesson(d: Dictionary)
signal moved

const ORDER := ["place", "drill", "move", "hill", "stop", "roundabout", "bend", "gears", "bite", "restart"]
const TITLES := {"place": "Set up the gear stick", "drill": "One-minute gear drill", "move": "Moving off", "hill": "Hill start", "stop": "Stopping", "roundabout": "Gears for roundabouts", "bend": "Gears for bends",
	"gears": "1, 2, 3 and back", "bite": "Find the bite", "restart": "After a stall"}
const NEEDS_CLUTCH := ["bite", "restart"]
const TURNS := {"place": 1, "drill": 1, "move": 3, "hill": 3, "stop": 2, "roundabout": 3, "bend": 1, "gears": 2, "bite": 4, "restart": 1}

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
	_done = false; turn = 0; stalls = 0; clean_turns = 0; tips.clear()
	_then = Callable()
	gb.asked = 99; gb.drill = id in ["place", "drill"]; gb.placing = false
	if id == "drill": return _drill_start()
	if id in NEEDS_CLUTCH and gb.settings.help == "gears":
		gb.drive.help = 1            # for this lesson only
	gb.drive.hill_help = id != "hill"
	_turn()


func _exit_tree() -> void:
	if gb and is_instance_valid(gb): gb.apply(); gb.drive.hill_help = true; gb.asked = 99; gb.drill = false; gb.placing = false


func own_clutch() -> bool: return gb.drive.help != 0


func repeat_last() -> void:
	if k >= 0 and k < steps.size(): say.emit(steps[k].do)


# --- the steps ------------------------------------------------------------------------------------

func _s_(do: String, until: Callable, note := "", hold := 0.0) -> Dictionary: return {"do": do, "until": until, "note": note, "hold": hold}


func _first() -> Array:
	var on := [_s_("Clutch right down, then 1st", func(): return gb.gear == 1, "Left and forward")] if own_clutch() else [_s_("Lever into 1st", func(): return gb.gear == 1, "Left and forward")]
	on[0]["gear"] = 1
	return on


func _off(hill := false) -> Array:
	var gas := 1500.0 if hill else 1150.0
	var l := _first()
	if own_clutch():
		l.append(_s_("A little gas, hold it" if not hill else "A bit more gas, hold it", func(): return gb.rpm > gas and gb.rpm < 3200.0, "About %d on the rev dial" % (2000 if hill else 1500), 0.4))
		l.append(_s_("Clutch up slowly, to the bite", func(): return gb.drive.grip > (0.09 if hill else 0.05), "It trembles. The nose lifts", 0.35))
	l.append(_s_("Look all round, right shoulder last", func(): return not car.look_ok or _seen.has("shoulder_r"), "", 0.0 if car.look_ok else 2.0))
	if own_clutch():
		l.append(_s_("Handbrake off. Left hand still", func(): return not gb.handbrake))
		l.append(_s_("Now clutch slowly up", func(): return gb.clutch < 0.05 and car.speed_mph > (7.0 if id != "hill" else 3.0) and gb.running, "Keep the gas steady"))
	elif hill:
		l.append(_s_("Gas first, hold it", func(): return gb.drive.grip > 0.1, "The nose lifts", 0.3))
		l.append(_s_("Handbrake off", func(): return not gb.handbrake and car.speed_mph > 2.0))
	else:
		l.append(_s_("Handbrake off, gentle gas", func(): return not gb.handbrake and car.speed_mph > 8.0))
	return l


func _halt() -> Array:
	var l := [_s_("Mirrors, then brake gently", func(): return car.speed_mph < 10.0 and (not car.look_ok or _seen.has("rear") or _seen.has("left")), "Check behind before you slow")]
	l.append(_s_("Clutch down just before you stop" if own_clutch() else "Brake to a stop", func(): return car.speed_mph < 0.1, "" if not own_clutch() else "Not early: that is coasting"))
	l.append(_s_("Handbrake on, then neutral", func(): return gb.handbrake and gb.gear == 0))
	return l


func _build() -> Array:
	match id:
		"place": return _place()
		"move": return _off() + _halt()
		"hill": return _off(true) + [_s_("Lovely. Keep going", func(): return car.speed_mph > 7.0)]
		"stop": return _off() + [_go(2, 9.0), _s_("Up to about 20", func(): return car.speed_mph > 18.0)] + _halt()
		"gears": return _off() + [_go(2, 9.0), _go(3, 19.0), _s_("Up to 30", func(): return car.speed_mph > 27.0), _s_("Brake to about 15", func(): return car.speed_mph < 17.0, "Slow first, then the gear"), _s_("Now 2nd", func(): return gb.gear == 2 and _clutch_up()), _go(3, 19.0)]
		"roundabout": return _off() + [_go(2, 9.0), _go(3, 19.0),
			_s_("Hold about 30", func(): return world.to_line(car) < 100.0, "Roundabout ahead"),
			_s_("Mirrors. Brake early", func(): return car.speed_mph < 18.0 or world.to_line(car) < 25.0, "About 15 by the signs"),
			_s_("2nd gear, clutch up", func(): return (gb.gear in [1, 2] and _clutch_up()) or world.to_line(car) < 8.0, "Gear done before the line"),
			_s_("Look right. Clear: go. Car: wait", func(): return world.to_line(car) < -3.0, "If you stop: 1st")]
		"bend": return _off() + [_go(2, 9.0), _go(3, 19.0),
			_s_("Hold about 30", func(): return _to_bend() < 45.0, "Right bend ahead"),
			_s_("Brake before the bend", func(): return car.speed_mph < _bend_mph() + 1.0 or _to_bend() < 0.0, "About %d mph here" % roundi(_bend_mph())),
			_s_("Gear in, clutch up, then turn", func(): return _to_bend() < 2.0 and _clutch_up(), "2nd or 3rd, whichever pulls smoothly"),
			_s_("Gentle gas all the way round", func(): return _to_bend() < -45.0, "No brake, no clutch")]
		"bite": return _first() + [_s_("Clutch up very slowly", func(): return gb.drive.grip > 0.04 and gb.drive.grip < 0.4, "Stop when it trembles"),
			_s_("Hold it there", func(): return gb.drive.grip > 0.03 and gb.drive.grip < 0.45, "This is the bite", 2.0), _s_("Clutch right down again", func(): return gb.clutch > 0.9)]
		"restart": return _first() + [_s_("Let the clutch go, to stall it", func(): return not gb.running, "On purpose, this once"), _s_("Handbrake on", func(): return gb.handbrake),
			_s_("Clutch down, then neutral", func(): return gb.gear == 0), _s_("Start: press the right stick" if in_vr else "Start: press G", func(): return gb.running)] + _off()
	return []


func _go(g: int, mph: float) -> Dictionary:
	var s := _s_("%s at about %d" % [{2: "2nd", 3: "3rd"}[g], roundi(mph / 5.0) * 5] if not own_clutch() else "Off the gas, clutch down, %s" % {2: "2nd", 3: "3rd"}[g],
		func(): return gb.gear == g and _clutch_up() and car.speed_mph > mph - 4.0, {2: "Straight back, held left", 3: "Forward, let it centre"}[g])
	s["gear"] = g
	return s


func _clutch_up() -> bool: return gb.drive.grip > 0.8


func _to_bend() -> float: return _bend.y - _s


## About 0.22 g sideways: a calm, passenger-friendly bend. Ours, not official.
func _bend_mph() -> float: return clampf(sqrt(2.2 * _bend.x) * 2.237, 12.0, 28.0)


# --- the lever itself ------------------------------------------------------------------------------

## The stick stays where the car has it. This learns where their hand comes down, offers a small seat move when that is far
## off, then asks for a few changes to learn which way this arm pulls.
func _place() -> Array:
	var l := []
	if gb.rig and gb.rig.get("hands") is Array and gb.rig.hands.size() > 0 and in_vr:
		var ask := _s_("Rest your hand on the stick", func(): return gb.rig.grip(0) > 0.5, "Then squeeze L1", 0.4)
		ask["placing"] = true
		ask["then"] = func(): _wish = gb.land_here(); _say_wish()
		l.append(ask)
		var off := _s_("Let go", func(): return gb.rig.grip(0) < 0.1)
		off["placing"] = true
		l.append(off)
		_seat_step = _s_("Hold L1: the seat moves", _seat_moves)
		_seat_step["placing"] = true
		_seat_step["skip"] = func(): return _wish == Vector3.ZERO
		l.append(_seat_step)
		var off2 := _s_("Let go", func(): return gb.rig.grip(0) < 0.1)
		off2["placing"] = true
		off2["skip"] = func(): return gb.rig.grip(0) < 0.1
		l.append(off2)
	for g in [1, 2, 1, 2, 3, 4, 3, 4]:
		var s := _s_("Now %s" % gb.gear_name(g), func(): return gb.gear == g, "Slowly, the way your arm wants to move" if l.size() < 6 else "")
		s["gear"] = g
		l.append(s)
	return l


## A small seat move, only while they hold L1, slowly. R1 leaves the seat alone.
var _wish := Vector3.ZERO
var _seat_step := {}
func _say_wish() -> void:
	var w: PackedStringArray = []
	if absf(_wish.z) > 0.005: w.append("%d cm %s" % [roundi(absf(_wish.z) * 100.0), "closer" if _wish.z < 0.0 else "back"])
	if absf(_wish.y) > 0.005: w.append("%d cm %s" % [roundi(absf(_wish.y) * 100.0), "up" if _wish.y > 0.0 else "down"])
	_seat_step.note = ", ".join(w) + ". Squeeze R1 to leave it"


func _seat_moves() -> bool:
	if gb.rig.grip(1) > 0.5: _wish = Vector3.ZERO
	if _wish == Vector3.ZERO: return true
	if gb.rig.grip(0) > 0.5:
		var step := _wish.limit_length(0.04 * get_physics_process_delta_time())
		gb.rig.move_seat(step)
		_wish -= step
		if _wish.length() < 0.001: _wish = Vector3.ZERO
	return _wish == Vector3.ZERO


func _drill_start() -> void:
	_rng.randomize()
	_calls.clear(); _call = 0; _left = 60.0; _pause = 1.2; _word = "Gears only. The car stays still"; _wait_out = false
	gb.lever.reset(0); gb.drive.set_gear(0)
	if not gb.gear_changed.is_connected(_drill_got): gb.gear_changed.connect(_drill_got)
	steps = [_s_("Ready", func(): return false)]
	k = 0
	say.emit("I say a gear, you put it in")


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
			say.emit(gb.gear_name(_call).capitalize() if _call < 0 else gb.gear_name(_call))
	elif t > 7.0: _drill_mark(0)
	var hits := _calls.filter(func(c): return c[0] == c[1]).size()
	lesson.emit({"title": TITLES[id], "do": (gb.gear_name(_call).capitalize() if _call < 0 else gb.gear_name(_call)) if gb.asked != 99 else _word, "look": "%d right of %d" % [hits, _calls.size()] if not _calls.is_empty() else "Do not look down",
		"note": "%d s left" % maxi(ceili(_left), 0), "steer": car.steer})


func _drill_got(_from: int, to: int) -> void:
	if not _done and id == "drill" and gb.asked != 99: _drill_mark(to)


func _drill_mark(got: int) -> void:
	_calls.append([_call, got, snappedf(t, 0.01)])
	_word = "Yes" if got == _call else "No gear went in" if got == 0 else "That was %s" % gb.gear_name(got)
	if got != _call: say.emit(_word)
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
	if _then.is_valid(): _then.call(); _then = Callable()
	k += 1
	t = 0.0; held = 0.0; _seen.clear()
	if k >= steps.size():
		_end_turn()
		return
	if steps[k].has("skip") and steps[k].skip.call(): return _next()
	gb.asked = steps[k].get("gear", 99)
	gb.placing = steps[k].get("placing", false)
	if steps[k].has("then"): _then = steps[k].then
	say.emit(steps[k].do)


var _then := Callable()


func _physics_process(dt: float) -> void:
	if _done or car == null or not car.enabled or gb == null: return
	if gb.checking():
		lesson.emit({"title": "New controls", "do": gb.check_text(), "look": "The car waits for you", "note": "", "steer": car.steer})
		_checked = true
		return
	if _checked:
		_checked = false
		say.emit(steps[k].do)
	if id == "drill": return _drill(dt)
	t += dt
	if car.look_target != "": _seen[car.look_target] = true
	if id == "bend": _s = world.locate(car.global_position).x
	_judge(dt)
	if _done: return
	# After a stall, start this go again from the beginning.
	if not gb.running and not (id == "restart" and k <= 4): return _recover()
	var s: Dictionary = steps[k]
	if s.until.call():
		held += dt
		if held >= s.hold: _next()
	else: held = 0.0
	if not _done and k < steps.size():
		lesson.emit({"title": "%s  %d of %d" % [TITLES[id], turn + 1, TURNS[id]], "do": steps[k].do, "look": steps[k].note,
			"note": "Gear %s   %d mph" % [gb.gear_text(), roundi(car.speed_mph)], "steer": car.steer})


var _fixing := false
var _checked := false
func _recover() -> void:
	if not _fixing:
		_fixing = true
		say.emit("Stalled. Handbrake, clutch down, start" if stalls != 4 else "Tricky one. Options has an easier clutch")
	lesson.emit({"title": TITLES[id], "do": "Handbrake on. Clutch down. Start", "look": "It happens. Take your time", "note": "", "steer": car.steer})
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


func _stalled(_i: Dictionary) -> void:
	if _done or id == "restart" and k <= 4: return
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
		say.emit("Good. Again" if not _slip else tips[-1])
		_turn()
		return
	_done = true
	var level: String = gb.settings.help
	var r := {"mode": mode, "lesson": id, "clean": clean_turns, "turns": turn, "stalls": stalls,
		"good": "All %d clean" % turn if clean_turns == turn and turn > 1 else "Clean" if clean_turns == turn else "%d of %d clean" % [clean_turns, turn] if clean_turns > 0 else "Finished it",
		"fix": tips[0] if not tips.is_empty() else "Triggers cannot teach your foot the bite. Your real car does that." if own_clutch() else "In your real car, clutch down for every change."}
	# Ready for more: this level's moving off, hill start and stopping all done clean.
	if id == "place":
		gb.drill = false
		gb.lever.reset(0); gb.drive.set_gear(0)
		gb.save()
		finished.emit({"mode": mode, "lesson": id, "clean": 1, "turns": 1, "stalls": 0, "good": "The stick knows your arm now", "fix": "Now try the one-minute drill. Set this up again any time."})
		return
	var stats: Dictionary = gb.settings.get("clean", {})
	if clean_turns == turn: stats[level + ":" + id] = true
	gb.settings["clean"] = stats
	gb.save()
	if ["move", "hill", "stop"].all(func(x): return stats.has(level + ":" + x)): r["next_help"] = {"gears": "helped", "helped": "real"}.get(level, "")
	finished.emit(r)
