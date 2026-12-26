shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, cull_back, fog_disabled;
// "You can touch this": a soft see-through shape of exactly the size the code uses. Used by player/touch_areas.gd on capsules, tubes, discs and boxes.
// tint: cyan = hold or touch, amber = do this now (the only one that pulses), green = done.
uniform vec4 tint : source_color = vec4(0.0, 0.8, 1.0, 1.0);
uniform float strength = 1.0;
uniform float near = 0.0;    // a hand is coming
void fragment() {
	float f = 1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float amber = step(0.5, tint.r) * step(tint.b, 0.35);
	float beat = 0.5 + 0.5 * sin(TIME * 4.2);
	// brightest a little inside the outline, then away again: no hard rim
	float glow = f * f * (1.0 - smoothstep(0.86, 1.0, f));
	float a = 0.06 + 1.05 * glow;
	a *= 0.72 + 0.45 * near + amber * (0.30 * beat);
	ALBEDO = mix(pow(tint.rgb, vec3(1.35)), vec3(1.0), 0.15 * near);      // a little deeper than given, to show on the pale console
	ALPHA = clamp(a * strength, 0.0, 0.85);
}
