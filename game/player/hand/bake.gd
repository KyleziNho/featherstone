extends SceneTree
## Makes the glove meshes. Run after changing the shape or the bones in hand_model.gd:
##   Godot --headless --xr-mode off --path game -s res://player/hand/bake.gd            (about a minute)
##   Godot --headless --xr-mode off --path game -s res://player/hand/bake.gd -- solve   (prints joint angles)
## The right hand is one smooth solid (rounded cones melted together), turned into triangles, then
## tied to the bones. The left hand is its mirror. Vertex data for glove.gdshader:
##   UV = x, y and UV2.x = z of the flat right hand, COLOR.r = shade in the folds.

const CELL := 0.0052
const LOW := Vector3(-0.045, -0.105, -0.108)
const HIGH := Vector3(0.062, 0.172, 0.076)

var cones := []            # per digit: [a, b, ra, rb, centre, reach]
var palm := []
var webs := []
var vs := PackedVector3Array()


func _initialize() -> void:
	_shape()
	if OS.get_cmdline_user_args().has("solve"): _solve()
	else: _bake()
	quit()


static func cone(a: Vector3, b: Vector3, ra: float, rb: float) -> Array:
	return [a, b, ra, rb]


func _shape() -> void:
	var thick := [Vector4(.0112, .0102, .0094, .0080), Vector4(.0113, .0104, .0096, .0082), Vector4(.0108, .0098, .0090, .0078), Vector4(.0096, .0086, .0079, .0070), Vector4(.0150, .0124, .0116, .0092)]
	for f in 5:
		var t := HandModel.digit(f)
		var l := HandModel.THUMB_BONES if f == 4 else HandModel.BONES[f]
		var y := 0.0
		var parts := []
		for j in 3:
			var to: float = y - l[j]
			parts.append(cone(t * Vector3(0, y, 0), t * Vector3(0, to, 0), thick[f][j], thick[f][j + 1]))
			y = to
		cones.append(parts)
	# Palm: one cone to each knuckle, the ball of the thumb, the heel, and a pad under the fingers.
	var k := HandModel.KNUCKLE
	palm = [cone(Vector3(.027, .094, -.017), k[0] + Vector3(0, .002, .001), .0145, .0120), cone(Vector3(.028, .096, -.006), k[1], .0150, .0120),
		cone(Vector3(.027, .096, .006), k[2], .0150, .0116), cone(Vector3(.025, .092, .017), k[3], .0145, .0105),
		cone(Vector3(.021, .078, -.018), Vector3(.0150, .050, -.033), .0165, .0130),
		cone(Vector3(.020, .080, .020), Vector3(.0235, .036, .030), .0145, .0100),
		cone(Vector3(.0285, .019, -.026), Vector3(.0270, .027, .025), .0105, .0095),
		cone(Vector3(.026, .100, -.0095), Vector3(.026, .150, -.0125), .0185, .0215), cone(Vector3(.026, .100, .0095), Vector3(.026, .150, .0125), .0185, .0215)]
	for i in 3:
		var a := HandModel.digit(i) * Vector3(0, -0.006, 0)
		var b := HandModel.digit(i + 1) * Vector3(0, -0.006, 0)
		webs.append(cone(a, b, .0072, .0072))


static func smin(a: float, b: float, k: float) -> float:
	var h := maxf(k - absf(a - b), 0.0) / k
	return minf(a, b) - h * h * k * 0.25


## Distance to a cone with round ends.
static func dist(p: Vector3, c: Array) -> float:
	var a: Vector3 = c[0]
	var ba: Vector3 = c[1] - a
	var h := clampf((p - a).dot(ba) / ba.length_squared(), 0.0, 1.0)
	return (p - a - ba * h).length() - lerpf(c[2], c[3], h)


func finger(p: Vector3, f: int) -> float:
	var c: Array = cones[f]
	return minf(minf(dist(p, c[0]), dist(p, c[1])), dist(p, c[2]))


func hand(p: Vector3) -> float:
	var d := 1.0
	for c in palm.slice(0, 7): d = smin(d, dist(p, c), .016)
	d = smin(d, minf(minf(dist(p, webs[0]), dist(p, webs[1])), dist(p, webs[2])), .008)
	var f := 1.0
	for i in 4: f = smin(f, finger(p, i), .0015)
	d = smin(d, f, .008)
	d = smin(d, finger(p, 4), .014)
	return d


func solid(p: Vector3) -> float:
	var d := hand(p) if p.y < 0.135 else 1.0
	if p.y > 0.07:
		var w := smin(dist(p, palm[7]), dist(p, palm[8]), .02)
		w = smax(w, p.y - .138, .012)                    # end of the cuff
		w = smin(w, _band(p), .004)                      # strap round the wrist
		d = smin(d, w, .012)
		var arm := Vector3(p.x - .026, 0.0, p.z - clampf(p.z, -.0115, .0115)).length() - .0160
		d = smin(d, smax(arm, p.y - .157, .014), .006)   # a dark sleeve coming out of it
	return d


static func smax(a: float, b: float, k: float) -> float: return -smin(-a, -b, k)


func _band(p: Vector3) -> float:
	var w := smin(dist(p, palm[7]), dist(p, palm[8]), .02) - .0022
	return smax(w, absf(p.y - .112) - .0065, .003)


func slope(p: Vector3) -> Vector3:
	var e := .0004
	return Vector3(solid(p + Vector3(e, 0, 0)) - solid(p - Vector3(e, 0, 0)), solid(p + Vector3(0, e, 0)) - solid(p - Vector3(0, e, 0)), solid(p + Vector3(0, 0, e)) - solid(p - Vector3(0, 0, e))) / (2.0 * e)


func _bake() -> void:
	var t0 := Time.get_ticks_msec()
	var n := Vector3i(((HIGH - LOW) / CELL).ceil()) + Vector3i.ONE
	var g := PackedFloat32Array()
	g.resize(n.x * n.y * n.z)
	var at := func(i: int, j: int, k: int) -> int: return (i * n.y + j) * n.z + k
	for i in n.x: for j in n.y: for k in n.z:
		g[(i * n.y + j) * n.z + k] = solid(LOW + Vector3(i, j, k) * CELL)
	print("field ", n, " ", Time.get_ticks_msec() - t0, " ms")
	# Surface nets: one point in each cell the skin passes through.
	var id := {}
	for i in n.x - 1: for j in n.y - 1: for k in n.z - 1:
		var sum := Vector3.ZERO
		var count := 0
		for e in 12:
			var ax := e / 4
			var a := Vector3i.ZERO
			a[(ax + 1) % 3] = e & 1
			a[(ax + 2) % 3] = (e >> 1) & 1
			var b := a
			b[ax] = 1
			var x: float = g[at.call(i + a.x, j + a.y, k + a.z)]
			var y: float = g[at.call(i + b.x, j + b.y, k + b.z)]
			if (x < 0.0) != (y < 0.0):
				sum += Vector3(a).lerp(Vector3(b), x / (x - y))
				count += 1
		if count:
			id[Vector3i(i, j, k)] = vs.size()
			vs.append(LOW + (Vector3(i, j, k) + sum / count) * CELL)
	var quads := []
	for c: Vector3i in id:
		for ax in 3:
			var u := (ax + 1) % 3
			var v := (ax + 2) % 3
			if c[u] == 0 or c[v] == 0: continue
			var d := c
			d[ax] += 1
			if (g[at.call(c.x, c.y, c.z)] < 0.0) == (g[at.call(d.x, d.y, d.z)] < 0.0): continue
			var q := [c, c, c, c]
			q[1][u] -= 1
			q[2][u] -= 1
			q[2][v] -= 1
			q[3][v] -= 1
			quads.append(q.map(func(z): return id[z]))
	# Even the points out along the skin, then pull them back on to it.
	var next := []
	next.resize(vs.size())
	for i in vs.size(): next[i] = {}
	for q in quads:
		for i in 4:
			next[q[i]][q[(i + 1) % 4]] = 1
			next[q[i]][q[(i + 3) % 4]] = 1
	for turn in 6:
		var to := vs.duplicate()
		for i in vs.size():
			var m := Vector3.ZERO
			for o in next[i]: m += vs[o]
			var p: Vector3 = vs[i].lerp(m / next[i].size(), 0.5 if turn < 5 else 0.0)
			for s in 2:
				var gr := slope(p)
				p -= gr * solid(p) / maxf(gr.length_squared(), 0.2)
			to[i] = p
		vs = to
	var ns := PackedVector3Array()
	for p in vs: ns.append(slope(p).normalized())
	var ix := PackedInt32Array()
	for q in quads:
		var s: int = 0 if vs[q[0]].distance_to(vs[q[2]]) < vs[q[1]].distance_to(vs[q[3]]) else 1
		for tri in [[q[s], q[s + 1], q[s + 2]], [q[s], q[s + 2], q[(s + 3) % 4]]]:
			var face := (vs[tri[1]] - vs[tri[0]]).cross(vs[tri[2]] - vs[tri[0]])
			if face.dot(ns[tri[0]] + ns[tri[1]] + ns[tri[2]]) > 0.0: tri.reverse()       # Godot's front is clockwise
			ix.append_array(tri)
	print("points ", vs.size(), " triangles ", ix.size() / 3)
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for i in vs.size():
		var p := vs[i]
		uv.append(Vector2(p.x, p.y))
		uv2.append(Vector2(p.z, 0.0))
		var shade := 0.0
		for s in 4: shade += maxf(0.0, (s + 1) * .004 - solid(p + ns[i] * (s + 1) * .004)) / ((s + 1) * .004) * 0.5
		col.append(Color(clampf(1.0 - shade * 0.7, 0.0, 1.0), 0, 0))
		var w := _weights(p)
		for s in 4:
			bones.append(w[s][1])
			weights.append(w[s][0])
	for side in 2:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		var px := -1.0 if side == 0 else 1.0
		var v2 := vs.duplicate()
		var n2 := ns.duplicate()
		var i2 := ix.duplicate()
		if side == 0:
			for i in v2.size():
				v2[i].x *= -1.0
				n2[i].x *= -1.0
			i2.reverse()
		a[Mesh.ARRAY_VERTEX] = v2; a[Mesh.ARRAY_NORMAL] = n2; a[Mesh.ARRAY_INDEX] = i2
		a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_TEX_UV2] = uv2; a[Mesh.ARRAY_COLOR] = col
		a[Mesh.ARRAY_BONES] = bones; a[Mesh.ARRAY_WEIGHTS] = weights
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.resource_name = "glove"
		print(ResourceSaver.save(m, "res://player/hand/glove_%s.res" % ("left" if side == 0 else "right"), ResourceSaver.FLAG_COMPRESS))
	print("done ", Time.get_ticks_msec() - t0, " ms")


## The four bones that move this point most: [[weight, bone], ...].
func _weights(p: Vector3) -> Array:
	var w := {}
	var near := []
	var least := 1.0
	for f in 5:
		near.append(finger(p, f))
		least = minf(least, near[f])
	var total := 0.0
	var share := []
	for f in 5:
		share.append(exp(-(near[f] - least) / .0018))
		total += share[f]
	for f in 5:
		var s: float = share[f] / total
		var q := HandModel.digit(f).affine_inverse() * p
		var l := HandModel.THUMB_BONES if f == 4 else HandModel.BONES[f]
		var in0 := smoothstep(-.011, .013, -q.y)
		if f == 4:
			var body := 1.0
			for c in palm.slice(0, 4): body = minf(body, dist(p, c))
			in0 = smoothstep(-.012, .034, -q.y) * smoothstep(-.006, .008, body - near[4])
		var in1 := smoothstep(l.x - .0085, l.x + .0085, -q.y)
		var in2 := smoothstep(l.x + l.y - .0075, l.x + l.y + .0075, -q.y)
		var b := 1 + f * 3
		w[0] = w.get(0, 0.0) + s * (1.0 - in0)
		w[b] = s * in0 * (1.0 - in1)
		w[b + 1] = s * in0 * in1 * (1.0 - in2)
		w[b + 2] = s * in0 * in1 * in2
	var l := []
	for b in w: l.append([w[b], b])
	l.sort_custom(func(x, y): return x[0] > y[0])
	l = l.slice(0, 4)
	var sum: float = l[0][0] + l[1][0] + l[2][0] + l[3][0]
	for e in l: e[0] /= sum
	return l


# ---- closing the fingers round things ----

## The rim of a steering wheel, seen from the right hand holding it at three o'clock.
static func rim(p: Vector3) -> float:
	var q := Vector2(p.x + .178, p.z)
	return Vector2((q.length() - .178) / .0152, p.y / .0178).length() * .0165 - .0165


## The head of the gear lever under a palm, as cockpit.gd places it.
static func knob(p: Vector3) -> float:
	var d := (p - Vector3(-.030, -.003, 0)).abs() - Vector3(.036, .025, .023) + Vector3.ONE * .015
	return d.max(Vector3.ZERO).length() + minf(maxf(d.x, maxf(d.y, d.z)), 0.0) - .015


func _solve() -> void:
	var point := HandModel.SHUT[1].duplicate()
	var folded := []
	var m := HandModel.digit(1)
	for j in 3:
		if j > 0: m = m * Transform3D(Basis.IDENTITY, Vector3(0, -HandModel.BONES[1][j - 1], 0))
		m = m * Transform3D(Basis(HandModel.turn(point, 1, j)), Vector3.ZERO)
		folded.append(cone(m.origin, m * Vector3(0, -HandModel.BONES[1][j], 0), cones[1][j][2], cones[1][j][3]))
	var other := func(p: Vector3) -> float: return minf(dist(p, folded[0]), minf(dist(p, folded[1]), dist(p, folded[2])))
	print("middle finger ", folded)
	_thumb(point, other, (folded[1][0] + folded[1][1]) * 0.5 + Vector3(-.008, .016, -.004))
	print("point ", point)
	for what in ["rim", "knob"]:
		var now := []
		for f in 5: for j in 3: now.append(snappedf(_gap(HandModel.SHUT[2 if what == "rim" else 3], f, j, rim if what == "rim" else knob) * 1000.0, 0.1))
		print(what, " as shipped, gaps in mm ", now)
	for what in ["rim", "knob"]:
		var thing: Callable = rim if what == "rim" else knob
		var a := HandModel.SHUT[2 if what == "rim" else 3].duplicate()
		for f in 4:
			for j in 3: a[f * 4 + 1 + j] = 0.0
			for j in 3:
				var most: float = [70.0 if f < 3 else 8.0, 100.0, 48.0][j]     # a little finger bends late, not at its tip
				if what == "knob": most = [35.0, 75.0, 40.0][j]
				while a[f * 4 + 1 + j] < most and _gap(a, f, j, thing) > -.0004: a[f * 4 + 1 + j] += 1.0
		var goal := Vector3(-.012, .026, -.058) if what == "rim" else Vector3(-.036, .004, -.034)
		_thumb(a, thing, goal)
		var gaps := []
		for f in 5: for j in 3: gaps.append(snappedf(_gap(a, f, j, thing) * 1000.0, 0.1))
		print(what, " ", a, "\n gaps in mm ", gaps)


## Lay the thumb on the thing, near `goal`. Tries small changes and keeps the good ones.
func _thumb(a: PackedFloat32Array, thing: Callable, goal: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var low := [-25.0, -45.0, -15.0, 0.0, 0.0]
	var high := [25.0, 45.0, 50.0, 50.0, 60.0]
	var best := 1e9
	for n in 6000:
		var b := a.duplicate()
		for i in 5: b[16 + i] = clampf(roundf(b[16 + i] + rng.randfn() * lerpf(15.0, 2.0, n / 6000.0)), low[i], high[i])
		var cost := 0.0
		for j in 3:
			var g := _gap(b, 4, j, thing) * 1000.0
			cost += (g * g * 6.0 if g < 0.0 else (0.0 if j == 0 else g * g * 0.5))
		var t := HandModel.digit(4) * Transform3D(Basis(HandModel.turn(b, 4, 0)), Vector3.ZERO)
		for j in [1, 2]: t = t * Transform3D(Basis(HandModel.turn(b, 4, j)), Vector3(0, -HandModel.THUMB_BONES[j - 1], 0))
		cost += (t * Vector3(0, -HandModel.THUMB_BONES.z, 0) - goal).length_squared() * 2e5
		cost += (b[16] * b[16] + b[17] * b[17]) * .02 + pow(b[20] - b[19], 2.0) * .02
		if cost < best:
			best = cost
			for i in 5: a[16 + i] = b[16 + i]
	print("thumb cost ", snappedf(best, 0.1))


## Space between one finger bone and the thing it closes on.
func _gap(a: PackedFloat32Array, f: int, j: int, thing: Callable) -> float:
	var t := HandModel.digit(f)
	var l := HandModel.THUMB_BONES if f == 4 else HandModel.BONES[f]
	for i in j + 1:
		if i > 0: t = t * Transform3D(Basis.IDENTITY, Vector3(0, -l[i - 1], 0))
		t = t * Transform3D(Basis(HandModel.turn(a, f, i)), Vector3.ZERO)
	var c: Array = cones[f][j]
	var least := 1.0
	for s in range(0 if j == 0 else 3, 9):        # the near end belongs to the joint before
		var x := s / 8.0
		least = minf(least, thing.call(t * Vector3(0, -l[j] * x, 0)) - lerpf(c[2], c[3], x))
	return least
