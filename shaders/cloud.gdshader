shader_type spatial;
// A handful of cotton wool: the same lumps drawn over and over, each a little larger and thinner than the last,
// so that fibres stand out all round it. `fade` pulls it apart until there is nothing left.
render_mode unshaded, blend_mix, depth_draw_always, cull_back, shadows_disabled;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.5);
uniform vec3 sun_light = vec3(1.0);
uniform vec3 sky_light = vec3(0.3);
uniform float fade = 1.0;
uniform float grey = 0.0;
const float PILE = 2.6;               // how long the fibres are
varying float shell;
varying float hollow;
varying vec3 at;
varying vec3 out_;
varying vec3 facing;

void vertex() {
	shell = INSTANCE_CUSTOM.x;
	hollow = COLOR.r;
	at = VERTEX;
	out_ = NORMAL;
	// the outer fibres lie this way and that
	vec4 n = textureLod(noise_map, VERTEX.xz * 0.021 + VERTEX.y * 0.013, 0.0);
	vec3 pull = NORMAL + (vec3(n.r, n.g, textureLod(noise_map, VERTEX.zy * 0.027, 0.0).r) - 0.5) * 1.5 * shell;
	VERTEX += pull * PILE * shell;
	facing = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 w = pow(abs(normalize(out_)), vec3(3.0));
	w /= w.x + w.y + w.z;
	vec4 tufts = texture(noise_map, at.zy * 0.055) * w.x + texture(noise_map, at.xz * 0.055) * w.y + texture(noise_map, at.xy * 0.055) * w.z;
	vec4 hair = texture(noise_map, at.zy * 0.19) * w.x + texture(noise_map, at.xz * 0.19) * w.y + texture(noise_map, at.xy * 0.19) * w.z;
	float wool = clamp(0.58 * tufts.r + 0.56 * hair.g, 0.0, 1.0);
	float much = 1.25 * shell + 1.3 * (1.0 - fade) * (1.0 - fade) - 0.28 - 0.5 * (1.0 - smoothstep(0.0, 0.1, shell)) * fade;
	float a = smoothstep(much, much + 0.42, wool) * mix(1.0, 0.45, shell) * smoothstep(0.0, 0.5, fade);
	if (a < 0.012) discard;
	vec3 n = normalize(facing + (vec3(tufts.r, hair.r, tufts.g) - 0.5) * 0.7);
	float sun = smoothstep(-0.75, 1.0, dot(n, sun_dir));
	float deep = hollow * mix(0.80, 1.0, shell) * (0.82 + 0.36 * wool);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float shine = pow(max(dot(-v, sun_dir), 0.0), 3.0) * shell;      // thin edges light up against the sun
	vec3 c = sun_light * (0.10 + 0.90 * sun) * deep * (1.0 + 0.7 * shine) + sky_light * (0.62 + 0.38 * n.y) * mix(0.55, 1.0, hollow);
	ALBEDO = c * mix(vec3(0.94, 0.945, 0.95), vec3(0.50, 0.52, 0.56), grey);
	ALPHA = a;
}
