class_name DriveStreets
extends RefCounted
## Trees, woods, hedges and footways at the hill places, traced from the aerial photo: see streets.json.
## Uses DriveScenery to put things down, so nothing lands on tarmac, in front of a sign or in the view at a give-way line.

const FILE := "res://world/streets.json"
static var _data := {}
static var count := {}          ## why trees were left out, "" = planted; printed with the word "times" on the command line


static func data() -> Dictionary:
	if _data.is_empty() and FileAccess.file_exists(FILE):
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		if j is Dictionary: _data = j
	return _data


## How the house fronts are on a named road: verge (m of grass before the footway), paved (share of front gardens).
static func front(road: String) -> Dictionary: return data().get("front", {}).get(road, {})


static func build(sc: DriveScenery) -> void:
	var c: Array = sc._w.data.center
	# The same flat map as Projection in tools/geo.mjs.
	var to := func(q: Array) -> Vector2: return Vector2((float(q[1]) - float(c[1])) * 111320.0 * cos(deg_to_rad(float(c[0]))), (float(q[0]) - float(c[0])) * 111132.0)
	var d := data()
	var here := func(p: Vector2) -> bool: return sc._near.is_empty() or sc._near.has(DriveScenery._cell(p, 80.0))
	for f in d.get("footways", []): _footway(sc, f, to.call(f.from), to.call(f.to))
	for h in d.get("hedges", []):
		var P: Array = h.points.map(to)
		if here.call(P[0]): _hedge(sc, P)
	for t in d.get("trees", []):
		for q in t.points:
			var p: Vector2 = to.call(q)
			if here.call(p): _tree(sc, p, t.kind, float(t.size) * (0.92 + 0.16 * DriveScenery._r(p.x, p.y)))
	for w in d.get("woods", []): _wood(sc, PackedVector2Array(w.points.map(to)), here)
	_flush(sc)
	if OS.get_cmdline_user_args().has("times"): print("  street trees ", count)


static func _tree(sc: DriveScenery, p: Vector2, kind: String, size: float) -> bool:
	var no := "tarmac" if not sc._clear(p, 1.2) else "building" if sc._built(p) else "sign" if sc._hides_sign(p) else "view" if sc._in_view(p) else ""
	count[no] = count.get(no, 0) + 1
	if no != "": return false
	var r := sc._road(p)
	var n := Vector2.from_angle(DriveScenery._r(p.y, p.x) * TAU)
	if not r.is_empty() and r[1].distance_to(p) > 0.1: n = (r[1] - p).normalized()   # wide side along the road
	if kind.begins_with("bare"): sc._place(kind, sc._at(p, n, DriveScenery.LAND - 0.05, Vector3.ONE * size))
	else: _extra(sc, kind, sc._at(p, n, DriveScenery.LAND - 0.05, Vector3.ONE * size))
	return true


## Trees that DriveScenery has no list for go in a list of their own, one batch for each 200 m square.
static func _extra(sc: DriveScenery, kind: String, t: Transform3D) -> void:
	var all: Dictionary = sc.get_meta("street_trees", {})
	if not all.has(kind): all[kind] = {}
	var k := Vector2i(floori(t.origin.x / 200.0), floori(t.origin.z / 200.0))
	if not all[kind].has(k): all[kind][k] = []
	all[kind][k].append(t)
	sc.set_meta("street_trees", all)


## Trees on a loose grid, closer together near the road, with low growth at the edge where a driver can see it.
static func _wood(sc: DriveScenery, P: PackedVector2Array, here: Callable) -> void:
	var lo := P[0]
	var hi := P[0]
	for q in P: lo = lo.min(q); hi = hi.max(q)
	if not here.call((lo + hi) * 0.5): return
	var step := 6.4   # big bare crowns are see-through and dear to draw when they stack up, so few and well apart
	for i in ceili((hi.x - lo.x) / step) + 1:
		for j in ceili((hi.y - lo.y) / step) + 1:
			var a := DriveScenery._r(lo.x + i, lo.y + j, 1.0)
			var b := DriveScenery._r(lo.x + i, lo.y + j, 2.0)
			var p := lo + Vector2(i + a * 0.9 - 0.45, j + b * 0.9 - 0.45) * step
			if not Geometry2D.is_point_in_polygon(p, P): continue
			var r := sc._road(p)
			var far: float = r[0] if not r.is_empty() else 40.0
			var u := DriveScenery._r(p.x, p.y, 3.0)
			if far < 14.0 or u < 0.55:
				var kind := "bareLarge" if u < 0.2 and far > 17.0 else "bareSmall" if u < 0.94 else "evergreen"
				_tree(sc, p, kind, (0.75 if kind == "bareLarge" else 1.0) + 0.45 * a)
			if far < 22.0:
				for k in 3:
					var q := p + Vector2.from_angle((a + k / 3.0) * TAU) * (1.2 + b)
					if Geometry2D.is_point_in_polygon(q, P) and sc._clear(q, 0.9) and not sc._built(q) and not sc._hides_sign(q):
						var z := DriveScenery._r(q.x, q.y)          # mostly bramble and dead growth, the odd green bush
						var turn := Vector2.from_angle(b * TAU + k)
						if z > 0.92: sc._place("shrub", sc._at(q, turn, DriveScenery.LAND - 0.1)); continue
						for m: float in [1.0, -1.0]:                # the clump has one leafy side, so two of them back to back
							sc._place("hedge_clump", sc._at(q, turn * m, DriveScenery.LAND - 0.2, Vector3(1.0 + 0.4 * a, 0.5 + 0.35 * z, 1.5)))


static func _hedge(sc: DriveScenery, P: Array) -> void:
	for i in range(1, P.size()):
		var a: Vector2 = P[i - 1]
		var b: Vector2 = P[i]
		var n := maxi(1, roundi(a.distance_to(b) / 3.6))
		for k in n:
			var p := a.lerp(b, (k + 0.5) / n)
			if not sc._clear(p, 1.0) or sc._built(p) or sc._hides_sign(p) or sc._in_view(p): continue
			var t := sc._at(p, (b - a).normalized().orthogonal(), DriveScenery.LAND - 0.1, Vector3(a.distance_to(b) / n / 7.7, 0.8 + 0.25 * DriveScenery._r(p.x, p.y), 0.8))
			sc._place("field_hedge_body", t)
			sc._place("field_hedge_top", t)


## A strip of pavement beside a named road the exporter gave none (it has no speed limit in the map).
static func _footway(sc: DriveScenery, f: Dictionary, a: Vector2, b: Vector2) -> void:
	var last := []
	var n := ceili(a.distance_to(b) / 1.5) * 2
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		var best := []
		var bd := 60.0
		var c := DriveScenery._cell(p, 40.0)
		for x in range(-1, 2):
			for y in range(-1, 2):
				for k in sc._seg_at.get(c + Vector2i(x, y), []):
					var s: Array = sc._segs[k]
					var way: Dictionary = sc._w.data.roads[s[3]]
					if way.name != f.road or int(way.limit) > 0: continue
					var q := Geometry2D.get_closest_point_to_segment(p, s[0], s[1])
					if q.distance_to(p) < bd: bd = q.distance_to(p); best = [q, (s[1] - s[0]).normalized(), float(s[2])]
		if best.is_empty(): last = []; continue
		var out: Vector2 = best[1].orthogonal()
		if (out.y > 0.0) != (f.side == "north"): out = -out
		var kerb: float = best[2] + 1.2 - to_tarmac(sc, best[0] + out * (best[2] + 1.2), -out, 2.4)
		var e := [best[0] + out * (kerb + float(f.out)), best[0] + out * (kerb + float(f.out) + float(f.wide))]
		if sc._tarmac(e[0].x, e[0].y) and float(f.out) > 0.5 or sc._tarmac(e[1].x, e[1].y): last = []; continue
		if not last.is_empty() and last[0].distance_to(e[0]) > 0.2: sc._patch("pavement", [last[0], e[0], e[1], last[1]], DriveScenery.LAND + 0.012)
		if last.is_empty() or last[0].distance_to(e[0]) > 0.2: last = e


## Metres from p along n to the edge of the tarmac, to 2 cm. Gives reach if there is none.
static func to_tarmac(sc: DriveScenery, p: Vector2, n: Vector2, reach: float) -> float:
	var d := 0.0
	while d < reach and not sc._w.on_tarmac(p.x + n.x * d, p.y + n.y * d): d += 0.3
	if d >= reach: return reach
	var lo := maxf(0.0, d - 0.3)
	for i in 4:
		var m := (lo + d) * 0.5
		if sc._w.on_tarmac(p.x + n.x * m, p.y + n.y * m): d = m
		else: lo = m
	return lo


## After everything is put down: the trees kept by _extra.
static func _flush(sc: DriveScenery) -> void:
	var all: Dictionary = sc.get_meta("street_trees", {})
	for kind in all:
		for k in all[kind]:
			var tints := []
			tints.resize(all[kind][k].size())
			tints.fill(Color.WHITE)
			sc._many(Art.tree(kind), all[kind][k], tints, 0.0, 420.0, false)
	sc.remove_meta("street_trees")
