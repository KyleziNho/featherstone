class_name DriveWorld
extends Node3D
## Builds one exported place (game/data/<scene>.json + .bin + -signs.png) and answers questions about it.
## Map x east, y north -> Godot x, -z. Meshes come in 150 m cells so the far side of the map is culled.

signal ready_to_drive

const LAYER_GROUND := 1
## Fallback looks, used until the art folder has a material of that name: colour, roughness, metres per texture repeat.
const LOOKS := {
	"road": [Color(0.19, 0.195, 0.205), 0.92], "pavement": [Color(0.50, 0.49, 0.47), 0.95], "grass": [Color(0.23, 0.31, 0.14), 1.0],
	"kerb": [Color(0.62, 0.61, 0.58), 0.9], "concrete": [Color(0.55, 0.55, 0.53), 0.9], "paint": [Color(0.90, 0.90, 0.87), 0.7],
	"metal": [Color.WHITE, 0.55], "hedge": [Color(0.17, 0.21, 0.10), 1.0], "wall_red": [Color(0.52, 0.27, 0.20), 0.95],
	"wall_brown": [Color(0.45, 0.33, 0.25), 0.95], "wall_render": [Color(0.80, 0.77, 0.70), 0.95], "wall_industrial": [Color(0.60, 0.64, 0.67), 0.7],
	"roof_grey": [Color(0.27, 0.28, 0.31), 0.9], "roof_clay": [Color(0.42, 0.25, 0.19), 0.9], "roof_industrial": [Color(0.52, 0.54, 0.56), 0.7],
}
const SOLID_WALLS := ["wall_red", "wall_brown", "wall_render", "wall_industrial", "hedge"]
const GROUND := ["road", "pavement", "grass", "kerb", "concrete"]
const LIGHTS := {"red": [1, 0, 0], "redamber": [1, 1, 0], "green": [0, 0, 1], "amber": [0, 1, 0]}

var data := {}
var scene := ""
var traffic: Node3D
var people: Node3D
var track: Node                   ## where the learner is on the route
var route_line: DriveLine
var clock := 0.0                  ## drives the traffic lights
var _solids: StaticBody3D
var _ray := PhysicsRayQueryParameters3D.new()
var _lens: MultiMesh
var _lens_state := {}
var _tar := {}                    ## 10 m grid of tarmac outline edges
var _box: Array = []
var _middles := {}
var _ground := PackedInt32Array()
var _art: Script
var bin := PackedByteArray()      ## unpacked mesh and traffic buffers, let go once everything is built
static var _seen := {}            ## parsed scenes, so going back to one is quick


func load_scene(want: String) -> void:
	scene = want
	var base := "res://data/" + want
	if not FileAccess.file_exists(base + ".json"):
		push_error("No exported scene called " + want)
		return
	data = JSON.parse_string(FileAccess.get_file_as_string(base + ".json"))
	if ResourceLoader.exists("res://art/art.gd"): _art = load("res://art/art.gd")
	_index_middles()
	_meshes(base)
	_middles.clear()
	_index_tarmac()
	_solid_things()
	_lamps()
	_trees()
	_signal_heads()
	_sky()
	if data.has("testCentre"):
		var tc := TestCentre.new()
		add_child(tc)
		tc.build(self, data.testCentre)
	if ResourceLoader.exists("res://traffic/traffic.gd"):
		traffic = load("res://traffic/traffic.gd").new()
		traffic.name = "Traffic"
		add_child(traffic)
		traffic.setup(self)
	bin = PackedByteArray()
	if data.has("route"):
		route_line = DriveLine.from_points(data.paths[0].P, data.route.v)
		route_line.gives = data.route.gives
		route_line.stops = data.route.stops
		people = DrivePeople.new()
		add_child(people)
		people.setup(self)
		traffic.people = people
		track = RouteTrack.new()
		add_child(track)
		track.setup(self)
	var extra: GDScript = load("res://world/scenery.gd") if ResourceLoader.exists("res://world/scenery.gd") else null
	if extra and extra.can_instantiate():
		var sc: Node3D = extra.new()
		add_child(sc)
		sc.build(self)
	ready_to_drive.emit.call_deferred()


# --- Questions ------------------------------------------------------------

static func to3(x: float, y: float, h := 0.0) -> Vector3: return Vector3(x, h, -y)
static func pose(x: float, y: float, h: float, dir: float) -> Transform3D: return Transform3D(Basis(Vector3.UP, -dir), Vector3(x, h, -y))


## id is "from>to", an arm id, or any spawn name. Empty gives the first one.
func spawn(id: String) -> Transform3D:
	var list: Array = data.get("spawns", [])
	for s in list:
		if s.id == id: return pose(s.x, s.y, s.h, s.dir)
	for s in list:
		if id != "" and str(s.id).begins_with(id + ">"): return pose(s.x, s.y, s.h, s.dir)
	if list.is_empty(): return Transform3D.IDENTITY
	return pose(list[0].x, list[0].y, list[0].h, list[0].dir)


## A place on the route, s metres from the start.
func spawn_at(s: float) -> Transform3D:
	var p := route_line.at(s)
	return pose(p.x, p.y, p.z, route_line.dir(s))


## Tell the world the car was moved (start, retry). Traffic and people start afresh.
func car_moved(s := -1.0) -> void:
	if traffic: traffic.clear_all(); traffic._tick = 0
	if people: people.reset()
	if track: track.jump(s)


## Everything the examiner needs this tick, see coach/INPUTS.md.
func coach_frame(car: Node3D) -> Dictionary:
	return track.coach_frame(car) if track else {}


func height_at(p: Vector3) -> float:
	if not is_inside_tree(): return 0.0
	_ray.from = p + Vector3.UP * 1.2
	_ray.to = p + Vector3.DOWN * 12.0
	_ray.collision_mask = LAYER_GROUND
	if _solids: _ray.exclude = [_solids.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	return hit.position.y if hit else ground_at(p.x, -p.z)


## Ground surface at a map point, metres above the test centre yard. Roads on bridges are above this.
## Heights come from the Environment Agency survey (see tools/terrain.mjs); one plane per 25 m triangle.
func ground_at(x: float, y: float) -> float:
	if not data.has("ground"): return 0.0
	var g: Dictionary = data.ground
	var n := int(g.n)
	if _ground.is_empty(): _ground = PackedInt32Array(g.cm)
	var u := clampf((x - float(g.min)) / float(g.step), 0.0, n - 1.001)
	var v := clampf((y - float(g.min)) / float(g.step), 0.0, n - 1.001)
	var a := int(v) * n + int(u)
	u -= floorf(u); v -= floorf(v)
	if u + v <= 1.0: return (_ground[a] * (1.0 - u - v) + _ground[a + 1] * u + _ground[a + n] * v) * 0.01
	return (_ground[a + n + 1] * (u + v - 1.0) + _ground[a + n] * (1.0 - u) + _ground[a + 1] * (1.0 - v)) * 0.01


## Uphill is positive: metres of climb per metre driven, on the ground surface, for a car heading dir (0.05 = 5 %).
func slope_at(x: float, y: float, dir: float) -> float:
	return (ground_at(x + sin(dir) * 3.0, y + cos(dir) * 3.0) - ground_at(x - sin(dir) * 3.0, y - cos(dir) * 3.0)) / 6.0


func path_of(id: String) -> Dictionary:
	for p in data.get("paths", []):
		if "%s>%s" % [p.from, p.to] == id: return p
	return {}


## Is this map point on tarmac? Works on the real outline, so kerb checks agree with what you see.
func on_tarmac(x: float, y: float, h := -999.0) -> bool:
	if h - ground_at(x, y) > 0.3: return true       # ramps and bridges have walls instead
	var inside := false
	for e in _tar.get(floori(y / 10.0), []):
		if (e[1] > y) != (e[3] > y) and x < (e[2] - e[0]) * (y - e[1]) / (e[3] - e[1]) + e[0]: inside = not inside
	return inside


## The road nearest a map point: {name, limit, lanes, oneway, ring, over (m outside its edge), dir, side}
func road_at(x: float, y: float, h := 0.0) -> Dictionary:
	var best := {}
	var bd := 25.0
	var p := Vector2(x, y)
	for i in _box.size():
		var b: Rect2 = _box[i]
		if not b.has_point(p): continue
		var r: Dictionary = data.roads[i]
		var P: Array = r.pts
		for k in range(1, P.size()):
			var a := Vector2(P[k - 1][0], P[k - 1][1])
			var c := Vector2(P[k][0], P[k][1])
			var q := Geometry2D.get_closest_point_to_segment(p, a, c)
			var d := q.distance_to(p) - float(r.half)
			if d < bd and absf(float(P[k][2]) - h) < 2.5:
				bd = d
				best = {"name": r.name, "limit": int(r.limit), "lanes": int(r.lanes), "oneway": r.oneway, "ring": r.ring, "over": d, "dir": atan2(c.x - a.x, c.y - a.y), "side": signf((c - a).cross(p - a)), "off": q.distance_to(p), "service": r.service}
	return best


## red, redamber, green or amber
func signal_state(id: Variant) -> String:
	for s in data.get("signals", []):
		if str(s.id) == str(id): return _state(s)
	return "green"

func _state(s: Dictionary) -> String:
	var c: Dictionary = data.signalCycle
	if s.phase == "P": # crossing on its own: mostly green, each one at its own time
		var x: Dictionary = c.crossing
		var u := fposmod(clock + float(hash(str(s.id)) % 40), float(x.period))
		return "green" if u < x.green[1] else "amber" if u < x.amber[1] else "redamber" if u >= x.redAmber[0] else "red"
	var t := fposmod(clock + (0.0 if s.phase == "A" else float(c.offsetB)), float(c.period))
	if t >= c.green[0] and t < c.green[1]: return "green"
	if t >= c.amber[0] and t < c.amber[1]: return "amber"
	# Red with amber shows just before green, as on UK lights.
	return "redamber" if t < c.green[0] else "red"


# --- Building -------------------------------------------------------------

func material(n: String) -> Material:
	if _art and _art.has_method("material"):
		var m: Variant = _art.call("material", n)
		if m is Material: return m
	var l: Array = LOOKS.get(n, [Color(1, 0, 1), 0.9])
	var s := StandardMaterial3D.new()
	s.albedo_color = l[0]
	s.roughness = l[1]
	s.vertex_color_use_as_albedo = n == "metal" or n.begins_with("wall")
	s.vertex_color_is_srgb = true
	return s


func _sign_material(base: String) -> Material:
	var tex: Texture2D
	if ResourceLoader.exists(base + "-signs.png"): tex = load(base + "-signs.png")
	if tex == null:
		var img := Image.load_from_file(base + "-signs.png")
		img.generate_mipmaps()
		tex = ImageTexture.create_from_image(img)
	var s := StandardMaterial3D.new()
	s.albedo_texture = tex
	s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	s.alpha_scissor_threshold = 0.5
	s.roughness = 0.6
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	# Real signs are retroreflective, so keep them readable against the sky.
	s.emission_enabled = true
	s.emission_texture = tex
	s.emission_energy_multiplier = 0.25
	return s


## Scene buffers are gzipped on disk. An older plain .bin still loads.
static func read_bin(base: String) -> PackedByteArray:
	if FileAccess.file_exists(base + ".bin.gz"):
		return FileAccess.get_file_as_bytes(base + ".bin.gz").decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
	return FileAccess.get_file_as_bytes(base + ".bin")


func _meshes(base: String) -> void:
	bin = read_bin(base)
	var mats := {}
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	ground.collision_layer = LAYER_GROUND
	ground.collision_mask = 0
	add_child(ground)
	_solids = StaticBody3D.new()
	_solids.name = "Solids"
	_solids.collision_layer = LAYER_GROUND
	_solids.collision_mask = 0
	_solids.add_to_group("solid")
	add_child(_solids)
	for p in data.mesh.parts:
		var nv := int(p.nv)
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = bin.slice(int(p.p), int(p.p) + nv * 12).to_vector3_array()
		a[Mesh.ARRAY_NORMAL] = bin.slice(int(p.n), int(p.n) + nv * 12).to_vector3_array()
		if p.u >= 0: a[Mesh.ARRAY_TEX_UV] = bin.slice(int(p.u), int(p.u) + nv * 8).to_vector2_array()
		else: # flat ground: textured by map position
			var at: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var uv := PackedVector2Array()
			uv.resize(nv)
			for k in nv: uv[k] = Vector2(at[k].x, at[k].z)
			a[Mesh.ARRAY_TEX_UV] = uv
		if p.c >= 0: a[Mesh.ARRAY_COLOR] = bin.slice(int(p.c), int(p.c) + nv * 16).to_color_array()
		a[Mesh.ARRAY_INDEX] = bin.slice(int(p.i), int(p.i) + int(p.ni) * 4).to_int32_array()
		if p.mat == "grass": _sink_strays(a)
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		var n: String = p.mat
		if not mats.has(n): mats[n] = _sign_material(base) if n == "sign" else material(n)
		m.surface_set_material(0, mats[n])
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.name = "%s_%d_%d" % [n, p.cell[0], p.cell[1]]
		var flat := n in ["road", "pavement", "grass", "paint", "kerb"]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if flat else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if n in ["paint", "kerb", "metal", "sign"]: mi.visibility_range_end = 380.0
		add_child(mi)
		if n in GROUND or n in SOLID_WALLS:
			var cs := CollisionShape3D.new()
			var tri := m.create_trimesh_shape()
			if tri == null: continue
			cs.shape = tri
			cs.name = "c_" + str(mi.name)
			(ground if n in GROUND else _solids).add_child(cs)


## A few long stray triangles from the export lie across the road, 10 cm up (Bee Lane, 3024 to 3072 m on rio-10).
## They look like grass on the tarmac and feel like a kerb. Only long grass triangles that cover the practice route itself
## count. They sink to just under the tarmac, not away, because a bit of each may be the only ground there.
func _sink_strays(mesh: Array) -> void:
	var v: PackedVector3Array = mesh[Mesh.ARRAY_VERTEX]
	var tris: PackedInt32Array = mesh[Mesh.ARRAY_INDEX]
	var stray := {}
	for i in range(0, tris.size(), 3):
		var a := v[tris[i]]
		var b := v[tris[i + 1]]
		var c := v[tris[i + 2]]
		var x0 := minf(a.x, minf(b.x, c.x))
		var x1 := maxf(a.x, maxf(b.x, c.x))
		var z0 := minf(a.z, minf(b.z, c.z))
		var z1 := maxf(a.z, maxf(b.z, c.z))
		if x1 - x0 < 15.0 and z1 - z0 < 15.0: continue
		for gx in range(floori(x0 / 20.0), floori(x1 / 20.0) + 1):
			for gz in range(floori(z0 / 20.0), floori(z1 / 20.0) + 1):
				for q in _middles.get(Vector2i(gx, gz), []):
					if not stray.has(i) and Geometry2D.point_is_inside_triangle(Vector2(q.x, q.z), Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)):
						if absf(Plane(a, b, c).project(q).y - q.y) < 0.3: stray[i] = true
	if stray.is_empty(): return
	for i in stray:
		for k in 3:
			var o := tris[i + k]
			tris[i + k] = v.size()
			v.append(v[o] + Vector3.DOWN * 0.14)
			for part in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_COLOR]:
				if mesh[part] != null:
					var row = mesh[part]
					row.append(row[o])
					mesh[part] = row
	mesh[Mesh.ARRAY_VERTEX] = v
	mesh[Mesh.ARRAY_INDEX] = tris


## The practice route, and both sides of the car, by 20 m square.
func _index_middles() -> void:
	if not data.has("route"): return
	var l := DriveLine.from_points(data.paths[0].P, data.route.v)
	for i in int(l.L * 5.0):                 # every 20 cm: one of them is only 25 cm wide here
		var u := i * 0.2
		var p := l.at(u)
		var d := l.dir(u)
		for side in [0.0, -1.2, 1.2]:
			var q := to3(p.x + cos(d) * side, p.y - sin(d) * side, p.z)
			var key := Vector2i(floori(q.x / 20.0), floori(q.z / 20.0))
			if not _middles.has(key): _middles[key] = []
			_middles[key].append(q)

func _index_tarmac() -> void:
	for r in data.tarmac:
		for i in r.size():
			var a: Array = r[i]
			var b: Array = r[(i + 1) % r.size()]
			for k in range(floori(minf(a[1], b[1]) / 10.0), floori(maxf(a[1], b[1]) / 10.0) + 1):
				if not _tar.has(k): _tar[k] = []
				_tar[k].append([float(a[0]), float(a[1]), float(b[0]), float(b[1])])
	for r in data.roads:
		var b := Rect2(r.pts[0][0], r.pts[0][1], 0, 0)
		for p in r.pts: b = b.expand(Vector2(p[0], p[1]))
		_box.append(b.grow(float(r.half) + 25.0))


func _solid_things() -> void:
	var shapes := {}
	for s in data.solids:
		if not shapes.has(s[2]):
			var c := CylinderShape3D.new()
			c.radius = s[2]
			c.height = 3.0
			shapes[s[2]] = c
		var cs := CollisionShape3D.new()
		cs.shape = shapes[s[2]]
		cs.position = to3(s[0], s[1], ground_at(s[0], s[1]) + 1.5)
		_solids.add_child(cs)


## Same mesh many times, one MultiMesh per 200 m square so they can be culled.
func scatter(mesh: Mesh, poses: Array, reach := 0.0, shadow := true) -> void:
	var cells := {}
	for t in poses:
		var k := Vector2i(floori(t.origin.x / 200.0), floori(t.origin.z / 200.0))
		if not cells.has(k): cells[k] = []
		cells[k].append(t)
	for k in cells:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = cells[k].size()
		for i in cells[k].size(): mm.set_instance_transform(i, cells[k][i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.visibility_range_end = reach
		if not shadow: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


func _lamps() -> void:
	if data.lamps.is_empty(): return
	var poses := []
	for l in data.lamps: poses.append(pose(l.x, l.y, l.h, l.dir))
	if _art_things("lamp", poses): return
	var st := SurfaceTool.new()
	var pole := CylinderMesh.new()
	pole.top_radius = 0.045; pole.bottom_radius = 0.085; pole.height = 7.0; pole.radial_segments = 6; pole.rings = 0
	var arm := BoxMesh.new()
	arm.size = Vector3(1.3, 0.06, 0.06)
	var head := BoxMesh.new()
	head.size = Vector3(0.62, 0.09, 0.24)
	st.append_from(pole, 0, Transform3D(Basis(), Vector3(0, 3.5, 0)))
	st.append_from(arm, 0, Transform3D(Basis(), Vector3(0.6, 7.0, 0)))
	st.append_from(head, 0, Transform3D(Basis(), Vector3(1.4, 7.0, 0)))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.45, 0.48, 0.50)
	m.roughness = 0.6
	st.set_material(m)
	scatter(st.commit(), poses, 380.0)


## Uses the art folder's model if there is one. Returns false if not.
func _art_things(kind: String, poses: Array, reach := 420.0) -> bool:
	if _art == null: return false
	var fn := "tree" if kind != "lamp" else "lamp"
	if not _art.has_method(fn): return false
	var n: Variant = _art.call(fn, kind) if fn == "tree" else _art.call(fn)
	if n is Mesh:
		scatter(n, poses, reach)
		return true
	if not (n is Node3D): return false
	var found := false
	for c in ([n] + n.find_children("*", "MeshInstance3D", true, false)):
		if not (c is MeshInstance3D) or c.mesh == null: continue
		var local := Transform3D.IDENTITY
		var q: Node = c
		while q != n and q is Node3D:
			local = q.transform * local
			q = q.get_parent()
		var mesh: Mesh = c.mesh
		if c.material_override or c.get_surface_override_material_count() and c.get_surface_override_material(0):
			mesh = mesh.duplicate()
			for i in mesh.get_surface_count():
				var o: Material = c.get_active_material(i)
				if o: mesh.surface_set_material(i, o)
		scatter(mesh, poses.map(func(t): return t * local), reach)
		found = true
	n.free()
	return found


func _trees() -> void:
	var by := {}
	for t in data.trees:
		if not by.has(t.kind): by[t.kind] = []
		by[t.kind].append(Transform3D(Basis(Vector3.UP, t.r).scaled(Vector3.ONE * float(t.s)), to3(t.x, t.y, t.h)))
	for k in by:
		if _art_things(k, by[k]): continue
		var bare: bool = str(k).begins_with("bare")
		var st := SurfaceTool.new()
		var trunk := CylinderMesh.new()
		trunk.height = 3.0; trunk.top_radius = 0.12; trunk.bottom_radius = 0.2; trunk.radial_segments = 6; trunk.rings = 0
		st.append_from(trunk, 0, Transform3D(Basis(), Vector3(0, 1.5, 0)))
		var top := CylinderMesh.new()
		top.height = 5.0; top.top_radius = 1.0 if bare else 0.05; top.bottom_radius = 1.6; top.radial_segments = 8; top.rings = 0
		st.append_from(top, 0, Transform3D(Basis(), Vector3(0, 5.0, 0)))
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.36, 0.31, 0.26) if bare else Color(0.16, 0.25, 0.13)
		st.set_material(m)
		scatter(st.commit(), by[k], 420.0)


func _signal_heads() -> void:
	var heads := []
	for s in data.signals:
		for h in s.heads: heads.append([s, pose(h[0], h[1], h[2], h[3])])
	if heads.is_empty(): return
	scatter(Art.signal_head(), heads.map(func(h): return h[1]), 300.0)
	var lens := CylinderMesh.new()
	lens.top_radius = 0.105; lens.bottom_radius = 0.105; lens.height = 0.03; lens.radial_segments = 14; lens.rings = 0
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.vertex_color_use_as_albedo = true
	lens.material = lm
	_lens = MultiMesh.new()
	_lens.transform_format = MultiMesh.TRANSFORM_3D
	_lens.use_colors = true
	_lens.mesh = lens
	_lens.instance_count = heads.size() * 3
	for i in heads.size():
		for k in 3: # the driver reads the side facing back along the road (+Z of the pose)
			_lens.set_instance_transform(i * 3 + k, heads[i][1] * Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, 3.05 - k * 0.3, 0.12)))
		if not _lens_state.has(heads[i][0].id): _lens_state[heads[i][0].id] = {"s": heads[i][0], "at": [], "now": ""}
		_lens_state[heads[i][0].id].at.append(i * 3)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _lens
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_lights()


func _lights() -> void:
	const ON := [Color(1.0, 0.08, 0.05), Color(1.0, 0.62, 0.05), Color(0.1, 0.95, 0.45)]
	for id in _lens_state:
		var l: Dictionary = _lens_state[id]
		var now := _state(l.s)
		if now == l.now: continue
		l.now = now
		for at in l.at:
			for k in 3: _lens.set_instance_color(at + k, ON[k] if LIGHTS[now][k] else ON[k] * 0.09)


func _physics_process(dt: float) -> void:
	clock += dt
	if _lens and Engine.get_physics_frames() % 9 == 0: _lights()


func _sky() -> void:
	if _art:
		for fn in ["sky", "lighting", "environment"]:
			if _art.has_method(fn):
				var n: Variant = _art.call(fn)
				if n is Node: add_child(n)
				elif n is Environment:
					var we := WorldEnvironment.new()
					we.environment = n
					add_child(we)
				if n: return
	if get_viewport().find_world_3d().environment: return
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.36, 0.52, 0.72)
	sm.sky_horizon_color = Color(0.74, 0.79, 0.83)
	sm.ground_horizon_color = Color(0.62, 0.65, 0.66)
	sm.ground_bottom_color = Color(0.3, 0.32, 0.3)
	env.sky.sky_material = sm
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 220.0
	env.fog_depth_end = 700.0
	env.fog_light_color = Color(0.74, 0.79, 0.83)
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34, -140, 0)
	sun.light_energy = 1.25
	sun.light_color = Color(1.0, 0.95, 0.87)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 90.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(sun)
