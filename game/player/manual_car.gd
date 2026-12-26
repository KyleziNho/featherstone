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
	g.settings.help = "gears"
	g.apply()
	g.hint.connect(game.say_caption)
	g.speak.connect(game.say)


## What is said, in words that fit this car.
func words(text: String) -> String: return WORDS.get(text, text) if on() else text


## The right thumbstick was clicked in, or F on the keyboard. True when the car used it.
func clicked() -> bool: return on() and game.state == game.State.DRIVE and game.car.gearbox.right_click()


## One card with every control of this car.
func controls_page() -> void:
	var rows := [["Left hand on the stick, L1", "move it to change gear"], ["R2", "go"], ["L2", "brake"], ["Circle", "handbrake on or off"],
		["Reverse", "lift your hand, left, forward"], ["Left controller off?", "right stick: back brakes, up is next gear"]]
	if game.rig.origin == null: rows = [["W", "go"], ["S", "brake"], [". and ,", "gear up and down"], ["N", "neutral"], ["B", "reverse"], ["J", "handbrake"]]
	game.panel.open("Manual car", "The clutch works itself for now", [{"id": "learn", "title": "Headset check", "sub": "A gentle drive"}, {"id": "menu", "title": "Menu"}], 2, 0, rows)
