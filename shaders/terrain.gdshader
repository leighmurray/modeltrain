shader_type spatial;
// COLOR: r = static grass, g = bare rock, b = gravel (lane and station yard).
uniform sampler2D ground_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ground_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform float gravel_gain = 2.1;
varying vec3 wpos;

void vertex() {
	wpos = VERTEX;
}

void fragment() {
	vec4 n = texture(noise_map, wpos.xz * 0.021);
	vec4 f = texture(noise_map, wpos.xz * 0.17);
	vec2 guv = wpos.xz * 0.075;
	vec3 soil = texture(ground_a, guv).rgb;
	vec3 grass = soil * mix(vec3(0.42, 0.55, 0.20), vec3(0.95, 0.85, 0.42), smoothstep(0.35, 0.8, n.r));
	vec3 gravel = mix(vec3(dot(soil, vec3(0.4))), soil, 0.45) * gravel_gain * (0.75 + 0.5 * f.g);
	vec2 ruv = vec2(wpos.x + wpos.z * 0.8, wpos.y * 1.25) * 0.07;
	vec3 rock = mix(texture(rock_a, ruv).rgb, texture(rock_a, wpos.xz * 0.07).rgb, 0.3);
	float k = smoothstep(0.35, 0.65, COLOR.g + (f.r - 0.5) * 0.5);
	vec3 c = mix(soil, grass, smoothstep(0.2, 0.7, COLOR.r + (f.g - 0.5) * 0.4));
	c = mix(c, gravel, smoothstep(0.25, 0.7, COLOR.b + (f.r - 0.5) * 0.35));
	ALBEDO = mix(c, rock * vec3(0.95, 0.92, 0.86), k);
	// mud darkens towards the water
	ALBEDO *= mix(0.45, 1.0, smoothstep(-1.1, -0.2, wpos.y));
	NORMAL_MAP = mix(texture(ground_n, guv).rgb, texture(rock_n, ruv).rgb, k);
	NORMAL_MAP_DEPTH = 1.2;
	ROUGHNESS = mix(0.95, 0.35, smoothstep(-0.45, -0.8, wpos.y) * 0.8);
	SPECULAR = 0.3;
}
