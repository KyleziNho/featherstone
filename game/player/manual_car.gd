class_name ManualCar
extends Node
## Puts the manual car in and takes it out again, and holds everything about it that would otherwise be in main.gd:
## the question at the start, the picture of the controls, the Car and Clutch pages and the gear lessons.

const Lessons := preload("res://gearbox/gear_lessons.gd")
const LEVELS := ["gears", "helped", "real"]
const NAMES := {"gears": "Clutch works itself", "helped": "Easy clutch", "real": "Real clutch"}
## Said once each, when that level is first picked. From gearbox/CONNECT.md.
const HONEST := {"gears": "In your real car, press the clutch for every change.", "helped": "Triggers cannot teach your foot the bite. Your real car does that."}

## The other coaches talk about the automatic. These are the same lines for a car with a gear lever.
const WORDS := {
	"Hold the wheel with L1 and R1. Pull R2 to go.": "Lever to 1st. Circle for handbrake. Then R2.",
	"Pull the right trigger gently. Get to 15.": "Pull R2 gently. Get to 15.",
	"It rolls by itself. Squeeze more to speed up.": "In 1st? Handbrake off? Squeeze R2 more.",
	"Now press Circle for reverse. Creep back.": "Lever into reverse. Creep back.",
	"Now press R for reverse. Creep back.": "Press B for reverse. Creep back.",
	"Press Circle for reverse.": "Lever into reverse. Then handbrake off.",
	"Press Circle for forward.": "Lever into 1st. Then handbrake off.",
	"Press R for reverse.": "Press B for reverse.",
	"Press R for forward.": "Press full stop for 1st.",
	"Hold W to go. Get to 15.": "Full stop for 1st, J handbrake, W to go.",
}

var game: Node


func _init(p_game: Node) -> void: game = p_game


func on() -> bool: return game.car.gearbox != null
func box() -> Node: return game.car.gearbox


## The automatic has no gearbox node at all.
func set_on(yes: bool) -> void:
	game.settings.manual = yes
	if yes == on(): return
	if game.rig.hints:
		game.rig.hints.drive = [["lever", "brake"], ["hold1", "go", "handbrake"]] if yes else HandHints.DRIVE
		game.rig.hints.always = ["", ""]
	if not yes: game.car.gearbox.detach()
	game.cockpit.use("celica" if yes else "automatic")
	game.rig.fit()
	game.mirrors.change(game.cockpit.art)
	game.mirrors.adjust(game.rig.eye())
	game._place_ui()
	if not yes: return
	var g := ManualGearbox.new()
	g.kept = not game._testing()
	g.attach(game.car, game.rig, game.cockpit, g.kept)

	g.hint.connect(game.say_caption)
	g.speak.connect(game.say)


## A drive starts. In a lesson the lesson does the talking; in exam conditions nobody does.
func begin() -> void:
	if not on(): return
	box().taught = game.is_gears() or game.level.get("mode") == "first"
	box().quiet = game.settings.exam and game.is_test()


# --- Which car -------------------------------------------------------------------------------------

## The first page after the menu is built: which car, once; then how it works.
func welcome() -> void:
	if game.args.has("manual"):
		game.settings.car_asked = true
		buttons()
	elif not game._testing() and not game.settings.car_asked:
		game.panel.open("Which car?", "", [{"id": "car:manual", "title": "Manual", "sub": "Like your test"}, {"id": "car:automatic", "title": "Automatic", "sub": "Easier to start with"}], 2)
	elif FirstMinute.wanted(game.args): FirstMinute.offer(game.panel, game.rig.origin != null)


func pick(kind: String) -> void:
	var first: bool = not game.settings.car_asked
	game.settings.car_asked = true
	set_on(kind == "manual")
	game._save()
	if not first: page()
	elif on(): buttons()
	elif FirstMinute.wanted(game.args): FirstMinute.offer(game.panel, game.rig.origin != null)
	else: game._menu()


## The picked one is green and says so.
func _card(id: String, title: String, picked: bool, sub := "", off := false) -> Dictionary:
	var c := {"id": id, "title": title, "sub": "Picked" if picked else sub, "off": off}
	if picked: c.tone = Color(0.50, 0.95, 0.65)
	return c


func summary() -> String: return "Manual. " + NAMES[box().settings.help] if on() else "Automatic"


func page() -> void:
	var busy: bool = game.state != game.State.MENU
	var test: bool = busy and game.is_test()
	game.panel.open("Car", "", [
		_card("car:manual", "Manual", on(), "From the menu" if busy else "Like your test", busy),
		_card("car:automatic", "Automatic", not on(), "From the menu" if busy else "No gears, no clutch", busy),
		{"id": "clutch_page", "title": "Clutch", "sub": "Manual only" if not on() else "Not during a test" if test else NAMES[box().settings.help], "off": not on() or test},
		{"id": "options", "title": "Back"}], 2, 0 if on() else 1)


## The level to try next: one up once moving off, hill start and stopping have all gone cleanly.
func suggested() -> String:
	var clean: Dictionary = box().settings.get("clean", {})
	for l in LEVELS: if not ["move", "hill", "stop"].all(func(x): return clean.has(l + ":" + x)): return l
	return "real"


func clutch_page() -> void:
	var list := []
	for l in LEVELS:
		var sub: String = {"gears": "L2 is the brake", "helped": "L2 is the clutch", "real": "L2 is the clutch. Can stall"}[l]
		list.append(_card("clutch:" + l, NAMES[l], box().settings.help == l, "Try this next" if l == suggested() else sub))
	list.append({"id": "car_page", "title": "Back"})
	game.panel.open("Clutch", "", list, 2, LEVELS.find(box().settings.help))


func clutch(l: String) -> void:
	box().set_help(l)
	if not _told(l): clutch_page()


## One of the two honest messages, once. False when it has been said before.
func _told(l: String) -> bool:
	var key := "gears" if l == "gears" else "helped"
	if game.settings.told.has(key): return false
	game.settings.told.append(key)
	game._save()
	game.panel.open(NAMES[l], HONEST[key], [{"id": "clutch_page", "title": "OK"}], 1)
	return true


# --- The controls, as a picture ------------------------------------------------------------------------

func buttons() -> void:
	if not on(): return
	var help: String = box().settings.help
	var sub: String = NAMES[help]
	if help == "gears" and not game.settings.told.has("gears"):
		sub = HONEST.gears
		game.settings.told.append("gears")
		game._save()
	game.panel.open("Manual car", sub, [{"id": "first", "title": "The controls", "sub": "Try each one"}, {"id": "go:gears-move", "title": "Moving off", "sub": "First lesson"}, {"id": "menu", "title": "Menu"}],
		3, 1 if FileAccess.file_exists(FirstMinute.SEEN) else 0, ControlPicture.blank())
	ControlPicture.draw(game.panel, ControlPicture.KEYS if game.rig.origin == null else ControlPicture.HANDS if help == "gears" else ControlPicture.CLUTCH)


# --- Gear lessons, res://gearbox/gear_lessons.gd ---------------------------------------------------

## Three at a time, the first one not done yet lit up.
func lessons(page: int) -> void:
	if game.state != game.State.MENU: game._menu()
	set_on(true)
	game._save()
	var g: Node = game.car.gearbox
	var clean: Dictionary = g.settings.get("clean", {})
	var pages := ceili(Lessons.ORDER.size() / 3.0)
	page = posmod(page, pages)
	var list := []
	var at := -1
	for id in Lessons.ORDER.slice(page * 3, page * 3 + 3):
		var done: bool = clean.has("%s:%s" % [g.settings.help, id])
		if not done and at < 0: at = list.size()
		list.append({"id": "go:gears-" + id, "title": Lessons.TITLES[id], "sub": "Done" if done else ""})
	list.append({"id": "gears:%d" % (page + 1), "title": "More"} if page + 1 < pages else {"id": "menu", "title": "Menu"})
	game.panel.open("Manual gears", "Start at the top" if page == 0 else "", list, 2, maxi(at, 0))


func lesson_done(r: Dictionary) -> void:
	var list := [{"id": "retry", "title": "Again"}, {"id": "gears", "title": "Other lessons"}, {"id": "menu", "title": "Menu"}]
	if str(r.get("next_help", "")) != "": list.push_front({"id": "clutch_next", "title": "Try the easy clutch" if r.next_help == "helped" else "Try the real clutch", "sub": "The controls change"})
	game.panel.open(r.good, r.fix, list, 2)


func next_help() -> void:
	var g: Node = game.car.gearbox
	g.set_help({"gears": "helped"}.get(g.settings.help, "real"))
	game.retry()


## What is said, in words that fit this car.
func words(text: String) -> String: return WORDS.get(text, text) if on() else text


## The right thumbstick was clicked in, or F on the keyboard. True when the car used it.
func clicked() -> bool: return on() and game.state == game.State.DRIVE and game.car.gearbox.right_click()
