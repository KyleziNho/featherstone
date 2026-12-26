extends Node3D
## Plain gear lever and handbrake, used until the cockpit has its own GearLever and Handbrake.
## Same names, origins and sizes as agreed with ART, so nothing changes when theirs arrives.
const LEN := 0.24
const LAYER := 1 << 18
var lever: Node3D
var brake: Node3D
var _knob: StandardMaterial3D


static func _mat(c: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c; m.roughness = rough; m.metallic = metal
	return m


func _part(mesh: Mesh, at: Vector3, m: Material, parent: Node3D) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = mesh; i.position = at; i.material_override = m; i.layers = LAYER
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(i)
	return i


static func _cyl(bottom: float, top: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = bottom; c.top_radius = top; c.height = h; c.radial_segments = 20; c.rings = 1
	return c


func build(top_gear := 6) -> void:
	var dark := _mat(Color(0.05, 0.05, 0.055), 0.85)
	var steel := _mat(Color(0.7, 0.71, 0.73), 0.25, 0.9)
	lever = Node3D.new(); lever.name = "GearLever"; add_child(lever)
	lever.position = Vector3(0, 0.40, -0.20)
	_part(_cyl(0.052, 0.013, 0.075), Vector3(0, 0.148, 0), dark, lever)
	_part(_cyl(0.007, 0.006, 0.06), Vector3(0, 0.200, 0), steel, lever)
	_part(_cyl(0.013, 0.013, 0.010), Vector3(0, 0.212, 0), steel, lever)     # reverse ring
	var s := SphereMesh.new(); s.radius = 0.024; s.height = 0.052; s.radial_segments = 24; s.rings = 12
	_knob = _mat(Color(0.09, 0.09, 0.10), 0.35)
	_part(s, Vector3(0, LEN, 0), _knob, lever)
	var k := Node3D.new(); k.name = "GearKnob"; k.position.y = LEN; lever.add_child(k)
	var l := Label3D.new()
	l.text = "R 1 3 5\n   2 4 6" if top_gear == 6 else "R 1 3 5\n   2 4  "
	l.font_size = 64; l.pixel_size = 0.00011; l.outline_size = 0; l.shaded = false; l.layers = LAYER
	l.position = Vector3(0, LEN + 0.0268, 0); l.rotation.x = -PI / 2
	lever.add_child(l)
	brake = Node3D.new(); brake.name = "Handbrake"; add_child(brake)
	brake.position = Vector3(0.082, 0.49, 0.11)
	brake.rotation.x = deg_to_rad(12.0)
	var b := _part(_cyl(0.014, 0.017, 0.22), Vector3(0, 0.0, -0.11), dark, brake)
	b.rotation.x = -PI / 2
	_part(_cyl(0.006, 0.006, 0.012), Vector3(0, 0.0, -0.226), steel, brake).rotation.x = -PI / 2
	var g := Node3D.new(); g.name = "GripHandbrake"; g.position = Vector3(0, 0.0, -0.15); brake.add_child(g)


func glow(on: bool) -> void:
	if _knob == null: return
	_knob.emission_enabled = on
	_knob.emission = Color(1.0, 0.55, 0.1)
	_knob.emission_energy_multiplier = 0.8
