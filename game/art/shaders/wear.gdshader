shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled;
// Darkens the tarmac below it: a thin see-through coat, because multiply blending differs between renderers. COLOR.r = 0 lane, 1 gutter; COLOR.a = strength. UV = metres (across, along).
float h21(vec2 p) { p = fract(p * vec2(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x * 7.0); }
float noise(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0)), f.x), f.y); }
void fragment() {
	float far = length(fwidth(UV));
	float near = COLOR.a * (1.0 - smoothstep(70.0, 125.0, -VERTEX.z));
	vec3 c = vec3(1.0);
	if (COLOR.r < 0.5) {
		float x = UV.x + 0.10 * (noise(vec2(UV.y * 0.05, 3.0)) - 0.5);
		float tracks = exp(-pow((abs(x) - 0.74) / 0.24, 2.0));
		float oil = exp(-pow(x / 0.30, 2.0)) * smoothstep(0.35, 0.8, noise(vec2(UV.x * 1.5, UV.y * 0.25)));
		c -= vec3(0.20, 0.20, 0.19) * tracks * (0.65 + 0.6 * noise(vec2(UV.x * 3.0, UV.y * 0.35)));
		c -= vec3(0.17, 0.175, 0.18) * oil;
		// repairs: darker, newer tarmac in long rectangles with a sealed edge
		float b = floor(UV.y / 27.0);
		float r = h21(vec2(b, 5.0));
		if (r > 0.52) {
			vec2 o = vec2(mix(-0.75, 0.75, h21(vec2(b, 9.0))), (b + mix(0.3, 0.7, h21(vec2(b, 2.0)))) * 27.0);
			vec2 s = vec2(mix(0.32, 0.72, h21(vec2(b, 7.0))), mix(0.7, 6.5, pow(h21(vec2(b, 4.0)), 2.0)));
			vec2 e = s - abs(UV - o);
			float d = min(e.x, e.y);
			float a = max(far, 0.01);
			c *= 1.0 - 0.27 * smoothstep(-a, a, d);
			c *= 1.0 - 0.30 * (1.0 - smoothstep(0.03, 0.03 + a, abs(d))) * clamp(1.0 - far * 6.0, 0.0, 1.0);
		}
	} else {
		float edge = clamp(1.0 - UV.x / 0.55, 0.0, 1.0);
		float n = noise(vec2(UV.x * 5.0, UV.y * 0.7));
		c = mix(c, vec3(0.62, 0.54, 0.43), edge * (0.45 + 0.75 * n));
		float leaf = smoothstep(0.72, 0.80, noise(UV * 13.0)) * edge * clamp(1.0 - far * 9.0, 0.0, 1.0);
		c = mix(c, vec3(0.55, 0.36, 0.20), leaf * smoothstep(0.4, 0.7, noise(vec2(3.0, UV.y * 0.09))));
	}
	float dark = 1.0 - min(c.r, min(c.g, c.b));
	ALBEDO = COLOR.r < 0.5 ? vec3(0.030, 0.031, 0.034) : mix(vec3(0.050, 0.040, 0.028), vec3(0.085, 0.045, 0.018), clamp((c.r - c.b) * 1.5, 0.0, 1.0));
	ALPHA = clamp(dark * near, 0.0, 0.8);
}
