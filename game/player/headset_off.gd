class_name HeadsetOff
extends Node
## The headset came off in the middle of a drive: everything stops at once, nothing is held against the learner, and
## when they sit down again it counts them back in. On 26 December the car rolled on alone and kept hitting the kerb.
## A short loss of tracking is not that, and changes nothing.

const GONE := 0.3                ## seconds of "waiting for headset" before it pauses
const LEFT := 0.4                ## the same for a head far from the seat...
const FAR := 0.45                ## ...metres. Leaning to look is less than this
const BLIND := 1.0               ## and for a headset that cannot be seen
const BACK := 0.35               ## this near the seat, and still, for...
const SAT := 1.2                 ## ...seconds is sitting down again

var game: Node
var off := false                 ## paused by this, waiting for them to come back
var _t := {"gone": 0.0, "left": 0.0, "blind": 0.0}
var _sat := 0.0
var _was := Vector3.ZERO


func _init(p_game: Node) -> void: game = p_game


func _process(dt: float) -> void:
	var rig: VRRig = game.rig
	if rig.origin == null: return
	var h: Dictionary = rig.head_now()
	if h.is_empty(): return
	if off:
		if game.state != game.State.PAUSE: _end()        # they chose something in the menu themselves
		else: _wait(rig, h, dt)
		return
	_t.gone = _t.gone + dt if not h.on else 0.0
	_t.left = _t.left + dt if h.on and h.seen and h.far > FAR else 0.0
	_t.blind = _t.blind + dt if h.on and not h.seen else 0.0
	if _t.gone <= GONE and _t.left <= LEFT and _t.blind <= BLIND: return
	if game.state != game.State.DRIVE: return
	off = true
	_sat = 0.0
	rig.seat_watch.hold = true
	game._note("headset off: paused")
	for n in game.get_children(): if n is LostController: n.headset_off()
	game._pause("The headset came off. Nothing was marked.")


func _wait(rig: VRRig, h: Dictionary, dt: float) -> void:
	if h.on: rig.seat_watch.hold = not rig.seat_watch.pending       # a headset lying still on a table is not a driver
	var p: Vector3 = rig.camera.position
	var here: bool = h.on and h.seen and h.far < BACK and p.distance_to(_was) < 0.05
	if not here: _was = p
	_sat = _sat + dt if here else 0.0
	if _sat < SAT: return
	_end()
	game._note("headset back on")
	game._resume(true)


func _end() -> void:
	off = false
	_t = {"gone": 0.0, "left": 0.0, "blind": 0.0}
	game.rig.seat_watch.hold = false