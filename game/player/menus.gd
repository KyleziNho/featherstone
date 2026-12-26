class_name Menus
extends RefCounted
## Every page of cards except the report, the seat and the first minute. At most four big cards on a page,
## one of them the suggested next step; anything rarely used is one page further in or in the small strip.
##
## TO ADD SOMETHING: put a card in PRACTISE (a new lesson or mode) or in MORE (a new choice, such as which car),
## and its id in main.gd `_chosen`. test/clear_menus.gd fails if a page gets more than four big cards.

const PRACTISE := [
	{"id": "guide", "title": "Perfect drive", "icon": "road"},
	{"id": "park", "title": "Parking", "icon": "park"},
	{"id": "gears", "title": "Manual gears", "icon": "lever"},
	{"id": "meet", "title": "Parked cars", "icon": "road", "sub": "Go or wait?"},
	{"id": "first", "title": "The controls", "icon": "wheel"},
	# Full. PLACE FOR "Find the controls": under How it works (icon "look")
]
const MORE := [
	{"id": "options", "title": "Settings", "icon": "settings"},
	{"id": "report", "title": "Last report", "icon": "report"},
	{"id": "how", "title": "How it works", "icon": "how"},
	{"id": "car_page", "title": "Car", "icon": "lever"},
]
const TRAFFIC := ["light", "normal", "busy"]
const MODES := ["show", "quiz", "drive"]
const MODE_NAMES := {"show": "Show me", "quiz": "Test me", "drive": "On my own"}
const MODE_ICONS := {"show": "arrow", "quiz": "test", "drive": "wheel"}
const SHORT := {"reverse-bay": "Reverse in", "parallel": "Parallel", "forward-bay": "Drive in", "pull-up-right": "On the right"}

var main: Node
var panel: CardPanel


func _init(game: Node, p_panel: CardPanel) -> void:
	main = game
	panel = p_panel


static func small(id: String, title: String, icon := "") -> Dictionary:
	var d := {"id": id, "title": title, "small": true}
	if icon != "": d.icon = icon
	return d


# --- What to do next ----------------------------------------------------------------

## Modes of this lesson finished so far: 0 to 3.
func learned(id: String) -> int: return clampi(int(main.settings.get("learned", {}).get(id, 0)), 0, MODES.size())


## Where a lesson starts when nobody asks for anything else: the first mode not finished yet.
func mode_for(id: String) -> String: return MODES[learned(id)] if learned(id) < MODES.size() else "drive"


## The first lesson not finished, a started one before a new one. "" when all are done.
func next_lesson() -> String:
	var best := ""
	for id in ParkingGeo.IDS:
		if learned(id) > 0 and learned(id) < MODES.size(): return id
		if best == "" and learned(id) == 0: best = id
	return best


## The one thing to suggest, from what has been done: a test left half way, the controls, the headset check,
## the worst fault of the last test, the next parking lesson, then a whole mock test.
func next() -> Dictionary:
	var saved: Dictionary = main._read(main.RESUME_FILE)
	if not saved.is_empty(): return {"id": "resume_test", "sub": "Your test, %d min in" % int(saved.minutes), "icon": "road"}
	var headset: bool = main.rig.active or main.args.has("simvr")
	var fit: Dictionary = main.setup.suggest() if headset else {}
	if not fit.is_empty(): return fit
	if headset and main.manual.on() and main.manual.next_lesson() == "place": return {"id": "go:gears-place", "sub": "Set up the gear stick", "icon": "lever"}
	if headset and not main.look.complete():
		if not FileAccess.file_exists(FirstMinute.SEEN): return {"id": "first", "sub": "The controls", "icon": "wheel"}
		return {"id": "learn", "sub": "Headset check", "icon": "look"}
	var f := to_fix()
	if not f.is_empty(): return {"id": "fix_next", "sub": str(f.get("show", f.get("name", "One bit again"))), "icon": "again"}
	var id := next_lesson()
	if id != "": return {"id": "next_lesson", "sub": ParkingCoach.TITLES[id] + ": " + str(MODE_NAMES[mode_for(id)]).to_lower(), "icon": id}
	return {"id": "mock", "sub": "Mock test", "icon": "test"}


## The worst fault of the last test, until that bit has been tried again.
func to_fix() -> Dictionary:
	if main.report.is_empty() or str(main.settings.get("fixed", "")) == _stamp(): return {}
	var list: Array = main._ranked()
	return list[0] if not list.is_empty() and list[0].has("retry_s") else {}

func _stamp() -> String: return "%s %d %d" % [main.report.get("route", ""), int(main.report.get("seconds", 0)), main.report.get("faults", []).size()]


## A run is over: remember it, so that the next suggestion is the next step.
func finished(r: Dictionary) -> void:
	if main.is_lesson():
		var id := str(main.level.id).trim_prefix("park-")
		var done: int = MODES.find(str(r.get("mode", ""))) + 1
		if r.get("good") == "Parked" and int(main.settings.get("arrows", 2)) == 1: main.settings.arrow_good = int(main.settings.arrow_good) + 1
		if r.get("good") == "Parked" and done == learned(id) + 1:
			var all: Dictionary = main.settings.get("learned", {}).duplicate()
			all[id] = done
			main.settings.learned = all
			main._save()
	elif main.level.has("from_s") and not main.report.is_empty():
		main.settings.fixed = _stamp()
		main._save()


# --- Pages -----------------------------------------------------------------------

func home(sub: String) -> void:
	var go := next()
	go.merge({"title": "Carry on", "hero": true})
	if main.manual.on():
		var note: String = main.manual._once(["record"])      # a line on the page, once, never a card of its own
		if note != "": sub = note
	panel.open("Featherstone Drive", sub, [go,
		{"id": "practise", "title": "Practise", "icon": "wheel"},
		{"id": "mock", "title": "Mock test", "icon": "test", "off": main.routes.is_empty()},
		{"id": "more", "title": "More", "icon": "more"}], 3)


func practise() -> void:
	panel.open("Practise", "", PRACTISE + [small("menu", "Back", "back")], 2)


func more() -> void:
	var list := MORE.duplicate(true)
	for c in list:
		if c.id == "report" and main.report.is_empty(): c.merge({"off": true, "sub": "None yet"})
		if c.id == "car_page": c.sub = "Manual" if main.manual.on() else "Automatic"
	panel.open("More", "", list + [small("menu", "Back", "back"), small("quit", "Quit", "quit")], 2)


func how() -> void:
	var list := [
		{"id": "first", "title": "The controls", "icon": "wheel"},
		{"id": "learn", "title": "Headset check", "icon": "look"},
		{"id": "counts", "title": "What counts", "icon": "how"}]
	if main.manual.on(): list.insert(1, {"id": "buttons", "title": "Buttons", "icon": "lever"})
	panel.open("How it works", "", list + [small("more", "Back", "back")], 3 if list.size() == 3 else 2)


func lessons() -> void:
	var list := []
	for id in ParkingGeo.IDS: list.append({"id": "lesson:" + id, "title": SHORT[id], "icon": id, "sub": ["", "Next: test me", "Next: on my own", "All done"][learned(id)]})
	panel.open("Parking", "", list + [small("practise", "Back", "back")], 2, maxi(ParkingGeo.IDS.find(next_lesson()), 0))


## The other ways to do a lesson. Only offered after a run.
func modes() -> void:
	var id := str(main.level.id).trim_prefix("park-")
	var list := []
	for m in MODES: list.append({"id": "mode:" + m, "title": MODE_NAMES[m], "icon": MODE_ICONS[m]})
	panel.open(ParkingCoach.TITLES[id], "", list + [small("lesson_end", "Back", "back")], 3, MODES.find(mode_for(id)))


func routes(from := 0) -> void:
	var list := []
	var all: bool = main.routes.size() <= 4
	for r in main.routes.slice(from, from + (4 if all else 3)): list.append({"id": "go:" + r.id, "title": r.title, "icon": "road"})
	if from + 3 < main.routes.size() and not all: list.append({"id": "routes:%d" % (from + 3), "title": "More routes", "icon": "more"})
	panel.open("Mock test", "Practice routes, not official ones", list + [small("menu", "Back", "back")], 2)      # one under another it is taller than the windscreen


var _last := {}

## After a parking lesson: the next step first, then again, other ways, menu.
func lesson_end(r := _last) -> void:
	_last = r
	var id := str(main.level.id).trim_prefix("park-")
	var ok: bool = r.get("good") == "Parked"
	var up: int = MODES.find(str(r.mode)) + 1
	var go := {"id": "retry", "title": "Try again", "icon": "again"}
	if ok and up < MODES.size(): go = {"id": "mode:" + MODES[up], "title": "Next: " + str(MODE_NAMES[MODES[up]]).to_lower(), "icon": MODE_ICONS[MODES[up]]}
	elif ok and next_lesson() != "": go = {"id": "next_lesson", "title": "Next lesson", "sub": ParkingCoach.TITLES[next_lesson()], "icon": next_lesson()}
	go.hero = true
	var list := [go]
	if go.id != "retry": list.append({"id": "retry", "title": "Again", "icon": "again"})
	list.append_array([{"id": "modes", "title": "Other ways", "icon": "more"}, {"id": "park", "title": "Lessons", "icon": "park"}, small("menu", "Menu", "menu")])
	panel.open(r.good, r.fix, list, 3, 0, [["Set your own reference points with your instructor.", "", CardPanel.DIM]])


## After the headset check, or anything with no cards of its own.
func plain_end(r: Dictionary) -> void:
	var list := []
	if not r.has("cards"):
		var go := next()
		if go.id != "learn": list.append(go.merged({"title": "Carry on", "hero": true}))
		list.append_array([{"id": "retry", "title": "Again", "icon": "again"}, {"id": "menu", "title": "Menu", "icon": "menu"}])
	panel.open(str(r.get("good", "Done")), str(r.get("fix", "")), r.get("cards", list), 2)


func pause(kept: bool) -> void:
	var test: bool = main.is_test()
	var from: bool = main.level.has("from_s")
	var now := []                  # what only makes sense here: the first gets a big card, the rest go in the strip
	var c: Node = main.coach
	if main.is_lesson() and c and c.mode == "drive": now.append(["parked", "I have parked", "park"])
	elif c and "examiner" in c and c.examiner and "_man" in c.examiner and not c.examiner._man.is_empty(): now.append(["parked", "I have parked", "park"])
	if c is FirstMinute: now.append(["skip", "Skip this", "go"])
	if from: now.append(["report", "Full report", "report"])
	elif test: now.append(["finish", "End the test", "flag"])
	if main.is_lesson(): now.append(["park", "Lessons", "park"])
	var list := [{"id": "resume", "title": "Carry on", "icon": "go", "hero": true}]
	if not now.is_empty(): list.append({"id": now[0][0], "title": now[0][1], "icon": now[0][2]})
	list.append({"id": "retry", "title": "Start again" if test and not from else "Try again", "icon": "again"})
	list.append({"id": "options", "title": "Settings", "icon": "settings"})
	list.append(small("menu", "Menu", "menu"))
	for q in now.slice(1): list.append(small(q[0], q[1], q[2]))
	panel.open("Paused", "Your test is saved. Pausing is not a fault." if kept else "", list, 3)


# --- Settings ---------------------------------------------------------------------

## Every setting: which page, and what it is now. Each press changes it in front of you.
func options(at := 0, second := false) -> void:
	var s: Dictionary = main.settings
	var steer := 2 if s.stick else 1 if s.sticky else 0
	if not second:
		panel.open("Settings", "", [
			{"id": "stick", "title": "Steering", "icon": "wheel", "value": ["Squeeze, hold", "Sticky hands", "Thumbstick"][steer], "step": [steer, 3], "quick": true},
			{"id": "seat", "title": "Seat", "icon": "seat"},
			{"id": "traffic", "title": "Traffic, next drive", "icon": "road", "value": str(s.traffic).capitalize(), "step": [TRAFFIC.find(s.traffic), 3], "quick": true},
			{"id": "exam", "title": "Exam mode", "icon": "exam", "value": "On" if s.exam else "Off", "on": s.exam, "quick": true},
			small("back", "Back", "back")] + ([small("fit:start", "Get comfortable", "seat")] if main.state == main.State.MENU else []) + [small("options2", "More settings", "more")], 2, at)
		return
	panel.open("More settings", "", [
		{"id": "arrows", "title": "Arrows", "icon": "arrow", "value": ["Off", "Fade away", "On"][int(s.arrows)], "step": [2 - int(s.arrows), 3], "on": int(s.arrows) > 0, "quick": true},
		{"id": "shade", "title": "Comfort shade", "icon": "shade", "value": ["Off", "Light", "Strong"][s.vignette], "step": [s.vignette, 3], "on": s.vignette > 0, "quick": true},
		{"id": "voice", "title": "Voice", "icon": "voice", "value": "On" if s.voice else "Off", "on": s.voice, "quick": true},
		{"id": "stop_at_fail", "title": "Stop at a fail", "icon": "flag", "value": "On" if s.stop_at_fail else "Off", "on": s.stop_at_fail, "quick": true},
		small("options", "Back", "back"), {"id": "sharp", "title": "Sharpness %d%%" % roundi(s.sharp * 100), "icon": "sharp", "small": true, "quick": true}], 2, at)


# --- What is starting ----------------------------------------------------------------

func _picked(words: String, icon: String) -> void: main.hud.show_cue("pick", words, icon, 1.7)


## The short confirmation after a pick.
func starting(id: String, how: Dictionary) -> void:
	if id.begins_with("park-"):
		var p := id.trim_prefix("park-")
		_picked(ParkingCoach.TITLES[p], p)
	elif id == "learn": _picked("The controls" if how.get("mode") == "first" else "Headset check", "wheel" if how.get("mode") == "first" else "look")
	elif Guide.is_guide(how): _picked("Perfect drive", "road")
	elif id.begins_with("meet-"): _picked("Go or wait?", "road")
	elif how.has("resume"): _picked("Your test goes on", "road")
	elif how.has("from_s"): _picked("That bit again", "again")
	else: _picked("Mock test", "test")


## Picks that belong to these pages. True when it was one of them.
func chosen(id: String) -> bool:
	if id.begins_with("routes:"):
		routes(int(id.trim_prefix("routes:")))
		return true
	match id:
		"practise": practise()
		"more": more()
		"how": how()
		"modes": modes()
		"lesson_end": lesson_end()
		"options2": options(0, true)
		"next_lesson":
			var next_id := next_lesson() if next_lesson() != "" else str(ParkingGeo.IDS[0])
			main.start_level("park-" + next_id, {"mode": mode_for(next_id)})
		"fix_next":
			main.picked = to_fix()
			if not main.picked.is_empty(): main.start_level(main.report.route, {"from_s": float(main.picked.retry_s)})
		"stop_at_fail":
			main.settings.stop_at_fail = not main.settings.stop_at_fail
			main._save()
			options(3, true)
		"arrows":
			main.settings.arrows = (int(main.settings.arrows) + 2) % 3
			if int(main.settings.arrows) == 1: main.settings.arrow_good = 0
			main._save()
			options(0, true)
		"traffic":            # used when a drive starts: main.gd _set_traffic()
			main.settings.traffic = TRAFFIC[(TRAFFIC.find(main.settings.traffic) + 1) % 3]
			main._save()
			options(2)
		_: return false
	return true
