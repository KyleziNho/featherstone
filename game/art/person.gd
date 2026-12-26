class_name ArtPerson
extends Node3D
## A walker, 1.76 m tall, facing -Z. Legs and arms swing by themselves when it is moved.
const COATS := [Color("#8d2424"), Color("#26406f"), Color("#b98d2c"), Color("#30503a"), Color("#3a3b40"), Color("#7b6a58")]
static var _mat: ShaderMaterial
var _m: MeshInstance3D
var _last := Vector3.INF
var _phase := 0.0
var _amp := 0.0
func _init() -> void:
	name = "Person"; _m = MeshInstance3D.new(); _m.mesh = Art.prop("person"); add_child(_m)
	if _m.mesh == null: var c := CapsuleMesh.new(); c.radius = 0.23; c.height = 1.75; _m.mesh = c; _m.position.y = 0.88; set_process(false); return
	if _mat == null: _mat = ShaderMaterial.new(); _mat.shader = Art.res("shaders/person.gdshader")
	_m.material_override = _mat; _m.visibility_range_end = 220.0; set_coat(COATS[randi() % COATS.size()])
func set_coat(c: Color) -> void: var l := c.srgb_to_linear(); _m.set_instance_shader_parameter(&"coat", Vector3(l.r, l.g, l.b))
func _process(dt: float) -> void:
	var p := global_position; var d := 0.0 if _last == Vector3.INF else p.distance_to(_last); _last = p
	if d > 1.0: return
	_phase = fmod(_phase + d * TAU / 1.45, TAU); _amp = move_toward(_amp, 0.45 if d > dt * 0.2 else 0.0, dt * 2.5)
	_m.set_instance_shader_parameter(&"swing", sin(_phase) * _amp)
