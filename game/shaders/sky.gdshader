shader_type sky;
// Ciel en dégradé, soleil doux, nuages stylisés, étoiles.
uniform vec3 zenith : source_color = vec3(0.36, 0.62, 0.90);
uniform vec3 horizon : source_color = vec3(0.86, 0.92, 0.97);
uniform vec3 sun_col : source_color = vec3(1.0, 0.93, 0.78);
uniform vec3 sun_dir = vec3(0.3, 0.5, 0.4);
uniform float night = 0.0;
uniform float overcast = 0.0;

float h31(vec3 p) {
	p = fract(p * 0.3183 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float n2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = h31(vec3(i, 1.0));
	float b = h31(vec3(i + vec2(1, 0), 1.0));
	float c = h31(vec3(i + vec2(0, 1), 1.0));
	float d = h31(vec3(i + vec2(1, 1), 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void sky() {
	float up = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 col = mix(horizon, zenith, pow(up, 0.55));
	float sd = max(dot(EYEDIR, normalize(sun_dir)), 0.0);
	float clear = 1.0 - overcast;
	col += sun_col * (pow(sd, 6.0) * 0.16 + pow(sd, 60.0) * 0.22) * clear * (1.0 - night);
	col = mix(col, sun_col * 1.5, smoothstep(0.9985, 0.9990, sd) * clear * (1.0 - night));
	if (EYEDIR.y > 0.02) {
		vec2 p = EYEDIR.xz / (EYEDIR.y + 0.22) * 1.7 + vec2(TIME * 0.004, 0.0);
		float c = n2(p) * 0.55 + n2(p * 2.1 + 4.0) * 0.3 + n2(p * 4.3) * 0.15;
		float band = smoothstep(0.54 - overcast * 0.4, 0.62 - overcast * 0.2, c) * smoothstep(0.02, 0.22, EYEDIR.y);
		vec3 cloud = mix(horizon * 1.04, sun_col, 0.22 * clear) * mix(1.0, 0.45, night);
		col = mix(col, cloud, band * mix(0.55, 0.9, overcast));
		vec3 g = floor(EYEDIR * 190.0);
		float star = step(0.9972, h31(g)) * night * clear * (1.0 - band);
		col += vec3(star) * 0.8 * (0.6 + 0.4 * sin(TIME * 2.0 + h31(g + 3.0) * 30.0));
	}
	vec3 moon = normalize(vec3(-sun_dir.x, 0.55, -sun_dir.z));
	col = mix(col, vec3(0.95, 0.95, 0.86), smoothstep(0.9993, 0.9996, dot(EYEDIR, moon)) * night * clear);
	COLOR = col;
}
