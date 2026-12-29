shader_type spatial;
// Concrete kerb stones, 0.915 m long. UV = metres along the kerb, then up the face (0 to 0.115) and over the top (to 0.245).
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
float h21(vec2 p) { p = fract(p * vec2(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x * 7.0); }
float noise(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0)), f.x), f.y); }
void fragment() {
	float g = dot(texture(albedo_tex, UV * 0.9).rgb, vec3(0.3, 0.59, 0.11));
	float far = fwidth(UV.x);
	float stone = h21(vec2(floor(UV.x / 0.915), 3.0));
	vec3 c = vec3(0.30, 0.293, 0.272) * (0.72 + 0.5 * clamp(g * 3.0, 0.0, 1.0)) * (0.88 + 0.22 * mix(stone, 0.5, clamp(far * 0.8, 0.0, 1.0)));
	c *= 0.80 + 0.30 * noise(UV * vec2(0.35, 2.0));
	float low = 1.0 - smoothstep(0.0, 0.075, UV.y);      // road dirt and tyre scuffs at the foot
	c = mix(c, vec3(0.085, 0.080, 0.070), low * (0.35 + 0.45 * noise(vec2(UV.x * 1.7, 9.0))));
	float j = abs(fract(UV.x / 0.915) - 0.5) * 0.915;    // 0.4575 at a joint
	c *= 1.0 - 0.55 * smoothstep(0.4575 - 0.006 - far, 0.4575 - 0.003, j) * clamp(1.0 - far * 14.0, 0.0, 1.0);
	ALBEDO = c;
	ROUGHNESS = 0.93;
	SPECULAR = 0.2;
}
