shader_type spatial;
// Static grass fibres and foam foliage: soft light through thin material.
render_mode cull_disabled, diffuse_burley;
global uniform float season_snow;
global uniform float season_wet;
global uniform float season_autumn;
global uniform float season_bare;
global uniform float season_bloom;
uniform float evergreen = 0.0;
uniform vec3 tint = vec3(1.0);
uniform float gradient_height = 1.0;
uniform float root_shade = 0.35;
uniform float up_bias = 0.6;
uniform float through = 0.4;
uniform float lift = 0.0; // stands in for backlight where the renderer has none
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
#include "res://shaders/clouds.gdshaderinc"
varying float h;
varying vec3 sky_shade;
varying vec3 world;
varying flat float leaf;          // a number of its own for each leaf, and for each tree
varying flat float tree;
varying float low;

void vertex() {
	h = clamp(VERTEX.y / gradient_height, 0.0, 1.0);
	leaf = fract(sin(dot(floor(VERTEX * 40.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	tree = fract(sin(dot(floor(MODEL_MATRIX[3].xz * 8.0), vec2(39.346, 11.135))) * 24634.6345);
	low = 1.0 - smoothstep(2.0, 2.8, VERTEX.y);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	sky_shade = under_cloud(world);
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), up_bias));
}

void fragment() {
	// Normals lean upwards on purpose, so both sides of a leaf are lit alike.
	float n = texture(noise_map, world.xz * 0.31 + world.y * 0.23).g;
	vec3 c = tint * COLOR.rgb * mix(root_shade, 1.0, h) * (0.65 + 0.7 * n);
	float turns = 1.0 - evergreen;
	if (leaf < season_bare * turns * mix(0.985, 0.35, low)) {
		discard;                       // fallen; hedges and bushes keep a few
	}
	float shade = mix(root_shade, 1.0, h) * (0.65 + 0.7 * n);
	vec3 gold = mix(mix(vec3(0.46, 0.29, 0.030), vec3(0.42, 0.145, 0.018), smoothstep(0.25, 0.6, tree)), vec3(0.24, 0.070, 0.022), smoothstep(0.65, 0.95, tree));
	c = mix(c, gold * shade * (0.75 + 0.5 * leaf), turns * clamp(season_autumn * 1.6 - leaf * 0.6, 0.0, 1.0));
	// one tree in three is in blossom in spring, and the rest are a fresher green
	c = mix(c, c * vec3(1.35, 1.35, 0.9), turns * season_bloom);
	c = mix(c, mix(vec3(0.80, 0.70, 0.72), vec3(0.72, 0.42, 0.50), step(0.17, tree)) * mix(0.55, 1.0, h), turns * season_bloom * step(tree, 0.34) * step(leaf, 0.72) * (1.0 - low));
	c *= mix(1.0, 0.72, season_wet);
	c = mix(c, vec3(0.78, 0.84, 0.92) * (0.75 + 0.3 * n), season_snow * mix(step(leaf, 0.35), smoothstep(0.35, 0.75, n + leaf * 0.35), evergreen) * mix(0.9, 0.78, evergreen));
	c *= sky_shade;
	ALBEDO = c;
	ROUGHNESS = mix(0.85, 0.5, season_wet);
	SPECULAR = 0.2;
	BACKLIGHT = c * through;
	EMISSION = c * lift;
}
