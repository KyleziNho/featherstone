class_name StopMarks
extends Node
## Practice only: shows where to stop on the route, one marker at a time. A child of the examiner (coach.gd).
##
## Every place comes from the examiner's own events and numbers, never from a second list:
##   red light, person at a zebra    an arrow over the stop line
##   give way, roundabout            the empty triangle, because you only stop there if you have to
##   "Pull up on the left"           a box by the kerb, where the examiner's own checks find nothing wrong
## Not shown: green lights, turns with no line, places the paint does not confirm (stop_places.json), the final
## stop in the yard, manoeuvres. Never in exam mode. Green = the examiner would call it stopped in the right place.

const FILE := "res://player/stop_places.json"
const MS := 0.44704
const ZONE := 3.0                 ## metres before the line that still count as stopped at it
const EARLY := 6.0                ## seconds ahead it appears
const KERB := 0.30                ## metres from the kerb to aim for
const FADE_OVER := 14             ## good stops before "Fade away" is gone

var main: Node
var coach: Node
var mark: GuideMark
var now := {}                     ## what is marked: {id, kind, s, place}
var clear := true
var _was_good := false
var _wait := 0.0
var _hid := 0.0
var _alpha := 0.0
var _places: Array = []
var _signs: Array = []
var _near: Array = []             ## the signs and lights near enough to matter for this marker
var _spot_id := ""
var _spot := {}
var _probe: DriveTraffic


func _init(game: Node = null) -> void:
	main = game
	name = "StopMarks"


func _ready() -> void:
	coach = get_parent()
	mark = GuideMark.new()
	add_child(mark)
	var all: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE)) if FileAccess.file_exists(FILE) else null
	if all is Dictionary: _places = all.get(str(main.level.get("id", "")), [])
	var d: Dictionary = main.world.data
	for q in d.get("signs", []): _signs.append([DriveWorld.to3(q.x, q.y, q.h), float(q.w) * 0.5, float(q.pole), float(q.pole) + float(q.hgt)])
	for q in d.get("signals", []): for h in q.heads: _signs.append([DriveWorld.to3(h[0], h[1], h[2]), 0.3, 0.5, 3.4])


func _exit_tree() -> void: if _probe: _probe.free()


## How much of the help is left: 1 = all, 0 = none. Settings > Arrows.
static func strength(settings: Dictionary) -> float:
	if settings.get("exam", false) or not settings.get("help", true): return 0.0
	match int(settings.get("arrows", 2)):
		0: return 0.0
		1:
			var k := 1.0 - float(settings.get("arrow_good", 0)) / FADE_OVER
			return k if k > 0.2 else 0.0
	return 1.0


## "stop", "give" or "" for an event with no place to mark.
static func kind_of(e: Dictionary) -> String:
	if e.kind == "crossing": return "stop" if e.get("type") in ["signal", "zebra"] else ""
	if e.kind == "roundabout": return "give"
	return {"giveway": "give", "stop": "stop", "signals": "stop"}.get(str(e.get("control", "")), "")


## Where the examiner wants the front of the car: the first line if there is a bike box.
static func line_of(e: Dictionary) -> float: return float(e.get("sBox", e.sLine))


## [place, metres past it where the paint begins, slant of the paint], or [] when the paint does not confirm it.
func confirmed(s: float) -> Array:
	for q in _places: if absf(float(q[0]) - s) < 0.02: return q
	return []


## Does the examiner want a stop there now? f = its own view of this moment.
func _wanted(e: Dictionary, d: float, f: Dictionary) -> bool:
	if e.get("stop_id") != null:       # a give way has the name too, with nothing in it
		var st: String = f.get("signals", {}).get(str(e.stop_id), "")
		if st in ["red", "redamber"]: return true
		if st != "amber": return false
		var th: Dictionary = coach.detectors.th
		var room: float = d - absf(f.v) * th.react
		return absf(f.v) < 1.0 or (room > 0.0 and f.v * f.v / (2.0 * room) < th.amber_brake)
	if e.kind == "crossing": return f.get("peds", {}).get(e.id, "none") in ["waiting", "crossing"]
	return true


## The next place to mark, or {}.
func find(f: Dictionary) -> Dictionary:
	if not f.has("s"): return {}
	var det: Object = coach.detectors
	if not det.stopping.is_empty(): return _pull_up(det, f)
	if coach.examiner and not coach.examiner._man.is_empty(): return {}
	var reach := clampf(absf(f.v) * EARLY, 45.0, 95.0)
	for e in det.events:
		if not e.has("sLine") or kind_of(e) == "": continue
		var s := line_of(e)
		var d := s - float(f.s)
		if d < 0.0: continue
		if d > reach: return {}
		if confirmed(s).is_empty() or not _wanted(e, d, f): continue
		return {"id": e.id, "kind": kind_of(e), "s": s, "d": d}
	return {}


func _physics_process(dt: float) -> void:
	if main == null or main.world == null or not "data" in main.world or not coach.running: return
	var k := strength(main.settings) if not coach.exam and coach.examiner.phase == "drive" else 0.0
	var f: Dictionary = coach.last_frame
	if k <= 0.0 or f.is_empty():
		_drop()
		mark.visible = false
		return
	_wait -= dt
	if _wait <= 0.0:
		_wait = 0.1
		_choose(f)
	if now.is_empty():
		_alpha = 0.0
		mark.visible = false
		return
	var good := _good(f)
	if good and not _was_good:
		main.settings.arrow_good = int(main.settings.get("arrow_good", 0)) + 1
		main.audio.play("pick")
	_was_good = good
	mark.set_good(good)
	_alpha = move_toward(_alpha, k, dt * 2.0)


func _process(dt: float) -> void:
	if now.is_empty() or _alpha <= 0.0: return
	if main.panel.visible:                 # never through a page of cards
		mark.visible = false
		return
	var eye: Vector3 = main.rig.camera.global_position
	mark.show_to(eye, _alpha, clear)
	# It gives way to anything behind it at once, and comes back half a second after that has gone.
	var hides := GuideMark.covers(eye, mark.at, mark.up, mark.size, things(), 1.2 if mark.good else 0.36)      # the tick stands beside it
	_hid = 0.5 if hides else _hid - dt
	clear = _hid <= 0.0
	mark.show_to(eye, _alpha, clear)


func _drop() -> void:
	now = {}
	_was_good = false
	clear = true
	_hid = 0.0


func _choose(f: Dictionary) -> void:
	# Pulled up in the box: it stays, green, until they drive on.
	if now.get("kind") == "box" and _was_good and absf(f.v) < 0.7: return
	var got := find(f)
	if got.get("id") == now.get("id") and got.get("s") == now.get("s"):
		now.merge(got, true)
		return
	_drop()
	if got.is_empty(): return
	now = got
	_alpha = 0.0
	if got.kind == "box": mark.put("stop", got.place, GuideMark.outline(got.corners, 0.16))
	else:
		var L: DriveLine = main.world.route_line
		var p := L.at(got.s)
		var a := L.dir(got.s)
		var way := Vector3(sin(a), 0, -cos(a))
		var side := Vector3(cos(a), 0, sin(a))
		var mid: Vector3 = _down(DriveWorld.to3(p.x, p.y, p.z))
		now.place = mid
		# Just before the painted line and lying the same way, so the paint itself stays in sight.
		var paint := confirmed(got.s)
		var front := minf(float(paint[1]), 0.0) - 0.28
		var ends := [-1.2, 1.2].map(func(x: float): return _down(mid + side * x + way * (front + float(paint[2]) * x)))
		mark.put(got.kind, _down(mid + way * front), [GuideMark.strip(ends[0], ends[1], way, 0.36)])
	_near = _signs.filter(func(q): return q[0].distance_squared_to(mark.at) < 40000.0)      # covers() looks 180 m from the eye, past the marker


func _down(p: Vector3) -> Vector3: return Vector3(p.x, main.world.height_at(p) + 0.035, p.z)


## The same limits as the examiner's.
func _good(f: Dictionary) -> bool:
	var still: bool = absf(f.v) < float(coach.detectors.th.stop_mph) * MS
	if now.kind == "box": return still and not f.get("reverse", false) and _in_box(f)
	var d: float = float(now.s) - float(f.get("s", -99.0))
	return still and d >= 0.0 and d < ZONE


func _in_box(f: Dictionary) -> bool:
	var at: Vector3 = main.car.global_position
	return Vector2(at.x - now.place.x, at.z - now.place.z).length() < 3.5 and str(f.get("stop_bad", "x")) == "" and f.has("kerb_gap") and float(f.kerb_gap) <= float(coach.detectors.th.stop_kerb)


## Everything an arrow must not stand in front of.
func things() -> Array:
	var out := _near.duplicate()
	var t: DriveTraffic = main.world.traffic
	if t: for c in t.cars: out.append([DriveWorld.to3(c.x, c.y, c.h), maxf(c.hw, c.hl), 0.0, 3.6 if c.hl > 2.5 else 2.0])
	if main.world.people:
		for q in main.world.people.list:
			if q.node: out.append([q.node.global_position, 0.5, 0.0, 2.0])
	return out


# --- "Pull up on the left" ----------------------------------------------------------------

func _pull_up(det: Object, f: Dictionary) -> Dictionary:
	var id := str(det.stopping.id)
	if id != _spot_id or _spot.is_empty() or float(_spot.s) < float(f.s) - 3.0:
		_spot_id = id
		_spot = {}
		for e in det.events:
			if str(e.id) != id or not e.has("sEnd"): continue
			var v := absf(f.v)
			var from := maxf(float(e.s) + 4.0, float(f.s) + v * 2.0 + v * v / 3.0 + 12.0)
			while from < minf(float(e.sEnd) - 4.0, float(f.s) + 95.0):
				_spot = spot_at(from)
				if not _spot.is_empty(): break
				from += 3.0
	return {} if _spot.is_empty() else {"id": id, "kind": "box", "s": _spot.s, "d": float(_spot.s) - float(f.s), "place": _spot.place, "corners": _spot.corners}


## A place by the left kerb where the front of the car would be at s, or {} if anything about it is not certain:
## a straight kerb the whole length of the car, nothing parked, no bus stop, and the examiner's own _bad_place says "".
func spot_at(s: float) -> Dictionary:
	var w: Node = main.world
	var L: DriveLine = w.route_line
	var mid := s - RouteTrack.NOSE
	if absf(angle_difference(L.dir(mid - 6.0), L.dir(mid + 6.0))) > 0.06: return {}
	var a := L.dir(mid)
	var way := Vector3(sin(a), 0, -cos(a))
	var left := Vector3(-cos(a), 0, -sin(a))
	var gaps := []
	var space: PhysicsDirectSpaceState3D = main.car.get_world_3d().direct_space_state
	for o in [-2.4, 0.0, 2.4]:
		var p := L.at(mid + o)
		var from: Vector3 = _down(DriveWorld.to3(p.x, p.y, p.z)) + Vector3.UP * 0.02
		var ray := PhysicsRayQueryParameters3D.create(from, from + left * 6.0, 1)
		var hit := space.intersect_ray(ray)
		if hit.is_empty(): return {}
		gaps.append((hit.position - from).length())
	if gaps.max() - gaps.min() > 0.2 or gaps.min() < Feel.HALF_WIDTH + KERB - 0.1: return {}
	var c := L.at(mid)
	var place: Vector3 = _down(DriveWorld.to3(c.x, c.y, c.z) + left * (gaps[1] - Feel.HALF_WIDTH - KERB))
	for q in w.data.get("parked", []): if Vector2(q.x - place.x, q.y + place.z).length() < 11.0: return {}
	for q in w.data.get("busStops", []): if Vector2(q.x - place.x, q.y + place.z).length() < 22.0: return {}
	for q in w.traffic.cars: if q.v < 1.0 and Vector2(q.x - place.x, q.y + place.z).length() < 9.0: return {}
	if _bad(place, a, mid) != "": return {}
	var corners := []
	for q in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1)]: corners.append(_down(place + left * q.x * -(Feel.HALF_WIDTH + 0.08) + way * q.y * (Feel.HALF_LENGTH + 0.15)))
	return {"s": s, "place": place, "corners": corners}


## The examiner's own test of a place to stop (route_track.gd), asked about somewhere the car is not yet.
func _bad(place: Vector3, dir: float, mid: float) -> String:
	if _probe == null: _probe = DriveTraffic.new()
	_probe.px = place.x
	_probe.py = -place.z
	_probe.pdir = dir
	var track: RouteTrack = main.world.track
	var was := track.s
	track.s = mid
	var bad := track._bad_place(_probe)
	track.s = was
	return bad
