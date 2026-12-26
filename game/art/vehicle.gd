class_name ArtVehicle
extends Node3D
## A traffic vehicle. Origin on the ground at its centre, forward -Z. Three detail levels, one material, no extra nodes for lights.
const INFO := {   ## length, width without mirrors, height, wheel radius, distance between axles
	"hatchback": [4.08, 1.76, 1.47, 0.315, 2.55], "saloon": [4.62, 1.80, 1.44, 0.325, 2.78], "suv": [4.42, 1.84, 1.64, 0.355, 2.66],
	"van": [5.30, 1.98, 2.27, 0.345, 3.20], "bus": [10.8, 2.50, 3.02, 0.48, 5.77], "lorry": [7.6, 2.45, 3.50, 0.47, 4.70],
	"celica": [4.42, 1.75, 1.30, 0.307, 2.56]}   ## the learner's car from outside
const LOD_FAR := [22.0, 60.0, 420.0]
static var _mat: ShaderMaterial
static var _meshes := {}
var kind := "hatchback"
var length := 4.08
var width := 1.76
var _parts: Array[MeshInstance3D] = []
var _ind := 0
var _t := 0.0
var _lit := false
var _roll := 0.0

static func mesh(k: String, lod: int) -> Mesh:
	if _meshes.is_empty():
		var ps := Art.res("models/vehicles.glb") as PackedScene; if ps == null: return null
		var n := ps.instantiate()
		for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false): _meshes[str(m.name)] = m.mesh
		n.free()
	if k == "celica" and not _meshes.has("celica_0"):
		if not ResourceLoader.exists("res://art/models/celica_out.glb"): return _meshes.get("saloon_%d" % lod)
		var n := (load("res://art/models/celica_out.glb") as PackedScene).instantiate()
		for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false): _meshes[str(m.name)] = m.mesh
		n.free()
	return _meshes.get("%s_%d" % [k, lod])
static func material() -> ShaderMaterial:
	if _mat == null: _mat = ShaderMaterial.new(); _mat.shader = Art.res("shaders/vehicle.gdshader")
	return _mat

func setup(k: String, colour: Color) -> ArtVehicle:
	kind = k if INFO.has(k) else "hatchback"; length = INFO[kind][0]; width = INFO[kind][1]; name = kind.capitalize()
	for i in 3:
		var me := mesh(kind, i); var mi := MeshInstance3D.new()
		if me == null:
			if i > 0: break
			var b := BoxMesh.new(); b.size = Vector3(width, INFO[kind][2], length); mi.mesh = b; mi.position.y = b.size.y / 2.0; var s := StandardMaterial3D.new(); s.albedo_color = colour; mi.material_override = s; add_child(mi); return self
		mi.mesh = me; mi.material_override = material(); mi.visibility_range_begin = 0.0 if i == 0 else LOD_FAR[i - 1]; mi.visibility_range_end = LOD_FAR[i]
		if i == 2: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; mi.name = "LOD%d" % i; add_child(mi); _parts.append(mi)
	set_colour(colour); return self
func _put(p: StringName, v: Variant) -> void:
	for m in _parts: m.set_instance_shader_parameter(p, v)
func set_colour(c: Color) -> void: _put(&"paint", Vector3(c.srgb_to_linear().r, c.srgb_to_linear().g, c.srgb_to_linear().b))
func set_brake(on: bool) -> void: _put(&"brake", 1.0 if on else 0.0)
func set_reverse(on: bool) -> void: _put(&"reversing", 1.0 if on else 0.0)
func set_headlights(on: bool) -> void: _put(&"headlights", 1.0 if on else 0.0)
## -1 left, 0 off, 1 right, 2 hazards. Blinks by itself.
func set_indicator(dir: int) -> void:
	if dir == _ind: return
	_ind = dir; _t = 0.0; _lit = false; _put(&"ind_left", 0.0); _put(&"ind_right", 0.0)
## Turns the wheels. Call each frame with metres travelled since the last call, and the front wheel angle in radians (right positive).
func roll(metres: float, steer := 0.0) -> void:
	_roll = fmod(_roll + metres / float(INFO[kind][3]), TAU); _put(&"wheel_angle", _roll); _put(&"steer_angle", steer)
func _process(dt: float) -> void:
	if _ind == 0: return
	_t += dt; var on := fmod(_t, 0.72) < 0.38
	if on != _lit: _lit = on; _put(&"ind_left", 1.0 if on and _ind != 1 else 0.0); _put(&"ind_right", 1.0 if on and _ind > 0 else 0.0)
