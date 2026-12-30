shader_type sky;
// Ciel façon HDRI : air qui diffuse, halo du soleil, contre-crépuscule, cirrus, cumulus éclairés, étoiles.
// Il éclaire aussi la scène : la passe « cubemap » en donne une version simple, neige comprise vers le bas.
uniform vec3 zenith : source_color = vec3(0.36, 0.62, 0.90);
uniform vec3 horizon : source_color = vec3(0.86, 0.92, 0.97);
uniform vec3 sun_col : source_color = vec3(1.0, 0.93, 0.78);
uniform vec3 shade_col : source_color = vec3(0.55, 0.62, 0.88);
uniform vec3 sun_dir = vec3(0.3, 0.5, 0.4);
uniform float night = 0.0;
uniform float overcast = 0.0;
uniform vec2 drift = vec2(1.0, 0.0);
uniform vec3 ground = vec3(0.4);        // lumière renvoyée par la neige, pour l'ambiance venue d'en bas
global uniform sampler2D brush_tex : filter_linear_mipmap_anisotropic, repeat_enable;

float h31(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1137, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float h21(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1137));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 7.31 + p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p, int octaves) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < octaves; i++) {
		v += a * noise(p);
		p = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * p + 17.3;
		a *= 0.5;
	}
	return v / (1.0 - a * 2.0);
}

// Matière d'un cumulus : grandes masses, puis bords bourgeonnants.
float cumulus(vec2 p, int octaves) {
	return fbm(p * 0.9, 3) * 0.62 + fbm(p * 3.1 + 5.0, octaves) * 0.38;
}

void sky() {
	vec3 dir = EYEDIR;
	float up = clamp(dir.y, 0.0, 1.0);
	vec3 sun = normalize(sun_dir);
	float cs = dot(dir, sun);
	float sd = max(cs, 0.0);
	float open = 1.0 - smoothstep(0.35, 0.95, overcast);
	float day = 1.0 - night;
	float low = 1.0 - smoothstep(0.0, 0.35, sun.y);   // soleil bas : couleurs chaudes, côté soleil seulement

	// Épaisseur d'air : le bleu vient d'en haut, l'horizon blanchit sur les derniers degrés.
	// Soleil bas : la bande chaude reste près de l'horizon, sinon tout le ciel vire au mauve.
	float air = exp(-up * mix(5.2, 9.0, low)) * 0.80 + exp(-up * 22.0) * 0.20;
	vec3 cold = mix(horizon, shade_col, 0.45);         // à l'opposé du soleil couchant, l'air reste froid
	vec3 rim = mix(horizon, cold, low * open * (0.5 - 0.5 * cs) * 0.75);
	vec3 col = mix(zenith * mix(1.0, 0.82, up), rim, air);
	// Contre-crépuscule : ombre de la terre bleue sous une bande rose.
	float anti = low * open * day * smoothstep(0.1, -0.8, cs);
	col = mix(col, vec3(0.82, 0.48, 0.56) * dot(rim, vec3(0.333)) * 1.6, anti * exp(-pow((up - 0.14) / 0.07, 2.0)) * 0.35);
	// Diffusion vers l'avant : large lueur, puis halo serré.
	float glow = pow(sd, 6.0) * 0.16 + pow(sd, 48.0) * 0.35 + pow(sd, 700.0) * 1.6;
	glow += pow(sd, 3.0) * exp(-up * 7.0) * low * 0.28;
	col += sun_col * glow * open * day;

	float cover = 0.0;
	if (dir.y > 0.01) {
		int fine = AT_CUBEMAP_PASS ? 2 : 5;
		vec2 p = dir.xz / (dir.y + 0.14);
		float far = smoothstep(0.01, 0.16, dir.y);
		vec2 along = vec2(dot(p, drift), dot(p, vec2(-drift.y, drift.x)));
		// Cirrus : fibres étirées par le vent d'altitude, courbées, en bancs séparés.
		vec2 q = along * vec2(0.55, 1.5) - vec2(TIME * 0.0012, 0.0);
		q += (vec2(fbm(along * 0.7, 2), fbm(along * 0.7 + 9.0, 2)) - 0.5) * 1.1;
		float bank = smoothstep(0.42 - overcast * 0.30, 0.78, fbm(along * 0.42 + 3.0, 2));
		float wisps = smoothstep(0.38, 0.95, fbm(q * vec2(1.0, 3.6), fine)) * bank * far;
		wisps *= mix(0.40, 0.95, smoothstep(0.1, 0.6, overcast));
		vec3 veil_col = mix(horizon, sun_col, 0.45 * open) * mix(1.05, 0.35, night) + sun_col * pow(sd, 10.0) * 0.7 * open * day;
		col = mix(col, veil_col, clamp(wisps, 0.0, 0.92));

		// Cumulus : épaisseur lue vers le soleil, ventre froid, bord traversé de lumière.
		vec2 c_uv = p * 1.5 - drift * TIME * 0.006;
		float c = cumulus(c_uv, fine);
		float need = mix(0.60, 0.12, pow(overcast, 0.8));
		cover = smoothstep(need, need + mix(0.09, 0.22, overcast), c) * far;
		if (cover > 0.001) {
			vec2 to = normalize(sun.xz + 1e-4) * 0.10;
			float deep = max(c - need, 0.0);
			float shadow = max(cumulus(c_uv + to, 2) - need, 0.0) + max(cumulus(c_uv + to * 2.6, 2) - need, 0.0) * 0.7;
			float lit = exp(-shadow * 7.0) * 0.75 + exp(-deep * 14.0) * 0.25;
			vec3 belly = mix(shade_col, horizon, 0.55) * 0.72;
			vec3 top = mix(horizon, sun_col, 0.7) * 1.25;
			vec3 body = mix(belly, top, lit);
			body += sun_col * pow(sd, 14.0) * exp(-deep * 18.0) * 1.4;   // liseré à contre-jour
			vec3 grey = mix(zenith, horizon, 0.35 + 0.5 * smoothstep(0.25, 0.75, c));
			body = mix(body, grey, smoothstep(0.45, 0.95, overcast));
			body *= mix(1.0, 0.45, night);
			col = mix(col, mix(rim, body, mix(far, 1.0, 0.35)), cover * 0.96);
		}
		if (night > 0.0 && !AT_CUBEMAP_PASS) {
			vec3 s = dir * 260.0;
			vec3 cell_ = floor(s);
			float seed = h31(cell_);
			float star = step(0.985, seed) * smoothstep(0.42, 0.05, length(fract(s) - 0.5));
			float bright = pow(h31(cell_ + 3.0), 4.0) * 1.6 + 0.12;
			float blink = 0.85 + 0.15 * sin(TIME * 2.0 + seed * 900.0);
			col += mix(vec3(0.75, 0.84, 1.0), vec3(1.0, 0.88, 0.74), h31(cell_ + 7.0)) * star * bright * blink * night * open * (1.0 - cover) * (1.0 - wisps) * far;
		}
	}

	if (AT_CUBEMAP_PASS) {
		// Sans le disque : le soleil éclaire déjà par sa propre lumière. En bas, la neige renvoie le jour.
		COLOR = mix(ground, min(col, vec3(4.0)), smoothstep(-0.12, 0.02, dir.y));
	} else {
		float clear = open * (1.0 - cover);
		float disc = smoothstep(0.99990, 0.99996, cs);
		col += sun_col * disc * 14.0 * clear * day;
		vec3 moon = normalize(vec3(-sun_dir.x, 0.62, -sun_dir.z));
		float md = dot(dir, moon);
		vec3 side = normalize(cross(moon, vec3(0.0, 1.0, 0.0)));
		vec2 m = vec2(dot(dir, side), dot(dir, cross(side, moon))) / 0.0135;
		float ball = 1.0 - smoothstep(0.93, 1.0, length(m));
		float phase = smoothstep(-0.10, 0.25, dot(vec3(m, sqrt(max(1.0 - dot(m, m), 0.0))), normalize(vec3(0.75, 0.25, 0.45))));
		float seas = 0.72 + 0.28 * smoothstep(0.35, 0.65, noise(m * 2.3 + 4.0));
		if (md > 0.0) {
			col += vec3(0.28, 0.34, 0.55) * (pow(md, 260.0) * 0.22 + pow(md, 3000.0) * 0.35) * night * open;
			col = mix(col, vec3(1.7, 1.65, 1.5) * seas * (0.03 + 0.97 * phase), ball * night * clear);
		}
		COLOR = col;
	}
}
