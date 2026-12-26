extends RefCounted
## What the examiner says and asks, and when. Wording follows DT1 section 14, split into short lines.
## Order: tell-me, move off, directions, show-me, one manoeuvre, one normal stop, emergency stop on 1 test in 7,
## independent driving from the normal stop, back to the centre.

const TELL := [
	["How would you check the brakes before a journey?", "Not spongy or slack. Test as you set off.", "Look at the brake light.", "Pump them ten times at speed."],
	["Where is the recommended tyre pressure, and how do you check it?", "Manufacturer's guide. Reliable gauge, cold tyres.", "On the tyre. Check it hot.", "By eye. Kick the tyres."],
	["How should the head restraint be set?", "Rigid part level with eyes or ears, close behind.", "As low as it goes.", "Level with your shoulders."],
	["How do you check tyre tread and condition?", "No cuts or bulges. 1.6mm across the central three-quarters.", "At least 1mm at the edges.", "0.6mm across the whole tyre."],
	["How would you check headlights and tail lights?", "Switch them on, then walk round and look.", "Listen for a click.", "Wait for a warning light."],
	["How would you know of an anti-lock brake problem?", "The warning light would show.", "The brakes would squeak.", "The horn would stop working."],
	["How would you check the indicators?", "Switch them on, then walk round and look.", "Count the clicks.", "Ask the car behind."],
	["How would you check the brake lights?", "Press the brake. Use reflections, or ask someone.", "Look at the dashboard.", "Press the brake and listen."],
	["How would you check the power steering?", "Gentle pressure on the wheel while starting. It moves slightly.", "Turn the wheel with the engine off.", "Let go of the wheel while driving."],
	["When would you use the rear fog lights?", "When I cannot see beyond about 100 metres.", "Whenever it rains.", "On every unlit road."],
	["How do you know main beam is on?", "The blue warning light shows.", "The fan gets louder.", "The brake light shows."],
	["How would you check the engine oil?", "Dipstick, between the minimum and maximum marks.", "Look under the car.", "Dipstick, just above maximum."],
	["How would you check the coolant?", "Header tank, between the high and low marks.", "Feel the bonnet.", "Open the hot cap and look."],
	["How would you check the brake fluid?", "Reservoir, between the high and low marks.", "Press the brake and listen.", "Dip a finger in it."],
]
const SHOW := {"horn": "sound the horn", "wash_front": "wash the front windscreen", "wash_rear": "wash the rear windscreen", "lights": "switch on dipped headlights",
	"demist_front": "demist the front windscreen", "demist_rear": "set the rear demister", "window": "open and close the side window"}
const NTH := ["", "first", "second", "third", "fourth", "fifth", "sixth"]
const MINOR := ["limit", "bend", "crossing", "normal_stop", "manoeuvre", "emergency"]

var det: RefCounted
var events: Array = []
var length := 0.0
var mode := "examiner"            ## examiner, satnav or signs
var phase := "tell"               ## tell, drive, done
var out: Array = []               ## lines waiting to be spoken
var last := ""
var say: Callable
var ask: Callable
var mode_changed: Callable
var controls: Array = []
var use_emergency := false
var _quiet := 0.0
var _said := {}
var _wrong := 0
var _tell_right := -1
var _show := ""                   ## control being asked for
var _show_state := "todo"
var _show_t := 0.0
var _tries := 0
var _stop := {}
var _em := {}
var _man := {}
var _still := 0.0
var _rng := RandomNumberGenerator.new()


func setup(detectors: RefCounted, route: Dictionary, level: Dictionary) -> void:
	det = detectors
	events = route.get("events", [])
	length = float(route.get("L", route.get("length", 0.0)))
	controls = level.get("controls", [])
	_rng.seed = int(level.get("seed", Time.get_ticks_usec()))
	use_emergency = level.get("emergency", _rng.randi_range(1, 7) == 1)
	if controls.is_empty(): _show_state = "skip"
	else: _show = controls[_rng.randi_range(0, controls.size() - 1)]


func begin(can_ask: bool) -> void:
	if not can_ask:
		phase = "drive"
		_move_off()
		return
	var q: Array = TELL[_rng.randi_range(0, TELL.size() - 1)]
	_tell_right = _rng.randi_range(0, 2)
	var opts := [q[2], q[3]]
	opts.insert(_tell_right, q[1])
	line("First, a safety question.")
	ask.call({"id": "tell", "q": q[0], "options": opts})


## Start again part way round, with no questions.
func begin_from(s: float) -> void:
	phase = "drive"
	_show_state = "skip"
	for e in events:
		if float(e.get("sLine", e.s)) < s: _said[e.id] = 9
	line("Drive on when you are ready, please.")


func answer(i: int) -> void:
	if phase != "tell": return
	if i != _tell_right: _wrong += 1
	phase = "drive"
	line("Thank you.")
	_move_off()


func _move_off() -> void:
	line("Follow the road ahead unless signs say otherwise.")
	line("I will tell you about turns in plenty of time.")
	line("Move off when you are ready, please.")


func control_used(name: String) -> void:
	if _show_state != "asked" or phase == "tell": return
	if name == _show:
		_show_state = "done"
		line("Thank you.")
		_checks()


func _checks() -> void: det.checks_result(_wrong)


func line(text: String, now := false) -> void:
	if now:
		out.clear()
		_quiet = 0.0
	out.append(text)


func repeat_last() -> void:
	if last != "": line(last, true)


func tick(f: Dictionary) -> void:
	_quiet -= f.dt
	if _quiet <= 0.0 and out:
		last = out.pop_front()
		_quiet = 1.0 + last.length() * 0.062
		say.call(last)
	if phase != "drive": return
	var s := float(f.get("s", -1.0))
	var v := absf(f.v)
	_still = _still + f.dt if v < 0.25 else 0.0
	if not _man.is_empty():
		_manoeuvre(f, v)
		return
	if s < 0.0: return
	if _emergency(f, v): return
	_directions(s, v)
	_show_me(f, s, v)
	_places(f, s)
	if length > 0.0 and s > length - 70.0 and not _said.has("park"):
		_said["park"] = 1
		line("Pull up anywhere here, please.")
	if length > 0.0 and s > length - 70.0 and _still > 2.0: end()


func end() -> void:
	if phase == "done": return
	phase = "done"
	if _show_state == "done": pass
	elif _wrong > 0: det.checks_result(_wrong)
	line("That is the end of the test. Thank you.", true)


# --- Directions --------------------------------------------------------------

func words(e: Dictionary) -> String:
	if e.has("say") and str(e.say) != "" and (mode == "examiner" or e.kind == "loop"): return str(e.say)
	var turn := str(e.get("turn", "ahead"))
	if e.kind == "roundabout":
		var n: String = NTH[clampi(int(e.get("exitNo", 1)), 1, 6)]
		if mode == "satnav": return "At the roundabout, take the %s exit." % n
		if mode == "signs" and e.has("sign_to"): return ""
		if turn == "ahead": return "At the roundabout, follow the road ahead. It's the %s exit." % n
		return "At the roundabout, turn %s, please. It's the %s exit." % [turn, n]
	if turn == "ahead" or (mode == "signs" and e.has("sign_to")): return ""
	if mode == "satnav": return "Turn %s." % turn
	if e.get("emerge", false): return "At the end of the road, turn %s, please." % turn
	if e.kind == "signals" or e.get("control", "") == "signals": return "At the traffic lights, turn %s, please." % turn
	return "Take the next road on the %s, please." % turn


func _directions(s: float, v: float) -> void:
	var before := -999.0
	for e in events:
		if e.kind in MINOR: continue
		var at := float(e.get("sLine", e.s))
		var text := words(e)
		if text != "" and at > s:
			var d := at - s
			var stage := int(_said.get(e.id, 0))
			# Sat-navs speak twice. Nothing is said until the last junction is behind you.
			if mode == "satnav" and stage == 0 and d < 190.0 and d > 165.0 and s > before:
				_said[e.id] = 1
				line("In 200 yards, " + text[0].to_lower() + text.substr(1))
			elif stage < 2 and d < clampf(v * 10.0, 110.0, 240.0) and (s > before - 12.0 or d < 60.0):
				_said[e.id] = 2
				line(text)
			return
		before = float(e.get("sExit", at))


# --- Show me -------------------------------------------------------------------

func _show_me(f: Dictionary, s: float, v: float) -> void:
	if _show_state == "todo" and s > 700.0 and v > 6.0 and out.is_empty() and _quiet <= 0.0 and det._next_event(maxf(220.0, v * 16.0), 30.0).is_empty() and f.get("lead", {}).is_empty():
		_show_state = "asked"
		_show_t = f.t
		_tries = 1
		line("When it's safe, show me how you'd " + SHOW[_show] + ".")
		det.ask_show()
	elif _show_state == "asked" and f.t - _show_t > 25.0:
		if _tries < 2 and det._next_event(200.0, 30.0).is_empty():
			_tries = 2
			_show_t = f.t
			line("Once more, please. Show me how you'd " + SHOW[_show] + ".")
		elif _tries >= 2:
			_show_state = "done"
			_wrong += 1
			line("Don't worry. Carry on.")
			_checks()


# --- Normal stop, independent driving, manoeuvre, emergency stop -------------------

func _places(f: Dictionary, s: float) -> void:
	for e in events:
		if _said.has(e.id): continue
		var d := float(e.s) - s
		if e.kind == "normal_stop" and d < 70.0 and d > -40.0 and _clear_to(s, e.s):
			_said[e.id] = 1
			_stop = e
			det.ask_stop(e.id)
			line("Pull up on the left at a safe place, please.")
		elif e.kind == "manoeuvre" and d < 120.0 and d > -20.0 and _clear_to(s, e.s):
			_said[e.id] = 1
			_start_manoeuvre(e)
			return
		elif e.kind == "emergency" and use_emergency and d < 60.0 and d > -40.0 and _clear_to(s, e.s):
			_said[e.id] = 1
			_em = {"step": "pull", "e": e}
			det.ask_stop(e.id)
			line("Pull up on the left at a safe place, please.")
	if not _stop.is_empty() and det.stopping.is_empty():
		_stop = {}
		if mode == "examiner" and not _said.has("independent"):
			_said["independent"] = 1
			_set_mode("satnav")
			line("Now drive independently. Follow the sat-nav until I say.")
			line("Don't rely on the speeds it shows.")
		line("Drive on when you are ready.")
	if mode != "examiner" and length > 0.0 and s > length - 700.0:
		_set_mode("examiner")
		line("Thank you. That's the end of the independent driving.")
		line("I will direct you from now on.")


## No junction still to deal with between here and there, so the instruction cannot confuse.
func _clear_to(s: float, at: float) -> bool:
	for e in events:
		if e.kind not in MINOR and float(e.get("sExit", e.get("sLine", e.s))) + 5.0 > s and float(e.get("sLine", e.s)) < at: return false
	return true


func _set_mode(m: String) -> void:
	mode = m
	if mode_changed.is_valid(): mode_changed.call(m)


func _emergency(f: Dictionary, v: float) -> bool:
	if _em.is_empty(): return false
	match _em.step:
		"pull":
			if det.stopping.is_empty():
				_em.step = "brief"
				line("Soon I will ask for an emergency stop.")
				line("When I say 'Stop', stop quickly and safely.")
				line("I will check it is safe first.")
				line("Drive on when you are ready.")
		"brief":
			# Only with nobody close behind, on the quiet stretch, at a normal speed.
			var b: Dictionary = f.get("behind", {})
			if out.is_empty() and v > 8.5 and f.t - _em.get("fast", f.t) > 3.0 + float(_rng.seed % 4):
				if (b.is_empty() or b.gap > v * 4.0) and det._next_event(90.0, 10.0).is_empty():
					_em.step = "stop"
					line("Stop!", true)
					last = "Stop!"
			elif v > 8.5 and not _em.has("fast"): _em.fast = f.t
			if _em.step == "brief" and f.get("s", 0.0) > float(_em.e.get("sEnd", 1e9)) - 60.0 and not det._next_event(130.0, 10.0).is_empty(): _em = {}
		"stop":
			if not _em.has("called"):
				_em.called = true
				det.say_stop_now()
			elif det.estop.is_empty():
				_em = {}
				line("Thank you. I will not ask for that again.")
				line("Drive on when you are ready.")
	return not _em.is_empty() and _em.step == "stop"


func _start_manoeuvre(e: Dictionary) -> void:
	_man = {"e": e, "step": "place", "far": 0.0, "from": Vector2(det.f.get("x", 0.0), det.f.get("y", 0.0))}
	match str(e.type):
		"reverse_right": line("Pull up on the right when it is safe, please.")
		"parallel":
			line("Pull up on the left, well before the next parked car.")
		"reverse_bay": line("Turn into the car park, then reverse into a bay.")
		"forward_bay": line("Drive forward into any bay. Finish inside the lines.")


func manoeuvre_done() -> void:
	if not _man.is_empty() and _man.step in ["go", "out"]: _man.finished = true


func _manoeuvre(f: Dictionary, v: float) -> void:
	var type := str(_man.e.type)
	var id := str(_man.e.id)
	if f.v < 0.0: _man.far += v * f.dt
	if _man.from.distance_to(Vector2(f.get("x", 0.0), f.get("y", 0.0))) > 200.0:
		det.drop_manoeuvre()
		_man = {}
		line("Never mind. Carry on along the road.")
		return
	match _man.step:
		"place":
			if type in ["reverse_right", "parallel"]:
				if _still < 1.5: return
				if type == "reverse_right":
					line("Now reverse about two car lengths.")
					line("Keep reasonably close to the kerb.")
				else:
					line("Drive alongside the car ahead, then reverse in.")
					line("Finish within two car lengths, close to the kerb.")
			_man.step = "go"
			det.begin_manoeuvre(type, id)
		"go":
			var over: bool = _man.has("finished")
			if type == "reverse_right" and _man.far > 9.0 and not _man.has("told"):
				_man.told = true
				line("That's far enough. Stop there, please.")
			if type == "reverse_right": over = over or (_man.far > 5.0 and _still > 2.0)
			elif type == "parallel": over = over or (_man.far > 3.0 and _still > 6.0)
			else: over = over or (_still > 4.0 and f.has("bay") and int(f.bay.get("wheels_outside", 1)) == 0 and (type == "forward_bay" or _man.far > 2.0))
			if not over: return
			det.end_manoeuvre()
			if type == "forward_bay":
				_man = {"e": _man.e, "step": "out", "far": 0.0, "from": _man.from}
				det.begin_manoeuvre(type, id + ":out", true)
				line("Now reverse out, to the left or right.")
			else: _finish_manoeuvre()
		"out":
			if _man.has("finished") or (_man.far > 3.0 and f.v > 1.0):
				det.end_manoeuvre()
				_finish_manoeuvre()


func _finish_manoeuvre() -> void:
	_man = {}
	line("Thank you. Drive on when you are ready.")


func save_state() -> Dictionary:
	return {"mode": mode, "phase": phase, "said": _said, "wrong": _wrong, "show": _show, "show_state": _show_state if _show_state != "asked" else "todo", "emergency": use_emergency}.duplicate(true)

func load_state(d: Dictionary) -> void:
	_set_mode(d.mode)
	phase = "drive" if d.phase == "tell" else d.phase
	_said = d.said.duplicate(); _wrong = int(d.wrong); _show = d.show; _show_state = d.show_state; use_emergency = d.emergency
