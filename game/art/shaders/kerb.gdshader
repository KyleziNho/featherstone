shader_type spatial;
// Kerb stones for the practice places: concrete with a joint about every 0.9 m, a worn pale top edge and dirt at the foot. Placed by the world, so any mesh will do.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 run = vec2(0.0);     // which way the stones lie: (1, 0) along x, (0, 1) along z, (0, 0) no joints
varying vec3 wp;
varying vec3 wn;
float h21(vec2 p) { p = fract(p * vec2(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x * 7.0); }
float noise(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0)), f.x), f.y); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = normalize(MODEL_NORMAL_MATRIX * NORMAL); }
void fragment() {
	vec2 u = wn.y > 0.5 ? wp.xz : vec2(wp.x + wp.z, wp.y);
	float g = dot(texture(albedo_tex, u * 0.6).rgb, vec3(0.3, 0.59, 0.11));
	float s = dot(wp.xz, run) / 0.915;
	float w = max(fwidth(s), 0.002);
	float stone = h21(vec2(floor(s), 3.0));
	vec3 c = vec3(g) * vec3(1.25, 1.23, 1.17) * (0.88 + 0.22 * stone) * (0.85 + 0.3 * noise(u * 0.9));
	float joint = 1.0 - smoothstep(0.007, 0.007 + w, abs(fract(s + 0.5) - 0.5));
	c *= 1.0 - 0.5 * joint * step(0.5, run.x + run.y) * clamp(1.0 - w * 12.0, 0.0, 1.0);
	c *= mix(0.62, 1.0, smoothstep(-0.01, 0.07, wp.y));
	c *= 1.0 + 0.20 * smoothstep(0.085, 0.108, wp.y) * step(abs(wn.y), 0.5);
	ALBEDO = c;
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;
}
