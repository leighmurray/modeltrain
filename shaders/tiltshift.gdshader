shader_type canvas_item;
// A tilted lens: one band across the picture is sharp, and it softens gently above and below.
render_mode unshaded;
uniform sampler2D picture : hint_screen_texture, filter_linear, repeat_disable;
uniform float middle = 0.52;     // how far down the sharp band lies
uniform float sharp = 0.17;      // half its height
uniform float amount = 1.0;

void fragment() {
	float off = abs(SCREEN_UV.y - middle) - sharp;
	float r = amount * smoothstep(0.0, 0.42, off) * 0.0075;
	vec3 c = texture(picture, SCREEN_UV).rgb;
	if (r > 0.0002) {
		vec2 k = vec2(SCREEN_PIXEL_SIZE.x / SCREEN_PIXEL_SIZE.y, 1.0) * r;
		float turn = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) * 6.2831853;
		float sum = 1.0;
		for (int i = 1; i < 23; i++) {
			float a = float(i) * 2.3999632 + turn * 0.35;
			vec3 s = texture(picture, SCREEN_UV + vec2(cos(a), sin(a)) * sqrt(float(i) / 22.0) * k).rgb;
			float w = 1.0 + 1.5 * smoothstep(0.7, 1.0, max(s.r, max(s.g, s.b)));      // lamps bloom into discs
			c += s * w;
			sum += w;
		}
		c /= sum;
	}
	COLOR = vec4(c, 1.0);
}
