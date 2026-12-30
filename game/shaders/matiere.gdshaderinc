// Matière du bâti, des remontées et des objets sculptés (voir outils/blender/atelier.py).
// Sommet = matrice * ancre + rotation * écart : les pièces s'étirent, pas leurs détails.
// À inclure dans un shader `world_vertex_coords, cull_disabled`.
#include "res://shaders/gouache.gdshaderinc"

const int FIXE = 0;
const int TEINTE_A = 1;   // mur principal, selon l'instance
const int TEINTE_B = 2;   // volets, siège, livrée
const int VITRE = 3;
const int NEIGE = 4;
const int LAMPE = 5;
const int FACADE = 6;     // mur lointain avec fenêtres peintes
const int PIERRE = 7;
const int PLANCHES = 8;   // planches couchées
const int BARDAGE = 9;    // planches debout
const int TOLE = 10;      // bac acier à joints debout
const int LAUZE = 11;

uniform vec3 tints_a[8] : source_color;
uniform vec3 tints_b[8] : source_color;
uniform vec3 snow_col : source_color = vec3(1.0, 0.973, 0.918);
uniform vec3 stone_col : source_color = vec3(0.553, 0.522, 0.573);
uniform vec3 glass_col : source_color = vec3(0.19, 0.25, 0.42);
uniform float feux = 1.0;       // 0 : phares éteints même la nuit (voitures garées)
uniform vec3 sky_col : source_color = vec3(0.75, 0.84, 0.95);

varying flat ivec4 v_kind;  // matière, teinte A, teinte B, motif de mur
varying flat float v_seed;
varying vec3 v_local;       // mètres dans le repère de la pièce
varying vec3 v_world;
varying float g_brush;

float hash1(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1137) + 0.137);
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 7.31);
}

// custom = (x, z du bâtiment, graine, teintes). Les varyings se posent dans vertex(), voir bati.gdshader.
vec3 place_piece(mat4 m, vec3 world, vec2 uv, vec2 uv2, vec4 custom, out vec3 local) {
	vec3 b = vec3(uv, uv2.x);
	vec3 s = vec3(length(m[0].xyz), length(m[1].xyz), length(m[2].xyz));
	local = (inverse(m) * vec4(world, 1.0)).xyz * s + b;
	return world + mat3(m[0].xyz / s.x, m[1].xyz / s.y, m[2].xyz / s.z) * b;
}

ivec4 lire_teintes(float matiere_, float w_) {
	int w = int(w_ + 0.5);
	return ivec4(int(matiere_ + 0.5), w & 7, (w >> 3) & 7, w >> 6);
}

float joint(float x, float w) {
	float f = fract(x);
	float aa = max(fwidth(x), 0.0005);
	return (1.0 - smoothstep(w, w + aa, min(f, 1.0 - f))) * clamp(1.4 - aa * 2.5, 0.0, 1.0);
}

vec3 planches(vec3 col, vec2 p, float pas, float seed) {
	float r = p.y / pas;
	float k = hash1(vec2(floor(r), seed));
	float bout = joint(p.x / 4.2 + k * 3.0, 0.004);
	float bombe = smoothstep(0.0, 0.45, fract(r)) * 0.16;
	return col * (0.84 + k * 0.22 + bombe) * (1.0 - 0.55 * max(joint(r, 0.05), bout));
}

vec3 pierres(vec3 col, vec2 p, float seed) {
	float r = p.y / 0.36 + sin(p.x * 1.3 + seed) * 0.2 + sin(p.x * 4.1 + p.y) * 0.08;
	float rang = floor(r);
	float l = 0.38 + hash1(vec2(rang, seed)) * 0.6;
	float c = p.x / l + hash1(vec2(rang, 7.0)) * 5.0 + sin(p.y * 7.0 + rang) * 0.16;
	float k = hash1(vec2(floor(c), rang * 3.1));
	vec3 v = mix(col * 0.76, mix(col, vec3(0.86, 0.80, 0.74), 0.36), k);
	v = mix(v, v * vec3(1.10, 0.95, 0.88), step(0.75, k));
	return v * (1.0 - 0.32 * max(joint(r, 0.05), joint(c, 0.035)));
}

vec3 matiere(vec4 brut, vec3 n_world, vec3 view_world, vec4 b, out vec3 lueur) {
	vec3 nl = abs(cross(dFdx(v_local), dFdy(v_local)));
	nl /= max(max(nl.x, nl.y), max(nl.z, 1e-9));
	vec2 p = nl.y > 0.99 ? v_local.xz : (nl.x > nl.z ? v_local.zy : v_local.xy);
	int k = v_kind.x;
	vec4 vcol = vec4(pow(max(brut.rgb, vec3(0.0)), vec3(2.2)), clamp(brut.a, 0.0, 1.0));  // sRGB ; l'anticrénelage extrapole sous zéro
	vec3 col = vcol.rgb;
	float seche = vcol.a;
	lueur = vec3(0.0);
	if (k == TEINTE_A || k == FACADE) {
		int motif = v_kind.w & 7;
		vec3 mur = tints_a[v_kind.y];
		if (k == TEINTE_A) mur *= vcol.rgb;
		if (motif == 1) mur = planches(mur, p, 0.27, v_seed);
		else if (motif == 2) mur = planches(mur, p.yx, 0.22, v_seed);
		else if (motif == 3) mur = pierres(mur, p, v_seed);
		else mur *= 0.95 + 0.10 * smoothstep(0.0, 6.0, p.y) + (b.b - 0.5) * 0.12;
		col = mur;
		if (k == FACADE && nl.y < 0.5) {
			vec2 g = vec2(p.x / 3.1 + 0.5, p.y / 2.9);
			vec2 f = fract(g);
			float id = hash1(floor(g) + v_seed);
			float aa = clamp(fwidth(g.y) * 1.2, 0.03, 0.6);
			float d = max(abs(f.x - 0.5) / 0.19, abs(f.y - 0.52) / 0.23);
			float fen = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, d);
			float volet = (1.0 - smoothstep(1.0 - aa, 1.0 + aa, max(abs(abs(f.x - 0.5) - 0.27) / 0.075, abs(f.y - 0.52) / 0.24))) * step(0.35, id);
			col = mix(col, tints_b[v_kind.z], volet);
			col = mix(col, glass_col * (0.8 + id * 0.7), fen);
			float balcon = float(v_kind.w >> 3) * step(2.89, p.y) * (1.0 - smoothstep(0.33, 0.37, f.y));
			col = mix(col, tints_a[1] * (1.0 - 0.3 * joint(p.x / 0.24, 0.12)), balcon);
			lueur = fen * (1.0 - balcon) * step(0.42, id) * night_glow * vec3(1.0, 0.63, 0.27) * 1.3;
		}
	} else if (k == TEINTE_B) {
		col = tints_b[v_kind.z] * vcol.rgb;
	} else if (k == VITRE) {
		vec3 r = reflect(-view_world, n_world);
		float rasant = pow(1.0 - clamp(dot(view_world, n_world), 0.0, 1.0), 2.0);
		float bande = smoothstep(0.02, 0.10, sin((v_local.x * 0.8 + v_local.y) * 1.7 + v_seed + r.x * 2.0) - 0.45);
		col = mix(glass_col, sky_col, clamp(bande * 0.22 + rasant * 0.55 + 0.06, 0.0, 0.8));
		float allume = step(0.40, hash1(vec2(v_seed, v_seed * 1.7)));
		// pièce chaude : plafond clair, rideaux plus sombres sur les côtés, teinte propre à chaque pièce
		float haut = mix(0.55, 1.05, smoothstep(0.7, 2.4, v_local.y)) * (0.85 + 0.3 * b.b);
		float rideau = 1.0 - 0.4 * smoothstep(0.25, 0.32, abs(fract(v_local.x * 0.9 + 0.5) - 0.5));
		vec3 ampoule = mix(vec3(1.0, 0.50, 0.17), vec3(1.0, 0.70, 0.36), hash1(vec2(v_seed, 2.7)));
		lueur = night_glow * (allume * ampoule * haut * rideau + vec3(0.02, 0.03, 0.06));
	} else if (k == LAMPE) {
		lueur = vcol.rgb * (0.12 + night_glow * 2.2 * feux);
	} else if (k == NEIGE) {
		col = snow_col * mix(vec3(0.80, 0.86, 1.0), vec3(1.0), vcol.g);
	} else if (k == PIERRE) {
		col = pierres(col, p, v_seed);
	} else if (k == PLANCHES) {
		col = planches(col, p, 0.2, v_seed);
	} else if (k == BARDAGE) {
		col = planches(col, p.yx, 0.2, v_seed);
	} else if (k == TOLE) {
		col = tints_b[v_kind.z] * (1.0 - 0.4 * joint(v_local.x / 0.42, 0.06)) * (0.94 + 0.12 * hash1(vec2(floor(v_local.x / 0.42), v_seed)));
	} else if (k == LAUZE) {
		vec2 q = vec2(v_local.x / 0.55, v_local.z / 0.42);
		q.x += hash1(vec2(floor(q.y), 3.0)) * 4.0;
		col *= (0.75 + 0.45 * hash1(floor(q) + v_seed)) * (1.0 - 0.5 * max(joint(q.y, 0.06), joint(q.x, 0.04)));
	}
	if (k != NEIGE) {
		col = pigment(col, b, k == VITRE ? 0.10 : 0.34);
		// toit : un pan est enneigé ou nu d'un seul tenant, sinon la tôle perce en taches sur les pentes raides
		float bord = k == TOLE || k == LAUZE ? 0.5 : b.r;
		if (k != LAMPE) col = mix(col, snow_col, snow_on(n_world, seche, bord));
	}
	// grain fin du papier et légère variation propre à chaque objet
	float grain = texture(brush_tex, (p + v_local.zy * 0.31) * 0.9).g - 0.5;
	return col * (1.0 + grain * (k == VITRE ? 0.05 : 0.17)) * (0.95 + 0.10 * hash1(vec2(v_seed, 5.1)));
}
