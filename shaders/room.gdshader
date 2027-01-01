shader_type spatial;
// The room the tables stand in. One material to a wall: each corner says what it is made of, in COLOR (paint, and roughness)
// and UV2 (the width of the boards, and which map). Daylight only comes in where there is a window for it, and the lamps
// are reckoned here too, so that they cost the rest of the picture nothing.
render_mode cull_disabled;

uniform sampler2D wood_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brick_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brick_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform float gone = 0.0;            // 1 when the wall is out of the way
uniform float night = 0.0;
uniform float dull = 0.0;
uniform vec3 low;                    // the corners of the room
uniform vec3 high;
uniform int windows = 0;
uniform vec4 win_at[20];             // the middle, and half its width
uniform vec4 win_u[20];              // which way its width runs, and half its height
uniform vec4 win_v[20];              // which way its height runs, and how many panes across
uniform vec4 lamps[10];               // where they hang, and how strong
uniform int lamp_count = 0;
uniform float fill = 0.78;            // daylight that has been about the room a few times
uniform vec3 to_sun = vec3(0.46, 0.66, 0.59);

varying vec3 where;
varying vec3 face;
varying vec3 along;
varying float shine;

void vertex() {
	where = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 paint(vec3 c) {
	return pow(c, vec3(2.2));
}

// How much of the sun gets to this place through the windows.
float daylight(vec3 p) {
	float most = 0.0;
	for (int i = 0; i < windows; i++) {
		vec3 u = win_u[i].xyz;
		vec3 v = win_v[i].xyz;
		vec3 n = cross(u, v);
		float d = dot(to_sun, n);
		if (abs(d) < 0.05) {
			continue;
		}
		float t = dot(win_at[i].xyz - p, n) / d;
		if (t < 2.0) {
			continue;
		}
		vec3 q = p + to_sun * t - win_at[i].xyz;
		float soft = 1.2 + t * 0.012;
		vec2 at = vec2(dot(q, u), dot(q, v));
		vec2 size = vec2(win_at[i].w, win_u[i].w);
		vec2 edge = smoothstep(vec2(soft), vec2(-soft), abs(at) - size);
		// the shadows of the glazing bars
		float panes = win_v[i].w;
		float cell = 2.0 * size.x / panes;
		float bar_x = abs(fract((at.x + size.x) / cell + 0.5) - 0.5) * cell;
		float bar_y = abs(at.y);
		float bars = smoothstep(0.6 - soft * 0.5, 1.4 + soft, bar_x) * smoothstep(0.6 - soft * 0.5, 1.4 + soft, bar_y);
		most = max(most, edge.x * edge.y * mix(bars, 1.0, clamp(soft * 0.10, 0.0, 0.6)));
	}
	return most;
}

void fragment() {
	if (gone > 0.0) {
		float speck = fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))));
		if (speck < gone) {
			discard;
		}
	}
	vec3 c = paint(COLOR.rgb);
	float rough = COLOR.a;
	float board = UV2.x;
	int kind = int(UV2.y + 0.5);
	vec3 n = face;
	if (!FRONT_FACING) {
		n = -n;
	}
	vec3 dpx = dFdx(where);
	vec3 dpy = dFdy(where);
	vec2 dux = dFdx(UV);
	vec2 duy = dFdy(UV);
	vec3 tu = dpx * duy.y - dpy * dux.y;
	vec3 tv = dpy * dux.x - dpx * duy.x;
	float big = max(dot(tu, tu), dot(tv, tv));
	mat3 frame = big > 0.0 ? mat3(tu * inversesqrt(big), tv * inversesqrt(big), n) : mat3(vec3(1, 0, 0), vec3(0, 1, 0), n);
	float shade = 1.0;
	vec4 blot = texture(noise_map, where.xz * 0.0031 + where.yy * vec2(0.0027, 0.0041));
	if (kind == 1) {
		vec2 g = UV;
		float seed = 0.0;
		if (board > 0.0) {
			float row = floor(g.y / board);
			seed = fract(sin(row * 91.7) * 4375.5);
			g.x += seed * 400.0;
			g.y += seed * 77.0;
			float off = abs(fract(UV.y / board) - 0.5) * board;
			float w = max(fwidth(UV.y), 0.05);
			float groove = smoothstep(board * 0.5 - 0.45 - w, board * 0.5 - 0.1, off) * clamp(1.5 / w, 0.0, 1.0);
			shade *= 1.0 - 0.72 * groove;
			shade *= 0.86 + 0.28 * seed;
			// the ends of the boards
			float stave = 360.0 + 90.0 * seed;
			float butt = abs(fract((UV.x + seed * 900.0) / stave) - 0.5) * stave;
			shade *= 1.0 - 0.5 * smoothstep(stave * 0.5 - 0.35, stave * 0.5 - 0.05, butt);
		}
		vec3 m = texture(wood_a, g * vec2(0.0085, 0.0125)).rgb;
		float grey = dot(m, vec3(0.3, 0.6, 0.1));              // the grain, and only a little of the map's own colour
		c *= mix(vec3(grey), m, 0.25) / 0.17 * 0.4 + 0.6;
		c = mix(vec3(dot(c, vec3(0.3, 0.6, 0.1))), c, 0.66);
		vec3 b = texture(wood_n, g * vec2(0.0085, 0.0125)).xyz * 2.0 - 1.0;
		n = normalize(frame * vec3(b.xy * 0.55, 1.0));
		rough += (m.g - 0.4) * 0.2;
	} else if (kind == 2) {
		vec3 m = texture(brick_a, UV * 0.0105).rgb;
		c *= mix(vec3(dot(m, vec3(0.3, 0.6, 0.1))), m, 0.6) * 1.9 + c * 0.22;

		vec3 b = texture(brick_n, UV * 0.0105).xyz * 2.0 - 1.0;
		n = normalize(frame * vec3(b.xy, 1.0));
	} else if (kind == 5) {            // cloth
		float weave = 0.5 + 0.5 * sin(UV.x * 12.0) * sin(UV.y * 12.0);
		shade *= 0.93 + 0.07 * weave * clamp(0.5 / max(fwidth(UV.x), 0.001) * 0.1, 0.0, 1.0);
	}
	shade *= 0.9 + 0.2 * blot.r;
	// it is darker in the corners and under things
	vec3 in_by = min(where - low, high - where);
	vec3 corner = mix(0.72 + 0.28 * smoothstep(vec3(-2.0), vec3(90.0, 45.0, 90.0), in_by), vec3(1.0), clamp(abs(face) * 1.4 - 0.2, 0.0, 1.0));
	shade *= corner.x * corner.y * corner.z;
	vec3 lit = vec3(0.0);
	for (int i = 0; i < lamp_count; i++) {
		vec3 to = lamps[i].xyz - where;
		float d2 = dot(to, to);
		lit += vec3(1.0, 0.78, 0.52) * lamps[i].w * (0.25 + 0.75 * max(0.0, dot(n, to * inversesqrt(d2)))) / (1.0 + d2 * 0.00016);
	}
	ALBEDO = c * shade;
	ROUGHNESS = clamp(rough, 0.08, 1.0);
	METALLIC = kind == 4 ? 0.9 : 0.0;
	SPECULAR = 0.35;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float sky_side = 0.75 + 0.25 * n.y;
	EMISSION = c * shade * ((lit * 2.6 + vec3(0.05, 0.07, 0.12)) * night + vec3(1.0, 0.95, 0.87) * fill * sky_side * (1.0 - night) * (1.0 - 0.35 * dull));
	if (kind == 3) {
		ALBEDO = vec3(0.85, 0.82, 0.75);
		EMISSION = vec3(1.0, 0.74, 0.42) * night * 7.0;
	}
	AO = shade;
	shine = daylight(where + face * 0.5);
}

void light() {
	float much = LIGHT_IS_DIRECTIONAL ? shine : 1.0;
	float d = max(dot(NORMAL, LIGHT), 0.0);
	DIFFUSE_LIGHT += d * ATTENUATION * LIGHT_COLOR / PI * much;
	vec3 h = normalize(LIGHT + VIEW);
	float gloss = exp2(9.0 * (1.0 - ROUGHNESS));
	SPECULAR_LIGHT += d * pow(max(dot(NORMAL, h), 0.0), gloss) * gloss * 0.012 * ATTENUATION * LIGHT_COLOR * much * (1.0 - ROUGHNESS);
}
