class_name ParkingGeo
extends RefCounted
## Paths for the four parking lessons, worked out for this car's own size and turning circle.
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


static func _shift(start: Vector3, segs: Array, x: float) -> Vector3:
	return Vector3(start.x + x - run(start, segs)[-1].x, start.y, start.z)


## {start, segs [Vector2(d, k)], cars, gap, poses}
static func lesson(id: String) -> Dictionary:
	if _all.has(id): return _all[id]
	var r := radius()
	var k := 1.0 / r
	var up := PI / 2
	var q := PI / 4 * r
	var out := {}
	match id:
		"reverse-bay":     # bay x -1.25..1.25, y -5..0
			var cars := [parked(-BAY_W, -2.6, up), parked(BAY_W, -2.6, up), parked(BAY_W * 2.0, -2.6, -up)]
			var b := 0.3
			while b < 2.6:
				var start := pose(0, 1.95, PI)
				var y1 := start.y + r * (1.0 - cos(PI / 4)) - (b + r) * sqrt(0.5)
				var segs := [Vector2(2, 0), Vector2(q, -k), Vector2(-b, 0), Vector2(-q, k), Vector2(-(y1 + BAY_L - TAIL - 0.35), 0)]
				var st := _shift(start, segs, 0.0)
				var g := clear(st, segs, cars)
				if segs[4].x < -0.8 and g >= 0.45: out = {"start": st, "segs": segs, "gap": g, "cars": cars}
				b += 0.1
		"parallel":        # behind a car centred on x = 0; kerb is y = 0
			var cars := [parked(0, 1.13, PI)]
			var y0 := 1.13 + 0.88 + 1.0 + HALF
			var y1 := 0.28 + HALF
			var b := (y0 - y1 - 2.0 * r * (1.0 - cos(PI / 4))) / sqrt(0.5)
			var start := pose(BASE * 0.5 + 3.45, y0, PI)     # back bumper just behind its bumper
			var segs := [Vector2(3, 0), Vector2(-q, k), Vector2(-b, 0), Vector2(-q, -k)]
			out = {"start": start, "segs": segs, "cars": cars, "gap": clear(start, segs, cars)}
		"forward-bay":     # bays either side empty
			var cars := [parked(-BAY_W * 2.0, -2.6, up), parked(BAY_W * 2.0, -2.6, up)]
			var start := pose(0, 4.5, PI)
			var segs := [Vector2(2.5, 0), Vector2(2.0 * q, k), Vector2(start.y - r + BAY_L - BASE - TAIL - 0.35, 0)]
			var st := _shift(start, segs, 0.0)
			out = {"start": st, "segs": segs, "cars": cars, "gap": clear(st, segs, cars)}
		"pull-up-right":   # right kerb is y = 7.3
			var R := 14.0
			var a := deg_to_rad(24)
			var y0 := 1.6
			var y1 := ROAD - 0.35 - HALF
			var b := (y1 - y0 - 2.0 * R * (1.0 - cos(a))) / sin(a)
			var start := pose(0, y0, PI)
			var segs := [Vector2(2, 0), Vector2(a * R, -1.0 / R), Vector2(b, 0), Vector2(a * R, 1.0 / R), Vector2(1.5, 0), Vector2(-8.4, 0)]
			out = {"start": _shift(start, segs, 0.0), "segs": segs, "cars": [], "gap": 99.0}
	out.poses = run(out.start, out.segs)
	_all[id] = out
	return out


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
