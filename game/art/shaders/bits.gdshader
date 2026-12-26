shader_type spatial;
// Every small thing from models/street.glb. COLOR.a * 8 = surface (see src/street.py); the instance's custom colour is its tint.
float h21(vec2 p) { p = fract(p * vec2(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x * 7.0); }
float noise(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0)), f.x), f.y); }
varying flat vec4 tint;
varying flat float part;
varying vec3 wp;
varying vec3 wn;
void vertex() {
	tint = INSTANCE_CUSTOM;
	part = floor(COLOR.a * 8.0 + 0.5);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec3 c = COLOR.rgb;
	ROUGHNESS = 0.8;
	SPECULAR = 0.3;
	if (part == 1.0) { c = tint.rgb; ROUGHNESS = 0.45; }
	else if (part == 2.0) {
		vec2 u = vec2(abs(wn.x) > abs(wn.z) ? wp.z : wp.x, wp.y);
		float row = floor(u.y / 0.075);
		vec2 b = vec2(u.x / 0.225 + 0.5 * mod(row, 2.0), u.y / 0.075);
		vec2 f = fract(b);
		vec2 w = fwidth(vec2(u.x / 0.225, u.y / 0.075));
		float fade = clamp(1.0 - max(w.x, w.y) * 1.6, 0.0, 1.0);
		float m = max(1.0 - smoothstep(0.0, 0.09 + w.y, min(f.y, 1.0 - f.y) * 2.0 - 0.06), 1.0 - smoothstep(0.0, 0.04 + w.x, min(f.x, 1.0 - f.x) * 2.0 - 0.02));
		c = tint.rgb * mix(1.0, 0.84 + 0.32 * h21(vec2(floor(b.x), row)), fade);
		c = mix(c, vec3(0.33, 0.28, 0.23), mix(0.22, m * 0.8, fade));
		c *= 0.55;
		ROUGHNESS = 0.95;
	}
	else if (part == 3.0) { ROUGHNESS = 0.06; SPECULAR = 0.8; }
	else if (part == 4.0) {
		float x = (abs(wn.x) > abs(wn.z) ? wp.z : wp.x) / 0.14;
		float fw = fwidth(x);
		float fade = clamp(1.0 - fw * 1.8, 0.0, 1.0);
		c *= mix(0.92, (0.75 + 0.5 * h21(vec2(floor(x), 1.0))) * mix(1.0, 0.35, 1.0 - smoothstep(0.02, 0.10 + fw, min(fract(x), 1.0 - fract(x)))), fade) * tint.rgb * 2.0;
		ROUGHNESS = 0.95;
	}
	else if (part == 5.0) { METALLIC = 0.6; ROUGHNESS = 0.45; }
	ALBEDO = c;
}
