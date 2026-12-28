class_name ParkingGeo
extends RefCounted
## The four parking lessons: where things are, what is asked, and the sums that go with this car's size.
## The way in is worked out by parking_plan.gd.
## Lesson frame: metres, x east, y north, h radians anticlockwise from east, position = middle of
## the rear axle. k = 1 / turn radius, + is left. d < 0 means reverse.

const BASE := Feel.WHEELBASE
const TAIL := Feel.HALF_LENGTH - Feel.WHEELBASE * 0.5
const HALF := Feel.HALF_WIDTH
const LOCK_SLACK := 1.035          ## the taught circle is a touch wider than true full lock
const BAY_W := 2.5
const BAY_L := 5.0
const ROAD := 7.3
const IDS := ["reverse-bay", "parallel", "forward-bay", "pull-up-right"]

static var _all := {}


static func radius() -> float:
	return BASE / tan(Feel.MAX_ROAD_WHEEL) * LOCK_SLACK


static func pose(x: float, y: float, h: float) -> Vector3:
	return Vector3(x, y, h)


static func step(p: Vector3, ds: float, k: float) -> Vector3:
	if k == 0.0: return Vector3(p.x + ds * cos(p.z), p.y + ds * sin(p.z), p.z)
	var h := p.z + ds * k
	return Vector3(p.x + (sin(h) - sin(p.z)) / k, p.y - (cos(h) - cos(p.z)) / k, h)


static func at(p: Vector3, f: float, l: float) -> Vector2:
	return Vector2(p.x + f * cos(p.z) - l * sin(p.z), p.y + f * sin(p.z) + l * cos(p.z))


static func corners(p: Vector3) -> PackedVector2Array:
	return [at(p, -TAIL, HALF), at(p, BASE + TAIL, HALF), at(p, BASE + TAIL, -HALF), at(p, -TAIL, -HALF)]


static func gap(a: PackedVector2Array, b: PackedVector2Array) -> float:
	if not Geometry2D.intersect_polygons(a, b).is_empty(): return 0.0
	var m := 1e9
	for i in 4:
		for j in 4:
			m = minf(m, a[i].distance_to(Geometry2D.get_closest_point_to_segment(a[i], b[j], b[(j + 1) % 4])))
			m = minf(m, b[i].distance_to(Geometry2D.get_closest_point_to_segment(b[i], a[j], a[(j + 1) % 4])))
	return m


## Every start point of a step, and the finish.
static func run(start: Vector3, segs: Array) -> Array[Vector3]:
	var out: Array[Vector3] = [start]
	for s in segs: out.append(step(out[-1], s.x, s.y))
	return out


## Smallest gap to any parked car over the whole path.
static func clear(start: Vector3, segs: Array, cars: Array) -> float:
	var m := 1e9
	var p := start
	for s in segs:
		var n := maxi(1, ceili(absf(s.x) / 0.1))
		for i in n + 1:
			var c := corners(step(p, s.x * i / n, s.y))
			for q in cars: m = minf(m, gap(c, corners(q)))
		p = step(p, s.x, s.y)
	return m


static func parked(cx: float, cy: float, h: float) -> Vector3:
	return Vector3(cx - BASE * 0.5 * cos(h), cy - BASE * 0.5 * sin(h), h)


## One lesson: {start, cars, low, high (kerbs), wide, legs, target, edges}. Two or three legs, driven one after the other.
## leg: {name, kind, back = the way it ends, goals [pose, cost], runs, say = the examiner's words, tip = said once,
## look = what to check first, shift = the goals are counted from where the car stands}
static func lesson(id: String) -> Dictionary:
	if _all.has(id): return _all[id]
	var up := PI / 2
	var out := {}
	var r := ParkingPlan.tightest()
	match id:
		"reverse-bay":     # bay x -1.25..1.25, y -5..0
			var y := -BAY_L + TAIL + 0.48        # in the middle of its length
			var goals := []
			for q in [[0.0, 0.0], [0.12, 0.4], [-0.12, 0.4], [0.2, 1.4], [-0.2, 1.4]]: goals.append([pose(q[0], y, up), q[1]])
			var away := []
			for x in [-8.0, -9.5]: for q in [[2.6, 0.0], [3.4, 0.4], [4.6, 1.5], [6.0, 3.0]]: away.append([pose(x, q[0], PI), q[1] + (-8.0 - x) * 0.1])
			out = {"start": pose(5.6, 1.95, PI), "cars": [parked(-BAY_W, -2.6, up), parked(BAY_W, -2.6, up), parked(BAY_W * 2.0, -2.6, -up)], "legs": [
				{"name": id, "kind": "bay", "back": true, "goals": goals, "runs": [1.0, 1.8, 2.6, 3.4, 4.2], "say": "Reverse into the empty bay on your left, please.", "tip": "Drive past it, about a metre from the lines."},
				{"name": id + " out", "kind": "aisle", "back": false, "goals": away, "runs": [1.0, 0.0], "leads": [0.0, 1.0, 1.6, 2.2, 2.8, 3.4, 4.2], "say": "Now drive out, to the left.", "tip": "Go straight until your seat passes the next car. Then turn.", "go": "Drive out left", "look": "both"}]}
		"parallel":        # behind a car centred on x = 0; kerb is y = 0
			var y1 := 0.28 + HALF
			var goals := []
			for i in 8: goals.append([pose(2.04 + 0.95 + BASE + TAIL + i * 0.4, y1, PI), absf(i - 1) * 0.35])
			for i in 4: goals.append([pose(2.04 + 1.1 + BASE + TAIL + i * 0.8, y1 + 0.1, PI), 0.9 + i * 0.4])
			out = {"start": pose(BASE * 0.5 + 6.5, 1.13 + 0.88 + 1.0 + HALF, PI), "cars": [parked(0, 1.13, PI)], "legs": [
				{"name": id, "kind": "kerb", "back": true, "goals": goals, "runs": [1.2, 0.9, 0.5, 0.0], "long": 1.2, "both": true, "beside": 1.13 + 0.88 + 1.0 + HALF, "say": "Park behind the car on the left, please.", "tip": "Pull up beside it, about a metre away."}]}
		"forward-bay":     # bays either side empty
			var y := -(BAY_L - BASE - TAIL - 0.48)
			var goals := []
			for q in [[0.0, 0.0], [0.12, 0.4], [-0.12, 0.4], [0.2, 1.4], [-0.2, 1.4]]: goals.append([pose(q[0], y, -up), q[1]])
			var away := []
			for x in [6.0, 7.5]: for q in [[4.0, 0.0], [4.8, 0.2], [5.8, 0.8], [3.2, 0.8]]: away.append([pose(x, q[0], PI), q[1] + (x - 6.0) * 0.1])
			out = {"start": pose(r + 3.4, 4.7, PI), "cars": [parked(-BAY_W * 2.0, -2.6, up), parked(BAY_W * 2.0, -2.6, up)], "legs": [
				{"name": id, "kind": "bay", "back": false, "goals": goals, "runs": [1.7, 1.3, 1.0, 2.5, 0.4], "long": 1.7, "say": "Drive into the bay on your left, please.", "tip": "Stay wide. Your back wheels cut the corner."},
				{"name": id + " out", "kind": "aisle", "back": true, "goals": away, "runs": [1.0, 0.0], "leads": [0.0, 1.0, 1.6, 2.2, 2.8, 3.4, 4.2], "say": "Now reverse out, to the left.", "tip": "Go straight back first. Your front swings out when you steer.", "go": "Reverse out left"}]}
		"pull-up-right":   # right kerb is y = ROAD
			var y1 := ROAD - 0.42 - HALF
			var there := []
			for i in 7: there.append_array([[pose(-5.0 - i * 3.0, y1, PI), i * 0.4], [pose(-5.0 - i * 3.0, y1 - 0.06, PI), 3.0 + i * 0.4]])
			var home := []
			for i in 5: home.append([pose(-17.0 - i * 3.0, 1.85, PI), i * 0.3])
			out = {"start": pose(13.0, 1.6, PI), "cars": [], "legs": [
				{"name": id, "kind": "right", "back": false, "goals": there, "runs": [4.0, 2.5, 1.0], "long": 4.0, "radii": [24.0, 15.0, 9.0, r], "say": "Pull up on the right when it is safe, please.", "tip": "Look well ahead for oncoming cars.", "look": "right"},
				{"name": id + " back", "kind": "right-back", "back": true, "goals": [[pose(8.4, y1, PI), 0.0], [pose(8.0, y1 - 0.1, PI), 0.5], [pose(8.8, y1 - 0.1, PI), 0.8], [pose(10.5, y1, PI), 2.0], [pose(13.0, y1 - 0.1, PI), 3.0]], "runs": [2.0, 0.5], "radii": [10.0, r], "shift": true, "say": "Now reverse about two car lengths.", "tip": "Look mainly out of the back window.", "both": true},
				{"name": id + " on", "kind": "rejoin", "back": false, "goals": home, "runs": [2.0, 0.5], "radii": [14.0, 8.0, r], "shift": true, "say": "Now move back to the left, when it is safe.", "tip": "Look all round. Signal if it helps anyone. Go when it is clear.", "go": "Move off, back left", "look": "away"}]}
	if id == "reverse-bay": out.legs[0].taught = true
	out.merge({"low": -5.55, "high": 9.0, "wide": 30.0} if id.ends_with("bay") else {"low": 0.0, "high": ROAD, "wide": 80.0})
	# The cars that art/yard.gd puts in the far bays: in the way of nothing, but there.
	out.around = [-4.0, -6.0, -7.0, 5.0, 7.0].map(func(b): return parked(b * BAY_W, -2.5, up)) if id.ends_with("bay") else []
	# Someone who comes by every other go: [leg, on the reversing part, y, going east, metres away, m/s]
	out.passer = {"reverse-bay": [0, true, 7.5, true, 24.0, 4.0], "forward-bay": [1, true, 4.6, true, 26.0, 4.0], "parallel": [0, true, 6.25, true, 34.0, 6.5], "pull-up-right": [0, false, 5.5, true, 48.0, 8.0]}[id]
	_all[id] = out
	return out


## The way into the bay as it is taught, from where the car is now: on past it, full lock away until 45 degrees, straight back,
## full lock round the corner, straight in. At 45 degrees that corner is in the left mirror. A turn begun late or early only
## changes how far it goes straight back. [[back, segs], ...] for ParkingPlan.part(), or [] when it cannot be done from here.
const BACK := 2.2                  ## metres straight back, when there is a choice
static func taught_bay(p: Vector3, end: Vector3) -> Array:
	var r := ParkingPlan.tightest()
	var h := fposmod(p.z, TAU)
	if h < PI * 0.75 or h > PI * 1.08: return []
	var turn := (h - PI * 0.75) * r
	var q := step(p, turn, -1.0 / r)
	var round_ := PI / 4 * r
	var back := (end.x - step(Vector3(0, 0, PI * 0.75), -round_, 1.0 / r).x - q.x) / cos(PI / 4)
	var on := 0.0
	if back < BACK and h > PI * 0.97:           # not turning yet: drive on first
		on = (BACK - back) * cos(PI / 4) / -cos(h)
		q = step(step(p, on, 0.0), turn, -1.0 / r)
		back = BACK
	var last := step(step(q, -back, 0.0), -round_, 1.0 / r).y - end.y
	if back < 0.2 or last < 0.8: return []
	return [[false, [Vector2(on, 0.0), Vector2(turn, -1.0 / r)]], [true, [Vector2(back, 0.0), Vector2(round_, 1.0 / r), Vector2(last, 0.0)]]]


# --- To and from the game world: lesson (x, y) is Godot (x, -z) ---------------

static func to_world(p: Vector2, up := 0.0) -> Vector3:
	return Vector3(p.x, up, -p.y)


## Where the car node goes: its origin is the middle of the car, not the rear axle.
static func car_at(p: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, p.z - PI / 2), to_world(at(p, BASE * 0.5, 0.0)))


static func pose_of(t: Transform3D) -> Vector3:
	var f := -t.basis.z
	var h := atan2(-f.z, f.x)
	var c := Vector2(t.origin.x, -t.origin.z)
	return Vector3(c.x - BASE * 0.5 * cos(h), c.y - BASE * 0.5 * sin(h), h)
