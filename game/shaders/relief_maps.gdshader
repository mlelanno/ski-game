shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Cartes calculées par la carte graphique à partir du relief réel.
// pass_ 0 : formes (R = crête 0 .. creux 1, G = ouverture au ciel). pass_ 1 : ombre portée des montagnes.
uniform sampler2D height_lin : filter_linear, repeat_disable;
uniform vec2 half_size;
uniform float cell = 8.0;
uniform int pass_ = 0;
uniform vec3 to_light = vec3(0.3, 0.5, 0.3);

float h(vec2 p) {
	vec2 uv = ((p + half_size) / cell + 0.5) / vec2(textureSize(height_lin, 0));
	return textureLod(height_lin, uv, 0.0).r;
}

float bend(vec2 p, float r, float c) {
	return (h(p + vec2(r, 0.0)) + h(p - vec2(r, 0.0)) + h(p + vec2(0.0, r)) + h(p - vec2(0.0, r))) * 0.25 - c;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * half_size;
	float c = h(p);
	if (pass_ == 0) {
		float hollow = clamp(bend(p, 40.0, c) / 5.0, -1.0, 1.0);  // même mesure que SnowField.hollow_at()
		float sky = 0.0;
		for (int i = 0; i < 12; i++) {
			float a = float(i) / 12.0 * TAU + 0.2;
			vec2 d = vec2(cos(a), sin(a));
			float top = 0.0;
			float r = 24.0;
			for (int k = 0; k < 10; k++) {
				top = max(top, (h(p + d * r) - c) / r);
				r *= 1.6;
			}
			sky += 1.0 - top / sqrt(1.0 + top * top);
		}
		COLOR = vec4(hollow * 0.5 + 0.5, pow(clamp(sky / 12.0, 0.0, 1.0), 1.6), 0.0, 1.0);
	} else {
		vec2 d = to_light.xz / max(length(to_light.xz), 1e-3);
		float rise = to_light.y / max(length(to_light.xz), 1e-3);
		float free_ = 1.0;
		float r = 18.0;
		for (int k = 0; k < 60; k++) {
			float gap = c + 3.0 + rise * r - h(p + d * r);
			free_ = min(free_, 0.5 + gap / (r * 0.05 + 6.0));
			r *= 1.115;
		}
		COLOR = vec4(clamp(free_, 0.0, 1.0), 0.0, 0.0, 1.0);
	}
}
