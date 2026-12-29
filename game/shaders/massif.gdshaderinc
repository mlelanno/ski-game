// Dessin des montagnes, commun au terrain et à l'horizon : facettes, hachures, ombres portées.
// À inclure après height.gdshaderinc et gouache.gdshaderinc.

uniform vec3 rock_a : source_color = vec3(0.42, 0.36, 0.40);
uniform vec3 rock_b : source_color = vec3(0.62, 0.52, 0.50);
uniform vec3 snow_col : source_color = vec3(1.0, 0.973, 0.918);
uniform vec3 forest_col : source_color = vec3(0.12, 0.29, 0.28);

// Pinceau dont la taille suit la distance : le trait garde la même largeur à l'écran.
vec4 brush_screen(vec2 p, float dist, float width) {
	float lv = log2(max(dist, 3.0) * width);
	float k = floor(lv);
	vec4 a = texture(brush_tex, p / exp2(k) + k * 0.37);
	vec4 b = texture(brush_tex, p.yx / exp2(k + 1.0) + k * 0.37 + 0.37);
	return mix(a, b, smoothstep(0.2, 0.8, lv - k));
}

// Traits le long de la pente. La direction est arrondie à 16 caps, fondus deux à deux :
// le motif ne se tord jamais, même loin de l'origine.
vec4 along_slope(vec2 p, vec2 down, float tile) {
	float a = atan(down.y, down.x) / 6.28318 * 16.0;
	float k = floor(a);
	float f = smoothstep(0.3, 0.7, a - k);
	float a0 = k * 0.392699;
	float a1 = a0 + 0.392699;
	vec2 d0 = vec2(cos(a0), sin(a0));
	vec2 d1 = vec2(cos(a1), sin(a1));
	vec4 t0 = texture(brush_tex, vec2(dot(p, vec2(-d0.y, d0.x)), dot(p, d0) * 0.6) / tile + k * 0.173);
	vec4 t1 = texture(brush_tex, vec2(dot(p, vec2(-d1.y, d1.x)), dot(p, d1) * 0.6) / tile + (k + 1.0) * 0.173);
	return mix(t0, t1, f);
}

vec4 hachure(vec2 p, vec2 down, float dist) {
	float lv = log2(max(dist, 14.0) * 0.42);
	float k = floor(lv);
	return mix(along_slope(p, down, exp2(k)), along_slope(p, down, exp2(k + 1.0)), smoothstep(0.25, 0.75, lv - k));
}

// Graine de la facette (pavage irrégulier) qui contient p.
vec2 facet_seed(vec2 p, float size) {
	vec2 q = p / size;
	vec2 i = floor(q);
	vec2 best = q;
	float d = 9.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = i + vec2(float(x), float(y));
			vec2 s = c + 0.5 + (vec2(hash21(c + 7.7), hash21(c + 91.3)) - 0.5) * 0.9;
			float e = dot(s - q, s - q);
			if (e < d) {
				d = e;
				best = s;
			}
		}
	}
	return best * size;
}

// La neige est presque blanche : au soleil haut on retient la lumière pour garder pigment et modelé.
vec3 snow_gain(float sun_y) {
	return mix(vec3(0.84, 1.0, 1.0), vec3(0.72, 0.775, 0.80), smoothstep(0.10, 0.38, sun_y));
}

// Trois valeurs franches pour les versants : la référence est la clarté d'un sol plat à la même heure,
// pour que la neige plate soit « au soleil » du matin au soir.
// `broad` : même calcul sur le relief seul. Il choisit la valeur ; le micro-relief la module en douceur
// (neige épaisse et modelée) et ne la fait basculer que s'il est franc : bord de sillon, flanc de bosse.
vec3 massif_light(float ndl, float broad, float flat_, float att, vec3 light_col, float brush, float dry) {
	float ref = max(flat_, 0.13);
	float micro = (ndl - broad) / max(flat_, 0.30);
	float k = (broad / ref + micro * smoothstep(0.22, 0.55, abs(micro))) * att + (brush - 0.5) * dry;
	float half_tone = smoothstep(0.20, 0.30, k);
	float full = smoothstep(0.50, 0.60, k);
	float touch = smoothstep(1.45, 1.60, k);
	return light_col * (half_tone * 0.58 + full * 0.42 + touch * 0.10) * (1.0 + clamp(micro * 0.45, -0.30, 0.10)) / PI;
}
