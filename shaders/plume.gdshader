shader_type spatial;
// One puff of steam or smoke: a picture of a solid cloud, lit from wherever the sun is, that
// wears away into wisps as it ages.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D puffs : filter_linear_mipmap, repeat_disable;
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.5);    // towards the sun
uniform vec3 sun_light = vec3(1.0);
uniform vec3 sky_light = vec3(0.3);
varying flat vec4 what;       // tile, wear, soot, glow
varying flat vec3 toward;     // the sun, in the puff's own turned frame
varying flat float day;

void vertex() {
	what = INSTANCE_CUSTOM;
	day = COLOR.g;
	float spin = COLOR.r * 6.2831853;
	float size = length(MODEL_MATRIX[0].xyz);
	vec4 at = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	float c = cos(spin), s = sin(spin);
	vec2 q = VERTEX.xy * size;
	at.xy += vec2(q.x * c - q.y * s, q.x * s + q.y * c);
	POSITION = PROJECTION_MATRIX * at;
	vec3 l = (VIEW_MATRIX * vec4(sun_dir, 0.0)).xyz;
	toward = vec3(l.x * c + l.y * s, -l.x * s + l.y * c, l.z);
}

void fragment() {
	float tile = floor(what.x * 4.0 + 0.01);
	vec2 uv = (UV * 0.984 + 0.008 + vec2(mod(tile, 2.0), floor(tile / 2.0))) * 0.5;
	vec4 t = texture(puffs, uv);
	float wear = what.y;
	float a = smoothstep(wear * 0.72, wear * 0.72 + 0.62 - 0.2 * wear, t.a) * COLOR.a;
	float side = toward.x > 0.0 ? t.r : t.b;
	float under = (t.r + t.b) * 0.22;
	float height = toward.y > 0.0 ? t.g : under;
	vec3 w = abs(toward);
	w /= w.x + w.y + w.z;
	float face = toward.z > 0.0 ? 0.80 : 0.30 + 0.75 * (1.0 - t.a);   // thin edges shine against the sun
	float sun = side * w.x + height * w.y + face * w.z;
	float sky = 0.30 + 0.50 * t.g + 0.16 * (t.r + t.b) * 0.5;
	vec3 body = mix(vec3(0.93, 0.94, 0.96), vec3(0.115, 0.105, 0.098), what.z);
	vec3 c = body * (sun_light * sun * 1.75 + sky_light * sky) * day;
	// the fire shining up through the exhaust, seen after dark
	c += vec3(1.0, 0.36, 0.09) * what.w * (0.35 + 0.65 * (1.0 - t.g));
	ALBEDO = c;
	ALPHA = a;
}
