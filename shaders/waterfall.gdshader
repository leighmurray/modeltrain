shader_type spatial;
render_mode cull_disabled, depth_draw_never;
// A mountain stream falling down its gully: white streaks that run faster the steeper it is, and ice in winter.
global uniform float season_snow;
#include "res://shaders/clouds.gdshaderinc"
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
void fragment() {
	float run = TIME * (1.0 - smoothstep(0.35, 0.8, season_snow));
	float a = texture(noise_map, vec2(UV.x * 0.16 + 0.3, UV.y * 0.022 - run * 0.16)).g;
	float b = texture(noise_map, vec2(UV.x * 0.37, UV.y * 0.05 - run * 0.30)).r;
	float ice = smoothstep(0.35, 0.8, season_snow);
	float edge = smoothstep(0.0, 0.28, UV.x) * smoothstep(1.0, 0.72, UV.x);
	float white = smoothstep(0.30, 0.72, 0.55 * a + 0.55 * b);
	ALBEDO = mix(mix(vec3(0.16, 0.24, 0.27), vec3(0.86, 0.92, 0.95), white), mix(vec3(0.42, 0.58, 0.66), vec3(0.85, 0.91, 0.96), white), ice);
	ALPHA = edge * mix(0.45 + 0.55 * white, 0.95, ice);
	ROUGHNESS = mix(0.35, 0.12, ice);
	ALBEDO *= under_cloud((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	SPECULAR = 0.5;
}
