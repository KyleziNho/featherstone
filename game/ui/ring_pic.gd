class_name RingPic
extends RefCounted
## The real roundabouts of the game from above, as pictures on cards, in the dark while one loads, and in "Which lane?".
## Made by tools/ring_pics.gd. An icon called "rb:<place>" or "rb:<place>-<road in>" is one of these: CardIcon.make draws it.

const DIR := "res://ui/rings/"
const SHADER := "shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, depth_draw_opaque%s;
uniform vec4 col : source_color = vec4(1.0);
uniform sampler2D pic : source_color, filter_linear_mipmap_anisotropic;
uniform float radius = 0.07;
void fragment() {
	vec2 p = abs(UV - 0.5) - 0.5 + radius;
	float d = length(max(p, 0.0)) - radius;
	ALBEDO = texture(pic, UV).rgb * col.rgb;
	ALPHA = col.a * (1.0 - smoothstep(-fwidth(d), fwidth(d), d));
}"
const WAY := Color(0.30, 0.95, 0.55)
const DARK := Color(0.02, 0.05, 0.08)
static var _all := {}
static var _pics := {}
static var _shaders := {}


static func all() -> Dictionary:
	if _all.is_empty() and FileAccess.file_exists(DIR + "rings.json"):
		var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "rings.json"))
		if j is Dictionary: _all = j
	return _all


## What the pictures were made from. Another stamp now: make them again.
static func stamp(place: String) -> String:
	var lanes: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/lanes.json"))
	return (FileAccess.get_md5("res://data/%s.json" % place) + JSON.stringify(lanes.get(place, {}) if lanes is Dictionary else {}, "", true)).md5_text()


static func has(name: String) -> bool: return FileAccess.file_exists(DIR + name + ".webp")


static func picture(name: String) -> Texture2D:
	if not _pics.has(name):
		var i := Image.new()
		if not has(name) or i.load_webp_from_buffer(FileAccess.get_file_as_bytes(DIR + name + ".webp")) != OK: return null
		i.generate_mipmaps()
		_pics[name] = ImageTexture.create_from_image(i)
	return _pics[name]


## in_front: seen through everything, for the sign in the dark.
static func make(name: String, size: float, c := Color.WHITE, order := 4, in_front := false) -> MeshInstance3D:
	var key := ", depth_test_disabled" if in_front else ""
	if not _shaders.has(key):
		_shaders[key] = Shader.new()
		_shaders[key].code = SHADER % key
	var m := ShaderMaterial.new()
	m.shader = _shaders[key]
	m.render_priority = order
	m.set_shader_parameter("pic", picture(name))
	m.set_shader_parameter("col", Color(1, 1, 1, c.a))
	var i := MeshInstance3D.new()
	i.name = "Icon"
	i.mesh = QuadMesh.new()
	i.mesh.size = Vector2.ONE * size
	i.material_override = m
	i.layers = CardPanel.LAYER
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return i


## What is drawn over a picture: an arrow at the way out, and the lane all the way round when it may be told.
static func over(way: Dictionary, size: float, told: bool) -> MeshInstance3D:
	var b := CardIcon.Pen.new()
	var at := func(q: Array) -> Vector2: return Vector2(q[0] - 0.5, 0.5 - q[1])
	if told:
		var pts: Array = way.pts.map(at).filter(func(p): return absf(p.x) < 0.485 and absf(p.y) < 0.485)
		b.c = DARK; b.path(pts, 0.026)
		b.c = WAY; b.path(pts, 0.015)
	var a: Vector2 = at.call(way.out[0])
	var dir: Vector2 = (at.call(way.out[1]) - a).normalized()
	a = a.clamp(Vector2(-0.42, -0.42), Vector2(0.42, 0.42))
	b.c = DARK; b.disc(a, 0.062)
	b.c = Color(1.0, 0.80, 0.22) if not told else WAY; b.disc(a, 0.053)
	b.c = DARK; b.line(a - dir * 0.030, a + dir * 0.008, 0.016); b.head(a + dir * 0.034, dir, 0.045)
	return CardIcon.flat(b, size, 5)
