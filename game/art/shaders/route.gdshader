shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// The way to drive, laid on the tarmac by art/park_look.gd. The mesh is a plain ladder: x = side (-1, 1), z = step 0-63. All shape comes from `path`, so the ribbon bends without a new mesh.
// Forward: solid edges, one broad arrow. Reverse: broken edges, two thin arrows (as on a rewind button).
const int N = 64;
uniform vec4 path[64];        // xyz place, w metres along
uniform float width = 1.78;
uniform float back = 0.0;
uniform float gone = 0.0;     // metres already driven
uniform float strength = 1.0;
uniform float faint = 0.0;    // 1 = the part after this one
uniform float good = 0.0;
varying float side;
varying float along;
varying float left;
vec4 at(int i) { return path[clamp(i, 0, N - 1)]; }
void vertex() {
	int i = int(VERTEX.z + 0.5);
	vec4 p = at(i);
	vec3 t = normalize(at(i + 1).xyz - at(i - 1).xyz + vec3(1e-5, 0.0, 0.0));
	side = VERTEX.x * width * 0.5;
	along = p.w;
	left = at(N - 1).w - p.w;
	VERTEX = p.xyz + normalize(cross(t, vec3(0.0, 1.0, 0.0))) * side + vec3(0.0, 0.018, 0.0);
	NORMAL = vec3(0.0, 1.0, 0.0);
}
float band(float v, float a, float b, float w) { return smoothstep(a - w, a + w, v) - smoothstep(b - w, b + w, v); }
void fragment() {
	float x = abs(side);
	float wx = max(fwidth(side), 0.004);
	float ws = max(fwidth(along), 0.004);
	float h = width * 0.5;
	vec3 blue = mix(vec3(0.010, 0.120, 0.780), vec3(0.330, 0.030, 0.480), back);
	blue = mix(blue, vec3(0.02, 0.45, 0.12), good);
	// a white edge with a dark line inside it: reads on pale and on dark tarmac
	float edge = band(x, h - 0.085, h - 0.012, wx);
	float dash = mix(1.0, band(fract(along / 0.9), 0.14, 0.86, min(ws / 0.9, 0.3)), back);
	dash = mix(dash, 0.7, smoothstep(0.15, 0.5, ws) * back);
	edge *= dash;
	float rim = band(x, h - 0.17, h - 0.085, wx) ;
	// arrows point where the car goes, whatever way it faces
	float gap = 1.7;
	float q = (along + x * 0.75 - TIME * 0.75) / gap;
	float wq = min(ws / gap + wx * 0.75 / gap, 0.25);
	float f = fract(q);
	float one = band(f, 0.30, 0.52, wq);
	float two = band(f, 0.24, 0.33, wq) + band(f, 0.45, 0.54, wq);
	float arrow = mix(one, two, back) * (1.0 - smoothstep(h * 0.62 - wx, h * 0.62 + wx, x));
	arrow = mix(arrow, 0.2, smoothstep(0.25, 0.6, ws));
	float white = max(edge, arrow * (1.0 - faint));
	float a = max(max(0.30, rim * 0.62), white * 0.92);
	a = mix(a, max(0.10, edge * 0.42), faint);
	a *= smoothstep(gone - 0.1, gone + 0.9, along) * smoothstep(-0.02, 0.05, left);
	ALBEDO = mix(blue, vec3(0.93, 0.95, 1.0), white);
	ALPHA = clamp(a * strength, 0.0, 1.0);
}
