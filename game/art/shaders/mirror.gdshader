shader_type spatial;
render_mode unshaded, shadows_disabled;
// Shows the picture from a mirror camera, flipped left to right as real mirrors are.
uniform sampler2D view : source_color, filter_linear_mipmap, repeat_disable;
void fragment() {
	vec2 e = abs(UV - 0.5) * 2.0;
	ALBEDO = texture(view, vec2(1.0 - UV.x, UV.y)).rgb * vec3(0.90, 0.93, 0.95) * (1.0 - 0.25 * smoothstep(0.93, 1.0, max(e.x, e.y)));
}
