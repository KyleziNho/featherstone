shader_type spatial;
// First pass of the faded hand: depth only.
render_mode unshaded, blend_mix, depth_draw_always, shadows_disabled;

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
