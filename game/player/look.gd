class_name Look
extends RefCounted
## Decides which mirror or shoulder the head is turned to. Uses the player's own angles when the
## headset check has measured them, and typical ones until then.
## Angles are degrees from straight ahead: yaw + = right, pitch + = up. Head only, not eyes.

const FILE := "user://look.json"
const TYPICAL := {
	"left": Vector2(-46, -6), "rear": Vector2(-20, 6), "right": Vector2(32, -9),
	"shoulder_l": Vector2(-88, -4), "shoulder_r": Vector2(82, -4),
}
## Where a head really can be for each look: yaw from, to, pitch from, to. Wide on purpose.
## Outside this the head was somewhere else, so the angle is not kept.
const CAN_BE := {
	"": [-12.0, 12.0, -18.0, 18.0],
	"left": [-75.0, -18.0, -24.0, 18.0], "rear": [-45.0, -8.0, -15.0, 30.0], "right": [12.0, 65.0, -28.0, 18.0],
	"shoulder_l": [-150.0, -50.0, -35.0, 30.0], "shoulder_r": [50.0, 150.0, -35.0, 30.0],
}
const ORDER := ["shoulder_l", "left", "rear", "right", "shoulder_r"]
const APART := 8.0                 ## degrees between neighbours, or they cannot be told apart
const VERSION := 2                 ## files without it were never checked, and tests could write them
var angles := TYPICAL.duplicate()
var measured: Array[String] = []
var ignored := ""                  ## why a saved file was not used, for the log
var file := FILE
var keep := true                   ## false in tests: never write the player's file
## Where the mirrors are, seen from the usual seat of the automatic. TYPICAL belongs to these.
const USUAL := {"left": Vector2(-63, -8), "rear": Vector2(-36, 9), "right": Vector2(39, -13)}
const LEAST := 12.0                ## degrees: a mirror never comes closer to straight ahead than this
var from := {}                     ## where each mirror was, seen from the seat, when its angle was measured
var now := {}                      ## the angles in use: angles, moved to where the mirrors are now
const PITCH_WEIGHT := 0.6
const REACH := 0.6               ## share of their own turn that counts as a look


func _init(p_file := FILE) -> void:
	file = p_file
	if not FileAccess.file_exists(file): return
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	if not j is Dictionary or int(j.get("version", 0)) != VERSION:
		ignored = "old or damaged file"
		return
	var found := {}
	for k in TYPICAL:
		var a: Variant = j.get(k)
		if a is Array and a.size() == 2 and a.all(func(x): return x is float or x is int): found[k] = Vector2(a[0], a[1])
	var bad := odd(found)
	if not bad.is_empty(): ignored = "not possible: " + ", ".join(bad)
	learn_all(found)
	var was: Variant = j.get("from")
	if was is Dictionary:
		for k in measured:
			var a: Variant = was.get(k)
			if a is Array and a.size() == 2 and a.all(func(x): return x is float or x is int): from[k] = Vector2(a[0], a[1])


## Call every frame with where the mirrors are now, seen from the seat: Mirrors.where(rig.eye()). After a change of
## seat, mirror or car a look then counts at the new place, turned as far as this player turns the head, with nothing to measure again.
func place(there: Dictionary) -> void:
	for id in there:
		var mine: Vector2 = angles[id]
		var old: Vector2 = USUAL[id]
		if measured.has(id):
			if not from.has(id):       # measured before this was kept: it was in this seat
				from[id] = there[id]
				save()
			old = from[id]
		var share := clampf(mine.x / old.x, 0.3, 1.1)
		var p: Vector2 = mine + (there[id] - old) * share
		if absf(p.x) < LEAST: p.x = signf(mine.x) * minf(LEAST, absf(mine.x))
		now[id] = p


## Could a head looking there ("" = straight ahead) be at this angle?
static func plausible(id: String, yaw: float, pitch: float) -> bool:
	var r: Array = CAN_BE[id]
	return yaw >= r[0] and yaw <= r[1] and pitch >= r[2] and pitch <= r[3]


## Names in a set of measured angles that cannot be right, alone or next to each other.
static func odd(found: Dictionary) -> Array:
	var out := []
	for k in found: if not plausible(k, found[k].x, found[k].y): out.append(k)
	var last := ""
	for k in ORDER:
		if not found.has(k) or out.has(k): continue
		if last != "" and found[k].x - found[last].x < APART:
			out.append(k)
			if not out.has(last): out.append(last)
		last = k
	return out


## Keeps the ones that can be right. The others stay as they were.
func learn_all(found: Dictionary) -> void:
	var bad := odd(found)
	for k in found: if not bad.has(k): learn(k, found[k].x, found[k].y)


func learn(id: String, yaw: float, pitch: float) -> bool:
	if not plausible(id, yaw, pitch): return false
	angles[id] = Vector2(yaw, pitch)
	from.erase(id)                     # place() fills it in with where the mirror is now
	now.erase(id)
	if not measured.has(id): measured.append(id)
	return true


func save() -> void:
	if not keep or measured.is_empty(): return
	var o := {"version": VERSION}
	for k in measured: o[k] = [snappedf(angles[k].x, 0.1), snappedf(angles[k].y, 0.1)]
	var was := {}
	for k in from: if measured.has(k): was[k] = [snappedf(from[k].x, 0.1), snappedf(from[k].y, 0.1)]
	o["from"] = was
	var f := FileAccess.open(file, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(o))


## Every mirror and both shoulders have been measured for this player.
func complete() -> bool:
	return measured.size() >= TYPICAL.size()


static func _far(a: Vector2, b: Vector2) -> float:
	return Vector2(a.x - b.x, (a.y - b.y) * PITCH_WEIGHT).length()


## "" when looking ahead or somewhere that is no mirror.
func target(yaw: float, pitch: float) -> String:
	var here := Vector2(yaw, pitch)
	var best := ""
	var near := _far(here, Vector2.ZERO)          # straight ahead
	for k in angles:
		var d := _far(here, now.get(k, angles[k])) * REACH / (1.0 - REACH)
		if d < near:
			near = d
			best = k
	# Past the shoulder is still the shoulder.
	if yaw > angles.shoulder_r.x: return "shoulder_r"
	if yaw < angles.shoulder_l.x: return "shoulder_l"
	if best != "" and _far(here, now.get(best, angles[best])) > (30.0 if best.begins_with("shoulder") else 24.0): return ""
	return best