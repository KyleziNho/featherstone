shader_type spatial;
// Cockpit surfaces. UV = metres (fine grain), UV2 = baked daylight (how much sky each spot sees, with bounce).
uniform vec3 colour : source_color = vec3(0.05);
uniform float rough = 0.6;
uniform float metal = 0.0;
uniform float spec = 0.4;
uniform float grain_scale = 8.0;
uniform float grain_depth = 0.5;
uniform sampler2D grain : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D daylight : source_color, filter_linear_mipmap, repeat_disable;
uniform float fill = 0.42;
varying vec3 n_view;
void fragment() {
	float raw = texture(daylight, UV2).r;
	float d = 0.20 + 0.86 * pow(raw, 0.55); // lifted a little: eyes adapt to the shade inside a car
	vec3 g = texture(grain, UV * grain_scale).rgb;
	float cavity = 1.0 - clamp(length(g.xy - 0.5) * 1.6 * grain_depth, 0.0, 0.5);
	ALBEDO = colour * cavity * mix(1.0, clamp(raw * 1.5 + 0.30, 0.0, 1.0), metal);
	NORMAL_MAP = g;
	NORMAL_MAP_DEPTH = grain_depth;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec * smoothstep(0.02, 0.50, raw);
	AO = d;
	AO_LIGHT_AFFECT = 0.0;
	// sunlight and road light bounced around the cabin, which the sky alone would leave too blue and too dark
	EMISSION = colour * cavity * (1.0 - metal) * vec3(1.0, 0.95, 0.88) * fill * (0.75 + 1.4 * sqrt(raw));
}
