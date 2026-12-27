class_name LostController
extends Node
## A controller that drops out in the middle of a test is not the learner's driving. Faults it can cause (waiting too
## long, crawling, pedals, signals not given) are written down as "couldn't tell" instead. Danger still counts, and so
## does everything the hands have no part in: looking, lanes, speed limits, lights.
## The examiner writes a fault down a moment after it happens; this looks in that moment, once a physics tick.

const FROM := 0.5                ## seconds without a controller before it counts as lost: shorter ones change nothing
const TO := 20.0                 ## after this long they have been told how to drive on without it
const GRACE := 3.0
const WHY := "A controller was off."
const CAUSED := ["progress_", "control_", "signals_", "move_off_control", "normal_stop", "eco"]

var game: Node
var excused := {}                ## "heading event" that began while a controller was off
var _left := 0.0
var _why := ""
var _from := -99.0               ## what was seen before this, the learner did
var _all := 0.0                  ## seconds for which looking and lanes are not judged either: nobody was driving (headset_off.gd)


func _init(p_game: Node) -> void: game = p_game


## Whatever is about to be written down, danger too: nobody is driving.
func nobody(why: String) -> void:
	_why = why
	if _all <= 0.0 and game.coach and "detectors" in game.coach and game.coach.detectors: _from = float(game.coach.detectors.t) - 1.5
	_all = 1.5
	_left = GRACE
	var coach: Node = game.coach
	if coach and coach.has_method("nobody"): coach.nobody()          # it judges nothing until this stops
	elif coach and "ledger" in coach and coach.ledger and "_wait" in coach.ledger: look(coach.ledger, true)


func _physics_process(dt: float) -> void:
	var coach: Node = game.coach
	if game.rig.presence == null or coach == null or not "ledger" in coach or coach.ledger == null or not "_wait" in coach.ledger: return
	if game.state != game.State.DRIVE: return
	_left = maxf(_left - dt, 0.0)
	_all = maxf(_all - dt, 0.0)
	for i in 2:
		var gone: float = game.rig.presence.lost_for[i]
		if gone > FROM and gone < TO: _left = GRACE
	look(coach.ledger, _left > 0.0)


## Takes back what is about to be written down. `now`: a controller is off, or was a moment ago.
func look(ledger: RefCounted, now: bool) -> void:
	for w: Dictionary in ledger._wait.duplicate():
		var id := "%s %s" % [w.heading, w.event]
		if _all <= 0.0 and (w.severity == "dangerous" or not CAUSED.any(func(h): return str(w.heading).begins_with(h))): continue
		if _all > 0.0 and float(w.get("t", 0.0)) < _from: continue
		if not now and not excused.has(id): continue
		if not excused.has(id): game._note("not marked, %s: " % (_why if _all > 0.0 else "a controller was off") + id)
		excused[id] = true
		ledger._wait.erase(w)
		ledger.couldnt_tell(w.heading, w.event, _why[0].to_upper() + _why.substr(1) + "." if _all > 0.0 else WHY)
