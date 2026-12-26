class_name ControlKeys
extends Node
## Keys and pad buttons for the car's controls that main.gd does not have already (H and 4 to 9 are there).
## The pad's cross and X are free while driving; in a menu they choose cards.

const KEYS := {"horn": "H", "wash_front": "4", "wash_rear": "5", "lights": "6", "demist_front": "7", "demist_rear": "8", "window": "9", "hazard": "0"}
const PAD := {JOY_BUTTON_DPAD_UP: "wash_front", JOY_BUTTON_DPAD_DOWN: "wash_rear", JOY_BUTTON_DPAD_LEFT: "demist_front", JOY_BUTTON_DPAD_RIGHT: "demist_rear", JOY_BUTTON_X: "lights", JOY_BUTTON_RIGHT_STICK: "window"}
const PAD_WORDS := {"horn": "Press the left stick", "wash_front": "D-pad up", "wash_rear": "D-pad down", "lights": "Press X", "demist_front": "D-pad left", "demist_rear": "D-pad right", "window": "Press the right stick"}
const GEARS := [JOY_BUTTON_X, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_RIGHT_STICK]     ## in a manual these are clutch, neutral, reverse and starter: use the keys
const HOLD := 0.7                 ## seconds of X for the hazard lights

var press: Callable              ## main.gd's _control, which ignores it unless driving
var manual: Callable             ## true in a manual car
var _x := -1.0


func _init(p_press: Callable, p_manual: Callable) -> void:
	press = p_press
	manual = p_manual
	set_process(false)


## No pad button for this one, because the gears need it.
func taken(id: String) -> bool: return manual.call() and GEARS.has(PAD.find_key(id))


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_0: press.call("hazard")
	elif e is InputEventJoypadButton and PAD.has(e.button_index) and not taken(PAD[e.button_index]):
		if e.button_index == JOY_BUTTON_X:
			if e.pressed:
				_x = 0.0
				set_process(true)
			elif _x >= 0.0:
				_x = -1.0
				set_process(false)
				press.call("lights")
		elif e.pressed: press.call(PAD[e.button_index])


func _process(dt: float) -> void:
	_x += dt
	if _x > HOLD:
		_x = -1.0
		set_process(false)
		press.call("hazard")