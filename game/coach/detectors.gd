extends RefCounted
## Turns what the car, driver and traffic did into chances and faults on the ledger.
## Input: one Dictionary per tick (coach/INPUTS.md). A missing key means "not known" and is never marked.

const MS := 0.44704
const HEAD_FOR := {"emerge": "junction_obs", "crossing": "judge_crossing", "meeting": "judge_meeting", "overtake": "judge_overtaking",
	"lane": "position_lane", "moveoff": "move_off_safely", "cyclist": "judge_overtaking", "hook": "junction_obs"}
const MAN := {"reverse_right": "reverse_right", "reverse_bay": "reverse_park", "parallel": "reverse_park", "forward_bay": "forward_park"}

## Route events that are not junctions or crossings.
const QUIET := ["limit", "bend", "normal_stop", "manoeuvre", "emergency", "ahead", "loop"]

## Something needed was done well. Comes from the very test that marks it, so it is never followed by "missed".
## look kinds: mirror, blind_spot, junction, look_round. Others: gave_way, rider, hazard, hill_start, gear_change, clean_junction, clean_roundabout.
signal good(kind: String, id: String)
const Manual := preload("res://coach/manual.gd")
var gears := Manual.new()         ## clutch, gears and handbrake, only in the manual car
var led: RefCounted
var th: Dictionary
var events: Array = []            ## route events in order
var f := {}                       ## this tick
var t := 0.0
var v := 0.0                      ## m/s, never negative
var mph := 0.0
var s := -1.0
var seen := {}                    ## last time the head pointed at: any left right shoulder_l shoulder_r rear L R
var blind_t := -99.0              ## last time we could not trust the head direction
var act := {}                     ## junctions and crossings in progress
var done := {}                    ## finished event ids
var hold := {}                    ## running timers
var man := {}                     ## manoeuvre in progress
var parked := false               ## pulled up at the roadside
var parked_side := "left"
var stopping := {}                ## a normal stop has been asked for
var estop := {}
var show_t := -99.0
var show_lat := 0.0
var _conf := {}
var _them := -99.0                ## last time someone had to brake for us and it was not our doing
var _stood := 0.0                 ## seconds we have been standing still
var _rolled := 0.0                ## metres rolled back since last going forwards
var _rolled_t := -99.0            ## last time we were rolling back
var _red_t := -99.0               ## last time we went through a red light
var _haz := {}
var _pass := {}
var _maybe: Array = []            ## position faults waiting to see if a parked car explains them
var _go := {}
var _ind := 0
var _ind_t := -99.0
var _ind_s := -999.0
var _brk := {}
var _brk_end := -99.0
var _brk_n := 0
var _limit := 0
var _limit_t := -99.0
var _lane := ""
var _lead := ""
var _lead_t := 0.0
var _bump := {}
var _left_on := -1.0
var _bend_t := -99.0
var _n := 0
var _amber_t := -99.0
var _haz_t := -99.0
var _parked_t := -99.0
var _drive_t := 0.0
var _praised := {}
var _in := {}                     ## seconds the head has been in each place
var _out := {}                    ## seconds since it left, so one lost tick does not restart the count
var _clean: Array = []            ## junctions waiting for a last check
var _back := 0.0
var _off_n := 0
var _meets := {}                  ## narrow places we are at, by id
var _meet_t := -99.0              ## last time an oncoming car and a narrow place explained what we did
var _ride := {}                   ## cyclists and motorbikes near us
var _ride_t := -99.0              ## last time moving out for one was right
var _ride_slow := false           ## and it was slow enough to cross a solid line for (HC rule 129)
var _rude := {}                   ## id -> {t, v, react}: a driver breaking a rule right in front of us
const HALF := 0.89                ## half the width of the car (player/feel.gd)
const LANE_NOTE := "Lane not checked here: we cannot read the arrows. Ask your instructor."
var _hit_t := -99.0
var _sure := ""
var _nice := {}                   ## hazard -> when we last praised it
var _broke := {}                  ## id -> last time that driver was breaking a rule
var _off_t := -99.0               ## last time we set off from the side of the road


var placed := false                ## started part way along, standing in our lane ("Retry this bit")
var _odo := 0.0
var _crash := {}                  ## the last thing we hit: {last, odo, marked}. Hitting it again, or being pushed on, is the same crash
var _off_place := false           ## the car rolled on with nobody driving: where it stands is not the learner's doing

## A fair place to start again: not in or just before a junction, so there is time to look and signal.
func safe_start(at: float) -> float:
	for i in 8:
		var hit := false
		for e in events:
			if e.kind in ["turn", "roundabout", "signals", "crossing"] and at > float(e.get("sLine", e.s)) - 75.0 and at < float(e.get("sExit", e.get("sLine", e.s))) + 8.0:
				at = float(e.get("sLine", e.s)) - 80.0
				hit = true
		if not hit: break
	return maxf(at, 0.0)

func setup(ledger: RefCounted, route_events: Array, from_s := 0.0) -> void:
	placed = from_s > 0.0
	led = ledger
	gears.setup(self)
	th = ledger.th
	events = route_events
	for e in events:
		if float(e.get("sLine", e.s)) < from_s: done[e.id] = true


## The car was on its own for a while (headset off, or both controllers out of sight). Nothing that began then, or was half
## seen, is judged. What is still well ahead starts afresh; what we are already in is left out.
func catch_up(frame: Dictionary) -> void:
	f = frame
	t = f.t
	s = float(f.get("s", -1.0))
	nobody_drove()

func nobody_drove() -> void:
	for id in act.keys():
		var e: Dictionary = act[id].e
		led.close(id)
		if float(e.get("sLine", e.s)) - s < 40.0:
			done[id] = true
			led.couldnt_tell("junction_obs" if e.kind != "crossing" else "pedestrian_crossings", id, "Nobody was driving.")
	for e in events: if float(e.get("sLine", e.s)) < s: done[e.id] = true
	for d in [act, hold, _conf, _haz, _pass, _brk, _bump, _meets, _ride, _rude, _go, _crash]: d.clear()
	_maybe.clear()
	_clean.clear()
	for e in events: if e.has("ring") and s > float(e.sLine) - 60.0 and s < float(e.sExit) + 40.0: _left_out = e.id      # not judged this time
	_rings = {}
	_stood = 0.0
	_rolled = 0.0
	_left_on = -1.0
	_lane = ""
	_ind_t = t
	_ind_s = s
	_hit_t = -99.0
	_off_t = -99.0
	placed = true
	_odo = 0.0
	_off_place = true
	gears.nobody_drove()


# --- Helpers ----------------------------------------------------------------

func _at() -> Dictionary:
	return {"t": t, "s": maxf(s, 0.0), "x": f.get("x", 0.0), "y": f.get("y", 0.0), "place": f.get("place", "")}

func _mark(heading: String, kind: String, severity: String, event: String, root: String, why := "") -> void:
	led.report(heading, kind, severity, event, root, _at(), why)

## Seconds this has been true without a break.
func _held(name: String, yes: bool) -> float:
	hold[name] = hold.get(name, 0.0) + f.dt if yes else 0.0
	return hold[name]

func _saw(what: String, since: float) -> bool: return seen.get(what, -99.0) >= since
func _any_look(since: float) -> bool: return _saw("any", since)
func _trust(since: float) -> bool: return blind_t < since
func _need(speed: float, dist: float) -> float: return speed * speed / (2.0 * maxf(dist, 0.1))

func _junction() -> Dictionary:
	for id in act:
		if act[id].e.kind != "crossing": return act[id]
	return {}

## Distance to the next route event, and how far behind the last one is.
func _next_event(ahead: float, behind := 0.0) -> Dictionary:
	if s < 0.0: return {}
	for e in events:
		if e.kind in QUIET: continue
		if float(e.get("sExit", e.s)) + behind > s and float(e.get("sLine", e.s)) - s < ahead: return e
	return {}


# --- Every tick ----------------------------------------------------------------

func step(frame: Dictionary) -> void:
	f = frame
	t = f.t
	v = absf(f.v)
	mph = v / MS
	var was := s
	s = float(f.get("s", -1.0))
	if s < 0.0 or (was >= 0.0 and absf(s - was) > 30.0): _lost()
	_looks()
	_mirrors_set()
	_indicator()
	if f.get("parked", []): _parked_t = t
	for k in f.get("signals", {}): if f.signals[k] == "amber": _amber_t = t
	for h in f.get("hazards", []): if h.on: _haz_t = t
	if v > 1.0: _drive_t += f.dt
	_odo += v * f.dt
	if s >= 0.0 and man.is_empty(): _events()
	_cleaned()
	if man.is_empty(): _rolling()
	gears.step()
	for k in f.get("breaking", {}): _broke[str(k)] = t
	_others()
	if man.is_empty(): _meeting()
	if man.is_empty(): _riders()
	_conflicts()
	_bumps()
	_kerb()
	if not estop.is_empty(): _emergency()
	if not man.is_empty(): _manoeuvre()
	else:
		_stops()
		_moving_off()
		_braking()
		_speeding()
		_too_slow()
		_following()
		_passing()
		_position()
		_ring()
		_hazards()
		_law()
	led.tick(t)


## Off the route: a wrong turn is not a fault, so drop whatever was half seen.
func _lost() -> void:
	for id in act:
		led.close(id)
		done[id] = true
	act.clear()
	_left_on = -1.0
	# Leaving by another exit is a wide move too, and no fault.
	if not _rings.is_empty(): led.take_back(_rings.id, "lane")
	_rings = {}


const MIRROR := {"left": "Left mirror", "rear": "Middle mirror", "right": "Right mirror"}

## A badly set mirror is never a fault here: the look still counts. The results say so, once for each mirror.
## DVSA: mirrors are set before the engine is started ("Precautions"); its listed fault is adjusting them while driving, which the game does not allow.
func _mirrors_set() -> void:
	if v < 2.0: return
	var bad: Dictionary = f.get("mirrors_bad", {})
	for id in bad: if MIRROR.has(id): led.note("%s badly set: %s. Set it before you start the engine." % [MIRROR[id], bad[id]], "", "mirror:" + str(id))


func _looks() -> void:
	if not f.get("look_ok", false):
		blind_t = t
		return
	var l: String = f.get("look", "")
	var yaw := float(f.get("yaw", 0.0))
	for k in ["left", "right", "rear", "shoulder_l", "shoulder_r"]: _glance(k, l == k)
	_glance("any", l != "" or absf(yaw) > 13.0)
	_glance("R", yaw > th.look_deg or l in ["right", "shoulder_r"])
	_glance("L", yaw < -th.look_deg or l in ["left", "shoulder_l"])


## A quick look counts: about 0.15 s in the right place, moving or still.
func _glance(what: String, there: bool) -> void:
	if there:
		_in[what] = _in.get(what, 0.0) + f.dt
		_out[what] = 0.0
		if _in[what] >= th.glance - 0.001: seen[what] = t
	elif _in.get(what, 0.0) > 0.0:
		_out[what] = _out.get(what, 0.0) + f.dt
		if _out[what] > 0.05: _in[what] = 0.0


func _praise(kind: String, id: String, root := "mirror") -> void:
	var k := kind + "/" + id
	if _praised.has(k) or not f.get("look_ok", false) or led.missed(id, root): return
	_praised[k] = true
	good.emit(kind, id)


## A junction passed with nothing marked, once late reactions by others have settled.
func _cleaned() -> void:
	for c in _clean.duplicate():
		if t - c.t < 2.5: continue
		_clean.erase(c)
		if not led.trouble(c.id, c.from): good.emit("clean_" + c.kind, c.id)


## Rolling back in a forward gear. Only possible if the car has no hill hold.
func _rolling() -> void:
	if f.has("manual") or led.heads.move_off_control.detect == "no": return     # manual.gd does it in the manual car
	if f.get("reverse", false) or f.v > -0.05:
		_back = 0.0
		return
	_back += v * f.dt
	if _back > th.roll_back: _mark("move_off_control", "rollback", "serious" if f.get("behind", {}).get("gap", 99.0) < 3.0 else "driving", "roll:%d" % int(t / 10.0), "roll", "You rolled back %.1f m." % _back)


func _indicator() -> void:
	var now := int(f.get("ind", 0))
	if now == _ind: return
	if now != 0:
		_ind_t = t
		_ind_s = s
		# Mirrors before signalling. Judged a moment later, so a glance at the same time counts.
		if v > 2.0 and man.is_empty(): _brk["sig"] = {"t": t, "event": _ctx("signal")}
	_ind = now


func _ctx(name: String) -> String:
	var j := _junction()
	if not j.is_empty(): return j.e.id + (":out" if j.crossed and j.e.kind == "roundabout" else "")
	_n += 1
	return "%s:%d" % [name, _n]


# --- Junctions, roundabouts, lights, crossings ----------------------------------

func _events() -> void:
	for e in events:
		if done.has(e.id) or act.has(e.id): continue
		if e.kind in QUIET: continue
		var d := float(e.get("sLine", e.s)) - s
		if d < 150.0 and d > -2.0:
			act[e.id] = {"e": e, "t0": t, "d0": d, "t60": -1.0, "t30": -1.0, "need": 0.0, "crossed": false, "on": {}, "cross_t": 0.0}
			led.open(e.id)
	for id in act.keys():
		var j: Dictionary = act[id]
		var line := float(j.e.get("sLine", j.e.s))
		var d := line - s
		if j.t60 < 0.0 and d < 60.0: j.t60 = t
		if j.t30 < 0.0 and d < th.look_window: j.t30 = t
		if j.e.kind == "crossing": _crossing(j, d)
		else: _at_junction(j, d)
		if s > float(j.e.get("sExit", line + 8.0)) + 6.0:
			if j.e.kind != "crossing": _leave(j)
			led.close(id)
			act.erase(id)
			done[id] = true
			if j.crossed and j.e.kind != "crossing" and _trust(j.t0): _clean.append({"id": id, "t": t, "from": j.t0, "kind": "roundabout" if j.e.kind == "roundabout" else "junction"})


func _at_junction(j: Dictionary, d: float) -> void:
	var e: Dictionary = j.e
	var id: String = e.id
	var round: bool = e.kind == "roundabout"
	var turn := str(e.get("turn", "ahead"))
	var control := str(e.get("control", "giveway" if round else "signals" if e.kind == "signals" else "none"))
	var gives := round or control in ["giveway", "stop"]
	var crossed_now: bool = d <= 0.0 and not j.crossed
	var state: String = f.get("signals", {}).get(str(e.get("stop_id", "")), "")
	var beyond := _walk_beyond(j.e)
	_ped_state(j, d + beyond, f.get("peds", {}).get(id, "none"))
	if j.crossed and beyond > 0.0 and d + beyond <= 0.0 and not j.has("walked"):
		j.walked = true
		_walkers(j)
	var red_long := _held(id + "r", state == "red") > 4.0

	# Approach speed: could you still stop at the line? A clear give way may be rolled through gently.
	if d > 8.0 and d < 60.0 and (gives or (control == "signals" and red_long)):
		led.chance("junction_speed", id)
		var need := _need(v, d)
		var clear: bool = f.get("gap", {}).get("clear", false)
		# A roundabout you can see is clear may be entered at the speed that suits its bend.
		var flows: bool = round and clear and f.has("sensible") and mph < float(f.sensible) + 2.0
		if _held(id + "a", need > th.approach_driving and not flows) > 0.2: _mark("junction_speed", "fast", "driving", id, "approach")
		if _held(id + "b", need > th.approach_serious and not clear) > 0.2: _mark("junction_speed", "fast", "serious", id, "approach")

	# Position before the turn.
	if not round and turn != "ahead" and f.has("lat") and d > 2.0 and d < 20.0 and v > 0.5:
		var lat := float(f.lat)
		var h := "junction_right" if turn == "right" else "junction_left"
		led.chance(h, id)
		if _held(id + "p", (lat < -th.pos_turn) if turn == "right" else (lat > th.pos_turn)) > 1.0: _mark(h, "position", "driving", id, "lane")

	# Signals: note every one and when.
	if _ind != 0 and d < 150.0:
		var k := "left" if _ind < 0 else "right"
		if not j.on.has(k): j.on[k] = {"t": t, "s": s, "secs": 0.0, "secs_near": 0.0, "last_s": s}
		j.on[k].secs += f.dt
		j.on[k].last_s = s
		if d < 40.0 and d > 0.0: j.on[k].secs_near += f.dt

	if control == "stop":
		led.chance("signs", id)
		if v < th.stop_mph * MS and d < th.stop_zone and d > -1.5: j.stopped = true
	if control == "signals" and state != "": _light(j, d, state, crossed_now)
	_waiting(j, d, gives, control, state, turn)

	# Praise the look as soon as it is complete: looks since t30 stay valid at the line.
	if (gives or e.get("emerge", false)) and control != "signals" and not j.crossed and j.t30 >= 0.0 and _trust(j.t30) and _saw("R", j.t30) and (round or _saw("L", j.t30)): _praise("junction", id, "emerge")
	if crossed_now:
		j.crossed = true
		j.cross_t = t
		j.cross_s = s
		j.at_line = _ind
		if control == "stop" and not j.get("stopped", false): _mark("signs", "stop", "serious", id, "line", "A stop sign is law.")
		if (gives or e.get("emerge", false)) and control != "signals":
			if not _trust(j.t30): led.couldnt_tell("junction_obs", id, "Head direction was not ready.")
			else:
				led.chance("junction_obs", id)
				var ok := _saw("R", j.t30) and (round or _saw("L", j.t30))
				if not ok: _mark("junction_obs", "nolook", "driving", id, "emerge", "Head direction only.")
		if turn == "right" and not round and control != "stop" and not e.get("emerge", false): led.chance("judge_crossing", id)
		_lane_choice(j, round)
		if beyond <= 0.0: _walkers(j)
		if not round: _cut_off(j)
		if turn != "ahead" and not round: _turn_mirror(j, turn, id)

	if j.crossed: _through(j, round, turn)


func _light(j: Dictionary, d: float, state: String, crossed_now: bool) -> void:
	var id: String = j.e.id
	led.chance("lights", id)
	if state == "amber" and j.get("state", "") == "green":
		j.amber_d = d
		j.amber_v = v
	j.state = state
	# Bike box: at red or amber you must stop at the FIRST white line (HC rule 178). Past it already when it changed: stop at the second.
	var box := float(j.e.get("sBox", -1.0))
	if box > 0.0 and s >= box and not j.has("box"):
		var could: bool = state in ["red", "redamber"]
		if state == "amber" and j.has("amber_d"):
			var room: float = j.amber_d - (float(j.e.get("sLine", j.e.s)) - box) - j.amber_v * th.react
			could = room > 0.0 and _need(j.amber_v, room) < th.amber_brake
		j.box = could
	if j.get("box", false) and d > 0.0 and v < th.stop_mph * MS and state != "green":
		j.box = false
		_mark("lights", "bikebox", "driving", id, "line", "At a red light, stop at the first white line.")
	if crossed_now:
		if state in ["red", "redamber"]: j.red = true
		elif state == "amber" and j.has("amber_d"):
			var room: float = j.amber_d - j.amber_v * th.react
			if room > 0.0 and _need(j.amber_v, room) < th.amber_brake: _mark("lights", "amber", "driving", id, "line")
	if j.get("red", false):
		if d < -3.0:
			j.red = false
			_red_t = t
			_mark("lights", "red", "serious", id, "line", "A red light is law.")
		elif v < th.stop_mph * MS:
			j.red = false
			_mark("lights", "over", "driving", id, "line")


## Sitting still when it was clear. Uses the traffic's own gap test, never a second one.
func _waiting(j: Dictionary, d: float, gives: bool, control: String, state: String, turn: String) -> void:
	var id: String = j.e.id
	var still: bool = v < th.stop_mph * MS and d < 8.0 and d > -3.0 and not j.get("gone", false)
	if d < -3.0: j.gone = true
	var free: bool = f.has("blocked") and not f.blocked
	if control == "signals":
		var right_ok: bool = turn != "right" or f.get("gap", {}).get("clear", false)
		if still: led.chance("progress_hesitation", id)
		if _held(id + "g", still and state == "green" and free and right_ok) > th.green_wait: _mark("progress_hesitation", "green", "driving", id, "wait")
	elif gives or turn == "right":
		if d < 8.0 and d > -3.0: led.chance("progress_hesitation", id)
		if still and not f.has("gap"):
			if _held(id + "u", true) > th.hesitate: led.couldnt_tell("progress_hesitation", id, "The traffic gap was not known.")
			return
		var h := _held(id + "w", still and free and f.get("gap", {}).get("clear", false))
		if h > th.hesitate: _mark("progress_hesitation", "wait", "driving", id, "wait")
		if h > th.hesitate_serious and f.get("behind", {}).get("held", false): _mark("progress_hesitation", "wait", "serious", id, "wait")


## A lane is wrong only if its own arrow was really read and does not allow the way we go. The advice alone never makes a fault.
func _lane_choice(j: Dictionary, round: bool) -> void:
	var e: Dictionary = j.e
	var n := int(e.get("approach", {}).get("n", e.get("lanes", f.get("lanes", 1))))
	var lane := str(f.get("lane", ""))
	if not round or str(e.get("lane", "")) == "single" or n < 2 or lane == "": return
	var way := {"left": "left", "right": "right"}.get(str(e.get("signalOn", "none")), "ahead") as String
	var allow: Array = e.get("ring", {}).get("allow", [])
	if not allow.is_empty() and int(f.get("lane_no", 0)) > 0:      # read for each lane: which ways out it goes to
		var can: Variant = allow[int(f.lane_no) - 1]
		if can == null: led.couldnt_tell("position_lane", e.id, LANE_NOTE); return
		led.chance("position_lane", e.id)
		if not can: _mark("position_lane", "choice", "driving", e.id, "lane")
		return
	if e.has("ring"): led.couldnt_tell("position_lane", e.id, LANE_NOTE); return      # _ring() writes the note
	var arrows: Array = e.get("arrows", [])
	var k := 0 if lane == "left" else n - 1 if lane == "right" else 1 if n == 3 else -1
	var mine := int(e.get("approach", {}).get("mine", -1))
	# The arrows must fit the map: as many as there are lanes, and the route's own lane must allow the way it goes.
	var fits: bool = arrows.size() == n and k >= 0 and (mine < 0 or arrows[mine] == null or way in arrows[mine])
	if not fits or arrows[k] == null:
		led.couldnt_tell("position_lane", e.id, LANE_NOTE)
		led.note(LANE_NOTE, str(e.get("road", "")), e.id)
		return
	led.chance("position_lane", e.id)
	if way not in arrows[k]: _mark("position_lane", "choice", "driving", e.id, "lane")


## The people cross past the line, often by several metres: how far past. You give way there, not at the line.
## A driver who stops for them inside the turn has done it right (rio-10, 2704 m and 5320 m).
func _walk_beyond(e: Dictionary) -> float:
	if not e.get("side"): return 0.0
	var far: float = float(e.side.get("s", 0.0)) - 2.5 - float(e.get("sLine", e.s))
	return far if far > 1.0 else 0.0


## People crossing, or waiting to cross, the road you turn into or out of.
func _walkers(j: Dictionary) -> void:
	var st: String = f.get("peds", {}).get(j.e.id, "none")
	if st == "none" or not j.has("ped_on"): return
	led.chance("awareness", j.e.id)
	if not j.get("ped_could", false): return
	_mark("awareness", "ped", "serious" if st == "crossing" else "driving", j.e.id, "ped")


func _turn_mirror(j: Dictionary, turn: String, id: String) -> void:
	var from: float = j.t60 if j.t60 >= 0.0 else t - th.mirror_before
	if not _trust(from): led.couldnt_tell("mirrors_direction", id, "Head direction was not ready.")
	else:
		led.chance("mirrors_direction", id)
		if _any_look(from) or j.get("mirror", false): _praise("mirror", id)
		else: _mark("mirrors_direction", "none", "driving", id, "mirror", "Head direction only.")


func _through(j: Dictionary, round: bool, turn: String) -> void:
	var e: Dictionary = j.e
	var id: String = e.id
	var out := float(e.get("sExit", e.get("sLine", e.s)))
	if round:
		# Straight-lining. A whole lane away means another lane, which is judged separately.
		var off := absf(float(f.get("lat", 0.0)))
		if _held(id + "c", not e.has("ring") and s < out and off > th.pos_turn and off < 2.5 and v > 2.0 and t - _ride_t > 4.0) > 1.2: _mark("position_normal", "cutting", "driving", id, "lane")
		if not j.has("t_prev") and s > float(e.get("sPrev", 0.0)) - 20.0: j.t_prev = t
	elif turn == "right" and s > out - 4.0 and s < out + 6.0 and f.has("wrong_side"):
		led.chance("junction_cut", id)
		# On the route line itself, the map is off, not the learner.
		if _held(id + "x", float(f.wrong_side) > th.wrong_side and (not f.has("lat") or float(f.lat) > th.map_error)) > 0.4:
			_mark("junction_cut", "cut", "serious" if float(f.get("oncoming", 999.0)) < 25.0 else "driving", id, "lane")


func _leave(j: Dictionary) -> void:
	var e: Dictionary = j.e
	var id: String = e.id
	if not j.crossed: return
	var round: bool = e.kind == "roundabout"
	var turn := str(e.get("turn", "ahead"))
	var want := str(e.get("signalOn", "none")) if round else turn if turn != "ahead" else "none"
	var line := float(e.get("sLine", e.s))
	var other := {"left": "right", "right": "left"}
	# Straight out of one junction into the next there is no time for a long signal.
	var tight := line - _last_exit(e) < 60.0
	# Lights in the middle of a roundabout or turn: the signal belongs to that, and is judged there.
	# Except right on a roundabout you are not going right at: nothing else would notice that.
	for o in events:
		if o != e and o.kind in ["roundabout", "turn"] and float(o.get("sLine", o.s)) < line and line < float(o.get("sExit", o.s)):
			if not (o.kind == "roundabout" and j.at_line > 0 and str(o.get("signalOn", "none")) != "right"): return
	led.chance("signals_correctly", id)
	# On the way in.
	if want in other:
		led.chance("signals_necessary", id)
		led.chance("signals_timed", id)
		var on: Dictionary = j.on.get(want, {})
		if j.on.get(other[want], {}).get("secs_near", 0.0) > th.wrong_hold and (not tight or j.at_line == (1 if want == "left" else -1)): _mark("signals_correctly", "wrong", "driving", id, "signal_in")
		elif on.is_empty(): _mark("signals_necessary", "missing", "driving", id, "signal_in")
		elif on.s > line: _mark("signals_timed", "late", "driving", id, "signal_in")
		elif on.last_s < line - 6.0: _mark("signals_necessary", "dropped", "driving", id, "signal_in")
		elif float(j.d0) < 60.0: led.couldnt_tell("signals_timed", id, "You were put down close to it, with no time for a long signal.")
		elif not tight and j.cross_t - on.t < th.signal_early_s and line - on.s < th.signal_early_m: _mark("signals_timed", "late", "driving", id, "signal_in")
	elif j.at_line != 0 and j.on.get("left" if j.at_line < 0 else "right", {}).get("secs_near", 0.0) > th.wrong_hold:
		_mark("signals_correctly", "wrong", "driving", id, "signal_in")
	# On the way out of a roundabout. Mini-roundabouts leave no time, so they are not marked.
	if round and not e.get("mini", false) and e.get("signalOff", "left") == "left" and want != "left":
		var out := float(e.sExit)
		var prev := float(e.get("sPrev", line))
		led.chance("signals_necessary", id + ":out")
		led.chance("signals_timed", id + ":out")
		var l: Dictionary = j.on.get("left", {})
		var slack: float = th.signal_ring_early + (10.0 if out - prev < 12.0 else 0.0)
		if l.is_empty() or l.last_s < prev - slack: _mark("signals_necessary", "missing", "driving", id + ":out", "signal_out")
		elif l.s > out - 3.0: _mark("signals_timed", "late", "driving", id + ":out", "signal_out")
		elif l.s > line and l.s < prev - slack: _mark("signals_timed", "early", "driving", id + ":out", "signal_out")
		var from: float = j.get("t_prev", j.cross_t) - 2.0
		if not _trust(from): led.couldnt_tell("mirrors_direction", id + ":out", "Head direction was not ready.")
		else:
			led.chance("mirrors_direction", id + ":out")
			if _any_look(from) or j.get("mirror_out", false): _praise("mirror", id + ":out", "mirror_out")
			else: _mark("mirrors_direction", "none", "driving", id + ":out", "mirror_out", "Head direction only.")
	_left_on = s if _ind != 0 else -1.0


func _last_exit(e: Dictionary) -> float:
	var out := -999.0
	for o in events:
		if o.id == e.id: break
		if o.kind in ["turn", "giveway", "stop", "signals", "roundabout"]: out = maxf(out, float(o.get("sExit", o.s)))
	return out


func _crossing(j: Dictionary, d: float) -> void:
	var id: String = j.e.id
	var st: String = f.get("peds", {}).get(id, "none")
	if st != "none": led.chance("pedestrian_crossings", id)
	_ped_state(j, d, st)
	var lit := str(j.e.get("type", "zebra")) == "signal"
	var light := ""
	if lit:
		light = f.get("signals", {}).get(str(j.e.get("stop_id", "")), "")
		if light != "": _light(j, d, light, d <= 0.0 and not j.crossed)
	if d <= 0.0 and not j.crossed:
		j.crossed = true
		if j.get("ped_could", false) and light not in ["red", "redamber"]:
			# At a red light, the light and the person are one mistake, marked as the light.
			if st == "crossing": _mark("pedestrian_crossings", "crossing", "serious", id, "line" if lit else "ped")
			elif st == "waiting" and j.e.get("type", "zebra") == "zebra": _mark("pedestrian_crossings", "waiting", "driving", id, "ped")
	if st != "none" and d > 0.0 and d < 15.0 and v < 1.0 and str(j.e.get("type", "zebra")) != "signal": j.waited = true
	if d < -4.0 and j.get("waited", false):
		j.waited = false
		if not led.trouble(id, 1e9): good.emit("gave_way", id)
	# At lights the painted line is about 2 m before the crossing itself. Stopping over the line at red is marked once, as the light.
	var on_it: bool = (d < -2.0 and d > -8.5) if lit else (d < -0.5 and d > -6.5)
	if _held(id + "o", on_it and v < th.stop_mph * MS and st == "none") > 2.0: _mark("pedestrian_crossings", "stopped_on", "driving", id, "line" if lit else "ped")


## When someone first needed you to stop, was there room to do it?
func _ped_state(j: Dictionary, d: float, st: String) -> void:
	if st == "none":
		j.erase("ped_on")
		j.erase("ped_could")
	elif j.get("ped_on", "") != st:
		if j.has("ped_on") and j.get("ped_could", false): pass      # already had time while they waited
		else: j.ped_could = d > 0.0 and _need(v, maxf(d - v * th.react, 0.1)) < th.approach_driving
		j.ped_on = st


# --- Meeting traffic at a narrow place ----------------------------------------------

## The one with the parked car on their side waits. Traffic says who should have waited (see INPUTS.md, "meet"),
## with the same rule the other cars obey, and never blames us for what we could not see or stop for.
func _meeting() -> void:
	var m: Dictionary = f.get("meet", {})
	if not m.is_empty() and m.dist < 40.0 and (m.held or not m.oncoming.is_empty()): _meet_t = t
	for q in f.get("met", []):
		_judge_meeting(q)
		_meets.erase(str(q.id))
	if m.is_empty(): return
	var k := str(m.id)
	if not _meets.has(k): _meets[k] = {"v0": -1.0, "low": 99.0, "hard": false, "decel": 0.0, "swerve": false, "hit": false, "in": false, "waited": 0.0, "free": 0.0, "late": false, "from": -1.0, "at": _at()}
	var w: Dictionary = _meets[k]
	# Pulling up because we were asked to, or an emergency stop, is not giving way: judged from when we drive on.
	var asked: bool = parked or not estop.is_empty()
	if asked and not m.entered:
		w.v0 = -1.0
		w.hard = false
	elif not stopping.is_empty() and _stood > 1.5: w.hard = false      # to pull up, or to wait: we cannot tell which
	if not m.entered:
		if v < 0.5 and m.priority == "other" and not m.oncoming.is_empty(): w.waited += f.dt
		w.at = _at()
		# Someone we can see comes first: did we ease off and leave them room?
		if m.clear: w.free += f.dt
		if m.priority == "other" and not m.clear and m.seen and not asked:
			# The way was clear and somebody new closes it: judged from now, not from the car before.
			if w.v0 >= 0.0 and w.free > 0.3:
				w.late = w.late or _late_meet(w)
				w.v0 = -1.0
				w.hard = false
			w.free = 0.0
			if w.v0 < 0.0:
				if w.from < 0.0: w.from = v
				w.v0 = v
				w.fair = float(m.dist) > v * 1.0 + v * v / 5.0      # seen early enough to ease off gently
		if w.v0 >= 0.0:
			w.low = minf(w.low, v)
			# Late is braking hard for a moment or more because there is little room left. A jolt while stopping far away is not.
			if _held("meet_hard", not m.clear and float(f.get("accel", 0.0)) < -th.meet_late and _need(v, maxf(float(m.dist), 0.5)) > th.meet_late * 0.5) > 0.15: w.hard = true
	elif not w.in:
		w.in = true
		w.at = _at()
		if m.priority == "other": led.chance("judge_meeting", k)
		if w.v0 >= 0.0 and m.clear_in and m.by != "player":
			if w.late or _late_meet(w): _mark("judge_meeting", "late", "driving", k, "with:meeting")
			elif w.low < w.from * 0.7 or w.low < 1.5: good.emit("gave_way", "wait:" + k)
	_judge_meeting(m)


func _late_meet(w: Dictionary) -> bool: return w.hard and w.v0 > 4.0 and w.get("fair", true)


func _judge_meeting(m: Dictionary) -> void:
	var w: Dictionary = _meets.get(str(m.id), {})
	if w.is_empty() or m.by != "player" or t - _broke.get(str(m.held_id), -99.0) < 4.0: return
	# The game put us there, or somebody was already in our path when we stopped.
	if (placed and _odo < 12.0) or f.get("stopped_for", false): w.excused = true
	if m.why == "stopped" and w.get("excused", false): return
	if w.hit and _same_crash():
		if _crash.marked and not w.has("ours"): return
		_crash.marked = true
		w.ours = true
	var sev := "serious"
	var why := "They had to wait for you."
	if w.hit or w.swerve or w.decel >= th.conflict_serious:
		sev = "dangerous"
		why = "An oncoming driver had to brake hard or swerve."
	elif m.why == "went": why = "The parked car was on your side, so they go first."
	elif m.why == "stopped": why = "You stopped where they could not get past."
	# They had waited first, or the way was clear when they went: too close to call.
	var doubt := ""
	if sev == "serious" and m.why == "went" and (w.waited > 3.0 or m.get("clear_in", false)): doubt = "Not clear who should go first."
	led.report("judge_meeting", "conflict", sev, str(m.id), "with:meeting", w.at, why, doubt)


# --- Cyclists and motorbikes ---------------------------------------------------------

func _riders() -> void:
	for r in f.get("riders", []):
		var k := str(r.id)
		if not _ride.has(k): _ride[k] = {"first": 0.0, "min": 99.0, "beside": false, "at": _at(), "v": 0.0, "passed": -99.0, "follow": 0.0, "side": 0.0, "behind": r.ahead < 0.0, "out": false, "past": false}
		var m: Dictionary = _ride[k]
		m.last = t
		m.kind = r.kind
		m.ahead = float(r.ahead)
		m.side = float(r.side)
		m.way = r.way
		_across(m, r)
		if r.way != "same": continue
		var beside: bool = r.gap < 0.0
		if r.ahead > 0.0 and not beside:
			m.first += f.dt                                # ahead of us on the road: they are ours to deal with
			if r.gap < 40.0 and absf(r.side) < 4.0:
				_ride_t = t
				_ride_slow = r.kind == "cycle" and r.v <= 10.0
				if r.gap < 20.0 and mph < r.v + 4.0 and v > 0.5: m.follow += f.dt
				# Too close behind. The seconds rule, at the lower speeds people really follow a bike.
				var close: bool = mph > 7.0 and absf(r.v - mph) < 4.0 and r.gap / maxf(v, 0.1) < th.gap_driving and absf(r.side) < 2.5
				led.chance("following", "rider:" + k)
				if _held("rider" + k, close) > th.gap_hold: _mark("following", "rider", "driving", "rider:" + k, "follow", "You left %.1f seconds." % (r.gap / maxf(v, 0.1)))
			if float(f.get("sideways", 0.0)) > 0.5: m.out = true
		if beside and m.first > (6.0 if m.behind else 1.0) and mph > r.v + 1.0 and v > 1.0:
			_ride_t = t
			if not m.beside:
				m.beside = true
				if m.out:
					var from: float = t - th.mirror_before - 2.0
					var id := "rider:" + k
					if not _trust(from): led.couldnt_tell("mirrors_direction", id, "Head direction was not ready.")
					else:
						led.chance("mirrors_direction", id)
						if _any_look(from): _praise("mirror", id)
						else: _mark("mirrors_direction", "none", "driving", id, "mirror", "Head direction only.")
			# Sideways movement of their own is not held against the learner.
			var room: float = float(r.clear) + float(r.get("moved", 0.0))
			if room < m.min and not m.past: m.merge({"min": room, "v": mph, "at": _at()}, true)
		# Still too close in front of them to pull back in (Bee Lane, 3035 m: a bend slowed us just past one).
		if m.beside and r.ahead < 0.0 and r.gap < 6.0: _ride_t = t
		if m.beside and not m.past and r.ahead < 0.0 and r.gap > 0.0:
			m.past = true
			m.passed = t
	for k in _ride.keys():
		var m: Dictionary = _ride[k]
		var id := "rider:" + str(k)
		if m.past and not m.has("judged"):
			m.judged = true
			led.chance("judge_overtaking", id)
			var ok: float = th.rider_room - th.rider_slack if m.kind == "cycle" else th.moto_room
			var near: float = th.rider_near if m.kind == "cycle" else th.moto_near
			if m.min < ok and not m.has("hooked"): led.report("judge_overtaking", "rider", "serious" if m.min < near else "driving", id, "rider", m.at, "You left %.1f m. Leave at least 1.5 m." % maxf(m.min, 0.0) if m.kind == "cycle" else "You left %.1f m." % maxf(m.min, 0.0))
		# Praise once it is over and nothing went wrong.
		if not m.has("told") and ((m.past and t - m.passed > 3.0) or (t - m.last > 2.0 and not m.beside and m.follow > 4.0)):
			m.told = true
			if (m.beside or m.follow > 4.0) and not led.trouble(id, t - 6.0): good.emit("rider", id)
		if t - m.last > 12.0: _ride.erase(k)


## Turning left with a rider alongside, or making one stop. HC rule H3: do not make them stop or swerve, however gently.
func _across(m: Dictionary, r: Dictionary) -> void:
	if r.way == "oncoming" or v < 1.5: return
	var j := _junction()
	if j.is_empty() or str(j.e.get("turn", "")) != "left" or j.e.kind == "roundabout": return
	var to_line: float = float(j.e.get("sLine", j.e.s)) - s
	if to_line > 25.0 or _ind == 1: return
	var control := str(j.e.get("control", "none"))
	if r.way == "same" and float(r.ahead) < 6.0 and float(r.ahead) > -14.0 and to_line > 0.0: m.free = maxf(m.get("free", 0.0), float(r.v))
	if m.first < 1.0 or (m.has("judged") and m.min < th.rider_near) or m.has("hooked"): return      # never in front of us, or already marked
	if j.crossed and r.way == "same" and r.gap < 0.0 and r.clear < th.rider_near:
		_mark("junction_obs", "hook", "serious", j.e.id, "hook", "They were right beside you.")
		m.hooked = true
	# Stopped, just behind us, with nothing else asking them to stop.
	elif control == "none" and r.ahead < 0.0 and r.ahead > -10.0 and to_line < 12.0 and m.get("free", 0.0) > 6.0 and r.v < 1.5:
		_mark("junction_obs", "hook", "serious", j.e.id, "hook", "You made them stop.")
		m.hooked = true


## Did we just turn left across this rider, who was going ahead?
func _hooked(k: String) -> bool:
	var m: Dictionary = _ride.get(k, {})
	if m.is_empty() or t - m.last > 1.0: return false
	var j := _junction()
	if j.is_empty() or not j.crossed: return false
	var left: bool = str(j.e.get("turn", "")) == "left" or (j.e.kind == "roundabout" and s > float(j.e.get("sPrev", j.e.get("sExit", 1e9))))
	return left and m.first > 1.0


## Passed a cyclist and then turned left in front of them (HC rule 167).
func _cut_off(j: Dictionary) -> void:
	if str(j.e.get("turn", "")) != "left": return
	for k in _ride:
		var m: Dictionary = _ride[k]
		# A close pass is already marked: the same moment is not marked twice.
		var tight: bool = m.min < (th.rider_room - th.rider_slack if m.kind == "cycle" else th.moto_room)
		if m.past and not tight and t - m.passed < 5.0 and m.ahead < 0.0 and m.ahead > -25.0 and t - m.last < 0.5: _mark("judge_overtaking", "cutoff", "driving", j.e.id, "hook", "Stay behind when you are about to turn left.")


# --- Other road users --------------------------------------------------------------

func _severity(c: Dictionary) -> String:
	if c.hit: return "dangerous"
	# DT1, meeting: driving on when you should clearly give way is serious, actual danger is dangerous.
	if c.kind == "meeting":
		if c.swerve or c.decel >= th.conflict_serious: return "dangerous"
		return "serious" if c.decel >= th.conflict_ignore else ""
	# HC rule H3 and 211: a turn must not make a cyclist going ahead stop or swerve.
	if c.kind == "hook": return "serious" if c.swerve or c.decel >= th.conflict_ignore else ""
	if c.swerve or c.decel >= th.conflict_serious: return "serious"
	return "driving" if c.decel >= th.conflict_ignore else ""


func _conflicts() -> void:
	for c in f.get("conflicts", []):
		# Traffic sees "the car in front got in my way". We know whether you had just pulled out from the kerb, or are parking.
		var mine: bool = c.get("by", "player") == "player"
		if c.kind in ["behind", "lane"] and t - _off_t < 7.0:
			c = c.duplicate()
			c.kind = "moveoff"
			mine = true
		elif not man.is_empty() and v > 0.3: mine = true
		var k := str(c.id)
		if t - _broke.get(k, -99.0) < 4.0 or c.get("rule", "") != "": mine = false      # their mistake, never the learner's
		elif _hooked(k):
			c = c.duplicate()
			c.kind = "hook"
			mine = true
		# At a narrow place the examiner looks at who should have waited, not only at who braked.
		elif _meets.has(str(f.get("meet", {}).get("id", ""))) and (c.kind == "meeting" or absf(float(c.get("turn", 0.0))) > 110.0 or (f.meet.entered and k in [str(f.meet.held_id), str(f.meet.oncoming.get("id", ""))])):
			var w: Dictionary = _meets[str(f.meet.id)]
			w.decel = maxf(w.decel, float(c.get("decel", 0.0)))
			w.swerve = w.swerve or c.get("swerve", false)
			w.hit = w.hit or c.get("hit", false)
			continue
		# Beside a parked car with nobody saying who should have waited: couldn't tell.
		if c.kind == "meeting" and f.get("meet", {}).is_empty() and t - _parked_t < 4.0: mine = false
		if not mine:
			if c.kind != "behind": _them = t
			continue
		if not _conf.has(k):
			var j := _junction()
			_conf[k] = {"kind": c.kind, "decel": 0.0, "swerve": false, "hit": false, "event": j.e.id if not j.is_empty() else "with:%s:%d" % [k, int(t)], "at": _at()}
		var m: Dictionary = _conf[k]
		m.decel = maxf(m.decel, float(c.get("decel", 0.0)))
		m.swerve = m.swerve or c.get("swerve", false)
		m.hit = m.hit or c.get("hit", false)
		m.last = t
	for k in _conf.keys():
		var m: Dictionary = _conf[k]
		if t - m.last < 1.0: continue
		_conf.erase(k)
		var sev := _severity(m)
		if sev == "": continue
		if m.hit and _same_crash():
			if _crash.marked: continue          # that crash is written down already
			_crash.marked = true
		var h: String = HEAD_FOR.get(m.kind, "judge_meeting")
		var root: String = "emerge" if m.kind in ["emerge", "crossing"] else "with:" + m.kind
		var kind := "hook" if m.kind == "hook" else "conflict"
		if m.kind == "lane" and m.event == _rings.get("id", "") and _rings.has("first") and m.at.t < _rings.last + 3.0 and m.last > _rings.first - 3.0:
			root = "lane"            # they had to react to the lane change: one fault, a worse one
			kind = "ring"
		if m.kind == "hook": root = "hook"
		if m.kind == "cyclist":
			root = "rider"
			m.event = "rider:" + k
		if m.kind == "moveoff":
			root = "moveoff"
			if _off_t > 0.0: m.event = "moveoff:%d" % _off_n
		if m.kind == "manoeuvre" or not man.is_empty():
			h = MAN[man.get("type", "reverse_bay")] + "_obs"
			root = "obs"
			m.event = man.get("id", m.event)
		led.report(h, kind, sev, m.event, root, m.at, "Another road user had to react.")


## Someone pulls out or stops suddenly in front. Easing off early earns praise, before it ever gets urgent.
func _others() -> void:
	var br: Dictionary = f.get("breaking", {})
	var slowing: bool = f.get("brake", 0.0) > 0.05 or f.get("accel", 0.0) < -0.6
	for k in br:
		var id := str(k)
		if br[k] in ["pulls_out", "stops_suddenly"] and not _rude.has(id): _rude[id] = {"t": t, "v": v, "react": -1.0, "was": slowing}
	for id in _rude.keys():
		var r: Dictionary = _rude[id]
		if r.react < 0.0 and (slowing and not r.was or v < r.v * 0.85): r.react = t - r.t
		if not slowing: r.was = false
		var ago: float = t - float(_broke.get(id, r.t))
		if ago > 6.0: _rude.erase(id)
		if ago < 1.0 or r.has("done"): continue
		r.done = true
		if r.v > 5.0 and r.react >= 0.0 and r.react < 3.0 and not led.trouble("hazard:car:" + id, r.t): _spotted("car:" + id)


func _spotted(k: String) -> void:
	if t - _nice.get(k, -99.0) > 20.0: good.emit("hazard", "hazard:" + k)
	_nice[k] = t


func _bumps() -> void:
	var b: Dictionary = f.get("bump", {})
	if not b.is_empty(): _hit_t = t
	if not b.is_empty() and _same_crash():
		_crash.last = t
		if _crash.marked: b = {}
	elif not b.is_empty(): _crash = {"last": t, "odo": _odo, "marked": false}
	if not b.is_empty(): _bump = {"t": t, "kind": b.kind, "id": b.get("id", ""), "v": b.speed, "at": _at(), "blame": mph > 1.0 or b.speed > 1.0 or t - _rolled_t < 3.0, "stood": _stood, "cut": _cut_up(),
		"ours": _ours(), "sure": b.get("still", false) or float(f.get("lead", {}).get("gap", 99.0)) < 4.0}
	_stood = _stood + f.dt if v < 0.3 else 0.0
	if f.v < -0.05 and not f.get("reverse", false) and man.is_empty():
		_rolled += v * f.dt
		if _rolled > 0.3: _rolled_t = t
	elif f.v > 0.3: _rolled = 0.0
	if _bump.is_empty() or t - _bump.t < 0.4: return
	var m := _bump
	_bump = {}
	var before: int = led.dangers
	_crashed(m)
	if led.dangers > before: _crash.marked = true


func _same_crash() -> bool:
	return not _crash.is_empty() and (_odo - _crash.odo < 3.0 or t - _crash.last < 10.0 and _odo - _crash.odo < 15.0)


func _crashed(m: Dictionary) -> void:
	if not man.is_empty():
		led.report(MAN[man.type] + "_control", "contact", "dangerous", man.id, "control", m.at)
	elif m.kind == "parked": led.report("clearance", "hit", "dangerous", "hit:%d" % int(m.t), "clear", m.at)
	elif m.kind == "vehicle":
		var who := str(m.get("id", ""))
		var near: Dictionary = f.get("meet", {})
		if near.get("by", "") == "player" and _meets.has(str(near.id)):
			_meets[str(near.id)].hit = true
			return
		# Someone else broke a rule. Only a learner who had time and did nothing shares the blame.
		if t - _broke.get(who, -99.0) < 6.0:
			var h: Dictionary = _haz.get("car:" + who, {})
			if not h.is_empty() and h.react < 0.0 and m.t - h.t > th.hazard_react and m.blame: led.report("eta", "collision", "dangerous", h.event, h.root, m.at)
			elif m.blame and _rude.has(who) and (_rude[who].react < 0.0 or _rude[who].t + _rude[who].react > m.t - 0.1) and m.t - _rude[who].t > th.hazard_react + 1.5:      # watched it creep out and did nothing
				led.report("eta", "collision", "dangerous", "hazard:car:" + who, "hazard", m.at)
			return
		var ours: bool = _conf.values().any(func(c): return c.hit)
		if not ours and not m.ours and (m.stood > 1.0 or m.cut):
			led.couldnt_tell("eta", "hit:%d" % int(m.t), "Someone drove into you, or cut across you. Not clearly your fault.")
			return
		for h in _haz.values():
			if t - h.t < 12.0 and (h.end < 0.0 or t - h.end < 2.0) and m.blame:
				led.report("eta", "collision", "dangerous", h.event, h.root, m.at)     # the same mistake as reacting late
				return
		for c in f.get("conflicts", []):
			if c.get("hit", false): return            # that entry already says who was to blame
		for c in _conf.values():
			if c.hit: return
		if m.blame: led.report("eta", "collision", "dangerous", "hit:%d" % int(m.t), "emerge", m.at, "", "" if m.sure or m.ours else "You touched, but we did not see who caused it.")
	elif m.v > 1.5: led.report("eta", "collision", "dangerous", "hit:%d" % int(m.t), "impact", m.at)


## Were we somewhere, or doing something, that makes a crash ours even if we were hardly moving?
func _ours() -> bool:
	# Out round parked cars, who should have waited is judged as a meeting.
	if float(f.get("wrong_side", 0.0)) > 0.4 and f.get("meet", {}).is_empty() and t - _parked_t > 4.0: return true
	if float(f.get("sideways", 0.0)) > 1.4 or t - _red_t < 10.0 or t - _rolled_t < 3.0: return true
	# Stopped past a give-way line, in the way, with no queue in front to explain it.
	if v > 0.3 or float(f.get("lead", {}).get("gap", 99.0)) < 8.0: return false
	for id in act:
		var j: Dictionary = act[id]
		if j.crossed and (j.e.kind == "roundabout" or j.e.get("control", "") in ["giveway", "stop"]) and s > float(j.e.get("sLine", j.e.s)) + 1.5 and s < float(j.e.get("sExit", j.e.s)): return true
	return false


## Someone came across us, and we did what could be done: braked at once and hard, or were nearly stopped.
## Never when we were on the wrong side, cutting across, or had just gone through a red light.
func _cut_up() -> bool:
	if _ours(): return false
	var quick := false
	for h in _haz.values():
		if h.kind != "pullout" or t - h.t > 12.0: continue
		if h.react < 0.0 or h.react > 1.0: return false          # late: that one is ours
		if h.peak > 4.0 or v < 0.5: quick = true
	return quick or (t - _them < 4.0 and v < 2.0)


func _hazards() -> void:
	for h in f.get("hazards", []):
		var k := str(h.id)
		if h.on and not _haz.has(k): _haz[k] = {"t": t, "v": v, "react": -1.0, "peak": 0.0, "kind": str(h.kind), "end": -1.0, "event": str(h.get("event", "hazard:" + k)), "root": "ped" if h.has("event") else "hazard"}
		if not h.on and _haz.has(k) and _haz[k].end < 0.0: _haz[k].end = t
	for k in _haz.keys():
		var h: Dictionary = _haz[k]
		var head := "road_users" if h.kind.begins_with("signal") else "awareness"
		if h.has("done"):
			if h.end >= 0.0 and t - h.end > 1.0: _haz.erase(k)
			continue
		if h.v < 2.0:
			h.done = true
			continue
		if h.react < 0.0 and (f.get("brake", 0.0) > 0.05 or f.get("accel", 0.0) < -0.6 or v < h.v * 0.9): h.react = t - h.t
		h.peak = maxf(h.peak, -float(f.get("accel", 0.0)))
		if h.react >= 0.0 and h.react < 1.0: led.chance(head, "hazard:" + k)
		if h.end >= 0.0 and h.react < 0.0 and h.end - h.t < th.hazard_react: h.done = true   # it went away by itself
		elif h.react < 0.0 and t - h.t > th.hazard_react:
			h.done = true
			_mark(head, "late", "driving", h.event, h.root)
		elif h.react > 1.0 and h.peak > th.harsh_brake and head == "awareness":
			h.done = true
			_mark(head, "sudden", "driving", h.event, h.root)
		elif h.end >= 0.0 and t - h.end > 1.0:
			h.done = true
			led.chance(head, "hazard:" + k)
			if h.react >= 0.0 and h.react < 1.5 and (h.kind != "slowing" or t - _broke.get(k.trim_prefix("car:"), -99.0) < 10.0) and not led.trouble("hazard:" + k, t - 6.0): _spotted(k)


# --- All the time ---------------------------------------------------------------------

func _slot() -> String: return "%d" % int(_drive_t / 120.0)


func _braking() -> void:
	var a := float(f.get("accel", 0.0))
	# Mirror before signalling.
	if _brk.has("sig") and t - _brk.sig.t > th.mirror_after:
		var g: Dictionary = _brk.sig
		_brk.erase("sig")
		_mirror("mirrors_signal", g.event, g.t)
	# Mirror before slowing.
	var slowing: bool = a < -th.brake_start
	if slowing and not _brk.has("on") and mph > 15.0 and t - _brk_end > 6.0 and t - _haz_t > 2.0 and t - _hit_t > 4.0 and estop.is_empty() and not _busy():
		if _held("slow", true) > 0.3:
			_brk.on = {"t": t - 0.3, "event": _ctx("slow")}
	elif not slowing: _held("slow", false)
	if _brk.has("on"):
		if not _brk.on.has("told") and t - _brk.on.t > th.mirror_after + 0.3:
			_brk.on.told = true
			_mirror("mirrors_speed", _brk.on.event, _brk.on.t)
		if not slowing and _held("ease", true) > 1.0:
			_brk.erase("on")
			_brk_end = t
	if slowing: _held("ease", false)
	# Harsh braking with nothing to explain it.
	if a < -3.0 and mph > 10.0: led.chance("control_footbrake", "brake:%d" % int(t / 10.0))
	if _held("harsh", a < -th.harsh_brake and mph > 5.0 and t - _hit_t > 4.0) > 0.25 and not _busy():
		var j := _junction()
		_mark("control_footbrake", "harsh", "driving", j.e.id if not j.is_empty() else "brake:%d" % int(t / 10.0), "approach")


## Something else explains sudden braking.
func _busy() -> bool:
	var l: Dictionary = f.get("lead", {})
	return not estop.is_empty() or t - _haz_t < 3.0 or t - _meet_t < 3.0 or t - _amber_t < 3.0 or t - _them < 3.0 or not f.get("conflicts", []).is_empty() or (not l.is_empty() and l.gap < v * 2.0 and l.v < mph - 5.0)


func _mirror(heading: String, event: String, when: float) -> void:
	var from: float = when - th.mirror_before
	if not _trust(from): led.couldnt_tell(heading, event, "Head direction was not ready.")
	else:
		led.chance(heading, event)
		# One good mirror check covers signalling, slowing and turning at the same junction.
		var j: Dictionary = act.get(event.trim_suffix(":out"), {})
		var key := "mirror_out" if event.ends_with(":out") else "mirror"
		if _any_look(from) or j.get(key, false) or _praised.has("mirror/" + event):      # praised already: never marked after
			if not j.is_empty(): j[key] = true
			_praise("mirror", event, key)
		else: _mark(heading, "none", "driving", event, "mirror_out" if event.ends_with(":out") else "mirror", "Head direction only.")


func _speeding() -> void:
	var lim := int(f.get("limit", 0))
	if lim > 0 and lim != _limit:
		if lim < _limit: _limit_t = t
		_limit = lim
	if lim > 0 and v > 2.0: led.chance("speed", "limit:" + _slot())
	var over := mph - lim if lim > 0 and t - _limit_t > th.speed_hold else 0.0
	if _held("over", over > th.speed_over) > th.speed_hold: _mark("speed", "limit", "driving", "limit:" + _slot(), "speed", "%d in a %d." % [roundi(mph), lim])
	if _held("over5", over > th.speed_serious) > th.speed_hold or _held("over10", over > th.speed_way) > 1.0: _mark("speed", "limit", "serious", "limit:" + _slot(), "speed", "%d in a %d." % [roundi(mph), lim])
	# Bends.
	var g := absf(float(f.get("lat_accel", 0.0)))
	if g > 1.8 and mph > 12.0:
		if t - _bend_t > 3.0:
			_n += 1
			led.chance("speed", "bend:%d" % _n)
			hold["bend_id"] = float(_n)
		_bend_t = t
	var be := "bend:%d" % int(hold.get("bend_id", 0.0))
	# Never blame anyone for driving at the speed the game itself calls sensible here.
	if f.has("sensible") and mph < float(f.sensible) + th.bend_margin: g = 0.0
	if _held("bend4", g > th.lat_driving) > 0.4: _mark("speed", "bend", "driving", be, "bend")
	if _held("bend5", g > th.lat_serious) > 0.3: _mark("speed", "bend", "serious", be, "bend")
	# Can you stop in the road you can see?
	if f.has("view"):
		var stop := v * 0.67 + v * v / (2.0 * 6.57) * (2.0 if f.get("wet", false) else 1.0)
		if _held("view", stop > float(f.view) * th.view_factor and mph > 15.0) > 2.0: _mark("speed", "view", "driving", "view:%d" % int(t / 20.0), "bend")


func _too_slow() -> void:
	var good := float(f.get("sensible", 0.0))
	var l: Dictionary = f.get("lead", {})
	# After a retry the car sets off from standing in the lane: give it room to get going.
	var free: bool = not (placed and _odo < 80.0) and good >= 20.0 and s >= 0.0 and not parked and stopping.is_empty() and estop.is_empty() and t - _haz_t > 5.0 and t - maxf(maxf(_parked_t, _ride_t), _meet_t) > 5.0 \
		and f.has("blocked") and not f.blocked and (l.is_empty() or l.gap > maxf(v, 5.0) * 4.0) and _next_event(150.0, 80.0).is_empty()
	if free: led.chance("progress_speed", _slot())
	var h := _held("crawl", free and mph < good * th.slow_share and good - mph > 8.0)
	if h > th.slow_hold: _mark("progress_speed", "slow", "driving", _slot(), "crawl")
	if h > th.slow_serious and f.get("behind", {}).get("held", false): _mark("progress_speed", "slow", "serious", _slot(), "crawl")


func _following() -> void:
	var l: Dictionary = f.get("lead", {})
	var id := str(l.get("id", ""))
	if id != _lead:
		_lead = id
		_lead_t = t
	var on := id != "" and mph > 15.0 and t - _lead_t > 4.0 and float(f.get("accel", 0.0)) > -0.5 and absf(l.v - mph) < 8.0
	if on and l.gap < v * 4.0: led.chance("following", "lead:" + id)
	var secs: float = l.gap / maxf(v, 0.1) / (2.0 if f.get("wet", false) else 1.0) if id != "" else 99.0
	if _held("near", on and secs < th.gap_driving) > th.gap_hold: _mark("following", "close", "driving", "lead:" + id, "follow", "%d seconds is the rule. You left %.1f." % [th.gap_time * (2.0 if f.get("wet", false) else 1.0), l.gap / maxf(v, 0.1)])
	if _held("tail", on and secs < th.gap_serious) > th.gap_hold: _mark("following", "close", "serious", "lead:" + id, "follow")


func _passing() -> void:
	for p in f.get("parked", []):
		var k := str(p.id)
		if not _pass.has(k): _pass[k] = {"clear": 99.0, "room": true, "v": 0.0, "at": _at()}
		var m: Dictionary = _pass[k]
		m.last = t
		m.room = m.room and p.get("room", false)
		if float(p.clear) < m.clear: m.merge({"clear": float(p.clear), "v": mph, "at": _at()}, true)
	for k in _pass.keys():
		var m: Dictionary = _pass[k]
		if t - m.last < 0.5: continue
		_pass.erase(k)
		if m.v < 2.0 or not stopping.is_empty(): continue
		led.chance("clearance", "car:" + k)
		if not m.room: continue
		var need: float = th.clear_slow if m.v < 10.0 else th.clear_driving
		if m.clear < need: led.report("clearance", "close", "serious" if m.clear < th.clear_serious and m.v > 5.0 else "driving", "car:" + k, "clear", m.at, "You left %d cm." % roundi(m.clear * 100))


func _position() -> void:
	var lane := str(f.get("lane", ""))
	var near := not _next_event(40.0, 15.0).is_empty()
	# Close to a junction the lanes only count where they are drawn on the way in (lane_sure).
	var sure := str(f.get("lane_sure", ""))
	if lane != "" and _lane != "" and lane != _lane and (not near or sure != "" and sure == _sure) and mph > 10.0 and float(f.get("sideways", 9.0)) > 1.4:
		_n += 1
		var from: float = t - th.mirror_before - 2.0
		var id := "lane:%d" % _n
		if not _trust(from): led.couldnt_tell("mirrors_direction", id, "Head direction was not ready.")
		else:
			led.chance("mirrors_direction", id)
			if _any_look(from): _praise("mirror", id)
			else: _mark("mirrors_direction", "none", "driving", id, "mirror", "Head direction only.")
	_lane = lane
	_sure = sure
	var plain := not _off_place and not near and v > 3.0 and stopping.is_empty() and estop.is_empty() and s >= 0.0
	if plain and f.has("lat"): led.chance("position_normal", _slot())
	if _held("off", plain and absf(float(f.get("lat", 0.0))) > th.lane_off and absf(float(f.get("lat", 0.0))) < 2.5) > th.lane_hold: _maybe_mark("off", "driving")
	if _held("kerbside", plain and float(f.get("kerb_gap", 9.0)) < th.kerb_near and float(f.get("lat", -9.0)) < -th.map_error) > 3.0: _mark("position_normal", "kerb", "driving", _slot(), "kerb")
	if _held("wrong", plain and float(f.get("wrong_side", 0.0)) > th.wrong_side) > 2.0: _maybe_mark("wrong", "serious" if float(f.get("oncoming", 999.0)) < 40.0 else "driving")
	# Moving out for parked cars is right. Wait to see whether one explains it.
	for m in _maybe.duplicate():
		if maxf(maxf(_parked_t, _ride_t), _meet_t) > m.t - 6.0: _maybe.erase(m)
		elif t - m.last > 5.0:
			_maybe.erase(m)
			led.report("position_normal", m.kind, m.sev, m.slot, "lane", m.at)
	if show_t > 0.0 and t - show_t < 12.0 and f.has("lat") and absf(float(f.lat) - show_lat) > th.lane_off and t - _parked_t > 6.0 and not near:
		_mark("vehicle_checks", "control", "driving", "checks", "lane")
	# Sitting in the right-hand lane.
	var why := _right_ahead()
	if int(f.get("lanes", 1)) >= 2 and mph > 15.0: led.chance("position_lane", "dual:" + _slot())
	if _held("rightlane", lane == "right" and int(f.get("lanes", 1)) >= 2 and mph > 15.0 and not why and not near and f.get("lead", {}).is_empty() and not f.get("passing", false)) > th.right_lane_s: _mark("position_lane", "right", "driving", "dual:" + _slot(), "rightlane")


## Does anything in the next 600 m need the right-hand lane? A crossing or lights on the way there do not hide it.
func _right_ahead() -> bool:
	if s < 0.0: return false
	return events.any(func(e): return not e.kind in QUIET and float(e.get("sExit", e.s)) > s and float(e.get("sLine", e.s)) - s < 600.0 \
		and (e.get("turn", "") == "right" or e.get("lane", "") == "right" or _any_lane(e)))


## A roundabout ahead whose arrows are not all read: the right-hand lane may be the lane for it.
func _any_lane(e: Dictionary) -> bool:
	return e.kind == "roundabout" and e.get("lane", "") != "single" and e.get("signalOn", "") != "left" and (e.get("arrows", []).is_empty() or null in e.arrows)


## Keeping one lane at a roundabout whose lane lines were read: `ring` in the event, from data/lanes.json (world/ring_rounds.gd).
## lat is measured from the line of the right lane, so 0 is the middle of it all the way through, also where it spirals outwards.
## A driving fault, as DT1 has it. Serious only with somebody level with us in that lane, or made to react. Moving over with a
## look and a signal, and nobody there, is allowed. Lines that are only a guess: nothing is marked, the results say so.
var _rings := {}
var _left_out := ""
func _ring() -> void:
	if s < 0.0 or not f.has("lat"): return
	for e in events:
		if e.has("ring") and e.id != _left_out and not e.get("mini", false) and s > float(e.sLine) - 60.0 and s < float(e.sExit) + th.ring_after: _on_ring(e, float(e.sLine) - s, s - float(e.sExit))


func _on_ring(e: Dictionary, d: float, gone: float) -> void:
	var id: String = e.id
	if _rings.get("id", "") != id: _rings = {"id": id}
	var r := _rings
	if d > 0.0:
		# Standing well before the line with nothing to wait for. DT1: stopping unnecessarily at junctions.
		if float(f.get("lead", {}).get("gap", 99.0)) < 15.0 or f.get("riders", []).any(func(q): return q.way == "same" and float(q.gap) < 15.0): r.lead = t
		var why: bool = f.get("blocked", true) or t - float(r.get("lead", -99.0)) < 3.0 or t - maxf(maxf(_haz_t, _meet_t), _off_t) < 5.0 \
			or events.any(func(q): return s < float(q.get("sLine", q.s)) and float(q.get("sLine", q.s)) < float(e.sLine) + 1.0 and f.get("signals", {}).get(str(q.get("stop_id", "")), "green") != "green") or f.get("peds", {}).values().any(func(q): return q != "none") or not gears._stall.is_empty() or f.get("reverse", false) \
			or placed and _odo < 80.0 or _off_place or parked or not stopping.is_empty() or not estop.is_empty()
		if _held("ring_stop", v < th.stop_mph * MS and d > 12.0 and d < 40.0 and not why) > th.ring_stop: _mark("progress_hesitation", "early", "driving", id, "wait")
	if not e.ring.sure:
		if d <= 0.0 and not r.has("slot"):
			r.slot = 0
			led.note(LANE_NOTE, str(e.get("road", "")), id)
		return
	var wide := float(e.ring.width)
	var lat := float(f.lat)
	var fair: bool = not _off_place and man.is_empty() and v > 1.5 and t - maxf(_ride_t, _parked_t) > 4.0
	var over_line: float = wide * 0.5 - HALF + th.lane_over      # this far from the middle, a wheel is that much over the line
	if d > 0.0:
		var aside := absf(lat / wide - roundf(lat / wide)) * wide
		# Moving over counts only if the car really went that way: half a metre in the last second.
		if not r.has("path"): r.path = []
		r.path.append([t, lat])
		while r.path[0][0] < t - 1.0: r.path.pop_front()
		var went: float = lat - r.path[0][1]
		if _held("ring_between", fair and d < 12.0 and aside > over_line and not _meant(e, int(signf(went)) if absf(went) >= 0.5 else 0)) > th.lane_over_s: _mark("position_lane", "straddle", "driving", id, "lane")
		return
	if not r.has("slot"):
		r.slot = roundi(lat / wide)
		for n in f.get("also_lat", {}): if r.slot != 0 and absf(f.also_lat[n]) < wide * 0.5: r.own = n; r.slot = 0      # the other lane for this exit
		var allow: Array = e.ring.get("allow", [])
		var no := int(f.get("lane_no", 0))
		r.unknown = r.slot != 0 and no > 0 and no <= allow.size() and allow[no - 1] != false      # right as well, but nobody traced its line
		led.chance("position_lane", id)
	if r.unknown: return
	if r.has("own"): lat = float(f.get("also_lat", {}).get(r.own, lat))
	var off: float = lat - r.slot * wide
	var way := 1 if off > 0.0 else -1
	var there: bool = f.get("beside_r" if way > 0 else "beside_l", false)
	var meant: bool = _meant(e, way)
	if absf(off) > wide * 0.5 and meant:      # moved over as one should: that is the lane now
		_new_lane(way)
		return
	if absf(off) < over_line or t - float(r.get("settling", t)) > 4.0: r.erase("settling")
	var across: bool = _held("ring_over", fair and absf(off) > wide * 0.5) > 0.3
	var near: bool = _held("ring_near", fair and absf(off) > over_line and not meant and not r.has("settling")) > th.lane_over_s
	# A drift is written down when it is over: until then it may be the start of a lane change.
	if near and gone < 0.0 and not across:
		if not r.has("drift"): r.drift = {"at": _at(), "there": false}
		r.drift.there = r.drift.there or there
	if gone < 0.0 and across:
		if not r.has("first"): r.first = t
		r.last = t
		_mark("position_lane", "ring", "serious" if there or r.get("drift", {}).get("there", false) else "driving", id, "lane")
		_new_lane(way)
	elif gone >= 0.0 and (across or near) and e.ring.get("exit_two", false): _mark("position_lane", "exit", "serious" if there else "driving", id, "lane")
	if r.has("drift") and (absf(off) < over_line or gone >= 0.0):
		led.report("position_lane", "drift", "serious" if r.drift.there else "driving", id, "lane", r.drift.at)
		r.erase("drift")


## In the next lane now: from here on that one is judged.
func _new_lane(way: int) -> void:
	_rings.slot += way
	_rings.settling = t
	_rings.erase("drift")
	for k in ["ring_over", "ring_near"]: hold.erase(k)


## Signalled and looked for first, and nobody there: a choice, not a mistake. Near our exit the left signal is there anyway,
## to say that we leave: then it takes a look to the left as well (HC rule 186).
func _meant(e: Dictionary, way: int) -> bool:
	if way == 0 or _ind != way or t - _ind_t <= 1.0 or f.get("beside_r" if way > 0 else "beside_l", false): return false
	var since: float = t - th.mirror_before
	if way < 0 and s > float(e.sPrev) - 12.0 and s < float(e.sExit): return _saw("left", since) or _saw("shoulder_l", since) or _saw("L", since)
	return _any_look(since)


func _maybe_mark(kind: String, sev: String) -> void:
	for m in _maybe:
		m.last = t
		if led.RANK[sev] > led.RANK[m.sev]: m.merge({"sev": sev, "kind": kind}, true)
		return
	_maybe.append({"kind": kind, "sev": sev, "t": t, "last": t, "slot": _slot(), "at": _at()})


func _kerb() -> void:
	if v > 2.0 and man.is_empty(): led.chance("control_steering", _slot())
	var up := int(f.get("wheels_up", 0))
	if _off_place:
		if _odo < 60.0 and (up > 0 or float(f.get("wrong_side", 0.0)) > 0.2 or absf(float(f.get("lat", 0.0))) > th.lane_off): return
		_off_place = false
	# In the middle of your lane there is no pavement: that is a map error, not a fault.
	var mid: bool = man.is_empty() and f.has("lat") and absf(float(f.lat)) < th.map_error
	var bump: bool = float(f.get("kerb", 0.0)) > 0.0 and not mid
	var on_it := _held("pavement", up >= 2 and not mid) > 0.7
	if bump or on_it:
		var sev := "serious" if on_it else "driving"
		if not man.is_empty(): _mark(MAN[man.type] + "_control", "mount" if on_it else "kerb", sev, man.id, "control")
		else: _mark("control_steering", "mount" if on_it else "kerb", sev, "kerb:%d" % int(t / 6.0), "kerb")
	if _held("hands", int(f.get("hands", -1)) == 0 and mph > 10.0) > th.hands_off: _mark("control_steering", "hands", "driving", "hands:%d" % int(t / 10.0), "hands")


func _law() -> void:
	for b in f.get("breach", []) if f.get("breach") is Array else ([f.breach] if f.has("breach") else []):
		if b.type == "solid_line":
			if t - _parked_t > 5.0 and not (_ride_slow and t - _ride_t < 5.0): _mark("markings", "solid", "serious", "line:" + str(b.id), "lane", "A solid white line on your side is law.")
		else: _mark("signs", "breach", "serious", "sign:" + str(b.id), "sign", "That sign is law.")
	var j := _junction()
	if f.get("box", false):
		var id: String = "box:" + (j.e.id if not j.is_empty() else str(int(t / 30.0)))
		led.chance("markings", id)
		if _held("box", v < th.stop_mph * MS and str(j.get("e", {}).get("turn", "")) != "right") > th.box_hold: _mark("markings", "box", "driving", id, "box")
	else: _held("box", false)
	# Signal left on after a junction.
	if _left_on >= 0.0:
		if _ind == 0 or not _next_event(150.0).is_empty() or not stopping.is_empty() or t - _parked_t < 4.0 or t - _ride_t < 4.0: _left_on = -1.0
		elif s - _left_on > th.cancel_m:
			_left_on = -1.0
			_mark("signals_correctly", "left_on", "driving", "left_on:%d" % int(t), "signal_after")


# --- Things the examiner asks for --------------------------------------------------------

func ask_stop(id: String) -> void: stopping = {"id": id, "s": s}

func _stops() -> void:
	if stopping.is_empty(): return
	var l: Dictionary = f.get("lead", {})
	var queue: bool = f.get("blocked", false) or (not l.is_empty() and l.gap < 5.0) or t - _meet_t < 2.0 or t - _ride_t < 2.0
	# Nose to nose with someone, or out round something: held up in traffic, not pulling up.
	if float(f.get("oncoming", 999.0)) < 15.0 and float(f.get("wrong_side", 0.0)) > 0.2: queue = true
	if not f.get("conflicts", []).is_empty() or not _conf.is_empty(): queue = true
	var others := queue
	var ahead := _next_event(12.0)
	if not ahead.is_empty() and float(ahead.get("sLine", ahead.s)) > s: queue = true
	# Still there after a while with nobody crossing: that is where they chose to pull up.
	if ahead.get("kind", "") == "crossing" and not f.get("blocked", false) and f.get("peds", {}).get(ahead.id, "none") == "none" and _held("stop_x", v < th.stop_mph * MS) > 4.0: queue = false
	# Never pulled up: move on, and do not guess why.
	if s >= 0.0 and stopping.get("s", -1.0) >= 0.0 and s - stopping.s > 250.0:
		led.couldnt_tell("normal_stop", stopping.id, "You did not pull up, so it was not marked.")
		stopping = {}
		return
	# A stop that began as waiting for others is still that, unless they signal left to pull up or simply stay.
	if v > 1.0: stopping.erase("held")
	elif others and v < th.stop_mph * MS: stopping.held = stopping.get("held", 0.0) + f.dt
	elif stopping.has("held") and _ind != -1:
		stopping.held += f.dt
		if stopping.held < 60.0: queue = true
	if _held("stopped", v < th.stop_mph * MS and not queue) < 1.5: return
	var id: String = stopping.id
	stopping = {}
	_held("stopped", false)
	parked = true
	parked_side = "left"
	_go = {}
	led.chance("normal_stop", id)
	var bad := str(f.get("stop_bad", ""))
	if bad == "zigzag": _mark("normal_stop", "illegal", "serious", id, "stop")
	elif bad != "": _mark("normal_stop", "place", "driving", id, "stop", bad)
	elif f.has("kerb_gap") and float(f.kerb_gap) > th.stop_kerb: _mark("normal_stop", "far", "driving", id, "stop")


## Moving off from the side of the road. Queues and junctions do not count.
func set_parked(side := "left") -> void:
	parked = true
	parked_side = side
	_go = {}

func _moving_off() -> void:
	if not parked: return
	if _go.is_empty():
		if mph < 0.8 or f.get("reverse", false): return
		_n += 1
		_go = {"t": t, "id": "moveoff:%d" % _n, "ind": _ind, "near": f.get("near", -1)}
		led.open(_go.id)
		_off_t = t
		_off_n = _n
		if _trust(t - th.move_look) and _saw("shoulder_r" if parked_side != "right" else "shoulder_l", t - th.move_look): _praise("blind_spot", _go.id, "moveoff")
	if t - _go.t <= 0.3: _go.shoulder = seen.get("shoulder_r" if parked_side != "right" else "shoulder_l", -99.0)
	if t - _go.t < 1.5: return
	var g := _go
	parked = false
	_go = {}
	led.close(g.id)
	var from: float = g.t - th.move_look
	var road := 1 if g.get("side", parked_side) != "right" else -1
	if g.ind == -road and not _signal_ahead(g.ind): _mark("signals_correctly", "wrong", "driving", g.id, "signal")
	elif int(g.near) > 0:
		led.chance("signals_necessary", g.id)
		if g.ind == 0: _mark("signals_necessary", "missing", "driving", g.id, "signal")
	if not _trust(from):
		led.couldnt_tell("move_off_safely", g.id, "Head direction was not ready.")
		return
	led.chance("move_off_safely", g.id)
	var over := "shoulder_r" if road > 0 else "shoulder_l"
	if g.get("shoulder", -99.0) >= from: pass
	elif seen.get(over, -99.0) >= from: _mark("move_off_safely", "late", "driving", g.id, "moveoff")
	elif not _any_look(from): _mark("move_off_safely", "none", "serious", g.id, "moveoff", "DVSA: no observation at all is serious.")
	else: _mark("move_off_safely", "blind", "driving", g.id, "moveoff")


func say_stop_now() -> void:
	estop = {"t": t, "react": -1.0, "peak": 0.0, "yaw": f.get("dir", 0.0), "v": v, "id": "estop"}

func _emergency() -> void:
	var e := estop
	var a := -float(f.get("accel", 0.0))
	if e.react < 0.0 and (float(f.get("brake", 0.0)) > 0.3 or a > 2.0): e.react = t - e.t
	if _held("estop_a", a > e.peak + 0.05) > 0.05: e.peak = a
	e.turn = maxf(e.get("turn", 0.0), absf(angle_difference(e.yaw, f.get("dir", 0.0))))
	if v > th.stop_mph * MS and t - e.t < 12.0: return
	estop = {}
	led.chance("controlled_stop", e.id)
	var r: float = e.react if e.react >= 0.0 else 12.0
	if r > th.estop_react: _mark("controlled_stop", "slow", "serious" if r > th.estop_react_serious else "driving", e.id, "estop")
	if e.peak < th.estop_decel: _mark("controlled_stop", "weak", "serious" if e.peak < th.estop_decel_serious else "driving", e.id, "estop")
	if e.turn > deg_to_rad(12.0): _mark("controlled_stop", "swerve", "serious" if e.turn > deg_to_rad(30.0) else "driving", e.id, "estop")
	set_parked("left")


## leaving: the reverse out of a bay you drove into. The parked position was already judged.
## Driven away from: nothing is marked.
func drop_manoeuvre() -> void:
	if man.is_empty(): return
	led.couldnt_tell(MAN[man.type] + "_control", man.id, "The parking was not finished, so it was not marked.")
	led.close(man.id)
	man = {}


func begin_manoeuvre(type: String, id: String, leaving := false) -> void:
	man = {"type": type, "id": id, "t": t, "dir": 0, "run": 0.0, "legs": 0, "first": -1.0, "worst": 0.0, "last_look": t, "start_seen": false, "leaving": leaving}
	led.open(id)
	parked = false
	led.chance(MAN[type] + "_control", id)

func _manoeuvre() -> void:
	var m := man
	var h: String = MAN[m.type] + "_obs"
	var d := 0 if v < 0.15 else (-1 if f.v < 0.0 else 1)
	m.run += f.v * f.dt if d != 0 else 0.0
	if d != 0 and d != m.dir:
		m.dir = d
		m.run = 0.0
		m.counted = false
		if d < 0: m.rev = t
	if not m.get("counted", true) and absf(m.run) > 0.5:
		m.counted = true
		m.legs += 1
	if not f.get("look_ok", false): m.unsure = true
	var looking: bool = str(f.get("look", "")) != "" or absf(float(f.get("yaw", 0.0))) > 45.0
	if looking: m.last_look = t
	if d < 0:
		if m.first < 0.0:
			m.first = t
			m.last_look = maxf(m.last_look if m.last_look > m.t else -99.0, t - 1.0)
			m.start_seen = _saw("shoulder_l", t - 6.0) or _saw("shoulder_r", t - 6.0) or (_saw("L", t - 6.0) and _saw("R", t - 6.0))
		if m.start_seen and not m.leaving: _praise("look_round", m.id, "obs")
		if looking and not m.has("look_rev"): m.look_rev = t - m.first
		m.worst = maxf(m.worst, t - maxf(m.last_look, m.rev))


## Call when the car is parked, or has finished reversing.
func end_manoeuvre() -> void:
	if man.is_empty(): return
	var m := man
	var c: String = MAN[m.type] + "_control"
	var o: String = MAN[m.type] + "_obs"
	var plan := 1 if m.type == "forward_bay" else 2
	var fixes := ceili(maxf(0.0, m.legs - plan) / 2.0)
	if fixes >= int(th.shunts_driving): _mark(c, "shunts", "serious" if fixes >= int(th.shunts_serious) else "driving", m.id, "control", "%d corrections." % fixes)
	var bay: Dictionary = f.get("bay", {})
	if m.leaving: pass
	elif m.type in ["forward_bay", "reverse_bay"]:
		if bay.is_empty(): led.couldnt_tell(c, m.id, "The bay position was not known.")
		elif int(bay.get("wheels_outside", 0)) > 0: _mark(c, "outside", "serious", m.id, "control")
		elif int(bay.get("wheels_on_line", 0)) > 0: _mark(c, "line", "driving", m.id, "control")
	else:
		var gap := float(f.get("kerb_gap_r" if m.type == "reverse_right" else "kerb_gap", -1.0))
		if gap > th.stop_kerb: _mark(c, "far", "driving", m.id, "control")
		if m.type == "parallel" and float(f.get("car_lengths", 0.0)) > th.park_lengths: _mark(c, "long", "driving", m.id, "control")
	if m.type != "forward_bay" or m.first >= 0.0:
		if m.get("unsure", false): led.couldnt_tell(o, m.id, "Head direction was not ready.")
		else:
			led.chance(o, m.id)
			if not m.start_seen and not m.has("look_rev"): _mark(o, "none", "serious", m.id, "obs", "No look round at any point.")
			elif not m.start_seen: _mark(o, "late", "driving", m.id, "obs")
			elif m.worst > th.obs_gap: _mark(o, "gaps", "driving", m.id, "obs")
	led.close(m.id)
	man = {}
	if m.type in ["reverse_right", "parallel"]: set_parked("right" if m.type == "reverse_right" else "left")


func ask_show() -> void:
	show_t = t
	show_lat = float(f.get("lat", 0.0))

func checks_result(wrong: int) -> void:
	led.chance("vehicle_checks", "checks")
	if wrong > 0: _mark("vehicle_checks", "wrong", "driving", "checks", "checks", "One or both wrong is one fault.")


## Is this signal right for a junction just ahead? Then it says nothing about moving off.
func _signal_ahead(ind: int) -> bool:
	if not f.has("s"): return false
	for e in events:
		var gap: float = float(e.get("sLine", e.s)) - float(f.s)
		if e.kind in ["turn", "roundabout"] and gap > -5.0 and gap < 100.0:
			if str(e.get("signalOn", "") if e.kind == "roundabout" else e.get("turn", "")) == ("left" if ind < 0 else "right"): return true
	return false

func save_state() -> Dictionary:
	return {"done": done, "parked": parked, "side": parked_side, "drive_t": _drive_t, "n": _n, "gears": [gears.stalls, gears._n, gears._gear_n, gears._coast_n]}.duplicate(true)

func load_state(d: Dictionary) -> void:
	done = d.done.duplicate(); parked = d.parked; parked_side = d.side; _drive_t = d.drive_t; _n = int(d.n)
	var g: Array = d.get("gears", [0, 0, 0, 0])
	gears.stalls = int(g[0]); gears._n = int(g[1]); gears._gear_n = int(g[2]); gears._coast_n = int(g[3])
