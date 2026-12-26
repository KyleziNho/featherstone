shader_type spatial;
// Tan leather driving glove. Where things go is worked out from the flat right hand stored in the
// UVs (see bake.gd), so nothing needs a texture and lines stay sharp up close.
#include "glove.gdshaderinc"
instance uniform float glow : hint_range(0.0, 1.0), instance_index(0) = 0.0;
instance uniform float ghost : hint_range(0.0, 1.0), instance_index(1) = 0.0;   // same slots as ghost.gdshader

varying vec3 flat_at;

void vertex() { flat_at = vec3(UV, UV2.x); }

void fragment() {
	vec3 c = leather(flat_at);
	float shade = COLOR.r;
	ALBEDO = c * mix(0.45, 1.0, shade);
	ROUGHNESS = 0.72;
	SPECULAR = 0.35;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	// A little light of its own, so it can be found in a dark cabin.
	EMISSION = c * 0.07 * shade + vec3(0.25, 0.85, 1.0) * glow * (0.03 + 0.55 * edge);
}
