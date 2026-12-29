shader_type sky;
// Ciel peint : lavis à bords francs, nuages en trois tons, traînées d'altitude, étoiles.
uniform vec3 zenith : source_color = vec3(0.36, 0.62, 0.90);
uniform vec3 horizon : source_color = vec3(0.86, 0.92, 0.97);
uniform vec3 sun_col : source_color = vec3(1.0, 0.93, 0.78);
uniform vec3 shade_col : source_color = vec3(0.55, 0.62, 0.88);
uniform vec3 sun_dir = vec3(0.3, 0.5, 0.4);
uniform float night = 0.0;
uniform float overcast = 0.0;
uniform vec2 drift = vec2(1.0, 0.0);
global uniform sampler2D brush_tex : filter_linear_mipmap_anisotropic, repeat_enable;

float h31(vec3 p) {
	p = fract(p * 0.3183 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float cloud_map(vec2 p) {
	return textureLod(brush_tex, p * 0.10, 0.0).b * 0.50 + textureLod(brush_tex, p.yx * 0.27 + 0.37, 0.0).b * 0.31 + textureLod(brush_tex, p * 0.71 + 0.11, 1.0).b * 0.19;
}

void sky() {
	float up = clamp(EYEDIR.y, 0.0, 1.0);
	vec2 around = vec2(atan(EYEDIR.z, EYEDIR.x) / 6.28318, up);
	// Dégradé posé en lavis : paliers au bord irrégulier plutôt que fondu numérique.
	float edge = textureLod(brush_tex, vec2(around.x * 3.0, up * 1.3), 1.0).b - 0.5;
	float g = pow(up, 0.40) * 9.0 + edge * 1.1;
	float k = (floor(g) + smoothstep(0.15, 0.85, fract(g))) / 9.0;
	vec3 col = mix(horizon, zenith, clamp(mix(pow(up, 0.40), k, 0.6), 0.0, 1.0));
	vec3 sun = normalize(sun_dir);
	float sd = max(dot(EYEDIR, sun), 0.0);
	float open = 1.0 - smoothstep(0.35, 0.95, overcast);
	float day = 1.0 - night;
	col = mix(col, sun_col, (pow(sd, 5.0) * 0.30 + pow(sd, 40.0) * 0.35) * open * day);
	float disc = smoothstep(0.99925, 0.99945, sd);

	float cover = 0.0;
	if (EYEDIR.y > 0.015) {
		vec2 p = EYEDIR.xz / (EYEDIR.y + 0.16) * 1.15;
		vec2 t = drift * TIME * 0.006;
		// Voile d'altitude : longues traînées de pinceau.
		vec2 s = vec2(dot(p, drift), dot(p, vec2(-drift.y, drift.x)));
		s += (textureLod(brush_tex, s * 0.021, 2.0).b - 0.5) * 2.4;   // courbées et courtes : jamais des rayons
		float streak = textureLod(brush_tex, vec2(s.y * 0.30, s.x * 0.12 - TIME * 0.0006), 1.5).r;
		float sheet = textureLod(brush_tex, s * 0.045 + 0.2, 0.0).b;
		float wisps = smoothstep(0.52, 0.85, streak * 0.5 + sheet * 0.6) * smoothstep(0.03, 0.2, EYEDIR.y);
		wisps *= mix(0.10, 0.70, smoothstep(0.1, 0.6, overcast));
		col = mix(col, mix(horizon, sun_col, 0.35 * open) * mix(1.03, 0.5, night), wisps);
		// Nuages : ventre bleuté, corps clair, bord ourlé de lumière du côté du soleil.
		float c = cloud_map(p - t);
		float toward = cloud_map(p - t - normalize(sun.xz + 1e-4) * 0.16);
		float need = mix(0.67, 0.24, overcast);
		cover = smoothstep(need, need + 0.035, c) * smoothstep(0.015, 0.10, EYEDIR.y);
		float deep = c - need;
		float lit = smoothstep(-0.03, 0.025, c - toward + 0.035 - deep * 0.35);
		vec3 body = mix(mix(shade_col, horizon, 0.62), mix(horizon, sun_col, 0.55) * 1.04, lit);
		body = mix(body, mix(zenith, horizon, 0.55 + 0.35 * smoothstep(0.35, 0.65, c)), smoothstep(0.5, 1.0, overcast));
		body *= mix(1.0, 0.55, night);
		col = mix(col, body, cover * mix(0.92, 0.96, overcast));
		vec3 cell_ = floor(EYEDIR * 210.0);
		float star = step(0.9966, h31(cell_)) * night * open * (1.0 - cover) * (1.0 - wisps);
		col += vec3(0.8, 0.86, 1.0) * star * (0.35 + 0.65 * h31(cell_ + 3.0)) * (0.75 + 0.25 * sin(TIME * 2.0 + h31(cell_ + 5.0) * 30.0));
	}
	col = mix(col, sun_col * 1.35 + 0.1, disc * open * day * (1.0 - cover * 0.85));
	vec3 moon = normalize(vec3(-sun_dir.x, 0.62, -sun_dir.z));
	float md = dot(EYEDIR, moon);
	float crescent = smoothstep(0.99955, 0.9997, md) * (1.0 - smoothstep(0.99955, 0.9997, dot(EYEDIR, normalize(moon + vec3(0.012, 0.010, 0.0)))));
	col += vec3(0.28, 0.34, 0.55) * pow(max(md, 0.0), 220.0) * 0.35 * night * open;
	col = mix(col, vec3(1.0, 0.97, 0.86), crescent * night * open * (1.0 - cover));
	COLOR = col;
}
