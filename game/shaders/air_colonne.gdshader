shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, fog_disabled;
// Colonne d'air : trois filets serrés en spirale sur un voile en cylindre, un anneau au pied et un au sommet. Mêmes formules que ascendances.gd (dans).
#include "res://shaders/voile_brume.gdshaderinc"
uniform float clair = 1.0;     // 0 la nuit, 1 en plein jour
instance uniform float montee = 0.0;   // chemin de l'air, en part du plafond
instance uniform float force = 4.0;    // m/s au coeur
instance uniform float vu = 1.0;       // 0 dedans ou au loin
instance uniform float graine = 0.0;
instance uniform vec2 penche = vec2(0.0);
const float PLAFOND = 900.0;
const float FILET = 0.5;               // distance au coeur, en rayons
varying float alpha;
varying float bord;
varying float haut;
varying float anneau;
varying float voile;
varying vec3 flanc;

// Point du brin : UV.y = avancée 0..1, UV2.x = 0 à 2 filets, 3 pied, 4 sommet ; 5 : voile (UV.x = tour).
vec3 brin(vec3 pied, float n, float t) {
	bool rond = n > 2.5;
	float h = rond ? (n < 3.5 ? 25.0 : PLAFOND * 0.75) : t * PLAFOND - 20.0;
	float a = (rond ? t : n / 3.0 + graine) * TAU + (rond ? 0.0 : h * 0.06);
	float r = FILET * (50.0 + 0.02 * max(h, 0.0));
	return pied + vec3(cos(a) * r + penche.x * max(h, 0.0), h, sin(a) * r + penche.y * max(h, 0.0));
}

void vertex() {
	voile = step(4.5, UV2.x);
	float n = voile > 0.5 ? 0.0 : UV2.x;
	vec3 o = brin(MODEL_MATRIX[3].xyz, n, UV.y);
	vec3 v = brin(MODEL_MATRIX[3].xyz, n, UV.y + 0.004) - o;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float loin = distance(o, cam);
	vec3 cote = normalize(cross(v, o - cam) + vec3(1e-5));
	anneau = step(2.5, n);
	haut = UV.y * PLAFOND - 20.0;
	bord = UV.x;
	if (voile > 0.5) {
		float h = max(haut, 0.0);
		flanc = vec3(cos(UV.x * TAU), 0.0, sin(UV.x * TAU));
		o = MODEL_MATRIX[3].xyz + flanc * FILET * (50.0 + 0.02 * h) + vec3(penche.x * h, haut, penche.y * h);
	} else o += cote * UV.x * max(0.8, loin * 0.0046) * mix(1.0, 0.7, anneau);
	alpha = vu * smoothstep(8.0, 60.0, loin) * mix(1.0, 0.6, smoothstep(350.0, 800.0, loin)) * reste_visible(cam, o);
	alpha *= mix(smoothstep(-35.0, 25.0, haut) * (1.0 - smoothstep(PLAFOND * 0.75, PLAFOND, haut)), 0.8, anneau);
	flanc = mat3(VIEW_MATRIX) * flanc;
	VERTEX = (VIEW_MATRIX * vec4(o, 1.0)).xyz;
}

void fragment() {
	// Bouffées portées par le filet, à la vitesse de l'air à cet endroit.
	float f = fract(haut / 75.0 - montee * exp(-FILET * FILET) * PLAFOND / 75.0);
	float bouffee = mix(smoothstep(0.1, 0.8, f) * smoothstep(1.0, 0.85, f), 0.35, anneau);
	float b = abs(bord);
	vec3 coeur = mix(vec3(0.34, 0.42, 0.62), mix(vec3(0.95, 0.36, 0.03), vec3(1.0, 0.72, 0.22), bouffee), clair);
	vec3 lisere = mix(vec3(0.05, 0.07, 0.12), vec3(0.42, 0.11, 0.01), clair);      // liseré sombre : tient sur la neige
	ALBEDO = mix(coeur, lisere, smoothstep(0.35, 0.85, b));
	ALPHA = alpha * (0.24 + 0.4 * bouffee) * (1.0 - smoothstep(0.6, 1.0, b));
	if (voile > 0.5) {      // plus dense sur les côtés, comme un tube de brume
		float face = abs(dot(normalize(flanc), normalize(VERTEX)));
		ALBEDO = coeur;
		ALPHA = alpha * (0.05 + 0.17 * pow(1.0 - face, 2.0));
	}
}
