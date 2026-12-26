shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Overhead wires. Never thinner than a pixel: far away they get fainter instead of breaking up. NORMAL = direction of the wire, UV.x = side.
uniform float radius = 0.011;
varying float fade;
void vertex() {
	vec3 v = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 d = normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 s = normalize(cross(d, normalize(v)));
	float px = -v.z * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float w = max(radius, px * 0.75);
	fade = clamp(radius / w, 0.0, 1.0) * (1.0 - smoothstep(70.0, 130.0, -v.z));
	POSITION = PROJECTION_MATRIX * vec4(v + s * w * (UV.x * 2.0 - 1.0), 1.0);
}
void fragment() { ALBEDO = vec3(0.035); ALPHA = fade * 0.9; }
