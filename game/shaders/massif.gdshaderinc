// Dessin des montagnes, commun au terrain et à l'horizon : facettes, hachures, ombres portées.
// À inclure après height.gdshaderinc et gouache.gdshaderinc.

uniform vec3 rock_a : source_color = vec3(0.42, 0.36, 0.40);
uniform vec3 rock_b : source_color = vec3(0.62, 0.52, 0.50);
uniform vec3 snow_col : source_color = vec3(1.0, 0.973, 0.918);
uniform vec3 forest_col : source_color = vec3(0.12, 0.29, 0.28);

// Les motifs changent de cap ou de taille par paliers : la coordonnée saute, et la carte graphique y lirait
// une moyenne de toute la texture (lignes pointillées). On lui donne donc l'empreinte réelle du pixel :
// `gx` et `gz` sont dFdx et dFdy de la position, calculés hors de toute branche.

// Pinceau dont la taille suit la distance : le trait garde la même largeur à l'écran.
vec4 brush_screen(vec2 p, vec2 gx, vec2 gz, float dist, float width) {
	float lv = log2(max(dist, 3.0) * width);
	float k = floor(lv);
	bool odd = mod(k, 2.0) > 0.5;     // un palier sur deux est tourné, le même des deux côtés de la limite
	float s0 = exp2(-k);
	float s1 = s0 * 0.5;
	vec4 a = textureGrad(brush_tex, (odd ? p.yx : p) * s0 + k * 0.37, (odd ? gx.yx : gx) * s0, (odd ? gz.yx : gz) * s0);
	vec4 b = textureGrad(brush_tex, (odd ? p : p.yx) * s1 + (k + 1.0) * 0.37, (odd ? gx : gx.yx) * s1, (odd ? gz : gz.yx) * s1);
	return mix(a, b, smoothstep(0.2, 0.8, lv - k));
}

vec4 strokes(vec3 p, vec3 gx, vec3 gz, vec2 d, float wall, float tile, float shift) {
	vec2 side = vec2(-d.y, d.x);
	vec4 c = vec4(0.0);
	if (wall < 1.0) {
		c = textureGrad(brush_tex, vec2(dot(p.xz, side), dot(p.xz, d) * 0.6) / tile + shift,
				vec2(dot(gx.xz, side), dot(gx.xz, d) * 0.6) / tile, vec2(dot(gz.xz, side), dot(gz.xz, d) * 0.6) / tile);
	}
	if (wall > 0.0) {
		c = mix(c, textureGrad(brush_tex, vec2(dot(p.xz, side), -p.y * 0.6) / tile + shift,
				vec2(dot(gx.xz, side), -gx.y * 0.6) / tile, vec2(dot(gz.xz, side), -gz.y * 0.6) / tile), wall);
	}
	return c;
}

// Traits le long de la pente. La direction est arrondie à 16 caps, fondus deux à deux :
// le motif ne se tord jamais, même loin de l'origine. `wall` : 1 = falaise, dessinée de face et non vue de dessus.
vec4 along_slope(vec3 p, vec3 gx, vec3 gz, vec2 down, float wall, float tile) {
	float a = atan(down.y, down.x) / 6.28318 * 16.0;
	float k = floor(a);
	float a0 = k * 0.392699;
	float a1 = a0 + 0.392699;
	return mix(strokes(p, gx, gz, vec2(cos(a0), sin(a0)), wall, tile, mod(k, 16.0) * 0.173),
			strokes(p, gx, gz, vec2(cos(a1), sin(a1)), wall, tile, mod(k + 1.0, 16.0) * 0.173), smoothstep(0.3, 0.7, a - k));
}

vec4 hachure(vec3 p, vec3 gx, vec3 gz, vec2 down, float wall, float dist) {
	float lv = log2(max(dist, 14.0) * 0.42);
	float k = floor(lv);
	return mix(along_slope(p, gx, gz, down, wall, exp2(k)), along_slope(p, gx, gz, down, wall, exp2(k + 1.0)), smoothstep(0.25, 0.75, lv - k));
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
	return mix(vec3(0.84, 1.0, 1.0), vec3(0.71, 0.785, 0.82), smoothstep(0.10, 0.38, sun_y));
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
