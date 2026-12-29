class_name Menus
extends RefCounted
## Every page of cards but Get comfortable's own. What is where is decided in status/smooth.md: each thing in one place.
##   Home: Carry on, Practise, Mock test, Settings.   Practise: Parking, Gears, Roundabouts, Parked cars, Guided drive.
##   Settings: one page.   Every ending: Carry on, Again, Menu.   Every pause: Carry on, Start again, Settings, Menu.
## test/clear_menus.gd fails if a page gets more, if a thing is in two places, or if a name differs from ui/names.gd.

const TRAFFIC := ["light", "normal", "busy"]
const PARK_HELP := ["Arrow", "Route too", "Everything"]
const CLUTCH := ["gears", "helped", "real"]
const CLUTCH_NAMES := ["Works itself", "Easy", "Real"]

var main: Node
var panel: CardPanel
var step: NextStep


func _init(game: Node, p_panel: CardPanel) -> void:
	main = game
	panel = p_panel
	step = NextStep.new(game)


static func small(id: String, title: String, icon := "") -> Dictionary:
	var d := {"id": id, "title": title, "small": true}
	if icon != "": d.icon = icon
	return d


static func _menu_card() -> Dictionary: return small("menu", Names.MENU, "menu")


# --- Pages -----------------------------------------------------------------------

func home(sub: String) -> void:
	var note: String = main.manual._once(["record"]) if main.manual.on() else ""      # a line on the page, once
	panel.open(str(Profile.of("test_centre")) + " Drive", note if note != "" else sub, [step.next().merged({"title": Names.CARRY_ON, "hero": true}),
		{"id": "practise", "title": Names.PRACTISE, "icon": "wheel"},
		{"id": "mock", "title": Names.MOCK, "icon": "test", "off": main.routes.is_empty()},
		{"id": "options", "title": Names.SETTINGS, "icon": "settings"}], 3)


func practise() -> void:
	var list := [
		{"id": "park", "title": Names.PARKING, "icon": "park"},
		{"id": "gears", "title": Names.GEARS, "icon": "lever", "off": not main.manual.on(), "sub": "" if main.manual.on() else "Manual car only"},
		{"id": "rings", "title": Names.RINGS, "icon": "ring"},
		{"id": "cars", "title": Names.CARS, "icon": "meet"},
		{"id": "guide", "title": Names.GUIDED, "icon": "road"},
		small("menu", "Back", "back")]
	# The robot driver does not pass it in the automatic yet: only in the manual until it does.
	if not main.manual.on(): list = list.filter(func(c): return c.id != "guide")
	panel.open(Names.PRACTISE, "", list, 2)


func parking() -> void:
	var list := []
	for id in ParkingGeo.IDS: list.append({"id": "go:park-" + id, "title": ParkingCoach.TITLES[id], "icon": id})
	panel.open(Names.PARKING, "", list + [small("practise", "Back", "back")], 2, maxi(ParkingGeo.IDS.find(step.lesson("park")), 0))


## The big ones on the test routes. Each is a set of short drives: ring_practice.gd
func rings() -> void:
	var list: Array = RingRounds.ids().map(func(id): return {"id": "go:ring-" + id, "title": RingRounds.PLACES[id], "icon": "ring"})
	panel.open(Names.RINGS, "", list + [small("practise", "Back", "back")], 2)


## Every setting there is. A press changes it in front of you.
func options(at := 0) -> void:
	var s: Dictionary = main.settings
	var resting: bool = main.state == main.State.MENU
	var test: bool = not resting and main.is_mock()
	var clutch: int = CLUTCH.find(main.manual.box().settings.help) if main.manual.on() else -1
	panel.open(Names.SETTINGS, "", [
		{"id": "guidance", "title": Names.GUIDANCE, "icon": "arrow", "value": "Off in a test" if test else "On" if s.guidance else "Off", "on": s.guidance and not test, "off": test, "quick": true},
		{"id": "voice", "title": "Voice", "icon": "voice", "value": "On" if s.voice else "Off", "on": s.voice, "quick": true},
		{"id": "traffic", "title": "Traffic", "icon": "road", "value": str(s.traffic).capitalize(), "step": [TRAFFIC.find(s.traffic), 3], "quick": true},
		{"id": "clutch", "title": "Clutch", "icon": "gear", "value": "Not in a test" if test else CLUTCH_NAMES[clutch] if clutch >= 0 else "Automatic car", "step": [clutch, 3], "off": test or clutch < 0, "quick": true},
		{"id": "fit:start", "title": Names.COMFORT, "icon": "seat", "off": not resting},
		{"id": "first", "title": Names.TUTORIAL, "icon": "hand", "off": not resting},
		{"id": "parkhelp", "title": "%s: %s" % [Names.PARK_HELP, PARK_HELP[s.parking] if s.guidance and not test else "Off"], "icon": "park", "small": true, "off": test or not s.guidance, "quick": true},
		{"id": "car", "title": "Car: " + (str(Profile.of("car")) if main.manual.on() else "Automatic"), "icon": "lever", "small": true, "quick": true, "off": not resting},
		{"id": "shade", "title": "Shade: " + ["Off", "Light", "Strong"][s.vignette], "icon": "shade", "small": true, "quick": true},
		small("back", "Back", "back")], 2, at)


const FOOT := "Practice marking, not official"

## Everything ends like this: one big heading, at most two short lines, the same three cards.
## words: how it went. lines: what to know, or a text of one or two sentences. go: the next step, when this ending knows a better one.
## more: small cards only this ending has. again: "Again" is the suggested one.
func end(words: String, lines: Variant = [], go := {}, more: Array = [], tone := CardPanel.INK, foot := "", again := false) -> void:
	if go.is_empty(): go = step.next(true)
	var next := go.merged({"title": Names.CARRY_ON})
	var same := {"id": "retry", "title": Names.AGAIN, "icon": "again"}
	var first := same if again else next
	first.hero = true
	if again:
		next.erase("sub")
		next.icon = "go"
	panel.open(words, "", [first, next if again else same, {"id": "menu", "title": Names.MENU, "icon": "menu"}] + more, 2, 0, [], tone, [], short(lines), foot)


## One or two lines. "Next time: " says nothing that the page does not.
static func short(lines: Variant) -> Array:
	var out: Array = lines if lines is Array else str(lines).replace(". ", ".\n").split("\n", false)
	out = Array(out).map(func(s): return str(s).strip_edges().trim_prefix("Next time: ")).filter(func(s): return s != "")
	return out.slice(0, 2).map(func(s): return s.left(1).to_upper() + s.substr(1))


func pause(kept: bool, why := "") -> void:
	var list := [{"id": "resume", "title": Names.CARRY_ON, "icon": "go", "hero": true},
		{"id": "retry", "title": Names.START_AGAIN, "icon": "again"},
		{"id": "options", "title": Names.SETTINGS, "icon": "settings"},
		{"id": "menu", "title": Names.MENU, "icon": "menu"}]
	if main.is_mock(): list.append(small("finish", Names.END_TEST, "flag"))
	panel.open(Names.PAUSED, why if why != "" else "Your test is saved." if kept else "", list, 3)


# --- The result of a test --------------------------------------------------------------

const TONE := {"driving": Color(1.0, 0.80, 0.36), "serious": Color(1.0, 0.48, 0.40), "dangerous": Color(1.0, 0.36, 0.36)}
const SEVERITY := {"driving": "Driving fault", "serious": "Serious", "dangerous": "Dangerous"}


func report() -> void:
	var r: Dictionary = main.report
	var word := Rewards.verdict(r)
	var tone: Color = {"Pass": Rewards.GREEN, "Fail": TONE.serious}.get(word, TONE.driving)
	var list: Array = main._ranked()
	var go := {}
	if not step.to_fix().is_empty(): go = {"id": "fix", "sub": Names.TRY_BIT, "icon": "again"}
	end(word, Rewards.lines(r, list[0] if not list.is_empty() else {}), go, [small("page:0", Names.FAULTS, "report")], tone, FOOT, word == "Not finished")


## All faults, worst first. One press on a fault says why, and has the button to try it again. Here too: what the marking leaves out.
func faults(n := 0) -> void:
	var list: Array = main._ranked()
	var pages := maxi(1, ceili(list.size() / 4.0))
	n = posmod(n, pages)
	main.page = n
	var cards := []
	for f in list.slice(n * 4, n * 4 + 4): cards.append({"id": "fault:" + str(f.id), "title": str(f.get("show", f.get("name"))), "tone": TONE.get(f.severity, CardPanel.INK), "sub": "%s, %s" % [SEVERITY.get(f.severity, ""), main._when(f)]})
	if pages > 1: cards.append(small("page:%d" % (n + 1), "More", "more"))
	panel.open(Names.FAULTS if not list.is_empty() else "No faults seen", "", cards + [small("report", "Back", "back")], 2, 0, [], CardPanel.INK, [], [], Rewards.left_out(main.report))


## One fault: what happened, and what to do about it. How bad, when, where and any doubt are small, at the bottom.
func fault(f: Dictionary) -> void:
	var what := str(f.get("why", "")).get_slice(". ", 0)
	var foot := ", ".join([SEVERITY.get(f.severity, ""), main._when(f), str(f.get("spot", f.get("place", "")))].filter(func(x): return x != ""))
	if f.get("estimate", false): foot += "\nRepeats are a game estimate. DVSA gives no fixed number."
	elif str(f.get("doubt", "")) != "":
		what = "We are not sure of this one"
		foot += "\n" + str(f.doubt)
	panel.open(str(f.get("show", f.get("name", ""))), "", [{"id": "bit", "title": Names.TRY_BIT, "icon": "again", "hero": true}, small("page:%d" % main.page, "Back", "back"), _menu_card()], 2, 0, [],
		TONE.get(f.severity, CardPanel.INK), [], short([what, TestOver.advice(f)]), foot)


# --- What is starting ----------------------------------------------------------------

## [name, picture, one line under it] shown in the dark while the place is made ready.
func starting(id: String, how: Dictionary) -> Array:
	if id.begins_with("park-"): return [ParkingCoach.TITLES[id.trim_prefix("park-")], id.trim_prefix("park-"), ""]
	if id.begins_with("gears-"): return [ManualCar.Lessons.TITLES[id.trim_prefix("gears-")], "lever", ""]
	if id == "learn": return [Names.COMFORT, "seat", ""] if how.get("mode") == "comfort" else [Names.TUTORIAL, "hand", ""]
	if Guide.is_guide(how): return [Names.GUIDED, "road", ""]
	if id.begins_with("ring-"): return [RingRounds.PLACES.get(id.trim_prefix("ring-"), Names.RINGS), "ring", ""]
	if id.begins_with("meet-"): return [Names.CARS, "meet", ""]
	if how.has("from_s"): return [Names.TRY_BIT, "again", ""]
	return [Names.MOCK, "test", main._title(id)]


## Picks that belong to these pages. True when it was one of them.
func chosen(id: String) -> bool:
	var s: Dictionary = main.settings
	match id:
		"practise": practise()
		"park": parking()
		"rings": rings()
		"ring-next": main.ring.next()
		"options": options()
		"gears": main.start_level("gears-" + step.lesson("gears"))
		"cars":
			if main.coach is MeetingCoach and main.state == main.State.RESULT: main.go_again(main.coach.another)
			else: main.start_level("meet-cars")
		"mock": main.start_level(step.route())
		"fix", "bit":
			if id == "fix": main.picked = step.to_fix()
			if not main.picked.is_empty(): main.start_level(main.report.route, {"from_s": float(main.picked.retry_s)})
		"guidance":
			main.set_guidance(not s.guidance)
			options(0)
		"voice":
			s.voice = not s.voice
			main.voice.on = s.voice
			main._save()
			options(1)
		"traffic":            # used when a drive starts: main.gd _set_traffic()
			s.traffic = TRAFFIC[(TRAFFIC.find(s.traffic) + 1) % 3]
			main._save()
			options(2)
		"clutch":
			if main.manual.on(): main.manual.box().set_help(CLUTCH[(CLUTCH.find(main.manual.box().settings.help) + 1) % 3])
			options(3)
		"parkhelp":
			s.parking = (s.parking + 1) % 3
			main._save()
			options(6)
		"car":
			main.manual.set_on(not main.manual.on())
			main._save()
			options(7)
		"shade":
			s.vignette = (s.vignette + 1) % 3
			main._save()
			options(8)
		_: return false
	return true
