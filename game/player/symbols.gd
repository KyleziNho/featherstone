class_name Symbols
extends RefCounted
## Dashboard symbols and small diagrams, drawn by us in the ISO 2575 style as flat triangles, so they stay
## sharp in a headset and need no picture files. A drawing is a list of shapes in a -1..1 square, y up:
##   ["l", [points], width]   line        ["f", [points]]            filled shape
##   ["c", centre, r, width]  ring        ["d", centre, r]           disc
## Any shape can end with a Color; otherwise it takes the colour asked for.

static func pts(a: Array) -> Array:
	var out := []
	for i in range(0, a.size(), 2): out.append(Vector2(a[i], a[i + 1]))
	return out


static func bow(a: Vector2, b: Vector2, lift: float, n := 8) -> Array:
	var out := []
	for i in n + 1:
		var t := float(i) / n
		out.append(a.lerp(b, t) + Vector2(0, lift * 4.0 * t * (1.0 - t)))
	return out


## The front windscreen: a fan. The rear one is a plain box.
static func fan() -> Array:
	var top := bow(Vector2(-0.95, 0.42), Vector2(0.95, 0.42), 0.34)
	var low := bow(Vector2(0.62, -0.72), Vector2(-0.62, -0.72), 0.20)
	return top + low + [top[0]]


static func pane() -> Array: return pts([-0.92, 0.66, 0.92, 0.66, 0.92, -0.72, -0.92, -0.72, -0.92, 0.66])


## Three wavy arrows of warm air.
static func warm() -> Array:
	var out := []
	for x in [-0.42, 0.0, 0.42]:
		var l := []
		for i in 11: l.append(Vector2(x + 0.085 * sin(i / 10.0 * TAU), lerpf(-0.44, 0.22, i / 10.0)))
		out.append(["l", l, 0.11])
		out.append(["f", pts([x - 0.17, 0.18, x + 0.17, 0.18, x, 0.50])])
	return out


## Two dotted jets of water from the middle of the bottom edge.
static func jets() -> Array:
	var out := [["l", pts([0, -0.98, 0, -0.42]), 0.12]]
	for s in [-1.0, 1.0]:
		for q in [[0.10, -0.12], [0.26, 0.16], [0.50, 0.20], [0.62, -0.06]]: out.append(["d", Vector2(q[0] * s, q[1]), 0.095])
	return out


static func shapes(id: String) -> Array:
	match id:
		"horn":
			return [["f", pts([-0.95, 0.62, -0.82, 0.62, -0.62, 0.30, -0.30, 0.16, 0.88, 0.16, 0.88, 0.00, -0.30, 0.00, -0.62, -0.14, -0.82, -0.46, -0.95, -0.46])],
				["l", pts([-0.12, 0.05, -0.12, -0.22, 0.0, -0.36, 0.42, -0.36, 0.54, -0.22, 0.54, 0.05]), 0.14], ["f", pts([0.84, 0.24, 0.96, 0.24, 0.96, -0.08, 0.84, -0.08])]]
		"wash_front": return [["l", fan(), 0.13]] + jets()
		"wash_rear": return [["l", pane(), 0.13]] + jets()
		"demist_front": return [["l", fan(), 0.13]] + warm()
		"demist_rear": return [["l", pane(), 0.13]] + warm()
		"lights":
			var lamp := pts([0.02, 0.62])
			for i in 13: lamp.append(Vector2(0.12, 0) + Vector2(0.80 * sin(i / 12.0 * PI), 0.62 * cos(i / 12.0 * PI)))
			lamp += pts([0.02, -0.62, 0.02, 0.62])
			var out := [["l", lamp, 0.14]]
			for k in 4: out.append(["l", pts([-0.18, 0.50 - k * 0.30, -0.92, 0.26 - k * 0.30]), 0.12])
			return out
		"window":
			return [["l", pts([-0.90, -0.62, -0.90, 0.10, -0.35, 0.74, 0.90, 0.74, 0.90, -0.62, -0.90, -0.62]), 0.13], ["l", pts([0.12, -0.20, 0.12, 0.32]), 0.13],
				["f", pts([-0.14, 0.24, 0.38, 0.24, 0.12, 0.56])], ["f", pts([-0.14, -0.12, 0.38, -0.12, 0.12, -0.44])]]
		"hazard":
			return [["l", pts([-0.86, -0.62, 0.86, -0.62, 0.0, 0.84, -0.86, -0.62, 0.86, -0.62]), 0.14], ["l", pts([-0.40, -0.35, 0.40, -0.35, 0.0, 0.33, -0.40, -0.35, 0.40, -0.35]), 0.12]]
		"left": return [["f", pts([-0.95, 0, -0.05, 0.80, -0.05, 0.36, 0.90, 0.36, 0.90, -0.36, -0.05, -0.36, -0.05, -0.80])]]
		"right": return [["f", pts([0.95, 0, 0.05, 0.80, 0.05, 0.36, -0.90, 0.36, -0.90, -0.36, 0.05, -0.36, 0.05, -0.80])]]
	return []


## Adds a drawing to a mesh. `t` puts the drawing's plane in place, `size` is its full height in metres.
## tag goes into UV2 for the controls' shader.
static func add(st: SurfaceTool, list: Array, t: Transform3D, size: float, c := Color.WHITE, tag := Vector2.ZERO) -> void:
	var k := size * 0.5
	for s in list:
		var col: Color = s[-1] if s[-1] is Color else c
		match s[0]:
			"l":
				var p: Array = s[1]
				var w: float = s[2] * 0.5
				for i in p.size() - 1:
					var d: Vector2 = (p[i + 1] - p[i]).normalized() * w
					var n := Vector2(-d.y, d.x)
					var e := d * 0.42              # overlap, so corners have no gap
					_tri(st, [p[i] - e + n, p[i + 1] + e + n, p[i + 1] + e - n, p[i] - e + n, p[i + 1] + e - n, p[i] - e - n], t, k, col, tag)
			"f":
				var poly := PackedVector2Array(s[1])
				var out := []
				for i in Geometry2D.triangulate_polygon(poly): out.append(poly[i])
				_tri(st, out, t, k, col, tag)
			"d", "c":
				var n := 20
				for i in n:
					var a := Vector2.from_angle(i * TAU / n)
					var b := Vector2.from_angle((i + 1) * TAU / n)
					if s[0] == "d": _tri(st, [s[1], s[1] + a * s[2], s[1] + b * s[2]], t, k, col, tag)
					else:
						var r0: float = s[2] - s[3] * 0.5
						var r1: float = s[2] + s[3] * 0.5
						_tri(st, [s[1] + a * r0, s[1] + a * r1, s[1] + b * r1, s[1] + a * r0, s[1] + b * r1, s[1] + b * r0], t, k, col, tag)


## Triangles seen from the +Z side, whichever way round they were given.
static func _tri(st: SurfaceTool, p: Array, t: Transform3D, k: float, c: Color, tag: Vector2) -> void:
	for i in range(0, p.size() - 2, 3):
		var cw: bool = (p[i + 1] - p[i]).cross(p[i + 2] - p[i]) < 0.0
		for j in ([i, i + 1, i + 2] if cw else [i, i + 2, i + 1]):
			st.set_color(c)
			st.set_uv2(tag)
			st.set_normal(t.basis.z.normalized())
			st.add_vertex(t * Vector3(p[j].x * k, p[j].y * k, 0.0))


## A drawing on its own, unlit, for cards and boards.
static func picture(list: Array, size: float, c := Color.WHITE) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	add(st, list, Transform3D.IDENTITY, size, c)
	var i := MeshInstance3D.new()
	i.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	i.material_override = m
	i.layers = CardPanel.LAYER
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return i