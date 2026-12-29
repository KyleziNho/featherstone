class_name RingPractice
extends Node
## Practise > Roundabouts: one way in and one way out of a real roundabout, about 40 seconds, then the next by itself.
## The place and its ways: world/ring_rounds.gd. The examiner is the one of the mock test and marks by the same rules.
## Words that nobody could read on the road are not made up: there it says to follow the arrows.
## Here is only which one comes next, how it starts and ends, and what is shown with Guidance on.

const AFTER := 33.0              ## metres past the exit where a go ends: the lane still counts to 25
const READ := {"good": 4.0, "bad": 7.0}      ## seconds the result stands before the next one starts
const PICK := 130.0              ## metres before the line: from reading the road to choosing the lane
const HOLD := 25.0               ## and from choosing it to keeping it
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
var _cue_t := 0.0
var _cue := ""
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
	main.world.set_round(now)
	main.level.pose = now.start
	main.level.from_s = main.world.route_line.project(now.start.origin.x, -now.start.origin.z).x


## The road, the examiner and the traffic know the way. Now the car is on the move, in the gear for it.
func go() -> void:
	var car: PlayerCar = main.car
	var e: Dictionary = now.route.events[0]
	var v: float = minf(main.world.route_line.speed(float(main.level.from_s)), float(now.route.limits[0][1]) * 0.44704 - 0.9)
	if car.gearbox: car.gearbox.start_in(4 if v > 13.0 else 3, v)
	car.speed = v
	car.hold = false
	main.rig.lever_wanted = false
	if main.world.traffic.has_method("fill_islands"): main.world.traffic.fill_islands()
	var ex: RefCounted = main.coach.examiner
	ex.out.clear()
	ex._said[e.id] = 2
	ex.line(ex.words(e))
	if main.help_on(): ex.line("Read the arrows and words on the road." if now.sure and not now.painted.is_empty() else "Follow the signs and arrows.")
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
	_cue = ""


# --- On the way ------------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if not on() or main.state != main.State.DRIVE:
		if show and _cue != "off": show.hush(); _cue = "off"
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
		main._step({})
		return
	var d: float = float(e.sLine) - nose
	var ind: int = main.car.indicator
	var leaving: bool = nose > float(e.sPrev) - 5.0 and d < 0.0
	var w := words(d, leaving and nose < float(e.sExit), ind, now, str(e.signalOn))
	main._step(w)
	if now.sure and not _said and (d < 90.0 if centre(now) else now.moves_out and d < 0.0):
		_said = true
		main.coach.examiner.line("Stay in the centre lane." if centre(now) else "Follow your lane as it moves out.")
	if now.sure: show.road(nose, float(e.sLine), 0.0, 0.0, 1.0)
	# One thing at a time: the mirror, then the signal.
	var want := 0
	var cue := ""
	if leaving and str(e.signalOff) == "left" and nose < float(e.sExit): want = -1; cue = "out"
	elif d < 110.0 and d > 0.0 and e.signalOn != "none": want = -1 if e.signalOn == "left" else 1; cue = "in"
	elif now.sure and d > HOLD and d < PICK and absf(lat) > 1.8: cue = "over"      # the lane is another one
	var det: RefCounted = main.coach.detectors
	if cue != _cue:
		_cue = cue
		_cue_t = det.t
	var side := "left" if want < 0 or want == 0 and lat > 0.0 else "right"
	var looked: bool = float(det.seen.get(side, -99.0)) > _cue_t - 3.0
	for k in ["left", "rear", "right"]: show.mirror(k, cue != "" and not looked and k == side and not (want != 0 and ind == want))
	show.stalk_to(want if cue != "" and looked and ind != want else 0)
	show.follow(dt)


## The small screen: the one thing to do now, and what comes after it.
## Which lane is said by the painted word, never by the number of the exit: two ways are a "2nd exit" here, in different lanes.
static func words(d: float, leaving: bool, ind: int, way: Dictionary, sig: String) -> Dictionary:
	var sure: bool = way.sure
	var painted := str(way.painted[0]) if not way.painted.is_empty() else ""
	var early: Dictionary = way.get("early", {})
	if sure and not early.is_empty() and d > float(early.at) - 5.0: return {"icon": "ring", "main": "Read the words", "next": _find(early.word)}
	if d > (PICK if sure else HOLD) and painted == "": return {"icon": "ring", "main": "Follow the arrows", "next": "pick your lane"}
	if d > PICK: return {"icon": "ring", "main": "Read the arrows", "next": _find(painted)}
	if d > HOLD: return {"icon": "ring", "main": "Pick your lane", "next": "stay in it"}
	if leaving and ind != -1 and sig != "left": return {"icon": "turn-left", "main": "Signal left", "next": "stay in lane"}
	if way.moves_out and d < 0.0: return {"icon": "ring", "main": "Follow your lane", "next": "it moves out"}
	return {"icon": "ring", "main": "Centre lane" if centre(way) else "Stay in your lane", "next": "signal left" if not leaving and sig != "left" and d > -60.0 else ""}


## A painted word that is too long for the small screen is left to the road.
static func _find(word: String) -> String:
	return "find " + word if DashScreen.wrong({"main": "Look", "next": "find " + word}) == "" else "pick your lane"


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
