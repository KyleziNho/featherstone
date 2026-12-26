shader_type spatial;
// COLOR.rgb = colour (white = coat), COLOR.a = limb: 0 body, 0.25 / 0.5 legs, 0.75 / 1 arms.
instance uniform vec3 coat : source_color = vec3(0.3);
instance uniform float swing = 0.0;
void vertex() {
	int k = int(COLOR.a * 4.0 + 0.5);
	if (k > 0) {
		float a = swing * ((k == 1 || k == 4) ? 1.0 : -1.0) * (k > 2 ? 0.8 : 1.0);
		float top = k > 2 ? 1.375 : 0.86;
		float s = sin(a);
		float c = cos(a);
		vec2 p = vec2(VERTEX.y - top, VERTEX.z);
		VERTEX.y = top + p.x * c - p.y * s;
		VERTEX.z = p.x * s + p.y * c;
	}
}
void fragment() {
	ALBEDO = COLOR.r > 0.95 ? coat : COLOR.rgb;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
}
