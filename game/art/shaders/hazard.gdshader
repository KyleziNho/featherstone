shader_type spatial;
// Yellow and black strip on a low bridge. UV in metres.
void fragment() {
	float x = (UV.x + UV.y) / 0.62;
	float w = fwidth(x);
	float s = smoothstep(0.25 - w, 0.25 + w, abs(fract(x) - 0.5));
	ALBEDO = mix(vec3(0.72, 0.46, 0.02), vec3(0.025), mix(s, 0.5, clamp(w * 1.5 - 0.5, 0.0, 1.0)));
	ROUGHNESS = 0.7;
}
