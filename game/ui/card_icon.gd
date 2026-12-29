class_name CardIcon
extends RefCounted
## Simple pictures for the cards, drawn from shapes so they stay sharp and need no files.
## No picture may look like a UK road sign with another meaning: red and white discs, octagons and blue discs are not for us.
## make("wheel", 0.08, colour) gives one flat picture, that many metres across.

static var _mats := {}


## The triangles of a picture, for the small flat screen in the dash.
static func shape(id: String, c := Color.WHITE) -> Pen:
	var b := Pen.new()
	b.c = c
	_draw(id, b)
	return b


static func make(id: String, size: float, c := Color.WHITE, order := 4) -> MeshInstance3D:
	if id.begins_with("rb:") and RingPic.has(id.trim_prefix("rb:")): return RingPic.make(id.trim_prefix("rb:"), size, c, order)
	return flat(shape(id if not id.begins_with("rb:") else "ring", c), size, order)


static func flat(b: Pen, size: float, order := 4) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = "Icon"
	m.mesh = b.done()
	m.scale = Vector3.ONE * size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_fog = true
	mat.render_priority = order
	m.material_override = mat
	m.layers = CardPanel.LAYER
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


static func has(id: String) -> bool:
	var b := Pen.new()
	_draw(id, b)
	return not b.v.is_empty()


## Collects triangles in a box from -0.5 to 0.5.
class Pen:
	var v := PackedVector3Array()
	var col := PackedColorArray()
	var c := Color.WHITE

	func tri(p: Vector2, q: Vector2, r: Vector2) -> void:
		for a in [p, q, r]:
			v.append(Vector3(a.x, a.y, 0))
			col.append(c)

	func poly(pts: Array) -> void:
		var P := PackedVector2Array(pts)
		var idx := Geometry2D.triangulate_polygon(P)
		for i in range(0, idx.size(), 3): tri(P[idx[i]], P[idx[i + 1]], P[idx[i + 2]])

	func line(a: Vector2, b: Vector2, w: float) -> void:
		var n := (b - a).orthogonal().normalized() * w * 0.5
		tri(a + n, b + n, b - n); tri(a + n, b - n, a - n)
		disc(a, w * 0.5, 10); disc(b, w * 0.5, 10)

	func path(pts: Array, w: float) -> void:
		for i in pts.size() - 1: line(pts[i], pts[i + 1], w)

	func disc(o: Vector2, r: float, n := 28) -> void:
		for i in n: tri(o, o + Vector2.from_angle(TAU * i / n) * r, o + Vector2.from_angle(TAU * (i + 1) / n) * r)

	func ring(o: Vector2, r: float, w: float, from := 0.0, to := TAU) -> void:
		for i in 36:
			var a := Vector2.from_angle(lerpf(from, to, i / 36.0))
			var b := Vector2.from_angle(lerpf(from, to, (i + 1) / 36.0))
			tri(o + a * r, o + b * r, o + b * (r - w)); tri(o + a * r, o + b * (r - w), o + a * (r - w))

	func box(o: Vector2, s: Vector2) -> void:
		var h := s * 0.5
		tri(o + Vector2(-h.x, -h.y), o + Vector2(h.x, -h.y), o + h); tri(o + Vector2(-h.x, -h.y), o + h, o + Vector2(-h.x, h.y))

	## Tip at a, pointing along way.
	func head(a: Vector2, way: Vector2, s: float) -> void:
		var d := way.normalized()
		tri(a, a - d * s + d.orthogonal() * s * 0.62, a - d * s - d.orthogonal() * s * 0.62)

	## A car from above. nose = the way it faces.
	func car(o: Vector2, nose: Vector2, s := 0.36, body := Color(0.45, 0.78, 1.0)) -> void:
		var f := nose.normalized() * s
		var r := f.orthogonal() * 0.5
		var was := c
		c = body
		poly([o - f * 0.5 - r * 0.92, o - f * 0.5 + r * 0.92, o + f * 0.32 + r * 0.92, o + f * 0.5 + r * 0.6, o + f * 0.5 - r * 0.6, o + f * 0.32 - r * 0.92])
		c = Color(0.06, 0.09, 0.13)
		poly([o + f * 0.10 - r * 0.72, o + f * 0.10 + r * 0.72, o + f * 0.27 + r * 0.55, o + f * 0.27 - r * 0.55])
		poly([o - f * 0.38 - r * 0.6, o - f * 0.38 + r * 0.6, o - f * 0.26 + r * 0.7, o - f * 0.26 - r * 0.7])
		c = was

	func done() -> ArrayMesh:
		var m := ArrayMesh.new()
		if v.is_empty(): return m
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_COLOR] = col
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		return m


const GREY := Color(0.62, 0.69, 0.76)
const GO := Color(1.0, 0.83, 0.0)


static var _routes: Dictionary = {}


## The shape of a test route from above, north up: tools/route_cards.py makes them from the routes the game drives.
static func routes() -> Dictionary:
	if _routes.is_empty():
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/route-cards.json"))
		if j is Dictionary: _routes = j
	return _routes


static func _route(id: String, b: Pen) -> void:
	var pts: Array = routes().get(id, {}).get("pts", []).map(func(q): return Vector2(q[0], q[1]) * 0.94)
	if pts.is_empty():
		_draw("road", b)
		return
	b.c = Color(0.42, 0.72, 1.0)
	b.path(pts, 0.042)
	b.c = Color.WHITE
	b.disc(pts[0], 0.065)            # the test centre
	b.c = Color(0.10, 0.42, 0.78)
	b.disc(pts[0], 0.034)


static func _draw(id: String, b: Pen) -> void:
	if id.begins_with("route:"):
		_route(id.trim_prefix("route:"), b)
		return
	match id:
		"tick": b.path([Vector2(-0.34, 0.0), Vector2(-0.10, -0.26), Vector2(0.36, 0.28)], 0.17)
		"go": b.poly([Vector2(-0.28, 0.40), Vector2(0.42, 0.0), Vector2(-0.28, -0.40)])
		"wheel":
			b.ring(Vector2.ZERO, 0.46, 0.10)
			b.disc(Vector2.ZERO, 0.13)
			for a in [0.0, PI, -PI / 2]: b.line(Vector2.ZERO, Vector2.from_angle(a) * 0.40, 0.10)
		"test", "exam":
			b.path([Vector2(-0.32, 0.36), Vector2(-0.32, -0.44), Vector2(0.32, -0.44), Vector2(0.32, 0.36), Vector2(-0.32, 0.36)], 0.07)
			b.box(Vector2(0, 0.38), Vector2(0.30, 0.16))
			for y in [0.12, -0.18]:
				b.path([Vector2(-0.21, y), Vector2(-0.15, y - 0.07), Vector2(-0.05, y + 0.07)], 0.05)
				b.line(Vector2(0.05, y), Vector2(0.21, y), 0.05)
		"dash": b.line(Vector2(-0.28, 0), Vector2(0.28, 0), 0.13)
		"lanes":                      # over into the next lane, long before the line
			var ink: Color = b.c
			b.c = Color(GREY, ink.a)
			for x in [-0.45, 0.45]: b.line(Vector2(x, -0.46), Vector2(x, 0.34), 0.05)
			for y in [-0.36, -0.08, 0.20]: b.line(Vector2(0, y - 0.06), Vector2(0, y + 0.06), 0.045)
			for x in [-0.36, -0.12, 0.12, 0.36]: b.box(Vector2(x, 0.45), Vector2(0.15, 0.07))
			b.c = ink
			b.path([Vector2(-0.23, -0.46), Vector2(-0.23, -0.28), Vector2(0.23, 0.0), Vector2(0.23, 0.10)], 0.10)
			b.head(Vector2(0.23, 0.33), Vector2(0, 1), 0.26)
		"dice":
			b.path([Vector2(-0.34, 0.34), Vector2(0.34, 0.34), Vector2(0.34, -0.34), Vector2(-0.34, -0.34), Vector2(-0.34, 0.34)], 0.08)
			for q in [Vector2(-0.16, 0.16), Vector2(0.16, 0.16), Vector2.ZERO, Vector2(-0.16, -0.16), Vector2(0.16, -0.16)]: b.disc(q, 0.06)
		"more": for x in [-0.32, 0.0, 0.32]: b.disc(Vector2(x, 0), 0.105)
		"menu": for y in [0.24, 0.0, -0.24]: b.line(Vector2(-0.32, y), Vector2(0.32, y), 0.10)
		"back":
			b.line(Vector2(-0.10, 0), Vector2(0.38, 0), 0.13)
			b.head(Vector2(-0.44, 0), Vector2.LEFT, 0.42)
		"again":
			b.ring(Vector2.ZERO, 0.38, 0.11, -0.2, PI * 1.55)
			b.head(Vector2(0.40, -0.30), Vector2(0.25, -1.0), 0.34)
		"report":
			b.path([Vector2(-0.30, 0.44), Vector2(-0.30, -0.44), Vector2(0.30, -0.44), Vector2(0.30, 0.44), Vector2(-0.30, 0.44)], 0.07)
			for y in [0.20, 0.0, -0.20]: b.line(Vector2(-0.15, y), Vector2(0.15, y), 0.06)
		"how":
			b.ring(Vector2.ZERO, 0.46, 0.08)
			b.disc(Vector2(0, 0.22), 0.07)
			b.line(Vector2(0, 0.05), Vector2(0, -0.24), 0.11)
		"settings":
			for q in [[0.26, 0.14], [0.0, -0.18], [-0.26, 0.02]]:
				b.line(Vector2(-0.40, q[0]), Vector2(0.40, q[0]), 0.06)
				b.disc(Vector2(q[1], q[0]), 0.115)
		"quit": b.line(Vector2(-0.28, -0.28), Vector2(0.28, 0.28), 0.13); b.line(Vector2(-0.28, 0.28), Vector2(0.28, -0.28), 0.13)
		"look", "eye":
			var up := []; var dn := []
			for i in 13:
				var x := lerpf(-0.48, 0.48, i / 12.0)
				up.append(Vector2(x, 0.26 * cos(x / 0.48 * PI / 2))); dn.append(Vector2(x, -0.26 * cos(x / 0.48 * PI / 2)))
			b.path(up, 0.07); b.path(dn, 0.07)
			b.disc(Vector2.ZERO, 0.14)
		"lever":
			b.line(Vector2(0, -0.30), Vector2(0, 0.16), 0.09)
			b.disc(Vector2(0, 0.26), 0.18)
			b.line(Vector2(-0.30, -0.40), Vector2(0.30, -0.40), 0.12)
		"seat": b.path([Vector2(-0.20, 0.42), Vector2(-0.12, -0.18), Vector2(0.30, -0.18)], 0.17); b.line(Vector2(-0.05, -0.42), Vector2(0.24, -0.42), 0.07)
		"voice":
			b.poly([Vector2(-0.44, 0.14), Vector2(-0.24, 0.14), Vector2(0.0, 0.36), Vector2(0.0, -0.36), Vector2(-0.24, -0.14), Vector2(-0.44, -0.14)])
			b.ring(Vector2(0.02, 0), 0.24, 0.07, -0.9, 0.9); b.ring(Vector2(0.02, 0), 0.42, 0.07, -0.9, 0.9)
		"shade": b.ring(Vector2.ZERO, 0.46, 0.20); b.disc(Vector2.ZERO, 0.06)
		"arrow": b.line(Vector2(0, 0.40), Vector2(0, -0.05), 0.20); b.head(Vector2(0, -0.46), Vector2(0, -1), 0.44)
		"road":
			b.line(Vector2(-0.34, -0.44), Vector2(-0.14, 0.44), 0.07); b.line(Vector2(0.34, -0.44), Vector2(0.14, 0.44), 0.07)
			for y in [-0.34, -0.02, 0.28]: b.line(Vector2(0, y), Vector2(0, y + 0.12), 0.05)
		"flag":
			b.line(Vector2(-0.28, -0.44), Vector2(-0.28, 0.42), 0.08)
			b.poly([Vector2(-0.28, 0.42), Vector2(0.40, 0.24), Vector2(-0.28, 0.02)])
		"fix": b.ring(Vector2(0, 0), 0.44, 0.08); b.line(Vector2(0, 0.20), Vector2(0, -0.04), 0.12); b.disc(Vector2(0, -0.22), 0.07)
		"warn":
			b.poly([Vector2(0, 0.46), Vector2(0.50, -0.42), Vector2(-0.50, -0.42)])
			b.c = Color(0.08, 0.05, 0.02)
			b.line(Vector2(0, 0.16), Vector2(0, -0.12), 0.11); b.disc(Vector2(0, -0.29), 0.065)
		"stop":
			# A raised flat hand. Never a disc or an octagon: those are road signs, and this only means "stop the car".
			b.path([Vector2(-0.20, -0.02), Vector2(-0.20, 0.28)], 0.125); b.path([Vector2(-0.055, 0.0), Vector2(-0.055, 0.41)], 0.125)
			b.path([Vector2(0.09, 0.0), Vector2(0.09, 0.36)], 0.125); b.path([Vector2(0.235, -0.04), Vector2(0.235, 0.22)], 0.125)
			b.poly([Vector2(-0.262, 0.04), Vector2(-0.262, -0.26), Vector2(-0.12, -0.46), Vector2(0.17, -0.46), Vector2(0.297, -0.24), Vector2(0.297, 0.04)])
			b.path([Vector2(-0.20, -0.24), Vector2(-0.40, 0.04)], 0.13)
		"bend": b.path([Vector2(-0.20, -0.44), Vector2(-0.20, 0.0), Vector2(-0.10, 0.16), Vector2(0.10, 0.22)], 0.17); b.head(Vector2(0.48, 0.24), Vector2(1, 0.05), 0.42)
		"slow": for y in [0.26, -0.06]: b.path([Vector2(-0.32, y), Vector2(0, y - 0.28), Vector2(0.32, y)], 0.14)
		"meet": b.car(Vector2(-0.21, -0.06), Vector2.UP * -1.0, 0.74); b.car(Vector2(0.21, 0.06), Vector2.UP, 0.74, GREY)
		"rider":
			b.ring(Vector2(-0.27, -0.22), 0.21, 0.06); b.ring(Vector2(0.27, -0.22), 0.21, 0.06)
			b.path([Vector2(-0.27, -0.22), Vector2(-0.02, -0.18), Vector2(-0.10, 0.12), Vector2(0.16, 0.10), Vector2(0.27, -0.22)], 0.07); b.disc(Vector2(0.02, 0.34), 0.11)
		"hill": b.poly([Vector2(-0.48, -0.42), Vector2(0.48, -0.42), Vector2(0.48, 0.10)]); b.line(Vector2(-0.42, -0.10), Vector2(0.06, 0.16), 0.11); b.head(Vector2(0.34, 0.32), Vector2(1, 0.55), 0.34)
		"gear": b.line(Vector2(-0.30, 0.34), Vector2(-0.30, -0.34), 0.10); b.line(Vector2(0, 0.34), Vector2(0, -0.34), 0.10); b.line(Vector2(0.30, 0.34), Vector2(0.30, 0), 0.10); b.line(Vector2(-0.30, 0), Vector2(0.30, 0), 0.10); b.disc(Vector2(-0.30, 0.34), 0.15)
		"star":
			for i in 5:
				var a := PI / 2 + i * TAU / 5
				b.tri(Vector2.ZERO, Vector2.from_angle(a) * 0.50, Vector2.from_angle(a + PI / 5) * 0.21); b.tri(Vector2.ZERO, Vector2.from_angle(a) * 0.50, Vector2.from_angle(a - PI / 5) * 0.21)
		"reverse": b.line(Vector2(0, 0.40), Vector2(0, -0.05), 0.18); b.head(Vector2(0, -0.48), Vector2(0, -1), 0.44)
		"ahead": b.line(Vector2(0, -0.40), Vector2(0, 0.05), 0.18); b.head(Vector2(0, 0.48), Vector2(0, 1), 0.44)
		"turn-left", "turn-right":
			var k := -1.0 if id == "turn-left" else 1.0
			b.path([Vector2(-0.18 * k, -0.42), Vector2(-0.18 * k, 0.14), Vector2(0.06 * k, 0.14)], 0.17); b.head(Vector2(0.48 * k, 0.14), Vector2(k, 0), 0.44)
		"ring", "ring-left", "ring-right", "ring-ahead":
			# In at the bottom, clockwise round the island, out where it was asked for.
			b.ring(Vector2.ZERO, 0.17, 0.05)
			b.line(Vector2(0.06, -0.48), Vector2(0.06, -0.30), 0.12)
			var end: float = {"ring-left": PI * 1.03, "ring-ahead": PI * 0.55, "ring-right": 0.05}.get(id, -PI * 0.35)
			b.ring(Vector2.ZERO, 0.35, 0.12, end, PI * 1.5)
			var o := Vector2.from_angle(end) * 0.29
			if id == "ring": b.head(o + Vector2(0.06, -0.12), Vector2(-0.35, -1), 0.30)
			else: b.head(o + Vector2.from_angle({"ring-left": PI, "ring-ahead": PI / 2, "ring-right": 0.0}[id]) * 0.21, Vector2.from_angle({"ring-left": PI, "ring-ahead": PI / 2, "ring-right": 0.0}[id]), 0.30)
		"pull-left", "pull-right":
			var k := -1.0 if id == "pull-left" else 1.0
			b.c = GREY; b.line(Vector2(0.42 * k, -0.46), Vector2(0.42 * k, 0.46), 0.06)
			b.c = GO; b.path([Vector2(-0.22 * k, -0.42), Vector2(-0.22 * k, -0.12), Vector2(0.10 * k, 0.10)], 0.14); b.head(Vector2(0.32 * k, 0.26), Vector2(k, 0.72), 0.36)
		"lane-ahead", "lane-left", "lane-right", "lane-left-ahead", "lane-ahead-right", "lane-left-right", "lane-left-ahead-right":
			# The arrow painted on the road, point for point as tools/build.mjs draws it (a shape 4 m long), made wider as a lane is.
			var way := id.trim_prefix("lane-").split("-")
			var on := "ahead" in way
			var q := func(p: Array, z := 1.0) -> Array: return p.map(func(v): return Vector2(v[0] * z * 0.50, v[1] * 0.24))
			var h := 0.12
			if on: b.poly(q.call([[-h, -2], [h, -2], [h, 0.32], [-h, 0.32]])); b.poly(q.call([[-0.43, 0.27], [-h, 0.32], [h, 0.32], [0.43, 0.27], [0, 2]]))
			else: b.poly(q.call([[-h, -2], [h, -2], [h, 0.3], [-h, 0.3]]))
			for z in [-1.0, 1.0]:
				if not ("left" if z < 0.0 else "right") in way: continue
				var y := -0.95 if on else 0.1
				b.poly(q.call([[-h, y], [h, y - 0.1], [h + 0.06, y + 0.25], [h, y + 0.72], [-h, y + 0.3]], z))
				b.poly(q.call([[h + 0.06, y + 0.25], [0.42, y + 0.5], [0.42, y + 0.95], [h, y + 0.72]], z))
				b.poly(q.call([[0.36, y + 0.12], [0.8, y + 0.95], [0.36, y + 1.3]] if on else [[0.34, y - 0.2], [0.85, y + 0.75], [0.34, y + 1.55]], z))
		"mirror-m", "mirror-l", "mirror-r", "mirror-lm", "mirror-mr", "mirror-lmr":
			# The three mirrors as they sit round the driver. The one to look at is lit.
			var lit := id.trim_prefix("mirror-")
			for q in [["m", Vector2(0, 0.26), Vector2(0.54, 0.22)], ["l", Vector2(-0.31, -0.20), Vector2(0.32, 0.32)], ["r", Vector2(0.31, -0.20), Vector2(0.32, 0.32)]]:
				b.c = GO if q[0] in lit else GREY
				b.box(q[1], q[2])
				if not q[0] in lit: b.c = Color(0.06, 0.09, 0.13); b.box(q[1], q[2] - Vector2(0.09, 0.09))
		"mirror":
			b.path([Vector2(-0.40, 0.18), Vector2(0.40, 0.18), Vector2(0.34, -0.20), Vector2(-0.34, -0.20), Vector2(-0.40, 0.18)], 0.09)
			b.line(Vector2(0, 0.20), Vector2(0, 0.42), 0.09)
		"hand", "hands": b.ring(Vector2.ZERO, 0.46, 0.09); b.disc(Vector2(-0.38, 0.10), 0.15); b.disc(Vector2(0.38, 0.10), 0.15); b.disc(Vector2.ZERO, 0.10)
		"handbrake-on", "handbrake-off":
			# The lever on its base, up or down, and an arrow the way it goes.
			var up := id == "handbrake-on"
			b.poly([Vector2(-0.48, -0.44), Vector2(0.30, -0.44), Vector2(0.22, -0.30), Vector2(-0.40, -0.30)])
			var tip := Vector2(0.24, 0.40) if up else Vector2(0.42, -0.02)
			b.line(Vector2(-0.30, -0.26), tip, 0.17)
			b.c = GO; b.disc(tip, 0.075)
			var x := -0.26 if up else 0.0
			b.line(Vector2(x, 0.02 if up else 0.44), Vector2(x, 0.20 if up else 0.26), 0.11); b.head(Vector2(x, 0.46 if up else 0.04), Vector2(0, 1 if up else -1), 0.24)
		"shoulder-left", "shoulder-right":
			var k := -1.0 if id == "shoulder-left" else 1.0
			b.disc(Vector2(-0.22 * k, 0.16), 0.17); b.poly([Vector2(-0.48, -0.44) if k > 0 else Vector2(-0.04, -0.44), Vector2(0.04, -0.44) if k > 0 else Vector2(0.48, -0.44), Vector2(-0.10, -0.08) if k > 0 else Vector2(0.38, -0.08), Vector2(-0.34, -0.08) if k > 0 else Vector2(0.10, -0.08)])
			b.c = GO; b.path([Vector2(-0.08 * k, 0.40), Vector2(0.16 * k, 0.36), Vector2(0.30 * k, 0.14)], 0.11); b.head(Vector2(0.32 * k, -0.18), Vector2(0, -1), 0.32)
		"wheel-left-1", "wheel-left-2", "wheel-right-1", "wheel-right-2":
			# An arrow round the wheel: a longer one means more turn.
			var k := -1.0 if id.begins_with("wheel-left") else 1.0
			var reach := PI * (0.42 if id.ends_with("1") else 0.80)
			var pts := []
			for i in 15: pts.append(Vector2.from_angle(PI / 2 - k * reach * (i / 14.0 - 0.5)) * 0.40)
			b.path(pts, 0.14)
			var way: Vector2 = pts[14] - pts[12]
			b.head(pts[14] + way.normalized() * 0.24, way, 0.38)
			b.c = Color.WHITE; b.ring(Vector2(0, -0.06), 0.22, 0.07); b.disc(Vector2(0, -0.06), 0.07)
		"horn":
			b.poly([Vector2(-0.40, 0.10), Vector2(-0.12, 0.10), Vector2(0.16, 0.34), Vector2(0.16, -0.34), Vector2(-0.12, -0.10), Vector2(-0.40, -0.10)])
			for q in [0.0, 0.24, -0.24]: b.line(Vector2(0.27, q), Vector2(0.44, q * 1.4), 0.06)
		"wash_front", "wash_rear":
			# The windscreen is a curved one, the back window a square one, as on the real switches.
			if id == "wash_front": b.path([Vector2(-0.44, 0.10), Vector2(-0.22, 0.24), Vector2(0.22, 0.24), Vector2(0.44, 0.10), Vector2(0.28, -0.34), Vector2(-0.28, -0.34), Vector2(-0.44, 0.10)], 0.06)
			else: b.path([Vector2(-0.40, 0.24), Vector2(0.40, 0.24), Vector2(0.40, -0.34), Vector2(-0.40, -0.34), Vector2(-0.40, 0.24)], 0.06)
			b.line(Vector2(0.0, -0.30), Vector2(-0.20, 0.10), 0.06)
			for q in [-0.20, 0.0, 0.20]: b.disc(Vector2(q, 0.40 - absf(q) * 0.3), 0.045)
		"lights":
			b.poly([Vector2(0.02, 0.32), Vector2(0.28, 0.24), Vector2(0.42, 0.0), Vector2(0.28, -0.24), Vector2(0.02, -0.32)])
			for q in [0.24, 0.08, -0.08, -0.24]: b.line(Vector2(-0.10, q), Vector2(-0.44, q - 0.08), 0.06)
		"demist_front", "demist_rear":
			if id == "demist_front": b.path([Vector2(-0.46, 0.16), Vector2(-0.22, 0.34), Vector2(0.22, 0.34), Vector2(0.46, 0.16), Vector2(0.30, -0.36), Vector2(-0.30, -0.36), Vector2(-0.46, 0.16)], 0.06)
			else: b.path([Vector2(-0.44, 0.34), Vector2(0.44, 0.34), Vector2(0.44, -0.36), Vector2(-0.44, -0.36), Vector2(-0.44, 0.34)], 0.06)
			for q in [-0.18, 0.0, 0.18]:
				b.path([Vector2(q, -0.24), Vector2(q + 0.05, -0.12), Vector2(q - 0.05, 0.0), Vector2(q, 0.10)], 0.05)
				b.head(Vector2(q, 0.24), Vector2(0, 1), 0.13)
		"window":
			b.path([Vector2(-0.44, -0.36), Vector2(-0.44, 0.02), Vector2(-0.16, 0.38), Vector2(0.44, 0.38), Vector2(0.44, -0.36), Vector2(-0.44, -0.36)], 0.06)
			b.line(Vector2(0.06, 0.18), Vector2(0.06, -0.04), 0.09); b.head(Vector2(0.06, -0.26), Vector2(0, -1), 0.26)
		"park": 
			b.path([Vector2(-0.18, -0.42), Vector2(-0.18, 0.40), Vector2(0.08, 0.40)], 0.14)
			b.ring(Vector2(0.06, 0.19), 0.28, 0.14, -PI / 2, PI / 2)
			b.line(Vector2(-0.18, -0.02), Vector2(0.08, -0.02), 0.14)
		"reverse-bay", "forward-bay":
			b.c = GREY
			for x in [-0.26, 0.26]: b.line(Vector2(x, -0.46), Vector2(x, 0.06), 0.045)
			b.line(Vector2(-0.26, -0.46), Vector2(0.26, -0.46), 0.045)
			b.car(Vector2(0, -0.19), Vector2.UP * (-1.0 if id == "reverse-bay" else 1.0), 0.46)
			b.c = GO
			b.line(Vector2(0, 0.46), Vector2(0, 0.30), 0.09); b.head(Vector2(0, 0.09), Vector2(0, -1), 0.22)
		"parallel":
			b.c = GREY
			b.line(Vector2(-0.36, -0.46), Vector2(-0.36, 0.46), 0.05)
			b.car(Vector2(-0.14, 0.27), Vector2(0, 1), 0.36, GREY)
			b.car(Vector2(-0.14, -0.24), Vector2(0, 1), 0.36)
			b.c = GO
			b.path([Vector2(0.32, 0.30), Vector2(0.32, 0.02), Vector2(0.24, -0.14)], 0.08); b.head(Vector2(0.10, -0.28), Vector2(-1, -0.9), 0.22)
		"pull-up-right":
			b.c = GREY
			b.line(Vector2(0.42, -0.46), Vector2(0.42, 0.46), 0.05); b.line(Vector2(-0.42, -0.46), Vector2(-0.42, 0.46), 0.05)
			for y in [-0.40, -0.12, 0.16]: b.line(Vector2(0, y), Vector2(0, y + 0.12), 0.035)
			b.car(Vector2(0.23, 0.22), Vector2(0, 1), 0.36)
			b.c = GO
			b.path([Vector2(-0.22, -0.40), Vector2(-0.20, -0.24), Vector2(0.06, -0.12)], 0.08); b.head(Vector2(0.24, -0.03), Vector2(1, 0.5), 0.22)
