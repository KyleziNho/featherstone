shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;
// Slim gate post at the stopping line: amber with dark rings, so that it shows against sky, hedge and tarmac.
uniform float strength = 1.0;
uniform float good = 0.0;
varying float h;
void vertex() { h = VERTEX.y; }
void fragment() {
	float ring = step(0.62, fract(h / 0.28));
	vec3 c = mix(vec3(1.0, 0.52, 0.0), vec3(0.03, 0.03, 0.05), ring);
	ALBEDO = mix(c, vec3(0.05, 0.80, 0.25), good * (1.0 - ring)) * (0.75 + 0.25 * NORMAL.x);
	ALPHA = strength;
}
