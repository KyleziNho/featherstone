class_name RingPractice
extends Node
## Practise > Roundabouts: one way in and one way out of a real roundabout, about 40 seconds, then the next by itself.
## The place and its ways: world/ring_rounds.gd. The examiner is the one of the mock test and marks by the same rules.
## Words that nobody could read on the road are not made up: there it says to follow the arrows.
## Here is only which one comes next, how it starts and ends, and what is shown with Guidance on.

const AFTER := 33.0              ## metres past the exit where a go ends: the lane still counts to 25
const READ := {"good": 4.0, "bad": 7.0}      ## seconds the result stands before the next one starts
const HOLD := 25.0               ## metres before the line: from here the lane is kept
const LOOK := 27.0               ## and from here the look to the right counts (the examiner's window opens at 30)
const OUT := 13.0                ## metres before the exit before ours: the left mirror. The signal waits until that exit is nearly level
const GRACE := 1.0               ## a look this long before the prompt is good enough
const LIFE := {"mirrors": 4.0, "again": 3.0, "shoulder": 4.0, "mirror_out": 2.5}      ## seconds, then it goes away by itself
const FAR := 150.0               ## metres of lane shown ahead
const SEVERITY := {"driving": "Driving fault", "serious": "Serious", "dangerous": "Dangerous"}
const NEXT := "The next one starts by itself"

var main: Node
var now := {}                    ## the go in progress: RingRounds
var show: GuideShow
var _same := false               ## Again: this one once more
var _plan: GuidePlan
var _left := -1.0                ## seconds until the next one, below 0 = it waits for a press
var _used := false               ## somebody drove
var _hit := -1.0
var cue := {}                    ## the one thing asked for now: {id, act, words, icon, zones, side, t}
var _again_t := -99.0
var _cues := false               ## something of ours is on show
var _done := {}                  ## what has been asked for in this go
var _said := false               ## what is said once, where the lane is easy to lose
var _late := false               ## moved into the lane in the last metres: allowed, but worth a tip
var _cut := false                ## went over to the left before the exit: allowed with a look, but worth a tip
var _high := 0.0                 ## seconds in a gear above the ones for this speed, on the way in


func setup(game: Node) -> void:
	main = game
	name = "RingPractice"
	process_physics_priority = 5      # after the examiner has looked at this moment


func on() -> bool: return main.is_ring() and not now.is_empty()
func place_id() -> String: return str(main.level.id).trim_prefix("ring-")


# --- Which one -------------------------------------------------------------------------

## What is kept for each way: {n: times driven, run: clean ones in a row, due: the go at which it should come again}
func _kept() -> Dictionary:
	if not main.settings.ring.has(place_id()): main.settings.ring[place_id()] = {"count": 0, "ways": {}}
	return main.settings.ring[place_id()]


## First one that went wrong and is due again, then a new one in the order of the list, then the one that is due longest.
## Never the same twice running.
static func pick(ways: Array, kept: Dictionary, last: String) -> String:
	var best := ""
	var least := 1e9
	for id in ways:
		if id == last and ways.size() > 1: continue
		var k: Dictionary = kept.ways.get(id, {})
		var due := float(k.get("due", 0.0))
		if k.is_empty(): due = -1000.0 + ways.find(id)
		elif int(k.run) == 0 and due <= int(kept.count): due -= 1e6
		if due < least: least = due; best = id
	return best


## A fault: again after two others. Clean: after 5 more, then 10, then 20.
static func remember(kept: Dictionary, id: String, clean: bool) -> void:
	kept.count = int(kept.count) + 1
	var k: Dictionary = kept.ways.get(id, {"n": 0, "run": 0, "due": 0})
	k.n = int(k.n) + 1
	k.run = int(k.run) + 1 if clean else 0
	k.due = int(kept.count) + (5 * int(pow(2, mini(k.run - 1, 2))) if clean else 2)
	kept.ways[id] = k


# --- The start ---------------------------------------------------------------------------

## In the dark, before the car is moved.
func place() -> void:
	var all: Array = main.world.rounds
	if not (_same and not now.is_empty()):
		var last := str(now.get("id", ""))
		var id: String = main.level.get("way", pick(all.map(func(r): return r.id), _kept(), last))      # way: tests
		now = all.filter(func(r): return r.id == id)[0]
	_same = true                     # Start again is this one. next() changes it
	_left = -1.0
	_used = false
	_hit = -1.0
	_late = false
	_cut = false
	_said = false
	_high = 0.0
	_done = {}
	_again_t = -99.0
	main.world.set_round(now)
	main.level.pose = now.start
	main.level.from_s = main.world.route_line.project(now.start.origin.x, -now.start.origin.z).x


## The road, the examiner and the traffic know the way. Now the car is on the move, in the gear for it.
func go() -> void:
	var car: PlayerCar = main.car
	var e: Dictionary = now.route.events[0]
	# Already at the speed of a lower limit just ahead: the go is about the roundabout.
	var lim := 99.0
	for q in now.route.limits: if float(q[0]) < float(main.level.from_s) + 90.0: lim = minf(lim, float(q[1]))
	var v: float = minf(main.world.route_line.speed(float(main.level.from_s)), lim * 0.44704 - 0.9)
	if car.gearbox: car.gearbox.start_in(4 if v > 13.0 else 3, v)
	car.speed = v
	car.hold = false
	main.rig.lever_wanted = false
	if main.world.traffic.has_method("fill_islands"): main.world.traffic.fill_islands()
	var ex: RefCounted = main.coach.examiner
	ex.out.clear()
	ex._said[e.id] = 2
	ex.line(ex.words(e))
	if main.help_on() and not now.sure: ex.line("Follow the signs and arrows.")
	# Put down on the move, nobody has had the time for a mirror: the first seconds are not judged for one.
	main.coach.detectors.blind_t = main.coach.detectors.t + 0.5
	_road()
	main.count_in()


## The lane to be in, on the road. Only where it was really read.
func _road() -> void:
	if show == null:
		show = GuideShow.new()
		add_child(show)
		show.setup(main)
		_plan = GuidePlan.new()
	_plan.line = main.world.route_line
	show.begin(_plan)
	show.reach(FAR, 2.0)
	_unask()


# --- On the way ------------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if not on() or main.state != main.State.DRIVE:
		if _cues: show.hush(); _unask(); _cues = false
		return
	if not is_instance_valid(main.coach) or not main.coach.running or not main.car.enabled: return
	var car: PlayerCar = main.car
	_used = _used or car.throttle > 0.05 or car.brake > 0.05 or absf(car.steer) > 0.03
	var tr: RouteTrack = main.world.track
	var e: Dictionary = now.route.events[0]
	if _hit < 0.0 and main.coach.detectors._hit_t > 0.0: _hit = 0.0
	if _hit >= 0.0: _hit += dt
	if tr.off_route or _hit > 2.0 or tr.s + RouteTrack.NOSE > float(e.sExit) + AFTER:
		main._finished(main.coach.end_now())
		return
	if tr.s < 0.0: return
	var d: float = float(e.sLine) - tr.s - RouteTrack.NOSE
	if d > 0.0 and d < HOLD and now.sure and absf(tr.lat) > RingRounds.WIDE * 0.5 and car.speed > 1.0: _late = true
	if d < -10.0 and tr.s + RouteTrack.NOSE < float(e.sExit) - 6.0 and now.sure and tr.lat < -RingRounds.WIDE * 0.5 and tr.also.is_empty(): _cut = true
	if d < 20.0 and tr.s < float(e.sExit) and car.gearbox and car.gearbox.clutch < 0.3 and car.speed > 1.5 and car.gearbox.gear > car.gearbox.drive.sensible(car.speed).y + 1: _high += dt
	_guide(e, tr.s + RouteTrack.NOSE, tr.lat, dt)


func _guide(e: Dictionary, nose: float, lat: float, dt: float) -> void:
	if not main.help_on():
		show.hush()
		_unask()
		main._step({})
		return
	var d: float = float(e.sLine) - nose
	_cues = true
	_prompt(e, nose, lat)
	main._step(words(d, nose < float(e.sExit), cue, now))
	if cue.is_empty() and now.sure and d > 0.0: main.hud.show_cue.callv(["guide"] + LaneSign.bar(now.sign, d) + [0.0])
	elif cue.is_empty(): main.hud.drop("guide")
	else: main.hud.show_cue("guide", cue.words, cue.icon, 0.0)
	# Said once, where the lane is easy to lose, and only while nothing else is asked for.
	if now.sure and not _said and cue.is_empty() and not _talking():
		if centre(now) and d > 45.0 and d < 95.0 and _done.has("mirrors"): _said = true; main.coach.examiner.line("Stay in the middle lane.")
		elif now.moves_out and d < 0.0 and float(e.sPrev) - OUT - nose > main.car.speed * 2.2: _said = true; main.coach.examiner.line("Follow your lane as it moves out.")
	if now.sure: show.road(nose, float(e.sLine), 0.0, 0.0, 1.0)
	var zones: Array = cue.get("zones", [])
	for k in ["left", "rear", "right"]: show.mirror(k, k in zones and not _seen(k))
	show.look_to(1, "R" in zones or "shoulder_r" in zones)
	show.look_to(-1, "shoulder_l" in zones)
	show.stalk_to(cue.side if cue.get("act") == "signal" else 0)
	show.fade_tick(dt)
	show.follow(dt)


# --- Mirror, signal, position, look: one prompt at a time, each once ------------------------------------

func _talking() -> bool: return main.hud.has("turn") or main.voice.talking.call()
## The examiner's own record of the head. The look at the line counts from 30 m before it, as it does for them.
func _seen(zone: String) -> bool:
	var from: float = float(cue.t) - GRACE
	if zone == "R": from = maxf(from, float(main.coach.detectors._junction().get("t30", from)))
	return float(main.coach.detectors.seen.get(zone, -99.0)) >= from


func _unask() -> void:
	cue = {}
	main.hud.drop("guide")


## What is due now becomes the prompt; what was really done, or has had its time, goes.
func _prompt(e: Dictionary, nose: float, lat: float) -> void:
	var det: RefCounted = main.coach.detectors
	var q := _due(e, nose, lat)
	if q.is_empty(): cue = {}; return
	if q.id != cue.get("id"):
		cue = q
		cue.t = det.t
		if q.act == "mirror": main.hud.drop("turn")      # never two things to read. A mirror that is due wins
	var did: bool = main.car.indicator == cue.side if cue.act == "signal" else cue.zones.all(func(z): return _seen(z))
	if did and cue.act == "mirror": show.tick(cue.zones[-1])
	if did or det.t - cue.t > float(LIFE.get(cue.id, 99.0)):
		_done[cue.id] = true
		cue = {}


static func _ask(id: String, act: String, words_: String, icon: String, zones: Array, side := 0) -> Dictionary:
	return {"id": id, "act": act, "words": words_, "icon": icon, "zones": zones, "side": side}


## About to brake, for a light, for somebody in front or for the line: the mirror comes before that too.
func _slow_soon(d: float, nose: float, v: float) -> bool:
	if v < 6.5: return false
	var f: Dictionary = main.coach.last_frame
	var lead: Dictionary = f.get("lead", {})
	if not lead.is_empty() and lead.v < v / GuidePlan.MS - 1.5 and lead.gap < v * 6.0: return true
	for q in now.route.stops:
		var to: float = float(q.s) - nose
		if to > 0.0 and to < GuidePlan.brake_room(v, 0.0) + v * GuidePlan.MIRROR_LEAD and f.get("signals", {}).get(str(q.id), "green") != "green": return true
	return d > 0.0 and d < GuidePlan.brake_room(v, GuidePlan.ROLL) + v * GuidePlan.MIRROR_LEAD


## No mirror for a while and braking to come. {} when there is no need.
func _again(d: float, nose: float, v: float) -> Dictionary:
	var det: RefCounted = main.coach.detectors
	if cue.get("id") == "again": return cue
	if det.t - maxf(float(det.seen.get("any", -99.0)), _again_t) < 4.0 or det._junction().get("mirror", false) and d > 0.0 or not _slow_soon(d, nose, v): return {}
	_again_t = det.t
	return _ask("again", "mirror", "Middle mirror", "mirror-m", ["rear"])


func _due(e: Dictionary, nose: float, lat: float) -> Dictionary:
	var d: float = float(e.sLine) - nose
	var v: float = main.car.speed
	var ind: int = main.car.indicator
	if d < 0.0:
		# Level with the exit before ours: mirror, then signal, before moving towards the exit.
		if str(e.signalOff) != "left" or str(e.signalOn) == "left" or nose < maxf(float(e.sLine) + 1.0, float(e.sPrev) - OUT) or nose > float(e.sExit) - 1.0: return _again(d, nose, v) if nose > float(e.sExit) else {}
		if not _done.has("mirror_out"): return _ask("mirror_out", "mirror", "Left mirror, then signal left", "mirror-l", ["left"])
		if not _done.has("signal_out") and ind != -1 and nose > float(e.sPrev) - 6.0: return _ask("signal_out", "signal", "Signal left", "turn-left", [], -1)
		return {}
	var sig: int = {"left": -1, "right": 1}.get(str(e.signalOn), 0)
	var late: bool = sig != 0 and ind != sig and not _done.has("signal")
	if d < LOOK and late and d > 12.0: return _ask("signal", "signal", "Signal left" if sig < 0 else "Signal right", "turn-left" if sig < 0 else "turn-right", [], sig)
	if d < LOOK: return {} if _done.has("look") else _ask("look", "look", "Look right", "look", ["R"], 1)
	var move: int = -int(signf(lat)) if now.sure and absf(lat) > 1.8 else 0      # the lane is another one
	if not _done.has("mirrors"):
		var far := GuidePlan.brake_room(v, GuidePlan.ROLL) + v * GuidePlan.MIRROR_LEAD
		if sig != 0 or move != 0: far = maxf(far, v * 9.0)
		far = clampf(far, 60.0, 135.0)
		if cue.get("id") != "mirrors" and d > far: return {} if _talking() else _again(d, nose, v)       # the direction first, while there is time
		if cue.get("id") == "mirrors": return cue
		if d > far * 0.6 and _talking() and not _slow_soon(d, nose, v): return {}
		var zones := ["rear"]
		if sig < 0 or move < 0: zones.append("left")
		if sig > 0 or move > 0: zones.append("right")
		return _ask("mirrors", "mirror", "Middle mirror" if zones.size() == 1 else "Mirrors: middle, %s" % " and ".join(zones.slice(1)), LaneSign.mirrors(zones), zones)
	if late: return _ask("signal", "signal", "Signal left" if sig < 0 else "Signal right", "turn-left" if sig < 0 else "turn-right", [], sig)
	if not _done.has("shoulder") and (move != 0 or cue.get("id") == "shoulder"):
		return cue if move == 0 else _ask("shoulder", "look", "%s shoulder, move if clear" % ("Left" if move < 0 else "Right"), "shoulder-left" if move < 0 else "shoulder-right", ["shoulder_l" if move < 0 else "shoulder_r"], move)
	return _again(d, nose, v)


## The small screen. Up to the line it is the lane: the arrow painted there and its word. On the way round, the one thing to do.
static func words(d: float, on_it: bool, asked: Dictionary, way: Dictionary) -> Dictionary:
	if d > 0.0:
		if way.sure: return LaneSign.words(way.sign, d)
		return {"icon": LaneSign.NONE, "main": "Follow the arrows", "next": "pick your lane" if d > LaneSign.STAY else "look right"}
	if asked.get("id") == "mirror_out": return {"icon": asked.icon, "main": "Left mirror", "next": "signal"}
	if asked.get("id") == "signal_out": return {"icon": asked.icon, "main": "Signal left", "next": "stay in lane"}
	if way.moves_out and on_it: return {"icon": LaneSign.NONE, "main": "Follow your lane", "next": "it moves out"}
	return {"icon": LaneSign.NONE, "main": "Stay in your lane", "next": ""}


static func centre(way: Dictionary) -> bool: return way.sure and way.lane == 2 and int(way.route.events[0].ring.n) == 3


# --- The end --------------------------------------------------------------------------------------

## A few words, then the next one by itself.
func ended(r: Dictionary) -> void:
	var by := {}
	for f in r.get("faults", []): if not f.get("estimate", false): by[f.id] = f
	var list: Array = r.get("worst_first", []).filter(func(i): return by.has(i)).map(func(i): return by[i])
	var lost: bool = main.world.track.off_route
	var clean: bool = list.is_empty() and not lost
	if clean or not list.is_empty(): remember(_kept(), now.id, clean)
	if clean: main.menus.step.mark("rings", place_id())
	else: main._save()
	var title := "No faults"
	var lines := []
	var tone := Rewards.GREEN
	var foot := ""
	if not list.is_empty():
		var f: Dictionary = list[0]
		title = str(f.show)
		tone = Menus.TONE.get(f.severity, CardPanel.INK)
		var how: String = SEVERITY[f.severity] if f.get("sure", true) else "Not sure"
		if list.size() > 1: how += ", and %d more" % (list.size() - 1)
		lines = [how, Tips.of(f)]
		if f.heading == "position_lane" and f.kind == "choice" and not now.painted.is_empty(): lines[1] = "For %s, take the %s lane." % [now.road, now.painted[0]]
		if f.heading == "position_lane" and f.kind == "ring" and f.severity == "driving":
			lines[0] = "With a car beside you, that's serious."
			foot = how + ". "
	elif lost:
		title = "Another exit"
		tone = CardPanel.INK
		lines = ["That is not a fault on a test.", "Count the exits as you pass them."]
	elif _cut: lines = ["Stay in your lane until your exit."]
	elif _late: lines = ["Get into your lane a little sooner."]
	elif _high > 1.5: lines = ["Try one gear lower on the way in."]
	# With nobody at the wheel it waits.
	_left = -1.0 if not _used else READ.good if clean else READ.bad
	main.menus.end(title, lines, {"id": "ring-next", "sub": "Another way", "icon": "ring"}, [], tone, foot + (NEXT if _used else ""), not clean)


func _process(dt: float) -> void:
	if _left < 0.0: return
	if not on() or main.state != main.State.RESULT or main._starting or not main.panel.visible: _left = -1.0; return
	if main.panel.pressing(): return
	_left -= dt
	if _left < 0.0: next()


func next() -> void:
	_left = -1.0
	_same = false
	main.go_again()


## Another practice was started, or this one afresh.
func forget() -> void:
	now = {}
	_same = false
	_left = -1.0
	if show: show.hush()
	_unask()
