shader_type spatial;
// The land mask holds: r = static grass, g = painted rock, b = gravel, a = distance to track.
// Steep ground shows bare rock of its own accord.
global uniform float season_snow;
global uniform float season_wet;
global uniform float season_autumn;
global uniform float season_bloom;
uniform sampler2D land_h : filter_nearest, repeat_disable;
uniform sampler2D land_m : filter_linear, repeat_disable;
uniform sampler2D ground_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ground_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform float gravel_gain = 2.1;
uniform vec2 origin = vec2(-122.0, -61.0);
const float STEP = 0.75;
uniform ivec2 size = ivec2(326, 170);
uniform int pools = 0;              // tables cut low, and the level of the water on each
uniform vec4 pool_at[16];
uniform float pool_y[16];
uniform vec4 sands = vec4(0.0);      // the table with a tide
uniform vec4 alps = vec4(0.0);       // the mountain table: darker rock, and snow on the heights all year
uniform vec4 wood = vec4(0.0);       // the forest: dark earth and roots where it is steep, and moss over the stones
uniform vec4 pit = vec4(0.0);        // the quarry: blue-grey granite, drilled and split, and the dust of it
uniform bool painted = false;        // water and ground painted by hand, anywhere
uniform sampler2D land_w : filter_nearest, repeat_disable;       // the level of the water there, or -99
uniform sampler2D land_k : filter_linear, repeat_disable;        // mountain rock, granite, woodland, sand
uniform vec2 tide_mark = vec2(-99.0);
#include "res://shaders/clouds.gdshaderinc"
varying vec3 wpos;
varying float slope;

float h(ivec2 c) {
	return texelFetch(land_h, clamp(c, ivec2(0), size - 1), 0).r;
}

float water_level(vec2 p) {
	if (painted) {
		float y = texelFetch(land_w, clamp(ivec2(round((p - origin) / STEP)), ivec2(0), size - 1), 0).r;
		if (y > -98.0) return abs(y - tide_mark.x) < 0.01 ? tide_mark.y : y;
	}
	for (int i = 0; i < pools; i++) {
		if (p.x > pool_at[i].x && p.y > pool_at[i].y && p.x < pool_at[i].z && p.y < pool_at[i].w) return pool_y[i];
	}
	return -0.75;
}

// Where the snowplough has been: how well it cleared, and the level of the rails there.
global uniform sampler2D swept_map;
global uniform vec4 swept_at;

float swept(vec3 p) {
	if (swept_at.z <= 0.0) return 0.0;
	vec2 at = (p.xz - swept_at.xy) / swept_at.zw;
	if (at.x < 0.0 || at.y < 0.0 || at.x > 1.0 || at.y > 1.0) return 0.0;
	vec4 m = textureLod(swept_map, at, 0.0);
	return p.y < m.g * 40.0 - 12.0 + 1.25 ? m.r : 0.0;
}

void vertex() {
	ivec2 c = ivec2(round((VERTEX.xz - origin) / STEP));
	VERTEX.y = h(c);
	vec2 g = vec2(h(c + ivec2(1, 0)) - h(c - ivec2(1, 0)), h(c + ivec2(0, 1)) - h(c - ivec2(0, 1))) / (2.0 * STEP);
	slope = length(g);
	NORMAL = normalize(vec3(-g.x, 1.0, -g.y));
	TANGENT = normalize(vec3(1.0, g.x, 0.0));
	BINORMAL = normalize(vec3(0.0, g.y, 1.0));
	wpos = VERTEX;
}

void fragment() {
	vec4 mask = texture(land_m, ((wpos.xz - origin) / STEP + 0.5) / vec2(size));
	vec4 n = texture(noise_map, wpos.xz * 0.021);
	vec4 f = texture(noise_map, wpos.xz * 0.17);
	float bare = max(mask.g, smoothstep(0.95, 1.35, slope + (n.g - 0.5) * 0.4));
	float turf = mask.r * smoothstep(1.9, 3.4, mask.a * 8.0) * (1.0 - smoothstep(0.75, 1.25, slope));
	vec2 guv = wpos.xz * 0.075;
	vec3 soil = texture(ground_a, guv).rgb;
	vec3 grass = soil * mix(vec3(0.42, 0.55, 0.20), vec3(0.95, 0.85, 0.42), smoothstep(0.35, 0.8, n.r));
	vec3 gravel = mix(vec3(dot(soil, vec3(0.4))), soil, 0.45) * gravel_gain * (0.75 + 0.5 * f.g);
	vec2 ruv = vec2(wpos.x + wpos.z * 0.8, wpos.y * 1.25) * 0.07;
	vec3 rock = mix(texture(rock_a, ruv).rgb, texture(rock_a, wpos.xz * 0.07).rgb, 0.3);
	float k = smoothstep(0.35, 0.65, bare + (f.r - 0.5) * 0.5);
	vec3 c = mix(soil, grass, smoothstep(0.2, 0.7, turf + (f.g - 0.5) * 0.4));
	c = mix(c, c * vec3(1.18, 0.80, 0.55), season_autumn * 0.6 * turf);
	c = mix(c, c * vec3(0.80, 1.16, 0.72), season_bloom * 0.7 * turf);
	c = mix(c, gravel, smoothstep(0.25, 0.7, mask.b + (f.r - 0.5) * 0.35));
	if (sands.z > sands.x && wpos.x > sands.x && wpos.z > sands.y && wpos.x < sands.z && wpos.z < sands.w) {
		// firm sand, ribbed by the sea, still damp below high water and shining where it lies lowest
		float beach = smoothstep(-4.9, -5.5, wpos.y + 0.5 * (n.g - 0.5));
		float ribs = 0.5 + 0.5 * sin(wpos.z * 5.2 + wpos.x * 1.6 + 9.0 * n.r + 3.0 * f.r);
		vec3 sand = vec3(0.50, 0.40, 0.265) * (0.80 + 0.28 * f.g + 0.10 * ribs) * mix(vec3(1.0), vec3(0.80, 0.86, 0.94), smoothstep(0.45, 0.7, n.b));
		c = mix(c, sand * mix(0.62, 1.0, smoothstep(-6.0, -5.4, wpos.y)), beach);
	}
	vec2 into = min(wpos.xz - alps.xy, alps.zw - wpos.xz);
	float alpine = alps.z > alps.x ? smoothstep(-2.0, 10.0, min(into.x, into.y)) : 0.0;
	vec4 laid = painted ? texture(land_k, ((wpos.xz - origin) / STEP + 0.5) / vec2(size)) : vec4(0.0);
	alpine = max(alpine, laid.r);
	vec3 stone = rock * vec3(0.95, 0.92, 0.86);
	// dark gneiss in beds that dip a little, streaked where water runs down it
	float beds = texture(noise_map, vec2(wpos.y * 0.05 + wpos.x * 0.006, wpos.z * 0.004 + 0.3)).r;
	vec3 gneiss = pow(rock, vec3(1.35)) * mix(vec3(0.34, 0.34, 0.37), vec3(0.66, 0.60, 0.54), smoothstep(0.3, 0.7, beds)) * (0.7 + 0.6 * n.g);
	into = min(wpos.xz - pit.xy, pit.zw - wpos.xz);
	float granite = pit.z > pit.x ? smoothstep(-2.0, 6.0, min(into.x, into.y)) : 0.0;
	granite = max(granite, laid.g);
	// upright joints with a tint of iron here and there, and a paler bloom of dust along the foot of each face
	float joints = texture(noise_map, vec2((wpos.x + wpos.z * 0.7) * 0.11, wpos.y * 0.035)).r * 0.6 + f.r * 0.4;
	float cold = dot(rock, vec3(0.33));
	vec3 split = vec3(cold) * mix(vec3(0.52, 0.56, 0.62), vec3(0.98, 1.0, 1.04), smoothstep(0.3, 0.7, joints)) * (0.75 + 0.5 * n.g);
	split = mix(split, split * vec3(1.12, 0.98, 0.84), smoothstep(0.66, 0.85, f.b + 0.25 * n.r - 0.1));
	into = min(wpos.xz - wood.xy, wood.zw - wpos.xz);
	float shady = wood.z > wood.x ? smoothstep(-2.0, 8.0, min(into.x, into.y)) : 0.0;
	shady = max(shady, laid.b);
	vec3 bank = mix(soil * vec3(0.50, 0.42, 0.34), pow(rock, vec3(1.3)) * vec3(0.42, 0.40, 0.36), smoothstep(0.58, 0.72, n.b));
	bank = mix(bank, vec3(0.085, 0.115, 0.032) * (0.6 + 0.9 * f.g), smoothstep(0.42, 0.62, n.r * 0.6 + f.b * 0.4) * (1.0 - smoothstep(1.3, 2.4, slope)) * smoothstep(-0.3, 1.2, wpos.y));
	stone = mix(stone, bank, shady);
	c = mix(c, c * vec3(0.72, 0.66, 0.58), shady * (1.0 - turf) * (1.0 - smoothstep(0.25, 0.7, mask.b)));      // needles and wet earth under the trees
	c = mix(c, vec3(dot(c, vec3(0.38))) * vec3(0.98, 1.0, 1.03), granite * smoothstep(0.3, 0.7, mask.b));
	float over = wpos.y - water_level(wpos.xz) - 0.75;
	if (laid.a > 0.02) {       // a beach: dry and pale at the top, dark and firm where the waves reach
		float ribs = 0.5 + 0.5 * sin(wpos.z * 4.6 + wpos.x * 2.2 + 9.0 * n.r + 3.0 * f.r);
		vec3 sand = vec3(0.52, 0.42, 0.28) * (0.82 + 0.28 * f.g + 0.06 * ribs) * mix(0.60, 1.0, smoothstep(-0.85, -0.25, over + 0.25 * (n.g - 0.5)));
		c = mix(c, sand, smoothstep(0.30, 0.62, laid.a + (f.r - 0.5) * 0.45));
	}
	ALBEDO = mix(c, mix(mix(stone, gneiss, alpine), split, granite), k);
	// mud darkens towards the water
	ALBEDO *= mix(0.45, 1.0, smoothstep(-1.1, -0.2, over));
	NORMAL_MAP = mix(texture(ground_n, guv).rgb, texture(rock_n, ruv).rgb, k);
	ROUGHNESS = mix(0.95, 0.35, smoothstep(-0.45, -0.8, over) * 0.8);
	if (sands.z > sands.x && wpos.x > sands.x && wpos.z > sands.y && wpos.x < sands.z && wpos.z < sands.w)
		ROUGHNESS = mix(ROUGHNESS, mix(0.55, 0.12, smoothstep(0.48, 0.66, n.g + 0.2 * f.b)), smoothstep(-5.9, -6.6, wpos.y));
	// wet through, with puddles where it lies low
	ALBEDO *= mix(1.0, 0.58, season_wet);
	ROUGHNESS = mix(ROUGHNESS, mix(0.55, 0.08, smoothstep(0.56, 0.72, n.g + 0.3 * f.b) * (1.0 - smoothstep(0.1, 0.4, slope))), season_wet);
	// snow, thin along the line where trains run and off the steep faces
	float line = smoothstep(0.9, 3.2, mask.a * 8.0);
	float high = alpine * smoothstep(24.0, 37.0, wpos.y + (n.r - 0.5) * 16.0);
	float lying = smoothstep(0.0, 0.30, max(season_snow, high) * 1.15 * (1.0 - 0.8 * swept(wpos)) * (1.0 - smoothstep(0.9 + 0.5 * high, 1.9 + 0.9 * high, slope + (n.g - 0.5) * 0.8)) * mix(0.52, 1.0, line) - 0.26 * f.r - 0.16 * n.g) * step(-0.95, over);
	ALBEDO = mix(ALBEDO, vec3(0.80, 0.85, 0.93) * (0.90 + 0.16 * f.g), lying);
	ROUGHNESS = mix(ROUGHNESS, 0.85, lying);
	ALBEDO *= under_cloud(wpos);
	NORMAL_MAP_DEPTH = mix(1.2, 0.3, lying);
	SPECULAR = 0.3;
}
