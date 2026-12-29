// Lecture commune du relief : B-spline cubique, comme StationData.height_at().
uniform sampler2D height_map : filter_nearest, repeat_disable;
uniform vec2 half_size;
uniform float cell = 8.0;

float height_at(vec2 xz) {
	vec2 dim = vec2(textureSize(height_map, 0));
	vec2 p = clamp((xz + half_size) / cell, vec2(1.0), dim - 3.001);
	ivec2 i = ivec2(p);
	vec2 t = p - vec2(i);
	vec2 w0 = (1.0 - t) * (1.0 - t) * (1.0 - t) / 6.0;
	vec2 w1 = (3.0 * t * t * t - 6.0 * t * t + 4.0) / 6.0;
	vec2 w3 = t * t * t / 6.0;
	vec2 w2 = 1.0 - w0 - w1 - w3;
	vec4 wx = vec4(w0.x, w1.x, w2.x, w3.x);
	vec4 wy = vec4(w0.y, w1.y, w2.y, w3.y);
	float h = 0.0;
	for (int r = 0; r < 4; r++) {
		float line = 0.0;
		for (int c = 0; c < 4; c++) {
			line += texelFetch(height_map, i + ivec2(c - 1, r - 1), 0).r * wx[c];
		}
		h += line * wy[r];
	}
	return h;
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x), mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), f.x), f.y);
}
