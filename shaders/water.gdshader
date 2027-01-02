shader_type spatial;
render_mode cull_back;
global uniform float season_snow;
global uniform float season_wet;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform vec2 pits[16];      // turntable pits are drained: no water there
uniform int pit_count = 0;
uniform vec3 body = vec3(0.020, 0.028, 0.016);
uniform float chop = 1.0;
uniform float clear = 0.0;           // a shallow sea over sand
uniform sampler2D land_h : filter_nearest, repeat_disable;
uniform vec2 origin = vec2(0.0);
uniform ivec2 size = ivec2(1);
#include "res://shaders/clouds.gdshaderinc"
uniform bool painted = false;        // colour: how much like the sea, how much it follows the tide, how steeply it runs; uv: which way
uniform float tide_off = 0.0;
varying vec3 w;
varying vec3 how;
varying vec2 runs;
varying vec2 board;
vec2 bottom(vec2 p) {          // how high the sand is, and how steep
	vec2 g = (p - origin) / 0.75;
	ivec2 c = ivec2(floor(g));
	vec2 f = g - vec2(c);
	ivec2 m = size - 1;
	float a = texelFetch(land_h, clamp(c, ivec2(0), m), 0).r, b = texelFetch(land_h, clamp(c + ivec2(1, 0), ivec2(0), m), 0).r;
	float d = texelFetch(land_h, clamp(c + ivec2(0, 1), ivec2(0), m), 0).r, e = texelFetch(land_h, clamp(c + ivec2(1, 1), ivec2(0), m), 0).r;
	return vec2(mix(mix(a, b, f.x), mix(d, e, f.x), f.y), length(vec2(b - a + e - d, d - a + e - b)) / 1.5);
}
void vertex() {
	how = painted ? COLOR.rgb : vec3(0.0);
	runs = UV;
	if (painted) VERTEX.y += COLOR.g * tide_off;
	w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; board = w.xz;
}
void fragment() {
	for (int i = 0; i < pit_count; i++) {
		if (distance(board, pits[i]) < 10.4) discard;
	}
	// Still, tinted casting resin with a faint skin of ripples.
	vec2 a = texture(noise_map, w.xz * 0.05 + TIME * 0.003).rb - 0.5;
	vec2 b = texture(noise_map, w.xz * 0.11 - TIME * 0.004).br - 0.5;
	float lively = painted ? mix(1.3, 2.6, how.r) : chop;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4((a.x + b.x) * 0.06 * lively, 0.0, (a.y + b.y) * 0.06 * lively, 0.0)).xyz);
	float white = 0.0;
	if (painted && how.b > 0.01) {       // where it falls it breaks up, and streams the way it goes
		vec2 way = normalize(runs + vec2(0.0001));
		float go = TIME * (0.25 + 0.55 * how.b);      // carried along a little way, over and over, two turns about
		float p1 = fract(go), p2 = fract(go + 0.5), turn = abs(2.0 * p1 - 1.0);
		vec2 near1 = w.xz - way * p1 * 2.6, near2 = w.xz - way * p2 * 2.6 + 17.0;
		float s1 = 0.0, s2 = 0.0;
		for (int i = -2; i <= 2; i++) {          // drawn out into streaks along it
			vec2 on = way * float(i) * 0.42;
			s1 += mix(texture(noise_map, (near1 + on) * 0.83).g, texture(noise_map, (near2 + on) * 0.83).g, turn) * 0.2;
			s2 += mix(texture(noise_map, (near1 + on) * 1.9).r, texture(noise_map, (near2 + on) * 1.9).r, turn) * 0.2;
		}
		float broad = texture(noise_map, w.xz * 0.11 - way * TIME * 0.01).g;
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(way.x * (s1 - 0.5), 0.0, way.y * (s2 - 0.5), 0.0)).xyz * 1.1 * smoothstep(0.02, 0.25, how.b));
		white = 0.85 * smoothstep(0.08, 0.50, how.b) * smoothstep(0.47, 0.66, s1 * 0.5 + s2 * 0.5 + 0.30 * (broad - 0.5) + 0.10 * (how.b - 0.4));
	}
	float edge = smoothstep(0.35, 0.95, pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0));
	ALBEDO = body;
	ALPHA = mix(0.80, 0.97, edge);
	ROUGHNESS = 0.05 * lively;
	SPECULAR = 0.6;
	if (clear > 0.5) {
		vec2 bed = bottom(w.xz);
		float deep = w.y - bed.x;
		float off = deep / max(bed.y, 0.05);          // and so how far it is to the edge
		vec3 shallow = painted ? mix(vec3(0.105, 0.108, 0.056), vec3(0.055, 0.135, 0.125), how.r) : vec3(0.055, 0.135, 0.125);
		vec3 dark = painted ? mix(vec3(0.030, 0.050, 0.036), body, how.r) : body;
		ALBEDO = mix(shallow, dark, smoothstep(0.1, painted ? 1.9 : 2.6, deep));
		ALPHA = mix(mix(painted ? 0.26 : 0.22, 0.90, smoothstep(0.0, painted ? 1.3 : 1.7, deep)), 0.97, edge * 0.7);
		// small waves run up the sand and leave a line of foam
		float wash = 0.26 + 0.20 * sin(TIME * 0.9 + 14.0 * texture(noise_map, w.xz * 0.013).r);
		float lace = texture(noise_map, w.xz * 0.45 + TIME * 0.01).g;
		float foam = smoothstep(wash + 0.25, wash, off) * smoothstep(0.30, 0.62, lace + 0.25);
		foam = max(foam, 0.45 * smoothstep(0.22, 0.0, abs(off - wash * 3.4)) * smoothstep(0.5, 0.7, lace));
		if (painted) foam = max(foam * smoothstep(0.35, 0.7, how.r), white * smoothstep(0.02, 0.12, deep));
		ALBEDO = mix(ALBEDO, vec3(0.82, 0.86, 0.86), foam);
		ALPHA = max(ALPHA, foam * 0.85);
		ROUGHNESS = mix(ROUGHNESS, 0.8, foam);
	}
	// pitted by the rain, and frozen over under the snow
	vec2 pit = texture(noise_map, w.xz * 0.9 + vec2(TIME * 0.9, -TIME * 0.7)).ga - 0.5;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(pit.x, 0.0, pit.y, 0.0)).xyz * 0.20 * season_wet);
	float ice = smoothstep(0.25, 0.75, season_snow);
	float drift = smoothstep(0.42, 0.62, texture(noise_map, w.xz * 0.035).r + 0.25 * texture(noise_map, w.xz * 0.21).g);
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, ice * 0.85));
	ALBEDO = mix(ALBEDO, mix(vec3(0.30, 0.40, 0.46), vec3(0.78, 0.84, 0.92), drift), ice);
	ROUGHNESS = mix(ROUGHNESS, mix(0.16, 0.85, drift), ice);
	ALPHA = mix(ALPHA, 1.0, ice);
	vec3 shade = under_cloud(w);
	ALBEDO *= shade;
	SPECULAR *= shade.g;
}
