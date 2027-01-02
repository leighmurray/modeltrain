// One weathered surface for everything that was modelled: base maps plus grime in the
// hollows, track dust creeping up from the rails, rust and a little edge wear.

global uniform float season_snow;
global uniform float season_wet;
// tunnels the player has made: how far in, and the level of the rails; then where the map lies
global uniform sampler2D tunnel_map;
global uniform vec4 tunnel_at;
#ifdef MIXED
// Everything a model is made of, in one: each corner says which row of a table its surface is in.
uniform sampler2D slots : filter_nearest, repeat_disable;
uniform sampler2DArray albedo_maps : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normal_maps : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray orm_maps : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform ivec2 livery = ivec2(-1);        // the rows that are painted to order, and the paint
uniform vec4 paint_a : source_color = vec4(1.0);
uniform vec4 paint_b : source_color = vec4(1.0);
uniform float night = 0.0;
varying flat vec4 s0;
varying flat vec4 s1;
varying flat vec4 s2;
varying flat vec4 s3;
varying flat vec4 s4;
#define tint s0
#define roughness s0.a
#define metallic s1.x
#define specular s1.y
#define clearcoat s1.z
#define grime s1.w
#define dust s2.x
#define dust_top s2.y
#define rust s2.z
#define scratches s2.w
#define glow s3
#define glow_energy (s3.a * night)
#define textured (s4.x > -0.5)
#define uv_scale s4.y
#define normal_depth s4.z
#define outdoors s4.w
#else
uniform float outdoors = 1.0;     // 0 for what never gets wet or snowed on
uniform vec4 tint : source_color = vec4(1.0);
uniform bool textured = false;
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable; // cavity, roughness, height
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
#endif
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable; // cloud, speckle, streak, scratch

// The tunnel runs round a curve and then straight along the back: x of the curve's centre,
// radius, angle where the tunnel starts, and its length. Zero length switches this off.
uniform vec4 tunnel = vec4(0.0);

#include "res://shaders/clouds.gdshaderinc"
varying vec3 wpos;
varying vec3 shade;
varying vec3 opos;
varying vec3 onrm;
varying vec3 wnrm;

// Where the snowplough has been: how well it cleared, and the level of the rails there.
global uniform sampler2D swept_map;
global uniform vec4 swept_at;

float swept(vec3 p) {
	if (swept_at.z <= 0.0) return 0.0;
	vec2 at = (p.xz - swept_at.xy) / swept_at.zw;
	if (at.x < 0.0 || at.y < 0.0 || at.x > 1.0 || at.y > 1.0) return 0.0;
	vec4 m = textureLod(swept_map, at, 0.0);
	return p.y < m.g * 40.0 - 12.0 + 1.25 ? m.r : 0.0;
}

#ifdef WALKS
// How a figure walks. Every corner knows which limb it is of and the height that is hung from, in UV2.y; how far it is
// through a pair of steps and how wide they are comes from gait.gd, for each figure by itself or for each of a crowd.
instance uniform vec2 gait = vec2(0.0);

vec3 swing(vec3 v, vec2 on, vec2 pivot) {
	v.xy -= pivot;
	return vec3(v.x * on.x - v.y * on.y + pivot.x, v.x * on.y + v.y * on.x + pivot.y, v.z);
}
#endif

void vertex() {
#ifdef WALKS
	float limb = 1.0 - UV2.y;
	vec2 step_ = gait + INSTANCE_CUSTOM.xy;
	bool laden = step_.y < 0.0;                           // something is in their hands: only the legs go
	step_.y = abs(step_.y);
	if (limb > 1.0 && step_.y > 0.001) {
		float which = floor(limb / 10.0);
		float hung = limb - which * 10.0 - 2.0;
		float go = sin(step_.x) * step_.y;
		float a = which < 1.5 ? go : which < 2.5 ? -go : laden ? 0.0 : which < 3.5 ? -go * 0.8 : which < 4.5 ? go * 0.8 : 0.0;
		vec2 on = vec2(cos(a), sin(a));
		VERTEX = swing(VERTEX, on, vec2(0.0, hung));
		NORMAL = swing(NORMAL, on, vec2(0.0));
		// An arm that is a model of its own goes with the shoulder that it is hung on.
		vec3 loose = which > 2.5 && hung < 0.005 ? vec3(0.0, 1.42, 0.2) : vec3(0.0);
		VERTEX += loose;
		if (!laden) {
			float hips = which > 2.5 && which < 4.5 ? (hung < 0.005 ? 1.42 : hung) * 0.61 : hung;
			VERTEX.y -= hips * (1.0 - cos(go));           // the hips come down as the feet go apart
			float roll = 0.10 * step_.y * cos(step_.x);       // and it waddles a little
			VERTEX.yz = vec2(VERTEX.y * cos(roll) - VERTEX.z * sin(roll), VERTEX.y * sin(roll) + VERTEX.z * cos(roll));
		}
		VERTEX -= loose;
	}
#endif
#ifdef MIXED
	int row = int(UV2.x + 0.5);
	s0 = texelFetch(slots, ivec2(0, row), 0);
	s1 = texelFetch(slots, ivec2(1, row), 0);
	s2 = texelFetch(slots, ivec2(2, row), 0);
	s3 = texelFetch(slots, ivec2(3, row), 0);
	s4 = texelFetch(slots, ivec2(4, row), 0);
	if (row == livery.x) s0.rgb = paint_a.rgb;
	if (row == livery.y) s0.rgb = paint_b.rgb;
#endif
	opos = VERTEX;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	shade = outdoors > 0.5 ? under_cloud(wpos) : vec3(1.0);
	onrm = NORMAL;
	wnrm = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

// Daylight reaching a point: 1 in the open, fading with distance from the nearer mouth.
float daylight(vec3 p) {
	if (tunnel_at.z > 0.0 && outdoors > 0.5) {
		vec2 at = (p.xz - tunnel_at.xy) / tunnel_at.zw;
		if (at.x > 0.0 && at.y > 0.0 && at.x < 1.0 && at.y < 1.0) {
			vec4 m = textureLod(tunnel_map, at, 0.0);
			if (m.r > 0.004 && p.y < m.g * 40.0 - 12.0 + 6.9 && p.y > m.g * 40.0 - 13.5) {
				return mix(0.15, 1.0, exp(-max(m.r * 40.0 - 1.0, 0.0) / 8.0));
			}
		}
	}
	if (tunnel.w <= 0.0 || p.z > 0.0 || p.y > 7.0) {
		return 1.0;
	}
	vec2 q = vec2(p.x - tunnel.x, p.z);
	bool bend = q.x > 0.0;
	float along = bend ? tunnel.y * (atan(-q.y, q.x) - tunnel.z) : tunnel.y * (1.5707963 - tunnel.z) - q.x;
	float aside = abs((bend ? length(q) : -q.y) - tunnel.y);
	float deep = min(along, tunnel.w - along);
	return aside > 2.9 ? 1.0 : mix(0.15, 1.0, exp(-max(deep - 1.0, 0.0) / 8.0));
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
#ifdef MIXED
		vec3 orm = texture(orm_maps, vec3(uv, s4.x)).rgb;
		c *= texture(albedo_maps, vec3(uv, s4.x)).rgb;
		NORMAL_MAP = texture(normal_maps, vec3(uv, s4.x)).rgb;
#else
		vec3 orm = texture(orm_map, uv).rgb;
		c *= texture(albedo_map, uv).rgb;
		NORMAL_MAP = texture(normal_map, uv).rgb;
#endif
		r = mix(r, orm.g, 0.7);
		cavity = orm.r;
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
	float day = daylight(wpos);
	// Rain darkens everything and leaves it shining; snow settles on whatever faces the sky.
	float open = outdoors * smoothstep(0.90, 0.99, day);
	float top = normalize(wnrm).y;
	float soak = season_wet * open;
	c *= mix(1.0, 0.66, soak * clamp(0.45 + 0.55 * top, 0.0, 1.0));
	r = mix(r, 0.16 + 0.2 * fine.g, soak * clamp(0.35 + 0.5 * top, 0.0, 1.0));
	float lying = smoothstep(0.0, 0.22, season_snow * 1.12 * (1.0 - 0.92 * swept(wpos)) * open * smoothstep(0.38, 0.80, top + (fine.r - 0.5) * 0.25) - 0.30 * big.g - 0.12);
	c = mix(c, vec3(0.80, 0.85, 0.92) * (0.9 + 0.15 * fine.g), lying);
	r = mix(r, 0.82, lying);
	m *= 1.0 - lying;
	ALBEDO = c * day * shade;
	ROUGHNESS = r;
	METALLIC = m;
	SPECULAR = specular * day * shade.g;
	CLEARCOAT = clearcoat * day * (1.0 - clamp(dirt + d, 0.0, 1.0)) * (1.0 - lying);
	CLEARCOAT_ROUGHNESS = 0.12;
	EMISSION = glow.rgb * glow_energy;
}
