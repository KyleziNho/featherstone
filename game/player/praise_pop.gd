class_name PraisePop
extends Node
## A few words and the name of a picture when something was done well. Draws nothing. Chooses what is worth saying,
## never during a junction or a manoeuvre, waits for a quiet moment, and lets it go if none comes: late praise would
## point at the wrong thing.

signal popped(kind: String, icon: String, words: String)
signal over

const SHOW := 2.6
const GAP := 7.0                 ## seconds between two
const AGAIN := 45.0              ## everyday things are not said again before this
const HELD := 30.0               ## the longest that praise earned in a junction is kept for the way out
const VERDICT := 3.0             ## seconds after a junction: the examiner may be about to call the whole of it clean
const PATIENCE := 4.0            ## a meeting is praised once the other car has gone by, so it may wait longer
## picture, how much it matters, and one to three words
const KINDS := {
	"meeting": ["meet", 9, ["Handled that well", "Good meeting", "Nicely waited"]],
	"hazard": ["eye", 8, ["Well spotted", "Good reaction"]],
	"rider": ["rider", 8, ["Plenty of room", "Good space"]],
	"gave_way": ["meet", 7, ["Good waiting", "Gave way well"]],
	"hill_start": ["hill", 7, ["Smooth hill start", "No rolling back"]],
	"lane": ["ring", 6, ["Right lane", "Good lane choice"]],
	"clean_roundabout": ["ring", 5, ["Tidy roundabout", "Lovely roundabout"]],
	"corner": ["bend", 4, ["Good corner speed", "Smooth bend"]],
	"slowed": ["slow", 4, ["Slowed in time", "Good braking"]],
	"clean_junction": ["star", 3, ["Tidy junction", "Nice junction"]],
	"look_round": ["eye", 3, ["Looked all round"]],
	"gear_change": ["gear", 2, ["Smooth change", "Good gear"]],
	"blind_spot": ["eye", 2, ["Good shoulder check"]],
	"junction": ["eye", 2, ["Good observation", "Looked both ways"]],
	"mirror": ["mirror", 1, ["Good mirrors", "Mirrors in time"]],
}

var allowed: Callable            ## false in exam conditions
var during: Callable             ## true from the last 60 m to the way out of a junction, or in a manoeuvre: hold it
var busy: Callable               ## true while a direction, a hazard or a fault has the learner's attention
var _t := 0.0
var _left := 0.0
var _next := 0.0
var _said := {}                  ## kind -> when
var _last := ""
var _want := {}                  ## {kind, at}
var _rng := RandomNumberGenerator.new()


func _ready() -> void: _rng.randomize()


func clear() -> void:
	_want = {}
	_said = {}
	_next = 0.0
	if _left > 0.0: over.emit()
	_left = 0.0


static func kind_of(kind: String, id: String) -> String: return "meeting" if kind == "gave_way" and id.begins_with("wait:") else kind


func offer(kind: String, id: String) -> void:
	kind = kind_of(kind, id)
	if not KINDS.has(kind) or not allowed.call(): return
	if _t - _said.get(kind, -999.0) < AGAIN and KINDS[kind][1] < 7: return
	if _want.is_empty() or KINDS[kind][1] > KINDS[_want.kind][1] or (KINDS[kind][1] >= 3 and KINDS[_want.kind][1] < 3): _want = {"kind": kind, "at": _t, "inside": during.call(), "from": _t}


## A fault has been written: nothing cheerful for a while.
func fault() -> void:
	_want = {}
	_next = maxf(_next, _t + 5.0)
	if _left > 0.0:
		_left = 0.0
		over.emit()


func tick(dt: float) -> void:
	_t += dt
	if _left > 0.0:
		_left -= dt
		if _left <= 0.0 or not allowed.call():
			_left = 0.0
			over.emit()
	if _want.is_empty(): return
	if during.call():
		# Earned in this junction: keep it until the way out. Earned before it: too late now.
		if _want.inside:
			_want.at = _t
			_want.out = _t
		if _t - _want.from > (HELD if _want.inside else PATIENCE): _want = {}
		return
	if not allowed.call() or _t - _want.at > PATIENCE * (3.0 if _want.kind == "meeting" else 1.0):
		_want = {}
		return
	# A moment's wait lets the best of several come first.
	if _t - _want.at < 0.15 or _t < _next or busy.call(): return
	if _want.has("out") and _t - _want.out < VERDICT and KINDS[_want.kind][1] < 3: return
	var list: Array = KINDS[_want.kind][2].duplicate()
	if list.size() > 1: list.erase(_last)
	_last = list[_rng.randi_range(0, list.size() - 1)]
	_said[_want.kind] = _t
	_next = _t + GAP
	_left = SHOW
	var kind: String = _want.kind
	_want = {}
	popped.emit(kind, KINDS[kind][0], _last)
