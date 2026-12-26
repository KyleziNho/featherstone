class_name ControllerWatch
extends Node
## While driving with one controller off: says which, and how to brake without the left one. It keeps
## saying it, in turns, until the controller is back. The first minute has its own words, so not there.

const EVERY := 5.0
const OFF := ["Left controller off. Press PS", "Right controller off. Press PS"]
const BRAKE := "Pull right stick back to brake"

var game: Node
var _t := 0.0
var _n := 0


func _init(p_game: Node) -> void: game = p_game


func _process(dt: float) -> void:
	var rig: VRRig = game.rig
	if rig.controls == null: return
	var spare := rig.spare
	if spare.off[0] == spare.off[1] or (rig.car.gearbox and spare.off[0]) or game.state != game.State.DRIVE or game.panel.visible or game.coach is FirstMinute:
		_t = 0.0
		_n = 0
		return
	_t -= dt
	if _t > 0.0: return
	_t = EVERY
	var words: String = OFF[0 if spare.off[0] else 1]
	# On the move the brake matters most, so that comes first.
	if spare.off[0] and (_n % 2 == 0) == (rig.car.speed_mph > 2.0): words = BRAKE
	if _n < 2: game.say(words)
	else: game.say_caption(words)
	_n += 1
	if _n <= 2: rig.pulse_both(90.0, 0.8, 0.15)
