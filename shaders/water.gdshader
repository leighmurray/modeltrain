shader_type spatial;
render_mode cull_back;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
varying vec3 w;
void vertex() { w = VERTEX; }
void fragment() {
	// Still, tinted casting resin with a faint skin of ripples.
	vec2 a = texture(noise_map, w.xz * 0.05 + TIME * 0.003).rb - 0.5;
	vec2 b = texture(noise_map, w.xz * 0.11 - TIME * 0.004).br - 0.5;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4((a.x + b.x) * 0.06, 0.0, (a.y + b.y) * 0.06, 0.0)).xyz);
	float edge = smoothstep(0.35, 0.95, pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0));
	ALBEDO = vec3(0.020, 0.028, 0.016);
	ALPHA = mix(0.80, 0.97, edge);
	ROUGHNESS = 0.05;
	SPECULAR = 0.6;
}
