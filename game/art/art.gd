class_name Art
extends RefCounted
## Everything visual. Each call returns something usable even when a file is missing.
const DIR := "res://art/"
static var _cache := {}
static var _mats := {}
static func res(path: String) -> Resource:
	if not _cache.has(path): _cache[path] = load(DIR + path) if ResourceLoader.exists(DIR + path) else null
	return _cache[path]
static func tex(n: String) -> Texture2D: return res("tex/" + n + ".webp") as Texture2D

## Right-hand-drive cockpit, see cockpit.gd. kind: "automatic", or "celica" for the six-speed manual coupe.
static func cockpit(kind := "automatic") -> Node3D: return ArtCockpit.new(kind)
## kind: hatchback, saloon, suv, van, bus, lorry. Returns an ArtVehicle (set_brake, set_indicator, set_headlights, set_reverse, roll).
static func vehicle(kind: String, colour := Color(0.6, 0.62, 0.65)) -> Node3D: return ArtVehicle.new().setup(kind, colour) if not ArtRider.INFO.has(kind) else rider(kind, colour)
## kind: cyclist, cyclist_hivis, cyclist_unlit, motorbike, motorbike_large. Returns an ArtRider: the ArtVehicle calls, plus glance and set_arm.
static func rider(kind: String, colour := Color(0, 0, 0, 0), seed := -1) -> Node3D: return ArtRider.new().setup(kind, colour, seed)
## [length, width, height, wheel radius, distance between axles] of any vehicle or rider.
static func size(kind: String) -> Array: return ArtRider.INFO.get(kind, ArtVehicle.INFO.get(kind, ArtVehicle.INFO.hatchback))
## A pedestrian that walks when moved.
static func person() -> Node3D: return ArtPerson.new()

## The way to drive, on the road: see park_look.gd.
static func route() -> Node3D: return ArtRoute.new()

## Meshes, so that they can go straight into a MultiMesh. Origin on the ground.
## kind: bareLarge (10 m), bareSmall (6 m), conifer (8 m), evergreen (4.5 m).
static func tree(kind: String) -> Mesh:
	var m := prop(kind)
	if m: return m
	var c := CylinderMesh.new(); c.top_radius = 0.1; c.bottom_radius = 1.5; c.height = 7.0; c.radial_segments = 8; c.rings = 0; c.material = plain(Color(0.25, 0.27, 0.18)); return _raised(c, 3.5)
## 8 m column, arm and lantern towards +X.
static func lamp() -> Mesh:
	var m := prop("lamp")
	if m: return m
	var c := CylinderMesh.new(); c.top_radius = 0.04; c.bottom_radius = 0.08; c.height = 8.0; c.radial_segments = 6; c.material = plain(Color(0.5, 0.52, 0.54)); return _raised(c, 4.0)
## Head, back plate, hoods and post. Lamps go at y 3.05, 2.75, 2.45, z +0.12, facing +Z.
static func signal_head() -> Mesh:
	var m := prop("signal_head")
	if m: return m
	var b := BoxMesh.new(); b.size = Vector3(0.34, 0.98, 0.2); b.material = plain(Color(0.03, 0.03, 0.035)); return _raised(b, 2.75)
## Traffic island bollard, 1 m, blank white face on +Z (0.30 x 0.62 m, centre y 0.66, z 0.10) for a sign.
static func bollard() -> Mesh:
	var m := prop("bollard")
	if m: return m
	var b := BoxMesh.new(); b.size = Vector3(0.35, 1.0, 0.2); b.material = plain(Color(0.85, 0.65, 0.05)); return _raised(b, 0.5)

static func prop(n: String) -> Mesh:
	if not _cache.has("#props"):
		var d := {}; var ps := res("models/props.glb") as PackedScene
		if ps:
			var r := ps.instantiate()
			for m: MeshInstance3D in r.find_children("*", "MeshInstance3D", true, false):
				for i in m.mesh.get_surface_count():
					var s := m.mesh.surface_get_material(i); m.mesh.surface_set_material(i, _prop_material(s.resource_name if s else ""))
				d[str(m.name)] = m.mesh
			r.free()
		_cache["#props"] = d
	return _cache["#props"].get(n)
## House fronts and street furniture from src/street.py, all in one material. Their tint is the MultiMesh custom colour.
static func street(n: String) -> Mesh:
	if not _cache.has("#street"):
		var d := {}; var ps := res("models/street.glb") as PackedScene
		if ps:
			var r := ps.instantiate(); var bits := ShaderMaterial.new(); bits.shader = res("shaders/bits.gdshader")
			for m: MeshInstance3D in r.find_children("*", "MeshInstance3D", true, false): m.mesh.surface_set_material(0, bits); d[str(m.name)] = m.mesh
			r.free()
		_cache["#street"] = d
	return _cache["#street"].get(n)
## A parked car for MultiMesh (custom colour = paint). lod 1 is near, 2 is far.
static func parked_car(kind: String, lod: int) -> Mesh:
	var k := "#%s%d" % [kind, lod]
	if not _cache.has(k):
		var m := ArtVehicle.mesh(kind, lod); if m: m = m.duplicate(); var s := special("vehicle_parked"); m.surface_set_material(0, s)
		_cache[k] = m
	return _cache[k]
## One shared material for a shader in shaders/.
static func special(n: String) -> ShaderMaterial:
	if not _mats.has("#" + n): var s := ShaderMaterial.new(); s.shader = res("shaders/%s.gdshader" % n); _mats["#" + n] = s
	return _mats["#" + n]
static func _prop_material(n: String) -> Material:
	match n:
		"bare", "conifer", "evergreen":
			var s := ShaderMaterial.new(); s.shader = res("shaders/foliage.gdshader"); s.set_shader_parameter("atlas", tex(n)); s.set_shader_parameter("thick", 1.6 if n == "bare" else 3.2); s.set_shader_parameter("saturation", {"bare": 0.55, "conifer": 0.75, "evergreen": 0.6}[n]); s.set_shader_parameter("tint", {"bare": Color(1.02, 0.95, 0.87), "conifer": Color(0.72, 0.76, 0.66), "evergreen": Color(0.74, 0.68, 0.50)}[n]); return s
		"hedgeleaf", "hedgesolid":
			var s := ShaderMaterial.new(); s.shader = res("shaders/foliage.gdshader"); s.set_shader_parameter("atlas", tex("evergreen" if n == "hedgeleaf" else "hedge")); s.set_shader_parameter("saturation", 0.45); s.set_shader_parameter("tint", Color(0.56, 0.53, 0.40) if n == "hedgeleaf" else Color(0.75, 0.68, 0.5)); s.set_shader_parameter("bark_edge", 0.2445 if n == "hedgeleaf" else 2.0); s.set_shader_parameter("bark_tint", Color(0.75, 0.68, 0.5)); return s
		"treeline":
			var s := ShaderMaterial.new(); s.shader = res("shaders/foliage.gdshader"); s.set_shader_parameter("atlas", tex("treeline")); s.set_shader_parameter("saturation", 0.8); s.set_shader_parameter("bark_edge", -1.0); s.set_shader_parameter("thick", 1.4); return s
		"galv": return plain(Color(0.52, 0.54, 0.56), 0.5, 0.4)
		"lampgrey": return plain(Color(0.28, 0.29, 0.31), 0.5)
		"white": return plain(Color(0.88, 0.88, 0.86), 0.5)
		"yellow": return plain(Color(0.90, 0.68, 0.05), 0.5)
		"led": return plain(Color(0.9, 0.9, 0.85), 0.3)
		"black": return plain(Color(0.03, 0.03, 0.034), 0.55)
	return plain(Color(0.5, 0.5, 0.5))
static func plain(c: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var s := StandardMaterial3D.new(); s.albedo_color = c; s.roughness = rough; s.metallic = metal; return s
static func _raised(m: PrimitiveMesh, h: float) -> Mesh:
	var st := SurfaceTool.new(); st.append_from(m, 0, Transform3D(Basis(), Vector3(0, h, 0))); st.set_material(m.material); return st.commit()

## name: road, pavement, grass, kerb, concrete, paint, metal, hedge, wall_red, wall_brown, wall_render, wall_industrial, roof_grey, roof_clay, roof_industrial.
## UV in metres; walls use one unit per window bay (3.2 x 2.7 m). metal and wall_* are tinted by vertex colour.
const LOOK := {   # texture, normal, repeats per unit, tint, saturation, bump, roughness, patchiness, windows
	"road": ["road", "road_n", 0.40, Color(0.80, 0.80, 0.82), 0.5, 1.0, 0.86, 0.30, 0.0], "pavement": ["road", "road_n", 0.55, Color(1.0, 0.98, 0.95), 0.5, 0.8, 0.95, 0.30, 0.0],
	"grass": ["grass", "grass_n", 0.42, Color(0.70, 0.78, 0.60), 0.72, 1.0, 1.0, 0.45, 0.0], "kerb": ["concrete", "concrete_n", 0.6, Color(0.57, 0.565, 0.55), 0.5, 0.6, 0.9, 0.5, 0.0],
	"concrete": ["concrete", "concrete_n", 0.35, Color(0.85, 0.85, 0.83), 0.5, 0.8, 0.9, 0.35, 0.0], "hedge": ["hedge", "", 0.75, Color(0.62, 0.60, 0.48), 0.55, 0.0, 1.0, 0.7, 0.0],
	"wall_red": ["wall_red", "", 1.0, Color(0.9, 0.9, 0.9), 0.85, 0.0, 0.95, 0.12, 1.0], "wall_brown": ["wall_brown", "", 1.0, Color(0.95, 0.95, 0.95), 0.9, 0.0, 0.95, 0.12, 1.0], "wall_render": ["wall_render", "", 1.0, Color(1.0, 0.98, 0.93), 0.9, 0.0, 0.95, 0.10, 1.0],
	"drive": ["concrete", "concrete_n", 0.5, Color(1.75, 1.75, 1.75), 0.4, 0.8, 0.95, 0.5, 0.0], "roof_grey": ["roof_grey", "roof_grey_n", 0.45, Color(0.8, 0.8, 0.82), 0.8, 1.0, 0.85, 0.25, 0.0], "roof_clay": ["roof_clay", "roof_clay_n", 0.45, Color(0.8, 0.8, 0.8), 0.8, 1.0, 0.9, 0.25, 0.0]}
## Coloured road and paving surfaces: the road texture with a tint.
const SURFACE := {"strip": Color(1.30, 0.98, 0.74), "buff": Color(1.52, 1.40, 1.32), "red": Color(1.30, 1.13, 1.10), "paving_brown": Color(1.95, 1.58, 1.42), "soil": Color(0.86, 0.69, 0.50), "bed": Color(0.40, 0.46, 0.27)}
static func material(n: String) -> Material:
	if _mats.has(n): return _mats[n]
	var m: Material; var sh := res("shaders/surface.gdshader") as Shader
	if n in ["road", "pavement", "grass", "paint"] and tex("road") and tex("grass"):
		var g := special("grass" if n == "grass" else "paint") if n in ["grass", "paint"] else ShaderMaterial.new()
		if n in ["road", "pavement"]: g.shader = res("shaders/road.gdshader"); g.set_shader_parameter("tint", Color(1.12, 1.12, 1.13) if n == "road" else Color(1.42, 1.39, 1.33))
		if n != "paint": var b := "grass" if n == "grass" else "road"; g.set_shader_parameter("albedo_tex", tex(b)); g.set_shader_parameter("normal_tex", tex(b + "_n"))
		_mats[n] = g; return g
	if n == "kerb" and res("shaders/route_kerb.gdshader") and tex("concrete"): var k := special("route_kerb"); k.set_shader_parameter("albedo_tex", tex("concrete")); _mats[n] = k; return k
	if SURFACE.has(n) and tex("road"): var b := ShaderMaterial.new(); b.shader = res("shaders/road.gdshader"); b.set_shader_parameter("tint", SURFACE[n]); b.set_shader_parameter("albedo_tex", tex("road")); b.set_shader_parameter("normal_tex", tex("road_n")); _mats[n] = b; return b
	if n == "wall_industrial" and res("shaders/shed.gdshader"): _mats[n] = special("shed"); return _mats[n]
	if LOOK.has(n) and sh and tex(LOOK[n][0]):
		var l: Array = LOOK[n]; var s := ShaderMaterial.new(); s.shader = sh; s.set_shader_parameter("albedo_tex", tex(l[0]))
		if l[1] != "": s.set_shader_parameter("normal_tex", tex(l[1]))
		s.set_shader_parameter("repeat_per_unit", Vector2(l[2], l[2])); s.set_shader_parameter("tint", l[3]); s.set_shader_parameter("saturation", l[4]); s.set_shader_parameter("bump", l[5]); s.set_shader_parameter("rough", l[6]); s.set_shader_parameter("patchy", l[7]); s.set_shader_parameter("windows", l[8]); m = s
	else:
		var p := plain({"road": Color(0.19, 0.195, 0.205), "pavement": Color(0.5, 0.49, 0.47), "grass": Color(0.23, 0.31, 0.14), "kerb": Color(0.62, 0.61, 0.58), "paint": Color(0.86, 0.86, 0.83), "metal": Color.WHITE, "hedge": Color(0.17, 0.2, 0.1), "wall_red": Color(0.5, 0.27, 0.2), "wall_brown": Color(0.45, 0.33, 0.25), "wall_render": Color(0.8, 0.77, 0.7), "wall_industrial": Color(0.60, 0.64, 0.67), "roof_grey": Color(0.27, 0.28, 0.31), "roof_clay": Color(0.42, 0.25, 0.19), "roof_industrial": Color(0.52, 0.54, 0.56)}.get(n, Color(0.55, 0.55, 0.53)), {"metal": 0.5, "paint": 0.65, "wall_industrial": 0.6}.get(n, 0.9))
		p.vertex_color_use_as_albedo = n == "metal" or n.begins_with("wall"); p.vertex_color_is_srgb = true; m = p
	_mats[n] = m; return m

## The same road, pavement, grass or paint for flat meshes without UVs; also kerb, kerb_x and kerb_z (joints along x or z).
static func flat(n: String) -> Material:
	var k := "flat_" + n
	if not _mats.has(k):
		var m: ShaderMaterial
		if n.begins_with("kerb"): m = ShaderMaterial.new(); m.shader = res("shaders/kerb.gdshader"); m.set_shader_parameter("albedo_tex", tex("concrete")); m.set_shader_parameter("run", Vector2(1, 0) if n == "kerb_x" else Vector2(0, 1) if n == "kerb_z" else Vector2.ZERO)
		else: m = (material(n) as ShaderMaterial).duplicate(); m.set_shader_parameter("world_uv", 1.0)
		_mats[k] = m
	return _mats[k]

## Winter daylight: thin bright cloud with a soft low sun a little west of south. Returns a node holding the WorldEnvironment ("Air") and light ("Sun").
const SUN_BEARING := 205.0   ## compass degrees, 0 = north
const SUN_HEIGHT := 23.2     ## where the bright patch sits in the sky picture
static func sky() -> Node3D:
	var n := Node3D.new(); n.name = "Daylight"; var we := WorldEnvironment.new(); we.name = "Air"; var e := Environment.new(); e.background_mode = Environment.BG_SKY; e.sky = Sky.new(); var t := res("sky/overcast.hdr") as Texture2D
	if t: var pm := PanoramaSkyMaterial.new(); pm.panorama = t; e.sky.sky_material = pm; e.sky_rotation = Vector3(0, deg_to_rad(29.53 - SUN_BEARING), 0)
	else: var ps := ProceduralSkyMaterial.new(); ps.sky_top_color = Color(0.55, 0.62, 0.70); ps.sky_horizon_color = Color(0.78, 0.80, 0.82); ps.ground_horizon_color = Color(0.62, 0.64, 0.64); ps.ground_bottom_color = Color(0.3, 0.31, 0.3); e.sky.sky_material = ps
	e.sky.process_mode = Sky.PROCESS_MODE_QUALITY; e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; e.tonemap_mode = Environment.TONE_MAPPER_AGX; e.tonemap_exposure = 1.0
	e.fog_enabled = true; e.fog_mode = Environment.FOG_MODE_DEPTH; e.fog_depth_begin = 160.0; e.fog_depth_end = 900.0; e.fog_light_color = Color(0.74, 0.76, 0.78); e.fog_sky_affect = 0.0; we.environment = e; n.add_child(we)
	var s := DirectionalLight3D.new(); s.name = "Sun"; s.rotation_degrees = Vector3(-SUN_HEIGHT, 180.0 - SUN_BEARING, 0); s.light_energy = 1.1; s.light_color = Color(1.0, 0.94, 0.85); s.light_angular_distance = 0.0
	s.shadow_enabled = true; s.shadow_opacity = 0.85; s.shadow_bias = 0.05; s.shadow_normal_bias = 1.6; s.shadow_blur = 1.6; s.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS; s.directional_shadow_split_1 = 0.05; s.directional_shadow_split_2 = 0.16; s.directional_shadow_split_3 = 0.42; s.directional_shadow_max_distance = 110.0; s.directional_shadow_fade_start = 0.8; n.add_child(s); return n
