shader_type spatial;
// One material for every traffic vehicle. COLOR.a * 16 = part id (see src/vehicles.py). Lights and wheels are per-instance.
instance uniform vec3 paint : source_color = vec3(0.6);
instance uniform float brake = 0.0;
instance uniform float ind_left = 0.0;
instance uniform float ind_right = 0.0;
instance uniform float reversing = 0.0;
instance uniform float headlights = 0.0;
instance uniform float wheel_angle = 0.0;
instance uniform float steer_angle = 0.0;
varying flat float part;
varying float h;
void vertex() {
	part = floor(COLOR.a * 16.0 + 0.5);
	h = VERTEX.y;
	if (part == 9.0 || part == 10.0 || (part == 13.0 && UV.x > 0.2)) {
		vec3 c = vec3(UV2.x, UV.x, UV.y);
		vec3 p = VERTEX - c;
		float s = sin(-wheel_angle);
		float k = cos(-wheel_angle);
		mat2 r = mat2(vec2(k, s), vec2(-s, k));
		p.yz = r * p.yz;
		NORMAL.yz = r * NORMAL.yz;
		if (UV2.y > 0.5) {
			float t = sin(-steer_angle);
			float q = cos(-steer_angle);
			mat2 y = mat2(vec2(q, -t), vec2(t, q));
			p.xz = y * p.xz;
			NORMAL.xz = y * NORMAL.xz;
		}
		VERTEX = c + p;
	}
}
void fragment() {
	vec3 c = COLOR.rgb;
	ROUGHNESS = 0.6;
	SPECULAR = 0.4;
	float shade = smoothstep(0.0, 0.55, h);
	if (part == 0.0) { c = paint; ROUGHNESS = 0.18; METALLIC = 0.25; c *= mix(0.45, 1.0, shade); }
	else if (part == 2.0) { ROUGHNESS = 0.05; SPECULAR = 0.9; }
	else if (part == 3.0 || part == 10.0) { METALLIC = 0.8; ROUGHNESS = 0.38; }
	else if (part == 4.0) { ROUGHNESS = 0.08; METALLIC = 0.4; EMISSION = vec3(1.0, 0.96, 0.88) * (0.08 + headlights * 1.6); }
	else if (part == 5.0) { ROUGHNESS = 0.15; EMISSION = vec3(1.0, 0.03, 0.02) * (0.05 + headlights * 0.25 + brake * 1.9); }
	else if (part == 6.0) { ROUGHNESS = 0.15; EMISSION = vec3(1.0, 0.42, 0.02) * ind_left * 1.9; }
	else if (part == 7.0) { ROUGHNESS = 0.15; EMISSION = vec3(1.0, 0.42, 0.02) * ind_right * 1.9; }
	else if (part == 8.0) { ROUGHNESS = 0.15; EMISSION = vec3(0.95) * reversing * 1.6; }
	else if (part == 9.0 || part == 1.0) { ROUGHNESS = 0.85; }
	else if (part == 13.0) { ROUGHNESS = 1.0; SPECULAR = 0.0; }
	ALBEDO = c;
	AO = mix(0.35, 1.0, shade);
}
