// The shadows of the clouds, which drift across everything out of doors. The map shows one patch of sky from
// above and is laid out again and again; clouds.gd moves it along with the clouds themselves.
global uniform sampler2D cloud_map : filter_linear, repeat_enable;
global uniform vec4 cloud_at;         // how far they have drifted, how dark their shadows are, and how high they hang
global uniform vec4 cloud_sun;        // which way the light slants, and one over the size of the patch

vec3 under_cloud(vec3 p) {
	if (cloud_at.z <= 0.0) return vec3(1.0);
	vec2 q = (p.xz + cloud_sun.xy * (cloud_at.w - p.y) - cloud_at.xy) * cloud_sun.zw;
	float much = textureLod(cloud_map, q, 0.0).r * cloud_at.z * smoothstep(-24.0, -16.0, p.y);
	return mix(vec3(1.0), vec3(0.47, 0.52, 0.62), much);
}
