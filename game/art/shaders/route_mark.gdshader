shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// Shapes that go with the route, on the ground: 0 = bay softly lit, 1 = outline of the parked car, 2 = stopping line, 3 = a line or kerb to keep beside.
uniform int kind = 0;
uniform vec2 half_size = vec2(1.0, 2.0);
uniform float strength = 1.0;
uniform float good = 0.0;
varying vec2 m;
void vertex() { m = VERTEX.xz; }
float box(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r; }
void fragment() {
	float w = max(length(fwidth(m)) * 0.7, 0.004);
	vec3 c = vec3(0.93, 0.95, 1.0);
	float a = 0.0;
	if (kind == 0) {
		float d = box(m, half_size, 0.12);
		a = (1.0 - smoothstep(-0.30, 0.0, d)) * (0.15 + 0.03 * sin(TIME * 1.8)) + 0.34 * smoothstep(-0.42, -0.06, d) * (1.0 - smoothstep(-0.06, 0.0, d));
		c = vec3(0.60, 0.74, 1.0);
	} else if (kind == 1) {
		vec2 b = half_size - vec2(0.03);
		b.x -= 0.10 * smoothstep(0.55, 1.0, abs(m.y) / half_size.y);
		float d = box(m, b, 0.42);
		float line = 1.0 - smoothstep(0.030 - w, 0.030 + w, abs(d + 0.03));
		a = max(line * 0.50, (1.0 - smoothstep(-0.05, 0.0, d)) * 0.07);
		// windscreen, so that the outline says which end is the front
		float s = box(m - vec2(0.0, -half_size.y * 0.30), vec2(half_size.x * 0.66, 0.24), 0.10);
		a = max(a, (1.0 - smoothstep(0.022 - w, 0.022 + w, abs(s))) * 0.28);
	} else if (kind == 3) {
		vec2 e = 1.0 - abs(m) / half_size;
		a = 0.75 * smoothstep(0.0, 0.8, e.x) * smoothstep(0.0, 0.08, e.y);
		c = vec3(0.60, 0.74, 1.0);
	} else {
		float d = box(m, half_size, 0.03);
		float t = step(0.5, fract(m.x / 0.36 + 0.25)) * clamp(1.4 - w * 8.0, 0.0, 1.0);      // checked, so that nobody takes it for a painted road line
		a = (1.0 - smoothstep(-w, w, d)) * 0.95;
		c = mix(vec3(1.0, 0.52, 0.0), vec3(0.03, 0.03, 0.05), t);
	}
	c = mix(c, vec3(0.05, 0.80, 0.25), good);
	ALBEDO = c;
	ALPHA = clamp(a * strength, 0.0, 1.0);
}
