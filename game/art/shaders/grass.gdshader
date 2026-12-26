shader_type spatial;
// Verges, lawns and fields. UV = map metres (x, -north). land: red = open country, from world/scenery.gd.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D land : filter_linear, repeat_disable, hint_default_black;
uniform float land_size = 4200.0;
float h21(vec2 p) { p = fract(p * vec2(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x * 7.0); }
float noise(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0)), f.x), f.y); }
// Fields: skewed rows of blocks, the same sums as field_of() in world/scenery.gd
uniform float world_uv = 0.0;   // 1 = lies flat and is measured by its place in the world, for meshes without UVs (Art.flat)
void vertex() { if (world_uv > 0.5) { UV = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; TANGENT = vec3(1.0, 0.0, 0.0); BINORMAL = vec3(0.0, 0.0, -1.0); } }
void fragment() {
	float far = length(fwidth(UV));
	vec3 t = texture(albedo_tex, UV * 0.42).rgb;
	t = mix(vec3(dot(t, vec3(0.3, 0.59, 0.11))), t, 0.8);
	float big = noise(UV * 0.045);
	float mid = noise(UV * 0.31 + 5.0);
	vec3 lawn = t * vec3(0.43, 0.66, 0.40) * (0.75 + 0.35 * big + 0.25 * mid);
	lawn = mix(lawn, t * vec3(0.52, 0.50, 0.36), 0.55 * smoothstep(0.78, 1.0, mid * 0.6 + big * 0.5));
	float open = smoothstep(0.35, 0.65, texture(land, UV / land_size + 0.5).r);
	if (open > 0.0) {
		vec2 q = vec2(UV.x * 0.940 + UV.y * 0.342, -UV.x * 0.342 + UV.y * 0.940);
		q += vec2(sin(q.y * 0.011) * 14.0, sin(q.x * 0.009) * 16.0);
		float row = floor(q.y / 150.0);
		float col = floor(q.x / 210.0 + fract(row * 0.37));
		float kind = fract(sin(row * 12.9898 + col * 78.233) * 43758.5453);
		float line = 0.5 + 0.5 * sin(q.y * 8.4);
		line = mix(line, 0.5, clamp(far * 2.2, 0.0, 1.0));
		float tram = smoothstep(0.90, 0.96, abs(fract(q.y / 12.0) * 2.0 - 1.0)) * clamp(1.0 - far * 1.2, 0.0, 1.0);
		vec3 f = t * vec3(0.42, 0.66, 0.36) * (0.8 + 0.4 * big);                                               // pasture
		if (kind < 0.22) f = vec3(0.115, 0.082, 0.056) * (0.65 + 0.45 * line + 0.35 * mid);                   // ploughed
		else if (kind < 0.48) f = mix(vec3(0.105, 0.085, 0.055), vec3(0.085, 0.150, 0.045), 0.45 + 0.35 * line + 0.2 * big) * (0.85 + 0.3 * mid) * (1.0 - 0.35 * tram); // young wheat
		else if (kind < 0.60) f = vec3(0.26, 0.205, 0.115) * (0.65 + 0.3 * line + 0.35 * mid);                // stubble
		else if (kind < 0.80) f *= vec3(1.12, 1.02, 0.85);
		lawn = mix(lawn, f, open);
	}
	ALBEDO = lawn;
	ROUGHNESS = 1.0;
	SPECULAR = 0.08;
	NORMAL_MAP = texture(normal_tex, UV * 0.42).rgb;
	NORMAL_MAP_DEPTH = 1.0 - clamp(far * 3.0, 0.0, 1.0);
}
