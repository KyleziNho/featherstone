class_name ManualCar
extends Node
## Puts the manual car in and takes it out again, and holds everything about it that would otherwise be in main.gd:
## the words that differ, and how a gear lesson ends.

const Lessons := preload("res://gearbox/gear_lessons.gd")
## Said once each. From gearbox/CONNECT.md.
const HONEST := {"reverse": "Reverse may be somewhere else in your own car. Look at its gear knob.",
	"record": "Your gear moves are saved on this PC only, to improve the stick."}
const NEXT_CLUTCH := {"helped": "Ready for the easy clutch: Settings, Clutch.", "real": "Ready for the real clutch: Settings, Clutch."}

## The other coaches talk about the automatic. These are the same lines for a car with a gear lever.
const WORDS := {
	"Hold the wheel with L1 and R1. Pull R2 to go.": "Lever to 1st. Circle for handbrake. Then R2.",
	"Pull the right trigger gently. Get to 15.": "Pull R2 gently. Get to 15.",
	"It rolls by itself. Squeeze more to speed up.": "In 1st? Handbrake off? Squeeze R2 more.",
	"Now press Circle for reverse. Creep back.": "Push right, then back: R. Creep back.",
	"Now press R for reverse. Creep back.": "Press B for reverse. Creep back.",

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
		game.rig.hints.drive = HandHints.wanted(game.rig.controls.rest, yes)
		game.rig.hints.always = ["", ""]
	if not yes: game.car.gearbox.detach()
	game.cockpit.use(str(Profile.of("car_model")) if yes else "automatic")
	game.rig.fit()
	game.mirrors.change(game.cockpit.art)
	game.mirrors.adjust(game.rig.eye())
	game._place_ui()
	if not yes: return
	var g := ManualGearbox.new()
	g.kept = not game._testing()
	g.attach(game.car, game.rig, game.cockpit, g.kept)
	# These were choices once. Whatever was saved, it is the car from the profile, and the hand that moves the stick.
	g.settings.merge({"gate": Profile.of("gears"), "stick": "hand", "hold": "hold", "picture": true}, true)
	g.apply()

	g.hint.connect(game.say_caption)
	g.speak.connect(game.say)


## A drive starts. In a lesson the lesson does the talking; in a mock test nobody does.
func begin() -> void:
	if not on(): return
	box().taught = game.is_gears() or str(game.level.get("mode")) in ["first", "comfort"]
	box().quiet = game.is_mock()
	box().tips = game.help_on()
	if not game.is_lesson(): box().want = 1


## The first message of these that has not been shown yet, and it never comes again. "" when all have.
func _once(keys: Array) -> String:
	for t in keys:
		if game.settings.told.has(t): continue
		game.settings.told.append(t)
		game._save()
		return HONEST[t]
	return ""


# --- Gear lessons, res://gearbox/gear_lessons.gd ---------------------------------------------------

## The stick is never moved to the hand, so that lesson is left out.
static func order() -> Array: return Lessons.ORDER


func lesson_done(r: Dictionary) -> void:
	var fix := str(r.fix)
	if r.get("lesson") == "drill":
		var text := _once(["reverse"])
		if text != "": fix = text
	if NEXT_CLUTCH.has(r.get("next_help", "")): fix = NEXT_CLUTCH[r.next_help]
	game.menus.end(r.good, fix)


## What is said, in words that fit this car.
func words(text: String) -> String: return WORDS.get(text, text) if on() else text


## Cross was pressed. True when it was the next gear, because the left controller is off.
func crossed() -> bool: return on() and game.state == game.State.DRIVE and game.car.gearbox.cross()


## The right thumbstick was clicked in, or F on the keyboard. True when the car used it.
func clicked() -> bool: return on() and game.state == game.State.DRIVE and game.car.gearbox.right_click()
