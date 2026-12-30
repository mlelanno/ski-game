// Relief, rugosité et intérieurs du bâti. À inclure après matiere.gdshaderinc : mêmes motifs, mêmes graines,
// pour que le creux tombe sur le joint peint. Tout s'efface avant de devenir plus fin que le pixel.

const float LUEUR = 0.42;  // la nuit, l'exposition double ce qui brille : au-delà, une fenêtre sort blanche

// Plan de la face dans le repère de la pièce, comme dans matiere().
vec2 plan_local(vec3 nl) {
	return nl.y > 0.99 ? v_local.xz : (nl.x > nl.z ? v_local.zy : v_local.xy);
}

// 0 au fond du joint, 1 sur la pièce ; `w` : demi-largeur de l'arrondi, en part du pas.
float bombe(float x, float w) {
	float f = fract(x);
	float aa = fwidth(x);
	return mix(smoothstep(0.0, w + aa, min(f, 1.0 - f)), 1.0, clamp(aa * 3.0 - 0.3, 0.0, 1.0));
}

float h_planches(vec2 p, float pas) {
	float fil = texture(brush_tex, vec2(p.y * 1.9, p.x * 0.16)).r - 0.5;
	return 0.011 * bombe(p.y / pas, 0.10) + 0.0022 * fil;
}

float h_pierres(vec2 p, float seed) {
	float r = p.y / 0.36 + sin(p.x * 1.3 + seed) * 0.2 + sin(p.x * 4.1 + p.y) * 0.08;
	float rang = floor(r);
	float l = 0.38 + hash1(vec2(rang, seed)) * 0.6;
	float c = p.x / l + hash1(vec2(rang, 7.0)) * 5.0 + sin(p.y * 7.0 + rang) * 0.16;
	float k = hash1(vec2(floor(c), rang * 3.1));
	return bombe(r, 0.16) * bombe(c, 0.11) * (0.020 + 0.014 * k) + 0.008 * (texture(brush_tex, p * 0.9 + k).b - 0.5);
}

// Hauteur (m), rugosité et reflet de face d'après la matière.
float relief(vec3 nl, out float rugueux, out float f0) {
	vec2 p = plan_local(nl);
	int k = v_kind.x;
	int motif = v_kind.w & 7;
	rugueux = 0.8;
	f0 = 0.04;
	float bois = h_planches(p, 0.27);
	float debout = h_planches(p.yx, 0.22);
	float pierre = h_pierres(p, v_seed);
	vec2 pas = fwidth(p);
	float grain = (texture(brush_tex, p * 0.8).g - 0.5) * (1.0 - smoothstep(0.004, 0.02, max(pas.x, pas.y)));
	if (k == TEINTE_A || k == FACADE) {
		if (motif == 1) return bois;
		if (motif == 2) return debout;
		rugueux = motif == 3 ? 0.85 : 0.9;
		return motif == 3 ? pierre : grain * 0.004;
	}
	if (k == PIERRE) {
		rugueux = 0.85;
		return pierre;
	}
	if (k == PLANCHES) return h_planches(p, 0.2);
	if (k == BARDAGE) return h_planches(p.yx, 0.2);
	if (k == TOLE) {
		rugueux = 0.35;
		f0 = 0.3;
		return 0.03 * (1.0 - bombe(v_local.x / 0.42, 0.07));
	}
	if (k == LAUZE) {
		rugueux = 0.75;
		vec2 q = vec2(v_local.x / 0.55, v_local.z / 0.42);
		q.x += hash1(vec2(floor(q.y), 3.0)) * 4.0;
		return 0.028 * bombe(q.y, 0.10) * bombe(q.x, 0.05) + 0.010 * hash1(floor(q) + v_seed) * bombe(q.y, 0.10) * bombe(q.x, 0.05);
	}
	if (k == VITRE) {
		rugueux = 0.08;
		return 0.0;
	}
	if (k == NEIGE) {
		rugueux = 0.8;
		f0 = 0.02;
		return grain * 0.006;
	}
	return grain * 0.0015;
}

// Pièce derrière la vitre : on suit le regard jusqu'au mur, au plafond ou au plancher qu'il touche.
// `vue` : de la caméra vers le point, dans le repère de la pièce sculptée. Rend la couleur ; `lum` : lampe allumée.
vec3 interieur(vec3 nl, vec3 vue, out float lum) {
	bool cote = nl.x > nl.z;
	vec2 p = cote ? v_local.zy : v_local.xy;
	vec3 d = normalize(cote ? vec3(vue.z, vue.y, abs(vue.x)) : vec3(vue.x, vue.y, abs(vue.z)));
	const vec3 salle = vec3(3.1, 2.7, 3.6);
	vec3 o = vec3(fract(p.x / salle.x + 0.5) * salle.x, clamp(p.y, 0.02, salle.y - 0.02), 0.0);
	vec3 s = step(vec3(0.0), d);
	vec3 t = (s * salle - o) / (abs(d) + 1e-4) * sign(d + 1e-5);
	t.z = salle.z / max(d.z, 0.05);
	float m = min(t.x, min(t.y, t.z));
	vec3 h = o + d * m;
	vec3 mur = mix(vec3(0.62, 0.50, 0.38), vec3(0.72, 0.68, 0.60), hash1(vec2(v_seed, 9.3)));
	vec3 col = mur;
	if (m == t.y) col = d.y > 0.0 ? vec3(0.80, 0.76, 0.70) : vec3(0.30, 0.19, 0.11);
	else if (m == t.z) {  // un meuble et un tableau au fond
		float x = h.x / salle.x + (hash1(vec2(v_seed, 4.1)) - 0.5) * 0.4;
		col = mix(col, vec3(0.20, 0.13, 0.09), step(abs(x - 0.5), 0.24) * step(h.y, 0.95));
		col = mix(col, vec3(0.32, 0.36, 0.40), step(abs(x - 0.5), 0.10) * step(abs(h.y - 1.65), 0.24));
	} else col *= 0.82;
	float rideau = smoothstep(0.24, 0.30, abs(fract(p.x * 0.9 + 0.5) - 0.5));
	col = mix(col, vec3(0.70, 0.62, 0.52), rideau * 0.6 * step(0.4, hash1(vec2(v_seed, 6.6))));
	vec3 lampe = vec3(salle.x * 0.5, salle.y - 0.35, salle.z * 0.5);
	float dl = distance(h, lampe);
	lum = 1.9 / (1.0 + dl * dl * 0.55);
	return col * mix(1.0, 0.35, h.z / salle.z);  // le jour, le fond de la pièce est plus sombre
}
