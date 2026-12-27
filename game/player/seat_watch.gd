class_name SeatWatch
extends RefCounted
## Decides when to put the driver's eyes back in the seat without being asked. Only decides, so it
## can be tested without a headset. Once centred it never says yes outside a menu.

const STILL_FOR := 1.0           ## seconds of steady, upright head
const STILL_M := 0.05            ## how far a steady head may drift
const STILL_DEG := 10.0
const UPRIGHT := 0.82            ## head's up direction against straight up (about 35 degrees)
const FAR := 0.5                 ## metres from the seat that is clearly wrong
const GIVE_UP := 10.0            ## the first time only: a fidgety head is centred anyway

const ASKED_FOR := 1.5          ## the same when the learner was asked to sit back
const ASKED_M := 0.03

var centred := false
var away := false                ## the headset has been off since the learner last sat back for us
var asked := false               ## "Sit back, look ahead" is showing: centre as soon as the head is still
var pending := false             ## the headset was away since the last recentre
var hold := false                ## the headset came off in a drive: far from the seat is then no reason to centre
var _still := 0.0
var _waited := 0.0
var _ref := Transform3D.IDENTITY
var _was_focused := false


## head: in tracking space. off: metres between the eyes and the driver's seat. True = recentre now.
func update(head: Transform3D, tracked: bool, focused: bool, in_menu: bool, off: float, dt: float) -> bool:
	if not focused:
		if _was_focused and centred: pending = true
		if _was_focused: away = true
		_was_focused = false
		_still = 0.0
		return false
	_was_focused = true
	if not centred: _waited += dt
	var steady := tracked and head.basis.y.y > UPRIGHT and head.origin.distance_to(_ref.origin) < (ASKED_M if asked else STILL_M) \
		and rad_to_deg(head.basis.z.angle_to(_ref.basis.z)) < STILL_DEG
	if steady: _still += dt
	else:
		_still = 0.0
		_ref = head
	if asked: return _still >= ASKED_FOR
	if not centred: return _still >= STILL_FOR or _waited >= GIVE_UP
	return in_menu and _still >= STILL_FOR and (pending or off > FAR and not hold)


## Wait for a still head, then centre once.
func ask() -> void:
	asked = true
	_still = 0.0


## Call after any recentre, by button or by itself.
func done() -> void:
	centred = true
	asked = false
	pending = false
	_still = 0.0
