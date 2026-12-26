shader_type spatial;
// The traffic cars again, for MultiMesh: paint from the instance's custom colour, no lamps, wheels still.
varying flat float part;
varying flat vec3 paint;
varying float h;
void vertex() { part = floor(COLOR.a * 16.0 + 0.5); h = VERTEX.y; paint = INSTANCE_CUSTOM.rgb; }
void fragment() {
	vec3 c = COLOR.rgb;
	ROUGHNESS = 0.6;
	SPECULAR = 0.4;
	float shade = smoothstep(0.0, 0.55, h);
	if (part == 0.0) { c = paint * mix(0.45, 1.0, shade); ROUGHNESS = 0.22; METALLIC = 0.25; }
	else if (part == 2.0) { ROUGHNESS = 0.05; SPECULAR = 0.9; }
	else if (part == 3.0 || part == 10.0) { METALLIC = 0.8; ROUGHNESS = 0.38; }
	else if (part >= 4.0 && part <= 8.0) { ROUGHNESS = 0.15; }
	else if (part == 9.0 || part == 1.0) { ROUGHNESS = 0.85; }
	else if (part == 13.0) { ROUGHNESS = 1.0; SPECULAR = 0.0; }
	ALBEDO = c;
	AO = mix(0.35, 1.0, shade);
}
