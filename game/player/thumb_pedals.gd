class_name ThumbPedals
extends RefCounted
## The right thumbstick as the right foot: forward is go, back is brake, never both. Sideways does nothing.
## The numbers were tuned with a made-up thumb in test/thumb.gd, against the same person on the trigger.

const DEAD := 0.12
const ASIDE := 0.15              ## a stick pushed right over sideways must also go this much further to count
const FULL := 0.95
const GO_FLAT := 0.60            ## the first two thirds of the way rise this gently: 20 and 30 mph are there
const STOP_FLAT := 0.60
const GO_IN := 0.06              ## seconds of easing, like a foot. More than this made holding a speed much harder
const GO_OUT := 0.06
const STOP_IN := 0.045
const STOP_OUT := 0.09
const CANCEL_FROM := 0.03        ## this much brake starts to take the go away...
const CANCEL_BY := 0.12          ## ...and here it is all gone

var go := 0.0
var brake := 0.0
var braked := false              ## has been used as a brake since the game started


## Forward above 0, back below, -1 to 1.
static func push(s: Vector2) -> float:
	var dead := DEAD + ASIDE * absf(s.x)
	return signf(s.y) * clampf((absf(s.y) - dead) / (FULL - dead), 0.0, 1.0)


## Travel to pedal, 0 to 1: an even, gentle slope first, then quickly to everything.
static func curve(x: float, flat: float) -> float: return flat * x + (1.0 - flat) * pow(x, 9.0)


func update(s: Vector2, dt: float) -> void:
	var y := push(s)
	var want_go := curve(maxf(y, 0.0), GO_FLAT)
	var want_stop := curve(maxf(-y, 0.0), STOP_FLAT)
	brake = lerpf(brake, want_stop, 1.0 - exp(-dt / (STOP_IN if want_stop > brake else STOP_OUT)))
	go = 0.0 if want_stop > 0.0 else lerpf(go, want_go, 1.0 - exp(-dt / (GO_IN if want_go > go else GO_OUT)))
	if go < 0.002 and want_go == 0.0: go = 0.0
	if brake < 0.002 and want_stop == 0.0: brake = 0.0
	if brake > 0.1: braked = true


func reset() -> void:
	go = 0.0
	brake = 0.0


## One foot on one pedal: any real braking takes the go away, whichever pedal it comes from.
static func one_foot(go_: float, brake_: float) -> float:
	return go_ * (1.0 - smoothstep(CANCEL_FROM, CANCEL_BY, brake_))
