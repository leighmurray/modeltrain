shader_type spatial;
// Static grass. Each tuft stands on the land wherever that is now, and lies hidden where the
// land mask says that nothing grows.
render_mode cull_disabled, diffuse_burley;
global uniform float season_snow;
global uniform float season_wet;
global uniform float season_autumn;
global uniform float season_bloom;
uniform sampler2D land_h : filter_nearest, repeat_disable;
uniform sampler2D land_m : filter_linear, repeat_disable;
uniform sampler2D land_o : filter_nearest, repeat_disable, hint_default_black;      // the squares that are not part of the land
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform float lift = 0.0;
uniform vec2 origin = vec2(-122.0, -61.0);
const float STEP = 0.75;
uniform ivec2 size = ivec2(326, 170);
uniform int lawns = 0;
uniform vec4 lawn[8];               // the gardens, where a trace of gravel in the mask stands for mown grass
uniform int pools = 0;              // tables cut low, and the level of the water on each
uniform vec4 pool_at[16];
uniform float pool_y[16];
uniform bool painted = false;
uniform sampler2D land_w : filter_nearest, repeat_disable;
uniform vec2 tide_mark = vec2(-99.0);
#include "res://shaders/clouds.gdshaderinc"
varying float up;
varying vec3 shade;
varying vec3 world;
varying flat float who;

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

void vertex() {
	vec2 g = (MODEL_MATRIX[3].xz - origin) / STEP;
	ivec2 c = ivec2(floor(g));
	vec2 f = g - vec2(c);
	float a = h(c), b = h(c + ivec2(1, 0)), d = h(c + ivec2(0, 1)), e = h(c + ivec2(1, 1));
	float y = mix(mix(a, b, f.x), mix(d, e, f.x), f.y);
	float slope = length(vec2(b - a + e - d, d - a + e - b)) / (2.0 * STEP);
	vec4 mask = textureLod(land_m, (g + 0.5) / vec2(size), 0.0);
	float grows = mask.r * smoothstep(1.9, 3.4, mask.a * 8.0) * smoothstep(1.25, 0.75, slope) * step(0.05, y - water_level(MODEL_MATRIX[3].xz));
	grows *= 1.0 - step(0.001, texelFetch(land_o, clamp(c, ivec2(0), size - 2), 0).r);
	float luck = fract(sin(dot(floor(MODEL_MATRIX[3].xz * 64.0), vec2(12.9898, 78.233))) * 43758.5453);
	up = clamp(VERTEX.y, 0.0, 1.0);
	who = fract(luck * 91.7);
	VERTEX.y *= 1.0 - 0.42 * season_snow;       // weighed down
	vec2 stands = MODEL_MATRIX[3].xz;
	for (int i = 0; i < lawns; i++) {
		if (stands.x > lawn[i].x && stands.y > lawn[i].y && stands.x < lawn[i].z && stands.y < lawn[i].w) {
			VERTEX.y *= mix(1.0, 0.26, smoothstep(0.03, 0.08, mask.b));
			break;
		}
	}
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.6));
	if (grows < luck * 0.98 + 0.01) {
		VERTEX = vec3(0.0, -400.0, 0.0);
	} else {
		// straight up, whichever way the tuft leans, or on high ground it would hang out over the edge
		mat3 m = mat3(MODEL_MATRIX);
		VERTEX += y * vec3(m[0].y / dot(m[0], m[0]), m[1].y / dot(m[1], m[1]), m[2].y / dot(m[2], m[2]));
	}
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	shade = under_cloud(world);
}

void fragment() {
	float n = texture(noise_map, world.xz * 0.31).g;
	vec3 c = COLOR.rgb * mix(0.35, 1.0, up) * (0.65 + 0.7 * n);
	c = mix(c, c * vec3(1.45, 0.86, 0.50), season_autumn * (0.35 + 0.6 * who));
	c = mix(c, c * vec3(0.80, 1.25, 0.70), season_bloom);
	// wild flowers in the spring grass
	c = mix(c, who < 0.03 ? vec3(0.85, 0.82, 0.78) : vec3(0.80, 0.60, 0.06), season_bloom * step(who, 0.055) * smoothstep(0.45, 0.75, up));
	c *= mix(1.0, 0.70, season_wet);
	c = mix(c, vec3(0.78, 0.84, 0.92), season_snow * (0.30 + 0.62 * step(0.35, who)) * smoothstep(0.1, 0.6, up + n * 0.4));
	c *= shade;
	ALBEDO = c;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	BACKLIGHT = c * 0.4;
	EMISSION = c * lift;
}
