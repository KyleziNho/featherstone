class_name DrivePlaces
extends RefCounted
## Dresses the real roundabouts from places.json (traced from the aerial photo). Looks only, like the rest of the scenery:
## nothing on tarmac, in front of a sign, or in the view at a give-way line. Things that fail a check are left out.
const FILE := "res://world/places.json"
const LOOK := {"sand": Color(0.56, 0.49, 0.39), "soil": Color(0.36, 0.29, 0.23), "rough": Color(0.31, 0.34, 0.20), "worn": Color(0.42, 0.41, 0.27)}   ## sRGB
const SPREAD := {"bareLarge": 1.6, "bareSmall": 1.0, "conifer": 3.4, "evergreen": 2.9}   ## metres kept clear of tarmac, at size 1

var _s: DriveScenery
var _w: DriveWorld
var _mounds: Array = []         ## [centre, outline, height]
var _green := {}                ## evergreen kinds -> transforms
var _stood: Array = []          ## every tree so far
var left_out := {}


static func dress(s: DriveScenery) -> void:
	if FileAccess.file_exists(FILE): DrivePlaces.new()._run(s)


func _run(s: DriveScenery) -> void:
	_s = s; _w = s._w
	for r in _w.data.rings:
		var c := Vector2(r.c[0], r.c[1])
		if r.mini or float(r.R) > 40.0: continue
		for o in _w.data.islands:
			var P := PackedVector2Array()
			for q in o: P.append(Vector2(q[0], q[1]))
			if Geometry2D.is_point_in_polygon(c, P): _mounds.append([c, P, 0.02 if r.get("flat", false) else clampf(float(r.R) * 0.055, 0.35, 1.3)])
	for t in _w.data.trees: _stood.append(Vector2(t.x, t.y))
	for place in JSON.parse_string(FileAccess.get_file_as_string(FILE)).places:
		var mid := _to(place.at)
		if mid.length() > float(_w.data.radius) or not _s._near.is_empty() and not _s._near.has(DriveScenery._cell(mid, 80.0)): continue
		for t in place.patches: _patch(_to(t.at), float(t.rx), float(t.ry), LOOK[t.look])
		for t in place.trees: _tree(t.kind, _to(t.at), float(t.size), 1.5, true)
		for l in place.lines: _line(l.kind, l.points.map(_to), float(l.size))
		for f in place.get("beds", []): _bed(PackedVector2Array(f.points.map(_to)), float(f.size))
		for f in place.woods: _wood(PackedVector2Array(f.points.map(_to)), float(f.gap))
	for kind in _green:
		_w.scatter(Art.tree(kind), _green[kind], 420.0)
		if OS.has_feature("editor") and DisplayServer.get_name() == "headless": _s.log_put[kind] = _green[kind]
	if not left_out.is_empty() and OS.has_feature("editor"): print("places left out ", left_out)


## lat, lon to map metres, the same sums as Projection in tools/geo.mjs.
func _to(q: Array) -> Vector2:
	var c: Array = _w.data.center
	return Vector2((float(q[1]) - float(c[1])) * 111320.0 * cos(deg_to_rad(float(c[0]))), (float(q[0]) - float(c[0])) * 111132.0)


## Metres the mown mound of a roundabout stands above the ground here: the same profile as islands() in tools/build.mjs.
func _mound(p: Vector2) -> float:
	for m: Array in _mounds:
		var P: PackedVector2Array = m[1]
		if not Geometry2D.is_point_in_polygon(p, P): continue
		var mid: Vector2 = m[0]
		var d := p - mid
		if d.length() < 0.05: return m[2]
		var far := mid + d.normalized() * 60.0
		for i in P.size():
			var hit: Variant = Geometry2D.segment_intersects_segment(mid, far, P[i], P[(i + 1) % P.size()])
			if hit == null: continue
			var k := d.length() / maxf(0.1, mid.distance_to(hit) - 0.5)
			return m[2] * (lerpf(1.0, 0.85, k / 0.5) if k < 0.5 else lerpf(0.85, 0.5, (k - 0.5) / 0.32) if k < 0.82 else maxf(0.0, lerpf(0.5, 0.0, (k - 0.82) / 0.18)))
	return 0.0


func _bad(why: String) -> void: left_out[why] = left_out.get(why, 0) + 1


func _free(p: Vector2, r: float) -> bool:
	if _s._tarmac(p.x, p.y): return false
	for i in 24:
		var q := p + Vector2.from_angle(i * TAU / 12.0) * (r if i < 12 else r * 0.5)
		if _s._tarmac(q.x, q.y): return false
	return true


## Would it hide a sign? Something traced one by one really stands there, so a sign beyond it is hidden in real life too:
## then only the last 14 m in front of the sign must be clear. Filled-in woodland keeps the full 45 m.
func _blocks(p: Vector2, traced: bool) -> bool:
	if not traced: return _s._hides_sign(p)
	for g in _w.data.signs:
		var d := p - Vector2(g.x, g.y)
		if d.length() < 1.5: return true
		var f := -(d.x * sin(g.dir) + d.y * cos(g.dir))
		if g.type != "street" and f > 0.0 and f < 14.0 and absf(d.x * cos(g.dir) - d.y * sin(g.dir)) < 2.0 + f * 0.04: return true
	return false


func _tree(kind: String, p: Vector2, size: float, apart := 1.5, traced := false) -> void:
	# Off the islands: behind the pavement, and filled-in trees keep their whole crown off the road.
	if not _free(p, SPREAD[kind] * size if _mound(p) > 0.0 else maxf(DriveScenery.FOOTWAY + 0.8, SPREAD[kind] * size) if traced else 5.0): _bad("tarmac"); return
	if _s._built(p): _bad("house"); return
	if _blocks(p, traced): _bad("sign"); return
	for v: Array in _s._views:
		if Geometry2D.get_closest_point_to_segment(p, v[0], v[1]).distance_to(p) < 5.0 * size: _bad("view"); return
	for q: Vector2 in _stood:
		if q.distance_squared_to(p) < apart * apart: return
	_stood.append(p)
	var t := _s._at(p, Vector2.from_angle(DriveScenery._r(p.x, p.y) * TAU), DriveScenery.LAND - 0.08 + _mound(p), Vector3.ONE * size)
	if kind in ["bareLarge", "bareSmall"]: _s._place(kind, t)
	else:
		if not _green.has(kind): _green[kind] = []
		_green[kind].append(t)


func _bush(kind: String, p: Vector2, along: Vector2, size: float, traced := false) -> void:
	size = minf(size, 0.75 if traced and _mound(p) > 0.0 else 1.4)   # never above 1.6 m; under 0.9 m on an island, so the signs across it stay in view
	var isle := _mound(p) > 0.0
	if not _free(p, size if isle else DriveScenery.FOOTWAY + size): _bad("tarmac"); return
	if _s._built(p) or _blocks(p, traced and isle): _bad("sign or house"); return
	_s._place(kind, _s._at(p, along.orthogonal(), DriveScenery.LAND - 0.03 + _mound(p), Vector3.ONE * size))


func _line(kind: String, P: Array, size: float) -> void:
	for i in range(1, P.size()):
		var a: Vector2 = P[i - 1]
		var b: Vector2 = P[i]
		var n := maxi(1, roundi(a.distance_to(b) / (1.15 * size)))
		for k in n:
			var p := a.lerp(b, (k + 0.5) / n)
			var r := DriveScenery._r(p.x, p.y, 2.0)
			_bush(kind, p, (b - a).normalized().rotated((r - 0.5) * (0.3 if kind != "shrub" else 3.0)), size * (0.85 + 0.4 * r), true)


## A bed or a strip filled with low shrubs, up to its edge.
func _bed(P: PackedVector2Array, size: float) -> void:
	var box := Rect2(P[0], Vector2.ZERO)
	for q in P: box = box.expand(q)
	var gap := size * 0.85
	for i in ceili(box.size.x / gap):
		for j in ceili(box.size.y / gap):
			var at := box.position + Vector2(i + 0.5 * (j % 2), j) * gap
			var r := DriveScenery._r(at.x, at.y, 7.0)
			var p := at + (Vector2(r, DriveScenery._r(at.y, at.x, 8.0)) - Vector2(0.5, 0.5)) * gap * 0.5
			if not Geometry2D.is_point_in_polygon(p, P): continue
			if not _free(p, size * 0.45): _bad("tarmac"); continue
			if _blocks(p, true): _bad("sign or house"); continue
			_s._place("shrub", _s._at(p, Vector2.from_angle(r * TAU), DriveScenery.LAND - 0.05 + _mound(p), Vector3(size, size * (0.75 + 0.3 * r), size)))


## Winter woodland: mostly bare trees, some evergreens, scrub along the edge.
func _wood(P: PackedVector2Array, gap: float) -> void:
	var box := Rect2(P[0], Vector2.ZERO)
	for q in P: box = box.expand(q)
	for i in ceili(box.size.x / gap):
		for j in ceili(box.size.y / gap):
			var at := box.position + Vector2(i, j) * gap
			var r := DriveScenery._r(at.x, at.y, 4.0)
			var p := at + Vector2(r, DriveScenery._r(at.y, at.x, 5.0)) * gap * 0.9
			if not Geometry2D.is_point_in_polygon(p, P): continue
			var u := DriveScenery._r(p.x, p.y, 6.0)
			_tree("bareLarge" if u < 0.2 else "bareSmall" if u < 0.76 else "evergreen" if u < 0.93 else "conifer", p, 0.75 + 0.4 * r, gap * 0.45)
	for i in P.size():
		var a := P[i]
		var b := P[(i + 1) % P.size()]
		var n := roundi(a.distance_to(b) / 1.7)
		for k in n:
			var p := a.lerp(b, (k + 0.5) / n)
			var r := DriveScenery._r(p.x, p.y, 7.0)
			if r < 0.75: _bush("shrub", p + Vector2(r - 0.4, 0.4 - r) * 2.0, (b - a).normalized().rotated(r * 6.0), 1.0 + 0.7 * r)


## Bare earth or rough grass with an uneven edge, laid over the mound.
func _patch(c: Vector2, rx: float, ry: float, col: Color) -> void:
	var rim := []
	for k in 20:
		var a := TAU * k / 20.0
		rim.append(Vector2(cos(a) * rx, sin(a) * ry) * (0.88 + 0.24 * DriveScenery._r(k, c.x)))
		if not _s._clear(c + rim[k], 0.3): _bad("patch"); return
	var o: Array = _s._bucket("drive", c)
	for k in 20:
		var u: Vector2 = rim[k]
		var v: Vector2 = rim[(k + 1) % 20]
		var f := [0.0, 0.4, 0.7, 1.0]
		for i in 3:
			for t: Array in [[c + u * f[i], c + u * f[i + 1], c + v * f[i + 1]], [c + u * f[i], c + v * f[i + 1], c + v * f[i]]]:
				if (t[1] - t[0]).cross(t[2] - t[0]) > 0.0: t = [t[0], t[2], t[1]]   # clockwise on the map, as _lay does it
				for q: Vector2 in t:
					o[0].append(Vector3(q.x, DriveScenery.LAND + 0.03 + _s._g(q) + _mound(q), -q.y)); o[1].append(Vector2(q.x, -q.y)); o[2].append(col)
