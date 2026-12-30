shader_type spatial;
// Static grass fibres and foam foliage: soft light through thin material.
render_mode cull_disabled, diffuse_burley;
uniform vec3 tint = vec3(1.0);
uniform float gradient_height = 1.0;
uniform float root_shade = 0.35;
uniform float up_bias = 0.6;
uniform float through = 0.4;
uniform float lift = 0.0; // stands in for backlight where the renderer has none
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
varying float h;
varying vec3 world;

void vertex() {
	h = clamp(VERTEX.y / gradient_height, 0.0, 1.0);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), up_bias));
}

void fragment() {
	// Normals lean upwards on purpose, so both sides of a leaf are lit alike.
	float n = texture(noise_map, world.xz * 0.31 + world.y * 0.23).g;
	vec3 c = tint * COLOR.rgb * mix(root_shade, 1.0, h) * (0.65 + 0.7 * n);
	ALBEDO = c;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	BACKLIGHT = c * through;
	EMISSION = c * lift;
}
