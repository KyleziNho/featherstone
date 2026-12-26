shader_type spatial;
// The glove fading to a pale, see-through hand: this controller is not being tracked.
render_mode blend_mix, depth_draw_never;
#include "glove.gdshaderinc"
instance uniform float glow : hint_range(0.0, 1.0), instance_index(0) = 0.0;
instance uniform float ghost : hint_range(0.0, 1.0), instance_index(1) = 0.0;

varying vec3 flat_at;

void vertex() { flat_at = vec3(UV, UV2.x); }

void fragment() {
	float shade = mix(0.45, 1.0, COLOR.r);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6);
	ALBEDO = mix(leather(flat_at), vec3(0.62, 0.72, 0.84), ghost) * shade;
	ROUGHNESS = 0.8;
	EMISSION = vec3(0.45, 0.62, 0.80) * ghost * (0.08 + 0.35 * edge) + vec3(0.25, 0.85, 1.0) * glow * 0.5 * edge;
	ALPHA = mix(1.0, 0.30 + 0.55 * edge, ghost);
}
