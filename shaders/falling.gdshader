shader_type spatial;
// Rain, snow or dead leaves, all worked out here from the number of each piece. They fall in a box
// round whatever is being looked at, which grows as the camera draws back, and only over the tables.
render_mode unshaded, cull_disabled, shadows_disabled, skip_vertex_transform, depth_draw_never, fog_disabled;
uniform int kind = 0;            // 0 rain, 1 snow, 2 leaves
uniform vec3 centre;
uniform float reach = 60.0;
uniform float amount = 1.0;
uniform vec2 wind = vec2(0.0);
uniform vec4 bounds = vec4(-122.0, -61.0, 121.75, 65.75);
uniform vec3 light = vec3(1.0);
varying float fade;
varying flat float mine;

vec3 rnd(float n) {
	return fract(sin(vec3(n * 12.9898, n * 78.233, n * 39.425) + 1.7) * vec3(43758.5453, 22578.1459, 19642.3490));
}

void vertex() {
	float id = float(INSTANCE_ID);
	vec3 r = rnd(id + 1.0);
	mine = r.x;
	vec3 box = vec3(reach * 2.0, reach * 1.1 + 10.0, reach * 2.0);
	float big = reach / 60.0;
	float speed = (kind == 0 ? 62.0 + 20.0 * r.y : (kind == 1 ? 6.5 + 3.0 * r.y : 5.0 + 2.5 * r.y)) * sqrt(big);
	vec3 p;
	p.y = box.y * (1.0 - fract(r.z + TIME * speed / box.y));
	float fallen = box.y - p.y;
	vec2 q = r.xy * box.xz + wind * fallen / speed * (kind == 0 ? 1.0 : 1.6);
	if (kind > 0) {
		q += vec2(sin(TIME * (0.7 + r.x) + r.z * 40.0), cos(TIME * (0.6 + r.y) + r.x * 40.0)) * (kind == 1 ? 1.2 : 2.6);
	}
	p.xz = centre.xz + box.xz * (fract((q - centre.xz) / box.xz) - 0.5);
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 to = normalize(eye - p);
	vec3 up = kind == 0 ? normalize(vec3(-wind.x / speed, 1.0, -wind.y / speed)) : INV_VIEW_MATRIX[1].xyz;
	vec3 side = normalize(cross(up, to));
	vec2 s = kind == 0 ? vec2(0.045, 2.0) : (kind == 1 ? vec2(0.24) * (0.6 + 0.8 * r.x) : vec2(0.34, 0.26));
	if (kind == 2) {
		float a = TIME * (1.0 + 2.0 * r.x) + r.y * 6.3;
		s.x *= abs(cos(a)) * 0.85 + 0.15;
		side = normalize(side * cos(a * 0.6) + up * sin(a * 0.6));
		up = normalize(cross(to, side));
	}
	s *= big;
	p += side * VERTEX.x * s.x + up * VERTEX.y * s.y;
	float here = step(rnd(id + 91.0).z, amount) * step(bounds.x, p.x) * step(p.x, bounds.z) * step(bounds.y, p.z) * step(p.z, bounds.w);
	fade = smoothstep(2.0, 7.0, distance(eye, p)) * smoothstep(1.0, 0.8, length(p.xz - centre.xz) / reach);
	POSITION = here > 0.5 ? PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0) : vec4(2.0, 2.0, 2.0, 1.0);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	if (kind == 0) {
		ALBEDO = vec3(0.80, 0.86, 0.92) * light;
		ALPHA = 0.50 * fade * (1.0 - q.x * q.x) * smoothstep(1.0, 0.2, abs(q.y));
	} else if (kind == 1) {
		ALBEDO = vec3(0.95, 0.97, 1.0) * light;
		ALPHA = 0.92 * fade * smoothstep(1.0, 0.35, length(q));
	} else {
		ALBEDO = mix(vec3(0.42, 0.24, 0.03), vec3(0.30, 0.09, 0.02), mine) * light;
		ALPHA = fade * smoothstep(1.0, 0.8, length(q * vec2(1.0, 1.3)));
	}
}
