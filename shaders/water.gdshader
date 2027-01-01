shader_type spatial;
render_mode cull_back;
global uniform float season_snow;
global uniform float season_wet;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform vec2 pits[16];      // turntable pits are drained: no water there
uniform int pit_count = 0;
uniform vec3 body = vec3(0.020, 0.028, 0.016);
uniform float chop = 1.0;
varying vec3 w;
varying vec2 board;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; board = w.xz; }
void fragment() {
	for (int i = 0; i < pit_count; i++) {
		if (distance(board, pits[i]) < 10.4) discard;
	}
	// Still, tinted casting resin with a faint skin of ripples.
	vec2 a = texture(noise_map, w.xz * 0.05 + TIME * 0.003).rb - 0.5;
	vec2 b = texture(noise_map, w.xz * 0.11 - TIME * 0.004).br - 0.5;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4((a.x + b.x) * 0.06 * chop, 0.0, (a.y + b.y) * 0.06 * chop, 0.0)).xyz);
	float edge = smoothstep(0.35, 0.95, pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0));
	ALBEDO = body;
	ALPHA = mix(0.80, 0.97, edge);
	ROUGHNESS = 0.05 * chop;
	SPECULAR = 0.6;
	// pitted by the rain, and frozen over under the snow
	vec2 pit = texture(noise_map, w.xz * 0.9 + vec2(TIME * 0.9, -TIME * 0.7)).ga - 0.5;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(pit.x, 0.0, pit.y, 0.0)).xyz * 0.20 * season_wet);
	float ice = smoothstep(0.25, 0.75, season_snow);
	float drift = smoothstep(0.42, 0.62, texture(noise_map, w.xz * 0.035).r + 0.25 * texture(noise_map, w.xz * 0.21).g);
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, ice * 0.85));
	ALBEDO = mix(ALBEDO, mix(vec3(0.30, 0.40, 0.46), vec3(0.78, 0.84, 0.92), drift), ice);
	ROUGHNESS = mix(ROUGHNESS, mix(0.16, 0.85, drift), ice);
	ALPHA = mix(ALPHA, 1.0, ice);
}
