shader_type spatial;
// What is seen out of a window of the room, far off and out of focus: sky, and trees if it looks out and not up.
render_mode unshaded, cull_disabled;

uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform float gone = 0.0;
uniform float night = 0.0;
uniform float dull = 0.0;
uniform float skylight = 0.0;
global uniform float season_snow;
varying vec3 where;

void vertex() {
	where = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (gone > 0.0) {
		float speck = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
		if (speck < gone) {
			discard;
		}
	}
	vec3 way = normalize(where - CAMERA_POSITION_WORLD);
	float up = way.y;
	float turn = atan(way.x, way.z);
	// a garden some way off, a little lower than the window
	vec3 day = mix(vec3(0.80, 0.90, 1.0), vec3(0.34, 0.56, 0.90), clamp(up * 1.6, 0.0, 1.0));
	float wisps = texture(noise_map, vec2(turn * 0.35, up * 0.9) + TIME * 0.0006).r;
	day = mix(day, vec3(1.0), smoothstep(0.45, 0.8, wisps) * 0.65);
	day = mix(day, vec3(0.62, 0.66, 0.70), dull * 0.85);
	vec3 dusk = mix(vec3(0.95, 0.50, 0.26), vec3(0.16, 0.22, 0.42), clamp(up * 2.5 + 0.35, 0.0, 1.0));
	vec3 dark = mix(vec3(0.030, 0.042, 0.085), vec3(0.008, 0.012, 0.030), clamp(up * 2.0, 0.0, 1.0));
	vec3 sky = night < 0.5 ? mix(day, dusk, smoothstep(0.08, 0.5, night)) : mix(dusk, dark, smoothstep(0.5, 0.95, night));
	float clumps = texture(noise_map, vec2(turn * 0.9, up * 1.3)).r - 0.5;
	float crown = texture(noise_map, vec2(turn * 0.3, 0.3)).r * 0.30 - 0.13 + clumps * 0.12;
	float trees = smoothstep(0.03, -0.03, up - crown) * (1.0 - skylight);
	float leaf = 0.5 + clumps + 0.5 * (texture(noise_map, vec2(turn * 2.6, up * 3.4)).r - 0.5);
	vec3 green = mix(vec3(0.10, 0.17, 0.06), vec3(0.30, 0.37, 0.18), smoothstep(0.25, 0.75, leaf));
	vec3 lawn = vec3(0.34, 0.40, 0.22) * (0.65 + 0.7 * texture(noise_map, vec2(turn * 1.1, up * 2.6)).r);
	lawn = mix(lawn, vec3(0.50, 0.45, 0.36), smoothstep(0.03, 0.0, abs(up + 0.44 + 0.1 * sin(turn * 3.0))) * 0.8);      // a garden path
	vec3 garden = mix(green, lawn, smoothstep(-0.14, -0.24, up));
	garden = mix(garden, vec3(0.80, 0.84, 0.90), season_snow * mix(0.35, 0.95, smoothstep(-0.12, -0.24, up)));
	garden *= mix(mix(1.0, 0.62, dull), 0.035, smoothstep(0.1, 0.8, night));
	vec3 c = mix(sky, garden, trees);
	// the glass gives back a little of the lamplit room
	c += vec3(0.055, 0.034, 0.016) * smoothstep(0.5, 1.0, night);
	ALBEDO = c * 0.9;
}
