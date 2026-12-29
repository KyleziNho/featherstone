class_name NextStep
extends RefCounted
## What has been done, and so what comes next. The one place that decides it, for the menu and every ending.
## What follows a lesson is always the next one of its own kind: never something else by surprise.
## settings.did = {"gears": {lesson: times}, "park": {...}, "cars": {...}}. The one done least comes next, in this order.

const GROUPS := ["gears", "rings", "park", "cars"]

var main: Node


func _init(game: Node) -> void: main = game


static func all(group: String, clutch := "real") -> Array:
	match group:
		"gears": return ManualCar.order().filter(func(id): return clutch != "gears" or not id in ManualCar.Lessons.NEEDS_CLUTCH)
		"park": return ParkingGeo.IDS
		"cars": return MeetingRoad.KINDS
		"rings": return RingRounds.ids()
	return []


func _all(group: String) -> Array: return all(group, main.manual.box().settings.help if main.manual.on() else "gears")


func times(group: String, id: String) -> int: return int(main.settings.did.get(group, {}).get(id, 0))


func mark(group: String, id: String) -> void:
	var g: Dictionary = main.settings.did.get(group, {})
	g[id] = times(group, id) + 1
	main.settings.did[group] = g
	main._save()


## The next lesson of this kind: one not done yet, else the one done least. `but`: not the one just finished.
func lesson(group: String, but := "") -> String:
	var best := ""
	for id in _all(group): if id != but and (best == "" or times(group, id) < times(group, best)): best = id
	return best


func left(group: String, but := "") -> bool: return _all(group).any(func(id): return id != but and times(group, id) == 0)


## [group, id] of the lesson on now, or ["", ""].
func here() -> Array:
	var id := str(main.level.get("id", ""))
	if id.begins_with("gears-"): return ["gears", id.trim_prefix("gears-")]
	if id.begins_with("park-"): return ["park", id.trim_prefix("park-")]
	if id.begins_with("ring-"): return ["rings", id.trim_prefix("ring-")]
	if main.coach is MeetingCoach: return ["cars", main.coach.kind]
	return ["", ""]


## The button for what comes after the one just done. It says what it is.
func after() -> Dictionary:
	var now := here()
	match now[0]:
		"gears", "park":
			var id := lesson(now[0], now[1])
			if now[0] == "gears": return {"id": "go:gears-" + id, "title": Names.NEXT + ManualCar.Lessons.TITLES[id], "icon": "lever"}
			return {"id": "go:park-" + id, "title": Names.NEXT + ParkingCoach.TITLES[id], "icon": id}
		"cars": return {"id": "cars", "title": "Next situation", "icon": "meet"}
	if str(main.level.get("id", "")) == "learn":            # the tutorial leads to the first lesson
		var first := lesson("gears") if main.manual.on() else lesson("park")
		return {"id": "go:gears-" + first, "title": Names.NEXT + ManualCar.Lessons.TITLES[first], "icon": "lever"} if main.manual.on() else {"id": "go:park-" + first, "title": Names.NEXT + ParkingCoach.TITLES[first], "icon": first}
	var other := route(str(main.level.get("id", "")))
	return {"id": "go:" + other, "title": Names.ANOTHER, "sub": main.menus.route_name(other), "icon": "route:" + other}


## What goes before everything else on this tab: the tutorial for somebody new, a test left half way, a fault to practise. {} = nothing.
func first_thing(tab: String) -> Dictionary:
	if not tutorial_done() and settled() == 0 and main.saved_test().is_empty() and main.report.is_empty(): return {"id": "first", "title": "Start here: tutorial", "sub": "Learn the controls", "icon": "hand"}
	if tab != "tests": return {}
	var saved: Dictionary = main.saved_test()
	if not saved.is_empty(): return {"id": "resume_test", "title": Names.FINISH, "sub": "%s, %d min in" % [main.menus.route_name(str(saved.get("route", ""))), int(saved.get("minutes", 0))], "icon": "go"}
	var f := to_fix()
	if f.is_empty(): return {}
	return {"id": "fix", "title": "Practise a fault", "sub": Hud.brief_fault(str(f.get("show", f.get("name", "")))) + ", from your last test", "icon": "fix"}


## A whole mock test is over: how it went is shown on its card.
func drove(r: Dictionary) -> void:
	main.settings.results[str(r.route)] = Rewards.verdict(r)
	main._save()


## Lessons finished so far.
func settled() -> int:
	var n := 0
	for g in GROUPS: n += main.settings.did.get(g, {}).size()
	return n


static func tutorial_done() -> bool: return FileAccess.file_exists(FirstMinute.SEEN)


## The worst fault of the last test, until that bit has been tried again.
func to_fix() -> Dictionary:
	if main.report.is_empty() or str(main.settings.fixed) == _stamp(): return {}
	var list: Array = main._ranked()
	return list[0] if not list.is_empty() and list[0].has("retry_s") else {}


func _stamp() -> String: return "%s %d %d" % [main.report.get("route", ""), int(main.report.get("seconds", 0)), main.report.get("faults", []).size()]


## Something is over: remember it, so that the next suggestion is the next step.
func finished(r: Dictionary) -> void:
	var now := here()
	match now[0]:
		"park": if r.get("good") == "Parked": mark("park", now[1])
		"gears": mark("gears", now[1])
		"cars": if r.get("verdict") != "error": mark("cars", now[1])
		_:
			if main.level.has("from_s") and not Guide.is_guide(main.level) and not main.report.is_empty():
				main.settings.fixed = _stamp()
				main._save()


## The route driven least lately, and not `but`. Those never driven come first, in the profile's order.
func route(but := "") -> String:
	var best := ""
	for r in main.routes: if r.id != but or main.routes.size() == 1: if best == "" or float(main.settings.routes.get(r.id, 0.0)) < float(main.settings.routes.get(best, 0.0)): best = r.id
	return best


# --- Settings from before ----------------------------------------------------------------------

const KEEP := ["voice", "vignette", "traffic", "guidance", "manual", "told", "seat", "did", "fixed", "routes", "guide", "parking", "results", "tab", "ring"]


## Takes what is still used from a saved file of any age, each part only if it is of the right kind. Three ways to do a
## parking lesson and a clutch level for each gear lesson have become one: done in any of them is done.
static func from_file(now: Dictionary, was: Dictionary, gearbox: Dictionary) -> Dictionary:
	var out := now.duplicate(true)
	for k in KEEP:
		var v: Variant = was.get(k)
		var number: bool = (v is float or v is int) and (out[k] is float or out[k] is int)
		if v != null and (typeof(v) == typeof(out[k]) or number): out[k] = int(v) if number else v
	if not out.traffic in Menus.TRAFFIC: out.traffic = now.traffic
	out.vignette = clampi(out.vignette, 0, 2)
	out.parking = clampi(out.get("parking", 0), 0, 2)
	if was.has("did"): return out
	# The car was asked about once; without an answer it is the manual, like the test.
	if not was.get("car_asked", false): out.manual = now.manual
	var did := {"gears": {}, "park": {}, "cars": {}}
	var learned: Variant = was.get("learned")
	if learned is Dictionary: for id in ParkingGeo.IDS: if (learned.get(id) is float or learned.get(id) is int) and learned[id] > 0: did.park[id] = 1
	for t in out.told: if str(t).begins_with("did:"): did.gears[str(t).trim_prefix("did:")] = 1
	var clean: Variant = gearbox.get("clean")
	if clean is Dictionary: for k in clean: did.gears[str(k).get_slice(":", 1)] = 1
	out.did = did
	return out
