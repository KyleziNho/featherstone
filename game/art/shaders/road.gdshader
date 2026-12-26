shader_type spatial;
// Worn tarmac. UV = map metres. Wheel tracks and gutter dirt are laid on top by world/scenery.gd (wear.gdshader).
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float slabs = 0.0;   // 1 = footway: paler, with joints and trench repairs
float h21(vec2 p) { p = fract(p * vec2(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x * 7.0); }
float noise(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0)), f.x), f.y); }
uniform float world_uv = 0.0;   // 1 = lies flat and is measured by its place in the world, for meshes without UVs (Art.flat)
void vertex() { if (world_uv > 0.5) { UV = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; TANGENT = vec3(1.0, 0.0, 0.0); BINORMAL = vec3(0.0, 0.0, -1.0); } }
void fragment() {
	vec3 t = texture(albedo_tex, UV * 0.42).rgb;
	float g = dot(t, vec3(0.3, 0.59, 0.11));
	float far = length(fwidth(UV));
	float big = noise(UV * 0.035);
	float mid = noise(UV * 0.21 + 7.0);
	float fine = mix(noise(UV * 1.7), 0.5, clamp(far * 1.2, 0.0, 1.0));
	vec3 c = mix(vec3(g), t, 0.35) * tint * (0.72 + 0.42 * big + 0.22 * mid + 0.14 * fine);
	c *= mix(vec3(1.0), vec3(1.05, 1.0, 0.93), mid);
	ALBEDO = c;
	ROUGHNESS = 0.92 - 0.12 * mid;
	SPECULAR = 0.25;
	NORMAL_MAP = texture(normal_tex, UV * 0.42).rgb;
	NORMAL_MAP_DEPTH = 1.0 - clamp(far * 3.0, 0.0, 0.8);
}
