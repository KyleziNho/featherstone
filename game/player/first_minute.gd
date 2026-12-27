class_name FirstMinute
extends Node
## The tutorial: from sitting down to a first short drive, in one go, about four minutes. The only place that teaches
## the controls. "Get comfortable" in Settings is its first part on its own (level mode "comfort"): seat, wheel, mirrors.
##
## Each step looks at the car, not at buttons, and says the ONE thing to do now: at most four words, the same on the
## windscreen, on the dash and aloud. So a step can never be out of order or stuck: whatever is missing is asked for.
## The next step starts half a second after the last is done; nothing waits for speech, nothing is marked, and the car
## is never moved. After HELP seconds it shows the movement, after MORE it offers another way. Skip does the step for you.

signal say(text: String)          ## not used: a step is shown and spoken, never captioned
signal tell(text: String)         ## aloud only
signal finished(result: Dictionary)
signal noted(text: String)
signal lesson(d: Dictionary)      ## {icon, main, next}: dash_screen.gd and hud.gd
signal moved(step: String)

const SIT := ["seat", "wheel", "rear", "left", "right"]
const MANUAL := ["first", "leave", "off", "go", "brake", "up", "second", "down", "stop", "reverse", "round", "back", "end"]
const AUTOMATIC := ["first", "leave", "go", "brake", "up", "down", "stop", "reverse", "round", "back", "end"]
## What the line under it says while the step before is on.
const NEXT := {"seat": "", "wheel": "Hold the wheel", "rear": "Middle mirror", "left": "Door mirrors", "right": "The other side", "first": "First gear", "leave": "Check mirrors",
	"off": "Handbrake off", "go": "Drive off", "brake": "Brake", "up": "Indicate right", "second": "Second gear", "down": "Indicate left", "stop": "Stop here",
	"reverse": "Reverse gear", "round": "Look all round", "back": "Reverse slowly", "end": "Finished"}
const MIRRORS := ["rear", "left", "right"]
## Highway Code 159: all mirrors, then the blind spot. 202: look all round first, then mainly through the rear window
## while it moves. The words are those of parking_coach.gd.
const LOOKS := {"leave": ["left", "rear", "right", "shoulder_r"], "round": ["shoulder_l", "shoulder_r"]}
const TURNED := 70.0              ## degrees: a head turned this far is looking behind
const GLANCE := 0.3
const KNOCK := {"rear": Vector2(10, -5), "left": Vector2(-5, 4), "right": Vector2(5, 4)}      ## as if somebody else drove it last
const SEEN := "user://first-minute.done"
const TICK := 0.5                 ## seconds the green tick stays before the next step
const HELP := 8.0
const MORE := 16.0
const ONE_OFF := 6.0              ## a hand whose controller is off is waited for this long, then the other will do
const SURE := 0.25                ## seconds the right thing must be true
const TOP := 15.0 / Feel.MPH      ## never faster than this here
const BACK_TOP := 4.0 / Feel.MPH
const ROAD_END := 118.0           ## metres along the practice road where the straight stops
const IN_VIEW := 0.6              ## radians from where the head points
const HOLD := TouchAreas.HOLD
const NOW := TouchAreas.NOW
const KEYS := {"Hold the wheel": "A and D steer", "Move it to suit": "Arrows move it", "See back window": "Arrows turn it", "first": "Full stop: first", "second": "Full stop: second", "neutral": "N: neutral", "reverse": "B: reverse gear",
	"off": "J: handbrake", "on": "J: handbrake", "go": "Hold W: go", "back": "Hold W: go back", "brake": "Hold S: stop", "up": "E: right", "down": "Q: left", "clutch": "Shift: clutch", "start": "G: start",
	"rear": "Hold 2: middle", "left": "Hold 1: left", "right": "Hold 3: right", "shoulder_r": "Shift 3: look right", "shoulder_l": "Shift 1: look left", "drive": "R: drive", "back_gear": "R: reverse"}
const PAD := {"Hold the wheel": "Left stick steers", "Move it to suit": "D-pad moves it", "See back window": "D-pad turns it", "first": "Right stick up-left", "second": "Right stick down-left", "neutral": "D-pad up: neutral", "reverse": "D-pad down: R",
	"off": "B: handbrake", "on": "B: handbrake", "go": "Hold RT: go", "back": "Hold RT: go back", "brake": "Hold LT: stop", "up": "RB: right", "down": "LB: left", "clutch": "Clutch down", "start": "Click right stick",
	"rear": "Look: rear mirror", "left": "Look: left mirror", "right": "Look: right mirror", "shoulder_r": "Look: right shoulder", "shoulder_l": "Look: left shoulder", "drive": "B: drive", "back_gear": "B: reverse"}

var game: Node                    ## main.gd
var setup: Node                   ## setup.gd: mirrors, wheel, seat
var car: PlayerCar
var rig: VRRig
var world: Node
var areas: TouchAreas
var fit_only := false             ## Get comfortable
var order: Array = []
var k := -1
var done := false
var words := ""                   ## what is asked for now
var share := 0.0
var fresh := true                 ## the mirrors were never set by hand
var meter := LookMeter.new()
var log_: Array = []              ## [step, seconds], for the test
var _t := 0.0                     ## seconds on this step
var _cue_t := 0.0                 ## and on this cue
var _good := 0.0
var _gap := 0.0
var _saw := 0.0
var _touched := false
var _circle := false             ## the automatic: Circle instead of the lever
var _by_stick := false            ## the button on the door did not work out: the thumbstick instead
var _still := 0.0
var _glanced := {}                ## looks done in this step
var _want := ""                   ## the look asked for now
var _behind := 0.0                ## seconds of reversing with the head turned
var _head_was := Vector3.INF
var _centred := false
var _at := Vector3.ZERO           ## where the car stood when the step began
var _spoken := {}
var _flat := "keys"
var _picture: Node3D
var _follower: Node3D
var _pill: Node3D
var _pill_text: Label3D
var _poke: Array[Poke] = [Poke.new(), Poke.new()]
var _shown := {}
var _way_words := ""
var _told := {}                   ## what the screens show: {icon, main, next}

var gb: Node:
	get: return car.gearbox


static func wanted(args: Dictionary) -> bool:
	if args.has("first"): return true
	for a in ["nosave", "simvr", "robot", "card", "shot"]: if args.has(a): return false
	return not FileAccess.file_exists(SEEN)


static func remember() -> void:
	var f := FileAccess.open(SEEN, FileAccess.WRITE)
	if f: f.store_string(Time.get_datetime_string_from_system())


# --- Start and end -----------------------------------------------------------------

func start(level: Dictionary, p_car: PlayerCar, p_world: Node) -> void:
	_leave()
	car = p_car; world = p_world; rig = game.rig; areas = rig.areas; setup = game.setup
	fit_only = level.get("mode") == "comfort"
	done = false; words = ""; k = -1; _spoken = {}; _shown = {}; log_ = []; _centred = false
	meter = LookMeter.new()
	_flat = "pad" if not Input.get_connected_joypads().is_empty() else "keys"
	setup.session = self
	fresh = setup.art != null and not setup.all[setup.kind].own
	order = SIT.filter(_fits)
	if not fit_only: order += (MANUAL.filter(func(q): return q != "off" or not own_clutch())) if gb else AUTOMATIC      # with a clutch the handbrake comes off at the bite
	if gb:
		if gb._map != gb.wanted_map(): gb._map = gb.wanted_map()        # this is where the pedals are learned: no separate check
		gb.lever.reset(0); gb.handbrake = true
	car.hold = true
	_told = {}
	if rig.controls: rig.controls.hint_only = true
	_someone_behind()
	_make_pill()
	_go_on.call_deferred()


func _fits(s: String) -> bool:
	if setup.art == null and s in MIRRORS: return false
	return s != "seat" and s != "wheel" or rig.origin != null or (s == "wheel" and fit_only and setup.has_column())


func _exit_tree() -> void: _leave()


## Leaves nothing lit, held, labelled or knocked out of place.
func _leave() -> void:
	if not is_instance_valid(setup) or setup.session != self: return
	setup.session = null
	setup.asking = ""
	setup._drop_all()
	if setup.art:
		for id in MIRRORS: if fresh and not setup.good(id): setup._put(id, setup.best(id))
		setup._switch(0)
		setup._saved("all")
	_clear_step()
	for n in [_follower, _pill]: if is_instance_valid(n): n.queue_free()
	if is_instance_valid(rig):
		if rig.hints: rig.hints.only = []
		if rig.controls: rig.controls.hint_only = false
	lesson.emit({})


func _clear_step() -> void:
	if is_instance_valid(areas): areas.clear()
	if is_instance_valid(_picture): _picture.queue_free()
	_picture = null


func step() -> String: return order[k] if k >= 0 and k < order.size() else ""


func _go_on() -> void:
	if done: return
	_clear_step()
	setup.asking = ""
	k += 1
	_t = 0.0; _cue_t = 0.0; _good = 0.0; _gap = 0.0; _saw = 0.0; _still = 0.0
	_touched = false; _by_stick = false; _circle = false
	_glanced = {}; _want = ""; _behind = 0.0
	_at = car.global_position
	words = ""
	share = float(k) / maxi(order.size(), 1)
	if k >= order.size(): return _end()
	var s := step()
	meter.start()
	if s == "rear" or s == "wheel" and setup.has_column(): setup.asking = s
	if s in MIRRORS:
		if fresh and (s == "rear" or setup.touch_point("Pad/TouchUp")): setup._put(s, setup.angles(s) + KNOCK[s])
		if s != "rear": setup._switch(0)
		if not setup.good(s) or fit_only:
			_picture = load("res://setup/mirror_picture.gd").new()
			car.body.add_child(_picture)
			_picture.show_for(setup, s)
	if s in ["up", "down"]: _no_signal()
	moved.emit(s)


func _no_signal() -> void:
	car.input.indicator = 0
	car.indicator = 0


## This step is right: a green tick for a moment, then the next one.
func _pass() -> void:
	var s := step()
	noted.emit("tutorial: %s in %.1f s" % [s, _t])
	log_.append([s, _t])
	game.audio.play("good", 0.6)
	rig.pulse_both(180.0, 0.5, 0.06)
	if s in MIRRORS:
		setup._drop_all()
		setup._switch(0)
	for id in areas.asked.keys(): areas.done(id)
	areas.show_way([]); areas.point(Vector3.INF); areas.squeeze(-1)
	setup.asking = ""
	if rig.hints: rig.hints.only = ["", ""]
	if is_instance_valid(_picture): _picture.tell(true)
	if s in ["second", "stop"]: _no_signal()
	_gap = TICK
	_tell({"icon": "tick", "main": words, "next": _after()})


## What comes after this step, unless it would only say the same again.
func _after() -> String:
	if k + 1 >= order.size(): return ""
	return NEXT[order[k + 1]] if DashScreen.wrong({"icon": "", "main": words, "next": NEXT[order[k + 1]]}) == "" else ""


func _end() -> void:
	done = true
	share = 1.0
	if not fit_only:
		_keep_looks()
		if not game._testing(): remember()
	var good: Dictionary = {"good": "All set", "fix": "Saved for every drive."} if fit_only else {"good": "You can drive it", "fix": ManualCar.HONEST.reverse if gb else ""}
	_leave()
	finished.emit(good)


## Does this step for them and goes on. Get comfortable: the same button says Next.
func skip() -> void:
	if done or k < 0 or _gap > 0.0: return
	var s := step()
	noted.emit("tutorial: skipped %s after %.1f s" % [s, _t])
	if s in MIRRORS and not setup.good(s): setup._drop_all(); setup._put(s, setup.best(s))
	elif gb: match s:
		"first": gb.lever.held = false; gb.lever.send(1)
		"second": gb.lever.held = false; gb.lever.send(2)
		"off": gb.set_handbrake(false)
		"reverse": if car.speed_mph < 1.0: gb.lever.held = false; gb.lever.send(-1)
	else: match s:
		"first": car.set_gear("D")
		"reverse": car.set_gear("R")
	log_.append([s, _t])
	_go_on()


func chosen(id: String) -> void: if id == "next": skip()


func repeat_last() -> void: if not done and words != "": tell.emit(words)


func own_clutch() -> bool: return gb != null and gb.drive.help != 0


## The same angles as a headset check would measure, kept for the marking.
func _keep_looks() -> void:
	if rig.controls == null or meter.found.is_empty(): return
	var bad := Look.odd(meter.found)
	if not bad.is_empty(): noted.emit("looks not kept: " + ", ".join(bad))
	game.look.learn_all(meter.found)
	game.look.save()


## A car waiting behind, so the mirrors have something to show.
func _someone_behind() -> void:
	if is_instance_valid(_follower): _follower.queue_free()
	_follower = load("res://art/art.gd").vehicle("hatchback", Color(0.16, 0.30, 0.55))
	world.add_child(_follower)
	_follower.global_transform = car.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 0, 13.0))


# --- What to do now ------------------------------------------------------------------

## The one thing to do now, from how the car is: {id, main, icon, why, ask: [[area, colour]], left, right: labels on the
## gloves, squeeze: hand, way: points the hand follows, point: [at, way]}. {ok = true}: this step is done.
func _now() -> Dictionary:
	var s := step()
	if s in SIT: return _sit(s)
	if LOOKS.has(s): return _looks(s)
	if gb and not gb.running and not s in ["up", "down"]: return _restart()
	match s:
		"first": return {"ok": true} if _in(1) else _gear(1)
		"off": return _brake_off()
		"go": return {"ok": true} if car.speed_mph > 7.0 else _go(1)
		"brake": return _stop() if car.speed_mph > 0.3 or _t < 0.4 else _neutral()
		"up", "down": return _signal(s)
		"second":
			if gb.gear == 2 and car.speed_mph < 4.0: return _gear(1)                  # too slow for second, or it stalled: first again
			if gb.gear == 2: return {"ok": true} if not own_clutch() or gb.clutch < 0.2 else _pedal("up2", "Clutch up", "clutch", 0, "L2  Clutch")
			if car.speed_mph < 7.0 and _road_left() > 8.0 and (gb.gear != 1 or not gb.lever.held): return _go(1)
			return _gear(2)
		"stop", "end":
			if car.speed_mph > 0.3: return _stop()
			if gb == null: return {"ok": true}
			if not gb.handbrake: return _button("on", "Handbrake on", "handbrake-on", "Circle")
			return _neutral()
		"reverse":
			if car.speed_mph > 0.3: return _stop()
			return {"ok": true} if _in(-1) else _gear(-1)
		"back":
			var gone: float = (car.global_position - _at).dot(car.global_basis.z)
			if gone > 1.5 and (_behind > 0.5 or rig.origin == null): return {"ok": true}
			return _look_behind(_go(-1))
	return {"ok": true}


func _in(g: int) -> bool: return gb.gear == g if gb else car.gear == ("D" if g > 0 else "R")
func _road_left() -> float: return ROAD_END - world.locate(car.global_position).x


## Hands may rest on the wheel with no button at all (rest_hold.gd, from the PC). Then L1 is only for moving things.
func _rests() -> bool: return rig.controls != null and "rest" in rig.controls and rig.controls.rest


func _grip(i: int, what: String) -> String: return what if rig.controls and rig.controls.auto else ["L1  ", "R1  "][i] + what


func _missing(i: int) -> Dictionary:
	return {"id": "off%d" % i, "main": "PS: %s controller" % ["left", "right"][i], "why": "Press the PS button to wake it.", "icon": "warn"}


func _sit(s: String) -> Dictionary:
	match s:
		"seat":
			var c := {"id": s, "main": "Look ahead", "icon": "look", "why": "Sit back in your chair first.", "left": "Stick  Closer, back", "right": "Stick  Up, down"}
			if not hands_on(): c.main = "Sit back, look ahead"
			if _cue_t > HELP and not _centred:
				c.merge({"main": "Press Triangle", "id": "centre", "left": "Triangle"}, true)
			if _centred and not fit_only: c.ok = true
			return c
		"wheel":
			var n := 0
			for i in 2: if setup.held[i] == "wheel" or rig.grab.held[i]: n += 1
			var enough := 1 if (_off(0) or _off(1)) and _t > ONE_OFF else 2
			if not hands_on(): return {"id": "fit", "main": "Move it to suit", "icon": "wheel", "ok": _touched and not fit_only}
			if n >= enough: _touched = true
			elif not _touched or setup.held.has("wheel"):
				for i in 2: if _off(i) and n == 0 and _t < ONE_OFF: return _missing(i)
				return {"id": s, "main": "Rest hands on wheel" if _rests() else "Hold the wheel", "icon": "hands", "ask": [["wheel", HOLD]], "left": "" if _rests() else _grip(0, "Hold"), "right": "" if _rests() else _grip(1, "Hold")}
			if not setup.has_column(): return {"ok": true}
			var c := {"id": "fit", "main": "Move it to suit", "icon": "wheel", "why": "Up, down, closer, further. Then let go.", "ask": [["wheel", NOW]], "left": _grip(0, "Move") if _rests() else "", "right": _grip(1, "Move") if _rests() else ""}
			c.ok = not setup.held.has("wheel") and not _rests() or _still > (1.5 if fit_only else 2.5)
			return c
		"rear":
			if setup.good(s) and not (fit_only and not _touched): return _seen_mirror(s)
			if not hands_on(): return {"id": s, "main": "See back window", "icon": "mirror"}
			if not setup.held.has("rear"):
				var c := {"id": s, "main": "Hold the mirror", "icon": "mirror", "ask": [["rear", HOLD]], "left": _grip(0, "Hold")}
				if _off(0): c.left = ""; c.right = _grip(1, "Hold")
				return c
			_touched = true
			return {"id": "turn", "main": "See back window", "icon": "mirror", "ask": [["rear", NOW]], "why": "Like the small picture."}
	# The door mirrors.
	if setup.good(s) and not (fit_only and not _touched): return _seen_mirror(s)
	if not hands_on(): return {"id": s, "main": "See back window", "icon": "mirror"}
	var side: int = -1 if s == "left" else 1
	_by_stick = _by_stick or _cue_t > MORE and _shown.get("id") in ["pad", s] and setup.moving == "" and not _off(0)
	if setup.touch_point("Pad/TouchUp") == null or _by_stick:
		return {"id": s, "main": "Left stick turns it", "icon": "mirror", "left": "Stick"}
	if setup.side != side: return {"id": s, "main": "Press %s" % s, "icon": "mirror", "touch": "Switch/Touch" + s.capitalize(), "ask": [["finger", HOLD]]}
	_touched = _touched or setup.moving != ""
	var a: String = setup.advice(s)
	var to := "Up" if a.begins_with("Up") else "Down" if a.begins_with("Down") else "Left" if a.ends_with("left") else "Right"
	return {"id": "pad", "main": "Press the lit button", "icon": "mirror", "touch": "Pad/Touch" + to, "ask": [["finger", HOLD]], "why": "Thin strip of car, horizon halfway."}


## The mirror is right. Whoever just set it was looking at it: that angle is kept, and only asked for if it was missed.
func _seen_mirror(s: String) -> Dictionary:
	if fit_only: return {"ok": true, "id": "good", "main": words, "icon": "mirror"} if not setup.held.has(s) and setup.moving == "" else {"id": "good", "main": words if words != "" else "Let go", "icon": "tick"}
	if meter.found.has(s) or not hands_on() and rig.origin == null: return {"ok": true}
	return _look(s, "See %s mirror" % {"rear": "middle"}.get(s, s), "mirror", "")


## Some looks in a row, each one a glance. One whose angle is not known yet is held a little longer, to measure it.
func _looks(s: String) -> Dictionary:
	for l in LOOKS[s]:
		if _glanced.has(l): continue
		if _want != l: _want = l; _saw = 0.0; _cue_t = 0.0
		_saw = _saw + get_process_delta_time() if _looks_at(l) else 0.0
		if _saw > (GLANCE if meter.found.has(l) or rig.origin == null else 0.9): _glanced[l] = true; continue
		var side: String = {"shoulder_l": "Left shoulder", "shoulder_r": "Right shoulder"}.get(l, "")
		var c := _look_cue(l, "Look all round" if s == "round" else side if side != "" else "Check mirrors", "mirror" if side == "" else "shoulder-left" if l == "shoulder_l" else "shoulder-right",
			"Both shoulders and every mirror." if s == "round" else "All three." if side == "" else "Bikes hide there.")
		if s == "round": c.next = side
		elif side == "": c.next = "Right shoulder"
		return c
	return {"ok": true}


func _looks_at(l: String) -> bool:
	var head := Vector2(car.head_yaw, car.head_pitch)
	return game.look.target(head.x, head.y) == l or meter.found.has(l) and head.distance_to(meter.found[l]) < 12.0


## Reversing: the head goes round before the car does, and stays there.
func _look_behind(c: Dictionary) -> Dictionary:
	if c.get("id") != "back" or rig.origin == null: return c
	if absf(car.head_yaw) > TURNED or _t > MORE:
		if car.speed < -0.1: _behind += get_process_delta_time()
		return c
	return {"id": "behind", "main": "Look behind", "icon": "look", "why": "Mostly through the back window.", "next": "Reverse slowly", "key": "back", "point": _look_cue("shoulder_l", "", "", "").get("point", [])}


func _look(s: String, main: String, icon: String, why: String) -> Dictionary:
	var there: bool = game.look.target(car.head_yaw, car.head_pitch) == s
	_saw = _saw + get_process_delta_time() if there else 0.0
	if meter.found.has(s) or _saw > 0.9 or (rig.origin == null and _saw > 0.3): return {"ok": true}
	_want = s
	return _look_cue(s, main, icon, why)


func _look_cue(s: String, main: String, icon: String, why: String) -> Dictionary:
	var c := {"id": "look", "main": main, "icon": icon, "why": why, "key": s, "left": _foot().strip_edges() if gb and gb.gear != 0 else ""}
	if rig.origin and _cue_t > HELP: c.main = "Turn your whole head"
	var way: Vector2 = Look.TYPICAL[s]
	if rig.origin and absf(car.head_yaw - way.x) > 25.0: c.point = [rig.eye() + Basis.from_euler(Vector3(deg_to_rad(-6.0), deg_to_rad(-24.0 * signf(way.x)), 0)) * Vector3.FORWARD * 0.75, Vector3(signf(way.x), 0, 0)]
	return c


# --- The stick, the pedals, the stalk ---------------------------------------------------------------

func _gear(g: int) -> Dictionary:
	var key: String = {1: "first", 2: "second", -1: "reverse", 0: "neutral"}[g]
	if gb == null: return _selector(g, key)
	if own_clutch() and gb.clutch < 0.8: return _pedal("clutch", "Clutch down", "clutch", 0, "L2  Clutch")
	if not hands_on(): return {"id": key, "main": key, "icon": "lever", "key": key}
	if _off(0): return {"id": "spare", "main": "Press Cross" if g > 0 else "Click right stick", "icon": "lever", "right": "Cross" if g > 0 else "Click stick"}
	if not gb.lever.held: return {"id": "take", "main": "Hold the stick", "icon": "lever", "ask": [["lever", HOLD]], "left": _foot() + _grip(0, "Hold")}
	if _shown.get("id") != key: _way_words = _way_to(g)             # said once, not again half way there
	return {"id": key, "main": _way_words, "icon": "lever", "ask": [["lever", NOW]], "way": _stick_way(g), "left": _foot().strip_edges(), "why": "" if g != -1 else "In your own car it may be elsewhere."}


## With a clutch of one's own: out of gear before the foot comes up, as in the real car.
func _neutral() -> Dictionary:
	if not own_clutch() or gb.gear == 0 or _off(0): return {"ok": true}
	var c := _gear(0)
	if c.id == "neutral": c.main = "Stick to the middle"
	return c


## With a clutch on L2 it stays down until the gear is in.
func _foot() -> String: return "L2  Keep down\n" if own_clutch() and gb._map == "left_foot" else ""


## The words come from the gate itself, so they stay right whichever pattern it has.
func _way_to(g: int) -> String:
	var to: Vector2 = gb.lever.slot(g)
	var from: Vector2 = gb.lever.pos
	var along := "forward" if to.y < 0.0 else "back"
	if absf(to.x - from.x) < 0.015: return "Straight %s" % along
	return "%s, then %s" % ["Left" if to.x < from.x else "Right", along]


func _stick_way(g: int) -> PackedVector3Array:
	var at: Transform3D = car.body.global_transform.affine_inverse() * gb._root.global_transform
	var to: Vector2 = gb.lever.slot(g)
	var p: Vector2 = gb.lever.pos
	var up: float = gb.Model.LEN + 0.06
	var out := PackedVector3Array()
	for q in [p, Vector2(p.x, 0), Vector2(to.x, 0), to]: out.append(at * Vector3(q.x, up, q.y))
	return out


## The automatic: brake first, then the selector.
func _selector(g: int, key: String) -> Dictionary:
	if not hands_on(): return {"id": key, "main": key, "icon": "lever", "key": "drive" if g > 0 else "back_gear"}
	if car.input.brake < 0.1: return _pedal("foot", "Hold the brake", "brake", 0, "L2  Brake", "stop") if not _off(0) else _stop()
	var foot := "L2  Keep down\n" if not _off(0) else ""
	if _cue_t > MORE and _shown.get("id") in ["take", key] or _circle or _off(0):
		_circle = true
		return {"id": "circle", "main": "Press Circle", "icon": "lever", "left": foot.strip_edges(), "right": "Circle" if foot != "" else "Stick  Keep back\nCircle"}
	if not rig.controls.holding("selector"): return {"id": "take", "main": "Hold the lever", "icon": "lever", "ask": [["selector", HOLD]], "left": foot + _grip(0, "Hold")}
	var by: int = HandControls.GEARS.find("D" if g > 0 else "R") - HandControls.GEARS.find(car.gear)
	var knob: Vector3 = game.cockpit.knob()
	if _shown.get("id") != key: _way_words = "%s to %s" % ["Back" if by > 0 else "Forward", "D" if g > 0 else "R"]
	return {"id": key, "main": _way_words, "icon": "lever", "ask": [["selector", NOW]], "left": foot.strip_edges(), "way": PackedVector3Array([knob + Vector3(0, 0.05, 0), knob + Vector3(0, 0.05, by * Cockpit.PLACE)])}


func _brake_off() -> Dictionary: return {"ok": true} if not gb.handbrake else _button("off", "Handbrake off", "handbrake-off", "Circle")


func _button(id: String, main: String, icon: String, what: String) -> Dictionary: return {"id": id, "main": main, "icon": icon, "right": what, "key": id, "why": "The lever works by hand too."} if not _off(1) else _missing(1)


func _pedal(id: String, main: String, key: String, hand: int, label: String, icon := "slow") -> Dictionary:
	if _off(hand): return _missing(hand)
	return {"id": id, "main": main, "icon": icon, "squeeze": hand, ["left", "right"][hand]: label, "key": key}


## Moving off, in whatever state the car is: gear, handbrake, then the pedals.
func _go(g: int) -> Dictionary:
	if gb and (gb.gear < 1 if g > 0 else gb.gear != -1): return _gear(g)
	if gb == null and not _in(g): return _gear(g)
	if hands_on() and rig.spare.waiting: return _stop()              # no L2: the car waits until the other brake has been used once
	# With the left controller off the car holds the brake itself until go is pressed (manual_gearbox.gd).
	if car.input.brake > 0.1 and car.speed_mph < 1.0 and hands_on() and (not _off(0) or rig.stick(1).y < -0.3):
		return {"id": "lift", "main": "Let the brake go", "icon": "go", "left": "L2  Let go" if not own_clutch() and not _off(0) else _foot().strip_edges(), "right": "Stick  Let go" if own_clutch() or _off(0) else ""}
	var key := "go" if g > 0 else "back"
	if g > 0 and hands_on() and not rig.on_stick() and not _off(1) and not (rig.grab.held[0] or rig.grab.held[1]):
		return {"id": "hold", "main": "Hold the wheel", "icon": "hands", "ask": [["wheel", HOLD]], "left": _foot().strip_edges(), "right": "" if _rests() else _grip(1, "Hold")}
	if own_clutch() and gb.clutch > 0.05:
		if car.input.throttle < 0.10: return _pedal("gas", "A little gas", key, 1, "R2  Go", "go").merged({"left": _foot().strip_edges()})
		if gb.handbrake and gb.drive.grip < 0.05: return _pedal("bite", "Clutch up slowly", "clutch", 0, "L2  Clutch").merged({"right": "R2  Keep gas"})
		if gb.handbrake: return _button("off", "Handbrake off", "handbrake-off", "Circle").merged({"left": "L2  Keep still", "right": "R2  Keep gas\nCircle"}, true)
		return _pedal("up", "Clutch slowly up", "clutch", 0, "L2  Clutch").merged({"right": "R2  Keep gas"})
	if gb and gb.handbrake: return _button("off", "Handbrake off", "handbrake-off", "Circle")
	return _pedal(key, "Gently go" if g > 0 else "Reverse slowly", key, 1, "R2  Go", "go")


func _stop() -> Dictionary:
	# Brake first, the clutch only just before it stops. The other way round is coasting.
	if own_clutch() and car.speed_mph < 6.0 and gb.gear != 0 and gb.clutch < 0.5: return _pedal("clutch", "Clutch down", "clutch", 0, "L2  Clutch").merged({"right": "Stick  Keep back"})
	if hands_on() and (_off(0) or gb and gb._map == "left_foot"):
		return {"id": "brake", "main": "Stick back: brake", "icon": "stop", "left": _foot().strip_edges() if own_clutch() and gb.clutch > 0.5 else "", "right": "Stick back"}
	return _pedal("brake", "Brake to a stop", "brake", 0, "L2  Brake", "stop")


func _restart() -> Dictionary:
	if not gb.handbrake: return _button("on", "Handbrake on", "handbrake-on", "Circle")
	if gb.clutch < 0.8 and own_clutch(): return _pedal("clutch", "Clutch down", "clutch", 0, "L2  Clutch")
	return {"id": "start", "main": "Click right stick", "icon": "again", "left": _foot().strip_edges(), "right": "Click stick", "key": "start", "why": "It stalled. Everybody does that."}


## A real UK stalk: up is right, down is left.
func _signal(s: String) -> Dictionary:
	var want := 1 if s == "up" else -1
	if car.indicator == want: return {"ok": true}
	var other: String = "Cross" if want > 0 else "Square"
	var c := {"id": s, "main": "Push stalk %s: %s" % [s, "right" if want > 0 else "left"], "icon": "turn-right" if want > 0 else "turn-left", "key": s, "ask": [["stalk", HOLD]], ["left", "right"][int(_off(0))]: "" if _rests() else _grip(int(_off(0)), "Hold")}
	if hands_on() and rig.controls.holding("stalk") or _cue_t > HELP:
		c.ask = [["stalk", NOW]]
		c.way = _stalk_way(want)
	var hand := 1 if want > 0 else 0
	if hands_on() and (_off(0) or _cue_t > MORE) and not _off(hand):
		c.main = "%s: %s" % [other, "right" if want > 0 else "left"]
		c.ask = []; c.erase("way"); c.erase("left"); c.erase("right"); c[["left", "right"][hand]] = other
	return c


func _stalk_way(up: int) -> PackedVector3Array:
	var p: Vector3 = game.cockpit.stalk_point(1.0) + Vector3(0, 0, 0.03)
	return [p, p + game.cockpit.stalk_up() * 0.06 * up]


# --- Every frame ---------------------------------------------------------------------------

func _off(i: int) -> bool: return hands_on() and rig.spare.off[i]
func hands_on() -> bool: return rig.controls != null and not rig.no_controllers()


func _physics_process(_dt: float) -> void:
	if car == null or done or k < 0: return
	# Gentle, and never past the end of the straight, however long go is held.
	if car.speed > 0.0: car.speed = minf(car.speed, minf(TOP, sqrt(maxf(0.0, 2.0 * 0.9 * _road_left()))))
	else: car.speed = maxf(car.speed, -BACK_TOP)


func _process(dt: float) -> void:
	if car == null or done or k < 0: return
	if game.state != game.State.DRIVE:
		areas.clear()
		if _pill: _pill.visible = false
		if _picture: _picture.visible = false
		return
	if _picture: _picture.visible = true
	car.enabled = not step() in SIT
	_press(dt)
	if done: return
	_measure(dt)
	if _gap > 0.0:
		_gap -= dt
		if _gap <= 0.0: _go_on()
		return
	_t += dt
	_cue_t += dt
	var c := _now()
	var ok: bool = c.get("ok", false)
	_good = _good + dt if ok else 0.0
	if ok and not c.has("main"): c = _shown.duplicate()
	if _good > SURE: _pass()
	elif not c.is_empty(): _show(c)


## The head, the seat and the wheel, while a step needs them.
func _measure(dt: float) -> void:
	var s := step()
	if s in SIT: setup.nudge("tilt" if s == "wheel" and Input.is_physical_key_pressed(KEY_SHIFT) else s, _arrows(), dt)
	if rig.origin == null: return
	var head := Vector2(car.head_yaw, car.head_pitch)
	match s:
		"seat":
			var f: Vector3 = -rig.camera.global_basis.z
			_still = _still + dt if _head_was != Vector3.INF and f.angle_to(_head_was) < 0.010 else maxf(_still - dt, 0.0)
			_head_was = f
			var go := Vector2(rig.stick(0).y, rig.stick(1).y)
			for i in 2: if absf(go[i]) < 0.3: go[i] = 0.0
			if go != Vector2.ZERO: rig.move_seat(Vector3(0, go.y, -go.x) * 0.06 * dt); game.mirrors.adjust(rig.eye()); _still = 0.0
			if not _centred and _still > 0.6 and _t > 1.2 and absf(head.x) < 40.0 and absf(head.y) < 25.0: centre()
			elif _centred: meter.update("", head, dt)
		"wheel":
			var v := 0.0
			for i in 2: v = maxf(v, rig.grab.speed if rig.grab.held[i] else 0.0)
			_still = _still + dt if _touched and setup.column().distance_to(_column_was) < 0.0004 and absf(v) < 5.0 else 0.0
			_column_was = setup.column()
		_:
			# While a mirror is being set the eyes also go to the hand: then only a head turned to that mirror is measured.
			var l: String = s if s in MIRRORS else _want if LOOKS.has(s) else ""
			if l != "" and _gap <= 0.0 and not meter.found.has(l) and (_shown.get("id") == "look" or game.look.target(head.x, head.y) == l): meter.update(l, head, dt)


var _column_was := Vector3.ZERO


## Puts the eyes in the seat. By itself when the head is still, or with Triangle.
func centre() -> void:
	if not _centred: rig.recentre()
	_centred = true
	meter.ahead = Vector2.ZERO
	game.mirrors.adjust(rig.eye())
	game._seat_found()


# --- Showing it --------------------------------------------------------------------------------

func _show(c: Dictionary) -> void:
	if c.id != _shown.get("id"):
		_cue_t = 0.0
		c = _now()                       # the late hint of the cue before is not for this one
		if c.get("ok", false): return
	var by: Dictionary = KEYS if _flat == "keys" else PAD
	if not hands_on(): c.main = by.get(c.get("key", c.main), c.main)
	if c.main != words or c.id != _shown.get("id"):
		words = c.main
		var why: String = c.get("why", "")
		if not _spoken.has(words) or rig.origin and absf(car.head_yaw) > 60.0 and step() in ["back", "end"]:      # nothing to read behind you: say it
			tell.emit(words + (". " + why if why != "" and not _spoken.has(why) else ""))
			_spoken[words] = true
			_spoken[why] = true
	_shown = c
	_tell({"icon": c.icon, "main": c.main, "next": c.next if c.has("next") and hands_on() else _after()})
	if not hands_on():
		areas.clear()
		return
	if c.has("touch"): areas.touch = setup.touch_point(c.touch)
	areas.ask_only(c.get("ask", []))
	areas.squeeze(c.get("squeeze", -1))
	areas.show_way(c.get("way", PackedVector3Array()) if c.id in ["first", "second", "reverse", "neutral"] or _cue_t > HELP or rig.controls.holding("stalk") else PackedVector3Array())
	var a: Array = c.get("point", [])
	if a.is_empty() and not c.get("ask", []).is_empty(): a = _where(c.ask[0][0])
	if a.is_empty(): areas.point(Vector3.INF)
	else: areas.point(a[0], a[1])
	rig.hints.only = [c.get("left", ""), c.get("right", "")]
	rig.hints.now = c.id in ["go", "back", "brake", "off", "on", "lift", "gas", "clutch", "up2", "start", "foot", "circle"]
	rig.presence._sign_t = HandPresence.DRIVE_PROMPT          # a sleeping controller is said here, not twice


## Out of sight, or not found after a while: an arrow. Just under the view it points the way to turn the head.
func _where(id: String) -> Array:
	var l := areas.line(id)
	if l.is_empty(): return []
	var at: Vector3 = (l[0] + l[1]) * 0.5
	var eye: Vector3 = car.body.global_transform.affine_inverse() * rig.camera.global_position
	var ahead: Vector3 = car.body.global_basis.inverse() * -rig.camera.global_basis.z
	if ahead.angle_to(at - eye) > IN_VIEW + (0.0 if _cue_t > 2.0 else 0.35):
		var turn := ahead.slerp((at - eye).normalized(), 0.35 / maxf(ahead.angle_to(at - eye), 0.36))
		return [eye + turn * 0.60, at - (eye + turn * 0.60)]
	return [at + Vector3(0, areas.shown(id) + 0.045, 0), Vector3.DOWN] if _cue_t > HELP else []


func _tell(d: Dictionary) -> void:
	if d == _told: return
	_told = d
	lesson.emit(d)


## Skip: a small button over the centre screen, for a fingertip. In Get comfortable it says Next.
func _make_pill() -> void:
	if is_instance_valid(_pill): _pill.queue_free()
	_pill = Node3D.new()
	car.body.add_child(_pill)
	_pill.add_child(CardPanel.plate(Vector2(0.10, 0.040), CardPanel.BASE, 0.018, 6))
	_pill_text = CardPanel.text("Skip", 0.020)
	_pill_text.position.z = 0.002
	_pill_text.render_priority = 8
	_pill.add_child(_pill_text)
	_place_pill()


func _place_pill() -> void:
	var at := Vector3(0.0, 0.80, -0.46) + (Vector3.ZERO if game.cockpit.kind == "celica" else Vector3(0.05, 0.12, 0.0))
	_pill.transform = Transform3D(Basis.looking_at(at - rig.eye(), Vector3.UP), at)


func _press(_dt: float) -> void:
	_pill.visible = hands_on() and _gap <= 0.0
	if not _pill.visible: return
	_place_pill()
	var s := step()
	var right: bool = fit_only and (not s in MIRRORS or setup.good(s))
	_pill_text.text = "Next" if right else "Do it for me" if _t > MORE and not fit_only else "Skip"
	var plate: MeshInstance3D = _pill.get_child(0)
	var wide := 0.10 if _pill_text.text.length() < 6 else 0.17
	(plate.mesh as QuadMesh).size.x = wide
	(plate.material_override as ShaderMaterial).set_shader_parameter("size", Vector2(wide, 0.040))
	var lit := false
	for i in 2:
		var tip: Vector3 = _pill.global_transform.affine_inverse() * rig.fingertip(i)
		var on: bool = rig.tracked(i) and not rig.grab.held[i] and setup.held[i] == "" and not (gb and gb.holds(i)) and absf(tip.x) < wide * 0.5 + 0.01 and absf(tip.y) < 0.032
		var hit := _poke[i].update("skip" if on else "", tip.z)
		if _poke[i].over != "": lit = true; rig.presence.pointing[i] = true
		if hit != "":
			rig.pulse(i, 200.0, 0.7, 0.03)
			game.audio.play("pick")
			skip()
			return
	_pill_text.modulate = TouchAreas.HOLD if lit or _t > MORE else CardPanel.INK


# --- Keys and pad --------------------------------------------------------------------------------

func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed: _flat = "keys"
	elif e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5): _flat = "pad"


func _arrows() -> Vector2:
	var w := Vector2(float(Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_LEFT)), float(Input.is_physical_key_pressed(KEY_UP)) - float(Input.is_physical_key_pressed(KEY_DOWN)))
	for id in Input.get_connected_joypads():
		w += Vector2(float(Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_RIGHT)) - float(Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_LEFT)), float(Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_UP)) - float(Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_DOWN)))
	if rig.origin and step() in ["left", "right"] and rig.stick(0).length() > 0.3: w += rig.stick(0)
	return w.clamp(-Vector2.ONE, Vector2.ONE)


## Tab or the pad's right shoulder skips. The arrows belong to the mirrors while they are being set.
func key(e: InputEvent) -> bool:
	if done or k < 0 or game.state != game.State.DRIVE: return false
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_TAB: skip(); return true
	if not step() in SIT: return false
	if e is InputEventKey: return e.physical_keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]
	if e is InputEventJoypadButton: return e.button_index in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN]
	return false


## Flat screen: where the camera looks while something is being set, [yaw to the left, pitch], or [].
func looking() -> Array:
	if not step() in MIRRORS or setup.art == null or done: return []
	var d: Vector3 = (setup._glass(step()).origin - rig.eye()).normalized()
	var a := Vector2(rad_to_deg(atan2(d.x, -d.z)), rad_to_deg(asin(d.y)))
	return {"rear": [-(a.x + 4), -10.0], "left": [-(a.x + 13), -14.0], "right": [-(a.x - 22), -9.0]}[step()]
