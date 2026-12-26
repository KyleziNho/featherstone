shader_type spatial;
render_mode cull_disabled, alpha_to_coverage;
// Branch cards and bark from one atlas (bark in u 0-0.25). Coverage is boosted far away so thin twigs do not vanish.
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 bark_tint : source_color = vec3(0.9);
uniform float bark_edge = 0.2445;
uniform float thick = 3.2;       // how solid the crown is from far off: 1 = just the drawn twigs
uniform float saturation = 0.8;
varying flat float bark;
void vertex() { bark = step(UV.x, bark_edge); }
void fragment() {
	vec4 t = texture(atlas, UV);
	vec2 px = UV * vec2(textureSize(atlas, 0));
	float lod = max(0.0, 0.5 * log2(max(dot(dFdx(px), dFdx(px)), dot(dFdy(px), dFdy(px)))));
	float a = bark > 0.5 ? 1.0 : t.a * (1.0 + min(lod, 1.5) * 0.12);
	float crisp = clamp((a - 0.45) / max(fwidth(a), 0.0001) + 0.5, 0.0, 1.0);
	float cover = bark > 0.5 ? 1.0 : mix(max(crisp, thick > 2.0 ? smoothstep(0.08, 0.35, a) : 0.0), clamp(a * thick, 0.0, 1.0), smoothstep(0.8, 2.5, lod)); // far twigs become a haze instead of a solid card
	ALPHA = cover;
	ALPHA_SCISSOR_THRESHOLD = 0.05;
	// Godot drops the alpha unless an edge is given, then sharpens it round that edge. This edge undoes the sharpening.
	ALPHA_ANTIALIASING_EDGE = clamp(cover - (cover - 0.5) * max(fwidth(cover), 0.0001) - 0.05, 0.0, 1.0);
	ALBEDO = mix(vec3(dot(t.rgb, vec3(0.3, 0.59, 0.11))), t.rgb, saturation) * mix(tint, bark_tint, bark);
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	if (!FRONT_FACING && bark < 0.5) NORMAL = -NORMAL; // the card normal already points out of the crown
}
