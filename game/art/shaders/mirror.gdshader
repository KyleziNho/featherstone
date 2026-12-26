shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
// Shows the picture from a mirror camera, flipped left to right as real mirrors are. The picture is stored darker (see HEADROOM in cockpit.gd); gain undoes that.
uniform sampler2D view : source_color, filter_linear, repeat_disable;
uniform float gain = 1.0;
void fragment() {
	vec2 e = abs(UV - 0.5) * 2.0;
	ALBEDO = texture(view, vec2(1.0 - UV.x, UV.y)).rgb * gain * vec3(0.93, 0.95, 0.96) * (1.0 - 0.18 * smoothstep(0.965, 1.0, max(e.x, e.y)));
}
