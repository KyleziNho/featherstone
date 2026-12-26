shader_type spatial;
// Roads, grass, roofs and walls. UV is in metres (walls: one window bay per unit).
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 repeat_per_unit = vec2(0.4);
uniform vec3 tint : source_color = vec3(1.0);
uniform float saturation = 1.0;
uniform float bump = 1.0;
uniform float rough = 0.9;
uniform float patchy = 0.25;   // slow light and dark patches, which hide the texture repeat
uniform float windows = 0.0;   // 1 on house walls: glass gets a shine, and bays differ
varying vec3 vc;
varying vec3 wp;
varying vec3 wn;
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0)), f.x), f.y); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wn = MODEL_NORMAL_MATRIX * NORMAL; vc = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(0.04045, COLOR.rgb)); }
void fragment() {
	vec2 u = UV * repeat_per_unit;
	vec3 c = texture(albedo_tex, u).rgb;
	bool squashed = false;
	if (windows > 0.5) {
		squashed = length(fwidth(UV)) < 0.12 * length(fwidth(wp)); // a wall bay is 3 m to the unit, a gable far more
		vec2 b = vec2(abs(wn.x) > abs(wn.z) ? wp.z : wp.x, -wp.y) / vec2(3.2, 2.7);
		vec3 plain = textureGrad(albedo_tex, vec2(b.x, 0.74 + 0.2222 * fract(b.y / 0.2222)), dFdx(b), dFdy(b)).rgb;
		if (squashed) c = plain;
	}
	c = mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, saturation) * tint * vc;
	vec2 m = windows > 0.5 ? UV * vec2(3.2, 2.7) : UV;
	c *= 1.0 + patchy * (noise(m * 0.13) + 0.6 * noise(m * 0.9) - 0.8);
	ROUGHNESS = rough;
	SPECULAR = 0.3;
	if (windows > 0.5 && !squashed) {
		vec2 f = fract(UV);
		if (f.x > 0.30 && f.x < 0.70 && f.y > 0.25 && f.y < 0.64 && dot(texture(albedo_tex, u).rgb, vec3(0.33)) < 0.30) {
			float r = h21(floor(UV) + 3.0);
			c = mix(c, vec3(0.30, 0.28, 0.25), step(0.72, r) * 0.7);
			ROUGHNESS = 0.08;
			SPECULAR = 0.7;
		}
	}
	ALBEDO = c;
	NORMAL_MAP = texture(normal_tex, u).rgb;
	NORMAL_MAP_DEPTH = bump;
}
