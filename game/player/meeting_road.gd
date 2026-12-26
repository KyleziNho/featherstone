class_name MeetingRoad
extends ParkingLot
## A made-up 30 mph road with a long row of parked cars and a right turn after it. It is NOT a copy
## of any real place. The road stays; plan_for() makes a new row, gaps and cars for every go.
## Road frame: s = metres along the road (Godot -z), x = + right of the centre line.
## The learner drives towards + s, on the left (x below 0).

const HALF_W := 3.0                ## half the road: 6 m, so one car fits past the parked ones, not two
const TURN := 212.0                ## middle of the side road on the right
const SIDE_HALF := 2.75
const LEARNER_X := -1.5
const HOLD := 12.0                 ## metres from the first parked car to the "decide" band. Advice, not a rule
const KINDS := ["clear", "close", "waits", "starts", "committed", "flash", "theirs", "hidden", "turn"]
const COLOURS := [Color(0.82, 0.83, 0.82), Color(0.10, 0.24, 0.42), Color(0.42, 0.09, 0.11), Color(0.12, 0.12, 0.13), Color(0.45, 0.47, 0.50), Color(0.16, 0.30, 0.22), Color(0.70, 0.68, 0.60)]
const SIZE := {"hatchback": Vector2(4.08, 1.76), "saloon": Vector2(4.62, 1.80), "suv": Vector2(4.42, 1.84), "van": Vector2(5.30, 1.98)}

static var bare := false           ## tests: no pictures, only shapes
var _row: Node3D


## Everything random about one go. blocks: [from, to] of each unbroken line of parked cars.
static func plan_for(kind: String, p_seed: int) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = p_seed * 31 + KINDS.find(kind) * 7919
	var long: Vector2 = {"clear": Vector2(55, 90), "close": Vector2(55, 65), "waits": Vector2(60, 88), "starts": Vector2(62, 95), "committed": Vector2(76, 98), "flash": Vector2(60, 90), "theirs": Vector2(58, 84), "hidden": Vector2(55, 65), "turn": Vector2(55, 60)}[kind]
	var L := r.randf_range(long.x, long.y)
	var gaps := 2 if L > 86.0 and r.randf() < 0.6 else 1
	var end := r.randf_range(150.0, 167.0)
	var from := end - L
	var gap := r.randf_range(22.0, 25.0)
	var share := (L - gaps * gap) / (gaps + 1)
	var p := {"kind": kind, "seed": p_seed, "side": 1 if kind == "theirs" else -1, "blocks": [], "cars": [], "drivers": []}
	var s := from
	for i in gaps + 1:
		var stop := s + share * (r.randf_range(0.88, 1.12) if i < gaps else 2.0)
		if i == gaps: stop = end
		var a := s
		p.blocks.append(Vector2(a, a))
		while true:
			var k: String = ["hatchback", "hatchback", "saloon", "suv", "van"][r.randi() % 5]
			var z: Vector2 = SIZE[k]
			if s + z.x > stop + 1.0 and s > a: break
			p.cars.append({"s": s + z.x * 0.5, "x": p.side * (HALF_W - r.randf_range(0.14, 0.26) - z.y * 0.5), "kind": k, "colour": COLOURS[r.randi() % COLOURS.size()], "size": z})
			s += z.x
			p.blocks[-1] = Vector2(a, s)
			s += r.randf_range(0.8, 1.5)
		s = p.blocks[-1].y + gap
	from = p.blocks[0].x
	end = p.blocks[-1].y
	p.spawn = from - r.randf_range(68.0, 80.0) - Feel.HALF_LENGTH
	# The other drivers. wait = standing at first. See MeetingCoach._cue for what sets them off.
	var one := {"kind": ["hatchback", "saloon", "suv", "van"][r.randi() % 4], "colour": COLOURS[r.randi() % COLOURS.size()], "s": end + r.randf_range(17.0, 36.0), "cruise": r.randf_range(8.5, 11.0), "patience": r.randf_range(11.0, 14.0)}
	p.spare = r.randf_range(3.0, 9.0)          # metres the learner has in hand when something changes
	p.beat = r.randf_range(0.8, 2.6)           # seconds, the same for someone standing still
	p.moves = true
	match kind:
		"clear":
			# Sometimes a car that has gone by long before it matters.
			if r.randf() < 0.5:
				one.s = from + r.randf_range(-12.0, 4.0)
				p.drivers = [one]
		"close":
			one.s = end + r.randf_range(38.0, 58.0)
			p.drivers = [one]
		"hidden":
			one.s = end + r.randf_range(38.0, 52.0)
			one.kind = "van"
			var two := one.duplicate()
			two.kind = ["hatchback", "saloon"][r.randi() % 2]
			two.colour = COLOURS[r.randi() % COLOURS.size()]
			two.s = one.s + r.randf_range(15.0, 24.0)
			p.drivers = [one, two]
		"flash":
			p.moves = r.randf() < 0.45
			p.drivers = [one]
		"theirs":
			p.moves = r.randf() < 0.4          # a driver who does not wait their turn
			p.drivers = [one]
		"committed":
			# Mostly with a gap still to come; sometimes in the last stretch, with none.
			p.block = 0 if r.randf() < 0.7 else gaps
			p.part = r.randf_range(0.2, 0.6) if p.block == 0 else r.randf_range(0.0, 0.25)
			one.s = end + r.randf_range(16.0, 20.0)
			p.drivers = [one]
		"turn":
			p.moves = r.randf() < 0.75
			one.s = TURN + (r.randf_range(44.0, 78.0) if p.moves else 125.0)
			p.drivers = [one]
		_: p.drivers = [one]
	return p


func load_scene(_name: String) -> void:
	_ground()
	if bare:
		_slab(-40, -40, 60, 400, 0.0, 0.3, null)
		_light()
		ready_to_drive.emit()
		return
	var tar := _mat(Color(0.36, 0.36, 0.37), 0.35, 1.0)
	tar.uv1_triplanar = true
	tar.uv1_world_triplanar = true
	tar.uv1_scale = Vector3.ONE * 0.25
	var kerb := _mat(Color(0.62, 0.61, 0.58))
	var path := _mat(Color(0.47, 0.46, 0.44))
	var white := _mat(Color(0.93, 0.93, 0.91))
	var far := 400.0
	var r := 4.0                    # corner radius of the side road
	_slab(-HALF_W, -40, HALF_W, far, 0.0, 0.3, tar)
	_slab(HALF_W, TURN - SIDE_HALF, 90, TURN + SIDE_HALF, 0.0, 0.3, tar)
	# Kerbs and pavements: left all the way, right broken by the side road.
	_slab(-HALF_W - 0.14, -40, -HALF_W, far, 0.11, 0.4, kerb)
	_slab(-HALF_W - 2.2, -40, -HALF_W - 0.14, far, 0.12, 0.4, path)
	for q in [[-40.0, TURN - SIDE_HALF - r], [TURN + SIDE_HALF + r, far]]:
		_slab(HALF_W, q[0], HALF_W + 0.14, q[1], 0.11, 0.4, kerb)
		_slab(HALF_W + 0.14, q[0], HALF_W + 2.2, q[1], 0.12, 0.4, path)
	for d in [-1.0, 1.0]:
		var e: float = TURN + d * SIDE_HALF
		var a := minf(e, e + d * 0.14)
		_slab(HALF_W + r, a, 90, a + 0.14, 0.11, 0.4, kerb)
		a = minf(e + d * 0.14, e + d * 2.2)
		_slab(HALF_W + r, a, 90, a + 2.06, 0.12, 0.4, path)
		_corner(Vector2(HALF_W, e), d, r, tar, kerb, path)
	# Centre line, 4 m dash and 2 m gap, broken at the junction. Give-way lines for the side road.
	var s := -40.0
	while s < far - 6.0:
		if s + 4.0 < TURN - 4.0 or s > TURN + 4.0: _slab(-0.05, s, 0.05, s + 4.0, 0.008, 0.008, white, false)
		s += 6.0
	for i in 4:
		for x in [HALF_W + 0.3, HALF_W + 0.8]: _slab(x, TURN - SIDE_HALF + 0.1 + i * 0.65, x + 0.2, TURN - SIDE_HALF + 0.5 + i * 0.65, 0.008, 0.008, white, false)
	for i in 14: _slab(HALF_W + 6.0 + i * 6.0, TURN - 0.05, HALF_W + 10.0 + i * 6.0, TURN + 0.05, 0.008, 0.008, white, false)
	_scenery()
	_light()
	ready_to_drive.emit()


## A rounded kerb corner between the road (x = c.x) and the side road (s = c.y), d = +1 far side, -1 near side.
func _corner(c: Vector2, d: float, r: float, tar: Material, kerb: Material, path: Material) -> void:
	var y0 := minf(c.y, c.y + d * r)
	_slab(c.x, y0, c.x + r, y0 + r, 0.0, 0.3, tar)
	var o := Vector2(c.x + r, c.y + d * r)          # middle of the arc
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 8
	for i in n:
		var a := _arc(o, d, r, float(i) / n)
		var b := _arc(o, d, r, float(i + 1) / n)
		for v in [a, b, o]:
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(v.x, 0.12, -v.y))
		var mid := (a + b) * 0.5
		var k := BoxMesh.new()
		k.size = Vector3(a.distance_to(b) + 0.02, 0.4, 0.14)
		var m := MeshInstance3D.new()
		m.mesh = k
		m.material_override = kerb
		var t := b - a
		m.transform = Transform3D(Basis(Vector3.UP, atan2(t.y, t.x)), Vector3(mid.x, -0.09, -mid.y))
		add_child(m)
		m.create_convex_collision()
	var f := MeshInstance3D.new()
	f.mesh = st.commit()
	f.material_override = path
	add_child(f)
	f.create_trimesh_collision()


static func _arc(o: Vector2, d: float, r: float, k: float) -> Vector2:
	var a := k * PI * 0.5
	return o + Vector2(-cos(a), -d * sin(a)) * r


func _scenery() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var trees: Array[Transform3D] = []
	var lamps: Array[Transform3D] = []
	for i in 74:
		var p := Vector3((HALF_W + rng.randf_range(9.0, 45.0)) * (1.0 if i % 2 else -1.0), 0, -rng.randf_range(-40, 390))
		if p.x > 0.0 and absf(-p.z - TURN) < 14.0: continue
		trees.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.1)), p))
	for i in 11:
		var s := -20.0 + i * 38.0
		if absf(s - TURN) < 8.0: continue
		var left := i % 2 == 0
		lamps.append(Transform3D(Basis(Vector3.UP, 0.0 if left else PI), Vector3((-HALF_W - 1.9) if left else (HALF_W + 1.9), 0.1, -s)))
	for d in [[Art.tree("bareLarge"), trees], [Art.lamp(), lamps]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = d[0]
		mm.instance_count = d[1].size()
		for i in d[1].size(): mm.set_instance_transform(i, d[1][i])
		var n := MultiMeshInstance3D.new()
		n.multimesh = mm
		add_child(n)
	# Low garden hedges, so there is something to judge speed and distance by.
	var green := _mat(Color(0.17, 0.27, 0.12), 0.5, 6.0)
	for i in 26:
		var s := -36.0 + i * 16.0
		_slab(-HALF_W - 3.4, s, -HALF_W - 2.6, s + 12.5, 0.95, 1.0, green, false)
		if s + 12.5 < TURN - 16.0 or s > TURN + 16.0: _slab(HALF_W + 2.6, s, HALF_W + 3.4, s + 12.5, 0.95, 1.0, green, false)


## Puts out the parked cars for one go.
func lay(p: Dictionary) -> void:
	if _row:
		remove_child(_row)
		_row.queue_free()
	_row = Node3D.new()
	add_child(_row)
	for c in p.cars:
		var b := vehicle(c.kind, c.colour, false)
		b.transform = place(c.x, c.s, 0.0 if p.side < 0 else PI)      # before it joins the scene, or it stands at 0, 0 for one tick
		_row.add_child(b)


## A solid car. moving = one that drives.
static func vehicle(kind: String, colour: Color, moving: bool) -> PhysicsBody3D:
	var body: PhysicsBody3D = AnimatableBody3D.new() if moving else StaticBody3D.new()
	if moving: (body as AnimatableBody3D).sync_to_physics = false
	body.collision_layer = 4
	body.collision_mask = 0
	var z: Vector2 = SIZE[kind]
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = Vector3(z.y, 1.3, z.x)
	c.shape = s
	c.position.y = 0.85
	body.add_child(c)
	if not bare:
		var a: Node3D = Art.vehicle(kind, colour)
		a.name = "Art"
		body.add_child(a)
	return body


## turn: radians to the right of straight up the road.
static func place(x: float, s: float, turn := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -turn), Vector3(x, 0, -s))


func spawn(_id := "") -> Transform3D:
	return place(LEARNER_X, 10.0)
