shader_type spatial;
// One weathered surface for everything that was modelled: base maps plus grime in the
// hollows, track dust creeping up from the rails, rust and a little edge wear.
render_mode cull_back;

uniform vec4 tint : source_color = vec4(1.0);
uniform bool textured = false;
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable; // cavity, roughness, height
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable; // cloud, speckle, streak, scratch
uniform float uv_scale = 1.0;
uniform float normal_depth = 1.0;
uniform float metallic = 0.0;
uniform float roughness = 0.6;
uniform float specular = 0.5;
uniform float clearcoat = 0.0;
uniform float grime = 0.25;
uniform float dust = 0.0;
uniform float dust_top = 2.0;
uniform float rust = 0.0;
uniform float scratches = 0.0;
uniform vec4 glow : source_color = vec4(0.0);
uniform float glow_energy = 0.0;

varying vec3 opos;
varying vec3 onrm;

void vertex() {
	opos = VERTEX;
	onrm = NORMAL;
}

vec4 tri(vec3 p, vec3 w) {
	return texture(noise_map, p.zy) * w.x + texture(noise_map, p.xz) * w.y + texture(noise_map, p.xy) * w.z;
}

void fragment() {
	vec3 w = pow(abs(normalize(onrm)), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec4 big = tri(opos * 0.11, w);
	vec4 fine = tri(opos * 0.55 + 0.37, w);
	vec3 c = tint.rgb * COLOR.rgb;
	float r = roughness;
	float cavity = 1.0;
	if (textured) {
		vec2 uv = UV * uv_scale;
		vec3 orm = texture(orm_map, uv).rgb;
		c *= texture(albedo_map, uv).rgb;
		r = mix(r, orm.g, 0.7);
		cavity = orm.r;
		NORMAL_MAP = texture(normal_map, uv).rgb;
		NORMAL_MAP_DEPTH = normal_depth;
		AO = mix(1.0, clamp(cavity * 1.6, 0.0, 1.0), 0.6);
	}
	float dirt = clamp(big.r * 0.65 + fine.b * 0.5 - 0.28, 0.0, 1.0) * grime * 1.6;
	c = mix(c, c * vec3(0.30, 0.27, 0.23), clamp(dirt, 0.0, 1.0));
	r = mix(r, 0.88, clamp(dirt * 0.9, 0.0, 1.0));
	r = clamp(r + (fine.g - 0.5) * 0.14 + (big.g - 0.5) * 0.1, 0.04, 1.0);
	float m = metallic * (1.0 - clamp(dirt, 0.0, 0.8));
	float d = dust * smoothstep(dust_top, dust_top * 0.12, opos.y + (fine.r - 0.5) * 0.9) * (0.45 + 0.7 * fine.b);
	d += dust * 0.35 * smoothstep(0.75, 1.0, normalize(onrm).y) * big.r;
	d = clamp(d, 0.0, 0.92);
	c = mix(c, vec3(0.150, 0.108, 0.072) * (0.7 + 0.5 * fine.g), d);
	r = mix(r, 0.95, d);
	m *= 1.0 - d;
	float ru = smoothstep(1.02 - rust, 1.25 - rust, big.b * 0.55 + fine.g * 0.55 + 0.12);
	c = mix(c, mix(vec3(0.105, 0.040, 0.016), vec3(0.27, 0.105, 0.035), fine.r), ru);
	r = mix(r, 0.93, ru);
	m *= 1.0 - ru;
	float sc = fine.a * scratches;
	c = mix(c, c * 1.7 + 0.03, sc);
	ALBEDO = c;
	ROUGHNESS = r;
	METALLIC = m;
	SPECULAR = specular;
	CLEARCOAT = clearcoat * (1.0 - clamp(dirt + d, 0.0, 1.0));
	CLEARCOAT_ROUGHNESS = 0.12;
	EMISSION = glow.rgb * glow_energy;
}
