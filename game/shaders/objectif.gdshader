shader_type canvas_item;
// Flocons fondus et givre sur l'objectif, dans la tempête. Discret : le centre reste net.

uniform float flakes = 0.0;    // flocons collés, 0..1
uniform float frost = 0.0;     // givre dans les coins, 0..1
uniform vec2 drift = vec2(0.0);
uniform sampler2D brush : filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(0.95, 0.97, 1.0, 1.0);

vec3 hash3(vec2 p) {
	vec3 q = vec3(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)), dot(p, vec2(419.2, 371.9)));
	return fract(sin(q) * 43758.5453);
}

void fragment() {
	vec2 aspect = vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	vec2 p = (UV - 0.5) * aspect;
	float edge = smoothstep(0.30, 0.95, length(p));
	float a = 0.0;
	for (int layer = 0; layer < 2; layer++) {
		float scale = layer == 0 ? 7.0 : 12.0;
		vec2 q = p * scale + float(layer) * 7.3;
		vec2 cell = floor(q);
		vec3 h = hash3(cell);
		float t = TIME * (0.16 + 0.12 * h.z) + h.x * 10.0;
		vec3 g = hash3(cell + floor(t) * 3.7);
		float life = fract(t);
		vec2 c = fract(q) - 0.5 - (g.xy - 0.5) * 0.55 - drift * life * life * 0.5;
		float r = 0.05 + 0.11 * g.z * g.z;
		float blot = texture(brush, c * 1.4 + g.xy).b - 0.5;
		float on = step(1.0 - flakes * mix(0.16, 0.6, edge), g.x);
		a += on * smoothstep(r, r * 0.55, length(c) + blot * 0.10) * smoothstep(0.0, 0.03, life) * (1.0 - life) * 0.34;
	}
	vec4 b = texture(brush, p * 1.3);
	vec4 b2 = texture(brush, p.yx * 3.1 + 0.4);
	float rim = length(p / aspect * vec2(1.55, 1.7));
	a += frost * smoothstep(0.86, 1.22, rim + (b.b - 0.5) * 0.35 + (b2.a - 0.5) * 0.16) * 0.42;
	COLOR = vec4(tint.rgb, clamp(a, 0.0, 0.6));
}
