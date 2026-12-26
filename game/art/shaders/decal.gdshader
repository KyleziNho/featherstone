shader_type spatial;
render_mode depth_draw_never, shadows_disabled;
// Printed icons: softly backlit, and as shaded as the panel they sit on.
uniform sampler2D ink : source_color, filter_linear_mipmap_anisotropic;
void fragment() {
	vec4 t = texture(ink, UV);
	ALBEDO = t.rgb;
	ALPHA = t.a;
	ROUGHNESS = 0.7;
	SPECULAR = 0.1;
	AO = 0.35;
	EMISSION = t.rgb * smoothstep(0.2, 0.6, max(t.r, t.g)) * 0.28;
}
