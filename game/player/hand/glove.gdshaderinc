// 1 inside a shape, 0 outside, with a soft edge one pixel wide so it does not shimmer in the headset.
float ink(float d) {
	float w = max(fwidth(d), 0.0002);
	return 1.0 - smoothstep(-w, w, d);
}

vec3 leather(vec3 p) {
	vec3 tan_leather = vec3(0.70, 0.29, 0.085);
	vec3 pale = vec3(0.76, 0.39, 0.15);
	vec3 dark = vec3(0.13, 0.065, 0.035);
	bool back = p.x > 0.030;
	vec3 c = mix(pale, tan_leather, smoothstep(0.016, 0.030, p.x));
	if (back) {
		// An oval opening over each knuckle.
		float o = length((p.yz - vec2(0.013, -0.0300)) / vec2(1.45, 1.0));
		o = min(o, length((p.yz - vec2(0.011, -0.0097)) / vec2(1.45, 1.0)));
		o = min(o, length((p.yz - vec2(0.015, 0.0105)) / vec2(1.45, 1.0)));
		o = min(o, length((p.yz - vec2(0.022, 0.0285)) / vec2(1.45, 1.0)) + 0.0006);
		c = mix(c, dark * 1.6, ink(abs(o - 0.0062) - 0.0008));
		c = mix(c, dark, ink(o - 0.0054));
		// Three rows of stitching down the back.
		float l = 1.0;
		for (int i = -1; i <= 1; i++) {
			float z = float(i);
			l = min(l, abs(p.z - z * mix(0.0195, 0.0125, smoothstep(0.03, 0.09, p.y))));
		}
		float run = step(0.036, p.y) * step(p.y, 0.092);
		c = mix(c, dark * 2.2, ink(l - 0.0006) * run);
	}
	// Strap round the wrist, and the dark sleeve.
	c = mix(c, dark * 1.8, ink(abs(p.y - 0.112) - 0.0068));
	return mix(c, vec3(0.045, 0.050, 0.065), ink(0.1385 - p.y));
}
