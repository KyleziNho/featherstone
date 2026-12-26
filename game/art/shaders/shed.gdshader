shader_type spatial;
// Industrial units: ribbed metal cladding over a brick plinth line. UV: one unit is 3.2 m along, 2.7 m down.
varying vec3 vc;
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() { vc = pow(COLOR.rgb, vec3(2.2)); }
void fragment() {
	float x = UV.x * 3.2 / 0.32;
	float fw = fwidth(x);
	float rib = mix(smoothstep(0.30, 0.42, abs(fract(x) - 0.5)), 0.4, clamp(fw * 2.0, 0.0, 1.0));
	float sheet = h21(floor(UV * vec2(1.0, 1.0)));
	vec3 c = vec3(0.30, 0.335, 0.36) * vc * (0.92 + 0.12 * sheet) * mix(1.0, 0.74, rib);
	float j = abs(fract(UV.y) - 0.5) * 2.0;
	c *= 1.0 - 0.35 * smoothstep(1.0 - 0.03 - fwidth(UV.y) * 2.0, 1.0, j) * clamp(1.0 - fwidth(UV.y) * 6.0, 0.0, 1.0);
	// a strip of rooflight-grey windows on some bays
	vec2 f = fract(UV);
	float w = step(0.55, h21(vec2(floor(UV.x / 4.0), floor(UV.y)))) * step(0.12, f.x) * step(f.x, 0.88) * step(0.28, f.y) * step(f.y, 0.62);
	c = mix(c, vec3(0.05, 0.06, 0.07), w);
	ALBEDO = c;
	ROUGHNESS = mix(0.55, 0.1, w);
	SPECULAR = 0.4;
}
