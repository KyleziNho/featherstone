class_name RingEarly
extends RingPractice
## Roundabouts > Early lane: only the way in, about 20 seconds. Read the road, mirrors, signal, into the lane in good time,
## and it ends just over the line. The score is how many metres before the line you were in the right lane, and stayed.
## The road, the examiner and the order of the goes are those of RingPractice. The first time each way is shown with the lane
## on the road; after a clean go only the mirrors are, because finding the lane is the game.

const GOOD := 60.0               ## metres before the line: early. Ours, no source: about 4 seconds at 30 mph
const TOP := 120.0               ## earlier than this is no better: nobody has to swerve over at once
const MIN := 25.0                ## and this is too late to be called early at all

var since := -1.0                ## metres before the line where the lane was right and stayed right. -1 = not in it
var stayed := false              ## it was the lane we began in
var _first := true


func _kept() -> Dictionary:
	var k := place_id() + ":early"
	if not main.settings.ring.has(k): main.settings.ring[k] = {"count": 0, "ways": {}, "best": 0.0}
	return main.settings.ring[k]


func place() -> void:
	super()
	since = -1.0
	stayed = false
	_first = true


func known() -> bool: return int(_kept().ways.get(now.get("id", ""), {}).get("run", 0)) > 0


func _physics_process(dt: float) -> void:
	if not on() or main.state != main.State.DRIVE or not is_instance_valid(main.coach) or not main.coach.running or not main.car.enabled:
		super(dt)
		return
	var tr: RouteTrack = main.world.track
	var d: float = float(now.route.events[0].sLine) - tr.s - RouteTrack.NOSE
	if tr.s >= 0.0 and d > 0.0 and now.sure:
		var near: bool = absf(tr.lat) < RingRounds.WIDE * 0.5
		if not near: for x in main.coach.last_frame.get("also_lat", {}).values(): near = near or absf(x) < RingRounds.WIDE * 0.5
		if near and since < 0.0:
			since = d
			stayed = _first
		elif not near: since = -1.0; stayed = false
		_first = false
	if tr.s >= 0.0 and d < -1.5:
		main._finished(main.coach.end_now())
		return
	super(dt)


func _guide(e: Dictionary, nose: float, lat: float, dt: float) -> void:
	if not main.help_on() or not known():
		super(e, nose, lat, dt)
		return
	show.hush()
	main._step({"icon": "ring", "main": "Read the arrows", "next": "pick your lane"} if float(e.sLine) - nose > MIN else {"icon": "ring", "main": "Stay in your lane", "next": "look right"})


func ticks() -> Array:
	var out := RingTicks.of(main.coach.ledger)
	if now.sure and out[2][1] != false: out[2][1] = since >= MIN
	for q in out: if q[0] == "Signal" and q[1] != false: q[1] = RingTicks.signal_in(main.coach.detectors, now.route.events[0])
	return out


func ended(r: Dictionary) -> void:
	var by := {}
	for f in r.get("faults", []): if not f.get("estimate", false): by[f.id] = f
	var list: Array = r.get("worst_first", []).filter(func(i): return by.has(i)).map(func(i): return by[i])
	var row := ticks()
	var signalled: Variant = row[1][1]
	var early: bool = not now.sure or since >= MIN
	var clean: bool = list.is_empty() and early and signalled != false and not main.world.track.off_route
	remember(_kept(), now.id, clean)
	var title := ""
	var lines := []
	var tone := Rewards.GREEN
	var word := "the %s lane" % now.painted[0] if not now.painted.is_empty() else "your lane"
	if not list.is_empty() and list[0].heading != "position_lane":
		title = str(list[0].show)
		tone = Menus.TONE.get(list[0].severity, CardPanel.INK)
		lines = [SEVERITY[list[0].severity], Tips.of(list[0])]
	elif now.sure and since < 0.0:
		title = "Another lane"
		tone = Menus.TONE.driving
		lines = ["For %s, take %s." % [now.road, word], "On a test, stay in it and go where it goes."]
	elif not list.is_empty():
		title = str(list[0].show)
		tone = Menus.TONE.get(list[0].severity, CardPanel.INK)
		lines = [SEVERITY[list[0].severity], Tips.of(list[0])]
	elif signalled == false:
		title = "Check your signal"
		tone = Menus.TONE.driving
		lines = ["%s signal in good time before the line." % str(now.route.events[0].signalOn).capitalize() if now.route.events[0].signalOn != "none" else "No signal on the way in when you go ahead."]
	elif not now.sure: title = "No faults"
	elif stayed:
		title = "Right lane, all the way"
		lines = ["You were in it from the start, and stayed."]
	else:
		var m := roundi(minf(since, TOP))
		var best := roundi(float(_kept().best))
		title = "%d m early" % m if since >= MIN and since < TOP else "Nice and early" if since >= TOP else "Too late"
		if since < MIN: tone = Menus.TONE.driving
		elif since < GOOD: tone = CardPanel.INK
		lines = ["In your lane in plenty of time." if since >= TOP else "New best." if m > best and best > 0 else "Your best is %d m." % maxi(best, m) if since >= MIN else "In your lane only %d m before the line." % m]
		if since < GOOD: lines.append("Read the words, mirrors, signal, then move.")
		if clean: _kept().best = maxf(best, m)
	if clean: main.menus.step.mark("rings", "early")
	else: main._save()
	_left = -1.0 if not _used else READ.good if clean else READ.bad
	main.menus.end(title, lines, {"id": "ring-next", "title": "Another way", "sub": "", "icon": "ring"}, [], tone, NEXT if _used else "", not clean)
