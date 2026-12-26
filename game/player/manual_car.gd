class_name ManualCar
extends Node
## Puts the manual car in and takes it out again, and holds everything about it that would otherwise be in main.gd.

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
	g.attach(game.car, game.rig, game.cockpit, not game._testing())

	g.hint.connect(game.say_caption)
	g.speak.connect(game.say)


## A drive starts: in a gear lesson the lesson does the talking.
func begin() -> void: if on(): game.car.gearbox.taught = game.is_gears()


# --- Gear lessons, res://gearbox/gear_lessons.gd ---------------------------------------------------

const Lessons := preload("res://gearbox/gear_lessons.gd")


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


## One card with every control of this car.
func controls_page() -> void:
	var rows := [["Left hand on the stick, L1", "move it to change gear"], ["R2", "go"], ["L2", "brake"], ["Circle", "handbrake on or off"],
		["Reverse", "lift your hand, left, forward"], ["Left controller off?", "right stick: back brakes, up is next gear"]]
	if game.rig.origin == null: rows = [["W", "go"], ["S", "brake"], [". and ,", "gear up and down"], ["N", "neutral"], ["B", "reverse"], ["J", "handbrake"]]
	game.panel.open("Manual car", "The clutch works itself for now", [{"id": "go:gears-move", "title": "Moving off", "sub": "First lesson"}, {"id": "menu", "title": "Menu"}], 2, 0, rows)
