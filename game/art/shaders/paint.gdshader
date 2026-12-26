shader_type spatial;
// Road markings: off-white, scuffed in places but always readable (never more than about a third worn away).
float h21(vec2 p) { p = fract(p * vec2(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x * 7.0); }
float noise(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0)), f.x), f.y); }
uniform float world_uv = 0.0;
void vertex() { if (world_uv > 0.5) { UV = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; } }
void fragment() {
	float far = clamp(length(fwidth(UV)) * 5.0, 0.0, 1.0);
	float area = noise(UV * 0.06 + 11.0);
	float chip = noise(UV * 9.0) * 0.6 + noise(UV * 23.0) * 0.4;
	float worn = mix(smoothstep(0.62 - 0.12 * area, 0.80 - 0.12 * area, chip), 0.12, far) * 0.5;
	ALBEDO = mix(vec3(0.66, 0.655, 0.62) * (0.88 + 0.12 * noise(UV * 1.3)), vec3(0.13, 0.13, 0.135), worn);
	ROUGHNESS = 0.75;
	SPECULAR = 0.3;
}
