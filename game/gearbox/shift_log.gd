extends RefCounted
## Writes down how the hand really moved for each gear change, so the lever can be tuned from real
## changes instead of pretend ones. One line per grab, in user://gear-shifts.jsonl, on this computer only.
## Holds: hand and knob places in the lever's own space (mm), wrist turn (degrees), gears, clutch help,
## speed, time taken. Nothing about who, where or when: no name, date, voice, picture or route.
const FILE := "user://gear-shifts.jsonl"
const MAX_BYTES := 3000000
var on := true
var file := FILE
var written := 0
var _now := {}
var _t := 0.0
var _next := 0.0


func begin(info: Dictionary) -> void:
	if not on: return
	_now = info
	_now.merge({"v": 1, "path": [], "events": []}, true)
	_t = 0.0; _next = 0.0


func full() -> bool: return not _now.is_empty() and _now.path.size() >= 1200


## hand: in lever space from the knob's middle place. wrist: turn and tilt, degrees.
func sample(dt: float, hand: Vector3, knob: Vector2, grip: float, wrist: Vector2) -> void:
	if _now.is_empty(): return
	_t += dt
	if _t < _next or _now.path.size() >= 1200: return
	_next = _t + 0.02
	_now.path.append([roundi(_t * 1000.0), roundi(hand.x * 1000.0), roundi(hand.y * 1000.0), roundi(hand.z * 1000.0), roundi(knob.x * 1000.0), roundi(knob.y * 1000.0), roundi(grip * 100.0), roundi(wrist.x), roundi(wrist.y)])


func event(what: String, gear: Variant) -> void:
	if not _now.is_empty() and _now.events.size() < 400: _now.events.append([roundi(_t * 1000.0), what, gear])


func end(gear: int) -> void:
	if _now.is_empty(): return
	var d := _now
	_now = {}
	if d.path.size() < 4 or not d.events.any(func(e): return e[1] in ["in", "out", "grind", "shut"]): return      # only rested a hand on it
	d["end"] = gear
	d["ms"] = roundi(_t * 1000.0)
	var f := FileAccess.open(file, FileAccess.READ_WRITE if FileAccess.file_exists(file) else FileAccess.WRITE)
	if f == null or f.get_length() > MAX_BYTES: return
	f.seek_end()
	f.store_line(JSON.stringify(d))
	written += 1


## The drill's own score, one line.
func note(d: Dictionary) -> void:
	if not on: return
	var f := FileAccess.open(file, FileAccess.READ_WRITE if FileAccess.file_exists(file) else FileAccess.WRITE)
	if f: f.seek_end(); f.store_line(JSON.stringify(d))
