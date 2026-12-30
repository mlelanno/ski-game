// Matières physiques des remontées : gares, pylônes, sièges et cabines.
// Le modèle range matière + 16 * classe (voir CLASSES dans outils/blender/remontees.py).
#include "res://shaders/matiere.gdshaderinc"

const int GALVA = 1;      // acier galvanisé, fleur de zinc
const int PEINT = 2;      // métal laqué
const int GOMME = 3;      // caoutchouc, skaï
const int ACIER = 4;      // acier usiné ou graissé
const int BETON = 5;

varying flat int v_classe;
varying vec3 v_normale;   // repère monde, lissée sur les tubes

int lire_classe(float code) {
	return int(code + 0.5) >> 4;
}

// Renvoie la couleur ; `fini` = rugosité, métal, réflectance.
vec3 appareil(vec4 brut, vec3 pos, vec3 nw, vec3 vue, vec4 b, out vec3 lueur, out vec3 fini) {
	int k = v_kind.x;
	int classe = k == TEINTE_A && (v_kind.w & 7) != 0 ? 0 : v_classe;  // mur de bois ou de pierre d'une gare
	vec3 col = matiere(brut, nw, vue, classe == 0 ? b : mix(vec4(0.5), b, 0.3), lueur);
	lueur *= 0.45;   // l'exposition de nuit double les lampes
	fini = vec3(0.85, 0.0, 0.5);
	if (k == VITRE) {
		col = glass_col * 0.16;
		fini = vec3(0.07, 0.0, 0.7);
	} else if (k == NEIGE) {
		fini = vec3(0.9, 0.0, 0.4);
	} else if (classe == GALVA) {
		col *= 0.9 + 0.2 * b.g;
		fini = vec3(0.42 + 0.16 * b.b, 0.85, 0.5);
	} else if (classe == PEINT) {
		fini = vec3(0.34 + 0.12 * b.b, 0.0, 0.5);
	} else if (classe == GOMME) {
		fini = vec3(0.72, 0.0, 0.45);
	} else if (classe == ACIER) {
		fini = vec3(0.38 + 0.1 * b.b, 0.9, 0.5);
	} else if (classe == BETON) {
		col *= 0.88 + 0.24 * b.g;
		fini = vec3(0.92, 0.0, 0.4);
	}
	if (k != NEIGE && k != LAMPE) {
		float blanc = snow_on(nw, brut.a, b.r);
		fini = mix(fini, vec3(0.9, 0.0, 0.4), blanc);
		if (k == VITRE) col = mix(col, snow_col, blanc);
	}
	return col;
}

// Normale lissée du modèle, tournée du côté qu'on voit : le sens des faces est libre.
vec3 normale_vue(vec3 pos, vec3 vue, mat4 camera) {
	vec3 f = cross(dFdx(pos), dFdy(pos));
	float l = length(f);
	f = l > 1e-12 ? f / l : vue;
	f = dot(f, vue) < 0.0 ? -f : f;
	vec3 n = (camera * vec4(v_normale, 0.0)).xyz;
	float ln = length(n);
	n = ln > 0.1 ? n / ln : f;
	n = dot(n, f) < 0.0 ? -n : n;
	return dot(n, f) > 0.55 ? n : f;
}
