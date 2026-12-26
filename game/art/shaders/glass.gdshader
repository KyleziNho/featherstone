shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, shadows_disabled, unshaded;
// Very faint edge haze so the windscreen reads as glass without hiding anything.
void fragment() {
	float f = pow(1.0 - abs(dot(normalize(VIEW), normalize(NORMAL))), 4.0);
	ALBEDO = vec3(0.55, 0.62, 0.68) * f * 0.10;
}
