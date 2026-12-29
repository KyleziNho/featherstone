class_name Menus
extends RefCounted
## Every page but Get comfortable's own. What is where is decided in status/smooth.md: each thing in one place.
##   The menu is one board. Tabs on the left: Mock tests, Parking, Gears, Roundabouts, On the road, Settings. What is in
##   the open tab is on the right, and one press starts it. Nothing is deeper than that.
##   Every ending: what comes next of the same kind by its name, Try again, and back to the tab it came from.
##   A button says what it does: nobody should have to guess where it goes.
## Where the cards stand: ui/board.gd. test/clear_menus.gd fails if a thing is in two places or a name differs from ui/names.gd.

const TRAFFIC := ["light", "normal", "busy"]
const PARK_HELP := ["Arrow", "Route too", "Everything"]
const CLUTCH := ["gears", "helped", "real"]
const CLUTCH_NAMES := ["Works itself", "Easy", "Real"]
## [id, name, picture]
const TABS := [["tests", Names.TESTS, "test"], ["park", Names.PARKING, "park"], ["gears", Names.GEARS, "lever"], ["rings", Names.RINGS, "ring"], ["road", Names.ROAD, "meet"], ["settings", Names.SETTINGS, "settings"]]
const LINES := {"tests": "The examiner directs you. Marked at the end.", "park": "One manoeuvre at a time, shown as you go.", "gears": "Short drills for the clutch and the stick.", "rings": "The real ones, seen from above, then driven.", "road": "Real situations, with help as you drive.", "settings": ""}

var main: Node
var panel: CardPanel
var step: NextStep
var quiz: RingQuiz
var tab := "tests"               ## the one that is open


func _init(game: Node, p_panel: CardPanel) -> void:
	main = game
	panel = p_panel
	step = NextStep.new(game)
	quiz = RingQuiz.new(game)
	open_tab(str(main.settings.tab))


static func name_of(id: String) -> String:
	for t in TABS: if t[0] == id: return t[1]
	return ""


func open_tab(id: String) -> void:
	if name_of(id) != "": tab = id


## The tab that the drive on now was started from.
func tab_of_drive() -> String:
	var id := str(main.level.get("id", ""))
	if id.begins_with("park-"): return "park"
	if id.begins_with("gears-"): return "gears"
	if id.begins_with("ring-"): return "rings"
	if id.begins_with("meet-") or Guide.is_guide(main.level): return "road"
	return "" if id in ["", "learn"] else "tests"


func route_name(id: String) -> String: return main._title(id).get_slice(", ", 0)


# --- The menu ---------------------------------------------------------------------

## note: one line that has to be seen now, such as how to choose. It takes the place of the tab's own.
func home(note := "", at := "") -> void:
	var once: String = main.manual._once(["record"]) if main.manual.on() and tab == "gears" else ""
	var rail := TABS.map(func(t): return {"id": "tab:" + t[0], "title": t[1], "icon": t[2], "now": t[0] == tab})
	var tiles: Array = {"tests": _tests, "park": _parking, "gears": _gears, "rings": _rings, "road": _road, "settings": _settings}[tab].call()
	var top := step.first_thing(tab) if tab != "settings" else {}
	if not top.is_empty(): for t in tiles: t.erase("next")              # one suggestion at a time
	Board.tabs(panel, rail, name_of(tab), note if note != "" else once if once != "" else LINES[tab], tiles, 2 if tab in ["park", "road"] else 3, top, at)


func is_home() -> bool: return panel.visible and not panel.cards.is_empty() and str(panel.cards[0].id).begins_with("tab:")


func _tests() -> Array:
	var best := step.route()
	var out := []
	for r in main.routes:
		var km := float(CardIcon.routes().get(r.id, {}).get("km", 0.0))
		out.append({"id": "go:" + r.id, "title": route_name(r.id), "sub": "%.1f miles" % (km * 0.6214), "icon": "route:" + r.id, "done": main.settings.results.get(r.id) == "Pass", "failed": main.settings.results.get(r.id) == "Fail", "pic": 0.17})
	out.append({"id": "mock", "title": Names.ANY_ROUTE, "sub": "Any route", "icon": "dice", "off": best == "", "pic": 0.11})
	return out


func _parking() -> Array: return ParkingGeo.IDS.map(func(id): return _lesson("park", id, ParkingCoach.TITLES[id], id))


## A gear lesson puts the learner in the manual car by itself.
func _gears() -> Array: return NextStep.all("gears", main.manual.box().settings.help if main.manual.on() else "gears").map(func(id): return _lesson("gears", id, ManualCar.Lessons.TITLES[id], GEAR_ICONS.get(id, "lever")))


const GEAR_ICONS := {"drill": "gear", "move": "ahead", "hill": "hill", "stop": "stop", "roundabout": "ring", "bend": "bend", "gears": "lever", "bite": "seat", "restart": "again"}


func _lesson(group: String, id: String, title: String, icon: String) -> Dictionary:
	var to_do := step.times(group, id) == 0
	return {"id": "go:%s-%s" % [group, id], "title": title, "icon": icon, "done": not to_do, "next": id == step.lesson(group) and to_do, "pic": 0.16 if group == "park" else 0.085}


## Read the lanes, then get into them early, then the whole of it. More roundabouts come after these by themselves: RingRounds.PLACES
func _rings() -> Array:
	var all := RingRounds.ids()
	var out := []
	var one: Dictionary = RingQuiz.ways()[0][1] if not RingQuiz.ways().is_empty() else {}
	if not one.is_empty(): out.append({"id": "lanes", "title": Names.LANES, "sub": "One minute", "icon": "rb:%s-%s" % [RingQuiz.ways()[0][0], one.from]})
	out.append({"id": "early", "title": Names.EARLY, "sub": "The way in", "icon": "lanes"})
	for id in all: out.append({"id": "go:ring-" + id, "title": RingRounds.PLACES[id], "sub": "Whole drive", "icon": "rb:" + id})
	for c in out: c.merge({"pic": 0.19, "done": step.times("rings", c.id.trim_prefix("go:ring-")) > 0})
	var to_do := out.find_custom(func(c): return not c.done)
	if to_do >= 0: out[to_do].next = true
	return out


func _road() -> Array:
	var out := [{"id": "cars", "title": Names.CARS, "sub": "Go or wait?", "icon": "meet", "pic": 0.15}]
	# The robot driver does not pass it in the automatic yet: only in the manual until it does.
	if main.manual.on(): out.append({"id": "guide", "title": Names.GUIDED, "sub": "Tips all the way", "icon": "route:" + Guide.own_route(), "pic": 0.17})
	return out


## Every setting there is. A press changes it in front of you. Two of them are only for a car that stands in the menu.
func _settings() -> Array:
	var s: Dictionary = main.settings
	var resting: bool = main.state == main.State.MENU
	var test: bool = not resting and main.is_mock()
	var clutch: int = CLUTCH.find(main.manual.box().settings.help) if main.manual.on() else -1
	var park: bool = s.guidance and not test
	var out := [
		{"id": "guidance", "title": Names.GUIDANCE, "icon": "arrow", "sub": "Off in a test" if test else "On" if s.guidance else "Off", "on": s.guidance and not test, "off": test},
		{"id": "voice", "title": "Voice", "icon": "voice", "sub": "On" if s.voice else "Off", "on": s.voice},
		{"id": "traffic", "title": "Traffic", "icon": "meet", "sub": str(s.traffic).capitalize(), "step": [TRAFFIC.find(s.traffic), 3]},
		{"id": "clutch", "title": "Clutch", "icon": "gear", "sub": "Not in a test" if test else CLUTCH_NAMES[clutch] if clutch >= 0 else "Automatic car", "step": [clutch, 3], "off": test or clutch < 0},
		{"id": "parkhelp", "title": Names.PARK_HELP, "icon": "park", "sub": PARK_HELP[s.parking] if park else "Off", "step": [s.parking, 3], "off": not park},
		{"id": "shade", "title": "Shade", "icon": "shade", "sub": ["Off", "Light", "Strong"][s.vignette], "step": [s.vignette, 3]}]
	for q in out: q.quick = true
	if resting: out.append_array([
		{"id": "car", "title": "Car", "icon": "lever", "sub": str(Profile.of("car")) if main.manual.on() else "Automatic", "step": [0 if main.manual.on() else 1, 2], "quick": true},
		{"id": "fit:start", "title": Names.COMFORT, "icon": "seat"},
		{"id": "first", "title": Names.TUTORIAL, "icon": "hand"}])
	for q in out: q.pic = 0.075
	return out


## Settings: a tab of the menu, or a page of its own during a drive.
func options(at := "") -> void:
	if main.state == main.State.MENU:
		tab = "settings"
		home("", at)
		return
	var tiles := _settings()
	var w := (Board.WIDE - Board.PAD * 2.0 - Board.GAP * 2.0) / 3.0
	var list := []
	for i in tiles.size(): list.append(tiles[i].merged({"look": "tile", "rect": Rect2(Board.PAD + (i % 3) * (w + Board.GAP), 0.112 + (i / 3) * (0.178 + Board.GAP), w, 0.178)}))
	list.append({"id": "back", "title": "Back", "icon": "back", "look": "button", "rect": Rect2(Board.PAD, 0.112 + 2 * (0.178 + Board.GAP), w, 0.080)})
	var start := list.find_custom(func(c): return c.id == at)
	panel.lay(Vector2(Board.WIDE, 0.112 + 2 * (0.178 + Board.GAP) + 0.080 + Board.PAD), [], [{"text": Names.SETTINGS, "h": 0.056, "at": Vector2(Board.PAD + 0.008, 0.058), "bold": true}], list, maxi(start, 0))


const FOOT := "Practice marking, not official"

## Everything ends like this: one big heading, at most two short lines, and buttons that say what they do.
## words: how it went. lines: what to know, or a text of one or two sentences. go: what to do next, when this ending knows better than step.after().
## more: buttons only this ending has. again: it did not go well, so doing it again is the suggested one.
func end(words: String, lines: Variant = [], go := {}, more: Array = [], tone := CardPanel.INK, foot := "", again := false) -> void:
	if go.is_empty(): go = step.after()
	var same := {"id": "retry", "title": Names.AGAIN, "icon": "again"}
	if not go.has("title"): go = go.merged({"title": str(go.get("sub", "")), "sub": ""}, true)
	if again: go = go.merged({"sub": ""}, true)          # as a small button: its name only
	var ticks: Array = [] if not main.is_ring() or main.coach == null else RingTicks.row(main.ring.judged() if main.ring is RingEarly else RingTicks.judged(main.coach.ledger))
	Board.sheet(panel, words, tone, short(lines), same if again else go, [go if again else same, _way_back()], more, [], foot, "", ticks)


## Back to the tab this came from, by its name.
func _way_back() -> Dictionary:
	var t := tab_of_drive()
	return {"id": "menu", "title": name_of(t) if t != "" else Names.MENU, "icon": "menu"}


## One or two lines. "Next time: " says nothing that the page does not.
static func short(lines: Variant) -> Array:
	var out: Array = lines if lines is Array else str(lines).replace(". ", ".\n").split("\n", false)
	out = Array(out).map(func(s): return str(s).strip_edges().trim_prefix("Next time: ")).filter(func(s): return s != "")
	return out.slice(0, 2).map(func(s): return s.left(1).to_upper() + s.substr(1))


func pause(kept: bool, why := "") -> void:
	var what: Array = starting(str(main.level.get("id", "")), main.level) if not main.level.is_empty() else [Names.MENU]
	var last := [{"id": "options", "title": Names.SETTINGS, "icon": "settings"}, {"id": "menu", "title": "Leave", "icon": "menu"}]
	if main.is_mock(): last.append({"id": "finish", "title": Names.END_TEST, "icon": "flag"})
	var line: String = why if why != "" else what[0] + (". Saved if you leave." if kept else "")
	Board.sheet(panel, Names.PAUSED, CardPanel.INK, [line], {"id": "resume", "title": Names.KEEP_ON, "icon": "go"}, [{"id": "retry", "title": Names.START_AGAIN, "icon": "again"}] + last.slice(0, 2 if last.size() == 2 else 1), last.slice(1) if last.size() == 3 else [])


# --- The result of a test --------------------------------------------------------------

const TONE := {"driving": Color(1.0, 0.80, 0.36), "serious": Color(1.0, 0.48, 0.40), "dangerous": Color(1.0, 0.36, 0.36)}
const SEVERITY := {"driving": "Driving fault", "serious": "Serious", "dangerous": "Dangerous"}


func report() -> void:
	var r: Dictionary = main.report
	var word := Rewards.verdict(r)
	var tone: Color = {"Pass": Rewards.GREEN, "Fail": TONE.serious}.get(word, TONE.driving)
	var list: Array = main._ranked()
	var go := {}
	if not step.to_fix().is_empty(): go = {"id": "fix", "title": Names.TRY_BIT, "icon": "fix"}
	end(word, Rewards.lines(r, list[0] if not list.is_empty() else {}), go, [faults_button()], tone, FOOT, word == "Not finished")


static func faults_button() -> Dictionary: return {"id": "page:0", "title": Names.FAULTS, "icon": "report"}


## All faults, worst first. One press on a fault says why, and has the button to practise it. Here too: what the marking leaves out.
func faults(n := 0) -> void:
	var list: Array = main._ranked()
	var pages := maxi(1, ceili(list.size() / 4.0))
	n = posmod(n, pages)
	main.page = n
	var rows := []
	for f in list.slice(n * 4, n * 4 + 4): rows.append({"id": "fault:" + str(f.id), "title": str(f.get("show", f.get("name"))), "dot": TONE.get(f.severity, CardPanel.INK), "sub": "%s, %s" % [SEVERITY.get(f.severity, ""), main._when(f)]})
	var more := [{"id": "page:%d" % (n + 1), "title": "More faults", "icon": "more"}] if pages > 1 else []
	Board.sheet(panel, Names.FAULTS if not list.is_empty() else "No faults seen", CardPanel.INK, [], {}, more + [{"id": "report", "title": "Back", "icon": "back"}], [], rows, Rewards.left_out(main.report))


## One fault: what happened, and what to do about it. How bad, when, where and any doubt are small, at the bottom.
func fault(f: Dictionary) -> void:
	var what := str(f.get("why", "")).get_slice(". ", 0)
	var foot := ", ".join([SEVERITY.get(f.severity, ""), main._when(f), str(f.get("spot", f.get("place", "")))].filter(func(x): return x != ""))
	if f.get("estimate", false): foot += "\nRepeats are a game estimate. DVSA gives no fixed number."
	elif str(f.get("doubt", "")) != "":
		what = "We are not sure of this one"
		foot += "\n" + str(f.doubt)
	Board.sheet(panel, str(f.get("show", f.get("name", ""))), TONE.get(f.severity, CardPanel.INK), short([what, TestOver.advice(f)]), {"id": "bit", "title": Names.TRY_BIT, "icon": "fix"},
		[{"id": "page:%d" % main.page, "title": "Back", "icon": "back"}, _way_back()], [], [], foot)


# --- What is starting ----------------------------------------------------------------

## [name, picture, one line under it] shown in the dark while the place is made ready.
func starting(id: String, how: Dictionary) -> Array:
	if id.begins_with("park-"): return [ParkingCoach.TITLES[id.trim_prefix("park-")], id.trim_prefix("park-"), ""]
	if id.begins_with("gears-"): return [ManualCar.Lessons.TITLES[id.trim_prefix("gears-")], "lever", ""]
	if id == "learn": return [Names.COMFORT, "seat", ""] if how.get("mode") == "comfort" else [Names.TUTORIAL, "hand", ""]
	if Guide.is_guide(how): return [Names.GUIDED, "road", ""]
	if id.begins_with("ring-"):
		var place: String = RingRounds.PLACES.get(id.trim_prefix("ring-"), Names.RINGS)
		return [Names.EARLY if how.get("game") == "early" else place, "rb:" + id.trim_prefix("ring-"), place if how.get("game") == "early" else ""]
	if id.begins_with("meet-"): return [Names.CARS, "meet", ""]
	if how.has("from_s"): return [Names.TRY_BIT, "fix", ""]
	return [Names.MOCK, "test", main._title(id)]


## Picks that belong to these pages. True when it was one of them.
func chosen(id: String) -> bool:
	var s: Dictionary = main.settings
	if id.begins_with("tab:"):
		open_tab(id.trim_prefix("tab:"))
		if tab != "settings": s.tab = tab            # the game opens where they were last
		main._save()
		home("", id)
		return true
	if id.begins_with("rq"):
		quiz.press(id)
		return true
	match id:
		"lanes": quiz.start()
		"early": main.start_level("ring-" + RingRounds.ids()[0], {"game": "early"})
		"ring-next": main.ring.next()
		"options": options()
		"cars":
			if main.coach is MeetingCoach and main.state == main.State.RESULT: main.go_again(main.coach.another)
			else: main.start_level("meet-cars")
		"mock": main.start_level(step.route())
		"fix", "bit":
			if id == "fix": main.picked = step.to_fix()
			if not main.picked.is_empty(): main.start_level(main.report.route, {"from_s": float(main.picked.retry_s)})
		"guidance": main.set_guidance(not s.guidance)
		"voice":
			s.voice = not s.voice
			main.voice.on = s.voice
		"traffic": s.traffic = TRAFFIC[(TRAFFIC.find(s.traffic) + 1) % 3]            # used when a drive starts: main.gd _set_traffic()
		"clutch": if main.manual.on(): main.manual.box().set_help(CLUTCH[(CLUTCH.find(main.manual.box().settings.help) + 1) % 3])
		"parkhelp": s.parking = (s.parking + 1) % 3
		"car": main.manual.set_on(not main.manual.on())
		"shade": s.vignette = (s.vignette + 1) % 3
		_: return false
	if id in ["guidance", "voice", "traffic", "clutch", "parkhelp", "car", "shade"]:
		main._save()
		options(id)
	return true
