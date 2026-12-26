shader_type spatial;
// Bicycles and motorbikes with riders, posed on the graphics card. Numbers for each kind come from rider.gd; meshes from src/riders.py.
// COLOR.a * 32 = surface, UV2.x = moving part, UV2.y = optional kit, UV.x = how far up the back a torso point is.
uniform vec2 front_axle; uniform vec2 rear_axle;   // y, z
uniform vec2 fork; uniform float rake;             // a point on the steering axis, and how far it leans back
uniform vec2 crank; uniform float crank_r; uniform float foot_x; uniform vec2 ankle;
uniform vec3 hip; uniform vec3 shoulder; uniform vec3 grip; uniform vec3 ground; uniform vec3 shift;
uniform vec2 leg_len; uniform vec2 arm_len;
instance uniform vec3 paint = vec3(0.2);
instance uniform vec3 coat = vec3(0.2);
instance uniform vec3 legs = vec3(0.03);
instance uniform vec3 hat = vec3(0.5);
instance uniform vec4 kit = vec4(1.0, 1.0, 0.0, 0.0);      // helmet, lights fitted, hi-vis, backpack
instance uniform vec4 motion = vec4(0.0);                   // wheel angle, crank angle, steer (right +), lean (right +)
instance uniform vec4 pose = vec4(0.0);                     // arm signal -1..1, look -1..1, left foot down 0..1
instance uniform vec4 lamps = vec4(0.0);                    // front, rear, left, right
varying flat float part;
vec3 spin(vec3 v, vec3 k, float a) { float c = cos(a); float s = sin(a); return v * c + cross(k, v) * s + k * dot(k, v) * (1.0 - c); }
vec3 bend(vec3 a, vec3 c, vec2 l, vec3 pole, out vec3 end) {   // where the knee or elbow goes
	vec3 d = c - a; float n = length(d); d /= n; n = min(n, (l.x + l.y) * 0.998); end = a + d * n;
	float k = (l.x * l.x - l.y * l.y + n * n) / (2.0 * n);
	return a + d * k + normalize(pole - d * dot(pole, d)) * sqrt(max(l.x * l.x - k * k, 0.0));
}
void vertex() {
	part = floor(COLOR.a * 32.0 + 0.5);
	int b = int(UV2.x + 0.5); int k = int(UV2.y + 0.5);
	vec3 p = VERTEX; vec3 n = NORMAL;
	const vec3 X = vec3(1.0, 0.0, 0.0);
	vec3 stem = vec3(0.0, cos(rake), sin(rake)); vec3 head = vec3(0.0, fork);
	float steer = -motion.z; float look = pose.y; float foot = pose.z;
	vec3 spine = normalize(vec3(0.0, shoulder.yz - hip.yz)); vec3 seat = vec3(0.0, hip.yz);
	vec3 move = shift * foot; float twist = -look * 0.5;
	if (b == 1) { p = vec3(p.x, rear_axle) + vec3(0.0, spin(p - vec3(0.0, rear_axle), X, -motion.x).yz); n = spin(n, X, -motion.x); }
	else if (b == 2) { p = vec3(p.x, front_axle) + vec3(0.0, spin(p - vec3(0.0, front_axle), X, -motion.x).yz); n = spin(n, X, -motion.x); }
	else if (b == 4) { p = vec3(p.x, crank) + vec3(0.0, spin(p - vec3(0.0, crank), X, -motion.y).yz); n = spin(n, X, -motion.y); }
	if (b == 2 || b == 3) { p = head + spin(p - head, stem, steer); n = spin(n, stem, steer); }
	if (b == 7) { p = seat + spin(p - seat, spine, twist * UV.x) + move; n = spin(n, spine, twist * UV.x); }
	else if (b == 15) { p += move; }
	else if (b == 8) { vec3 neck = vec3(0.0, shoulder.yz) + spine * 0.06; float a = -look * 1.35 + steer * 0.4; p = seat + spin(neck - seat, spine, twist) + move + spin(p - neck, vec3(0.0, 1.0, 0.0), a); n = spin(n, vec3(0.0, 1.0, 0.0), a); }
	else if (b >= 5 && b != 7) {
		float side = (b == 5 || b == 9 || b == 11 || b == 13) ? -1.0 : 1.0;
		vec3 a; vec3 c; vec3 e; vec3 j; vec2 l; bool arm = b >= 13;
		if (!arm) {
			vec3 pedal = vec3(0.0, crank) + spin(vec3(0.0, -side * crank_r, 0.0), X, -motion.y);
			if (b < 7) { p += pedal; }
			else {
				float tip = crank_r > 0.01 ? 0.16 * sin(motion.y + (side < 0.0 ? 0.0 : PI)) : -0.05;    // toes follow the pedal a little
				vec3 off = spin(vec3(0.0, ankle), X, -tip);
				vec3 g = vec3(ground.x * cos(motion.w) - ground.y * sin(motion.w), ground.x * sin(motion.w) + ground.y * cos(motion.w), ground.z);
				float f = side < 0.0 ? foot : 0.0;
				c = mix(pedal + vec3(side * foot_x, 0.0, 0.0) + off, g, f) + vec3(0.0, 0.08 * sin(f * PI), 0.0);
				a = vec3(side * hip.x, hip.yz) + move; l = leg_len;
				if (b >= 11) { float r = -tip * (1.0 - f); p = c + spin(p, X, r); n = spin(n, X, r); }
				else { j = bend(a, c, l, vec3(side * 0.10, 0.35, -1.0), e); }
			}
		} else {
			a = seat + spin(vec3(side * shoulder.x, shoulder.yz) - seat, spine, twist) + move; l = arm_len;
			float w = smoothstep(0.0, 1.0, clamp(pose.x * side, 0.0, 1.0));
			vec3 hold = head + spin(vec3(side * grip.x, grip.yz) - head, stem, steer);
			c = mix(hold, a + vec3(side * (l.x + l.y) * 0.995, 0.03, 0.02), w);
			j = bend(a, c, l, vec3(side * 0.42, -1.0, 0.45), e);
		}
		if (b >= 9 && b != 11 && b != 12) {
			float t = VERTEX.y; vec3 t1 = normalize(j - a); vec3 t2 = normalize(e - j);
			vec3 o = t < 1.0 ? mix(a, j, t) : mix(j, e, t);
			if (t >= 1.0) { o = j + (e - j) * (t - 1.0); }
			vec3 d = normalize(mix(t1, t2, smoothstep(0.82, 1.18, t)));
			vec3 s; vec3 f;
			if (arm) { f = normalize(vec3(0.0, 0.0, 1.0) - d * d.z); s = cross(d, f); } else { s = normalize(X - d * d.x); f = cross(s, d); }
			p = o + s * VERTEX.x + f * VERTEX.z; n = normalize(s * NORMAL.x + d * NORMAL.y * 0.4 + f * NORMAL.z);
		}
	}
	float c = cos(motion.w); float s = sin(motion.w);
	p = vec3(p.x * c + p.y * s, p.y * c - p.x * s, p.z); n = vec3(n.x * c + n.y * s, n.y * c - n.x * s, n.z);
	// Lit lamps never shrink to less than a couple of pixels, as real ones dazzle from far off.
	float on = part == 5.0 ? lamps.x : part == 6.0 ? lamps.y : part == 7.0 ? lamps.z : part == 8.0 ? lamps.w : 0.0;
	if (on > 0.1) { p += n * clamp(length((MODELVIEW_MATRIX * vec4(p, 1.0)).xyz) * 0.0010 - 0.022, 0.0, 0.06); }
	if ((k == 1 && kit.x < 0.5) || (k == 2 && kit.x > 0.5) || (k == 3 && kit.y < 0.5) || (k == 4 && kit.z < 0.5) || (k == 5 && kit.w < 0.5)) { p = vec3(0.0); }
	VERTEX = p; NORMAL = n;
}
void fragment() {
	vec3 c = COLOR.rgb; ROUGHNESS = 0.85; SPECULAR = 0.3;
	if (part == 0.0) { c = paint; ROUGHNESS = 0.25; SPECULAR = 0.5; }
	else if (part == 2.0) { METALLIC = 0.75; ROUGHNESS = 0.35; }
	else if (part == 4.0) { c = coat; EMISSION = coat * 0.22 * kit.z; }
	else if (part == 5.0) { ROUGHNESS = 0.1; EMISSION = vec3(1.0, 0.97, 0.90) * lamps.x * 2.6; }
	else if (part == 6.0) { ROUGHNESS = 0.15; EMISSION = vec3(1.0, 0.03, 0.02) * lamps.y * 2.2; }
	else if (part == 7.0) { ROUGHNESS = 0.15; EMISSION = vec3(1.0, 0.42, 0.02) * lamps.z * 2.4; }
	else if (part == 8.0) { ROUGHNESS = 0.15; EMISSION = vec3(1.0, 0.42, 0.02) * lamps.w * 2.4; }
	else if (part == 9.0) { ROUGHNESS = 0.06; SPECULAR = 0.8; }
	else if (part == 10.0) { ROUGHNESS = 0.4; EMISSION = c * 0.12; }
	else if (part == 11.0) { c = legs; }
	else if (part == 12.0) { c = hat; ROUGHNESS = 0.3; SPECULAR = 0.5; }
	ALBEDO = c;
}
