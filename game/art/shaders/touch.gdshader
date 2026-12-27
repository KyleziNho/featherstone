shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, cull_back, fog_disabled;
// "You can touch this": a soft see-through shape of exactly the size the code uses. Used by player/touch_areas.gd on capsules, tubes, discs and boxes.
// tint: cyan = hold or touch, amber = do this now (the only one that pulses), green = done.
uniform vec4 tint : source_color = vec4(0.0, 0.8, 1.0, 1.0);
uniform float strength = 1.0;
uniform float near = 0.0;    // a hand is coming
// The small screen must stay readable: the shape is left out where it stands in front of it. World space, length 0 = no screen.
uniform vec3 screen_at;
uniform vec3 screen_x;
uniform vec3 screen_y;
float off_screen(vec3 eye, vec3 way, vec3 at, vec3 x, vec3 y) {
	vec3 n = cross(x, y);
	float d = dot(way, n);
	if (abs(d) < 1e-7) return 1.0;
	vec3 h = eye + way * (dot(at - eye, n) / d) - at;
	vec2 q = vec2(dot(h, x) / dot(x, x), dot(h, y) / dot(y, y)) - 0.5;
	return smoothstep(0.50, 0.56, max(abs(q.x), abs(q.y)));
}
void fragment() {
	float f = 1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float amber = step(0.5, tint.r) * step(tint.b, 0.35);
	float beat = 0.5 + 0.5 * sin(TIME * 4.2);
	// brightest a little inside the outline, then away again: no hard rim
	float glow = f * f * (1.0 - smoothstep(0.86, 1.0, f));
	float a = 0.06 + 1.05 * glow;
	a *= 0.72 + 0.45 * near + amber * (0.30 * beat);
	ALBEDO = mix(pow(tint.rgb, vec3(1.35)), vec3(1.0), 0.15 * near);      // a little deeper than given, to show on the pale console
	if (dot(screen_x, screen_x) > 0.0) a *= off_screen(EYE_OFFSET, VERTEX - EYE_OFFSET, (VIEW_MATRIX * vec4(screen_at, 1.0)).xyz, (VIEW_MATRIX * vec4(screen_x, 0.0)).xyz, (VIEW_MATRIX * vec4(screen_y, 0.0)).xyz);
	ALPHA = clamp(a * strength, 0.0, 0.85);
}
