shader_type spatial;
// The land mask holds: r = static grass, g = painted rock, b = gravel, a = distance to track.
// Steep ground shows bare rock of its own accord.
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
varying vec3 wpos;
varying float slope;

float h(ivec2 c) {
	return texelFetch(land_h, clamp(c, ivec2(0), size - 1), 0).r;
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
	c = mix(c, gravel, smoothstep(0.25, 0.7, mask.b + (f.r - 0.5) * 0.35));
	ALBEDO = mix(c, rock * vec3(0.95, 0.92, 0.86), k);
	// mud darkens towards the water
	ALBEDO *= mix(0.45, 1.0, smoothstep(-1.1, -0.2, wpos.y));
	NORMAL_MAP = mix(texture(ground_n, guv).rgb, texture(rock_n, ruv).rgb, k);
	NORMAL_MAP_DEPTH = 1.2;
	ROUGHNESS = mix(0.95, 0.35, smoothstep(-0.45, -0.8, wpos.y) * 0.8);
	SPECULAR = 0.3;
}
