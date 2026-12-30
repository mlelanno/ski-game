// Commun aux arbres, au sous-bois, aux rochers et aux imposteurs.
#include "gouache.gdshaderinc"
#include "height.gdshaderinc"

uniform vec3 snow_col : source_color = vec3(1.0, 0.97, 0.92);
uniform vec4 band = vec4(-2.0, -1.0, 1e6, 2e6);  // apparition (début, fin) puis disparition (début, fin), en mètres

varying flat vec2 v_fade;
varying flat vec3 v_tone;
varying float g_brush;
varying float g_shade;

vec2 fade_at(float dist) {
	return vec2(smoothstep(band.x, band.y, dist), 1.0 - smoothstep(band.z, band.w, dist));
}

// Fondu tramé. Les bandes se suivent : un niveau est entier avant que le précédent ne commence à partir,
// la trame ne se voit donc que là où les deux silhouettes diffèrent.
bool faded(vec2 pixel) {
	float n = fract(52.9829189 * fract(dot(pixel, vec2(0.06711056, 0.00583715))));
	return n < 1.0 - v_fade.x || n >= v_fade.y;
}

// L'objectif n'est jamais dans un arbre : trame très près de lui, et sur l'axe qui le relie au skieur.
bool blocks_lens(vec2 pixel, vec3 view_pos) {
	float d = length(view_pos);
	float aside = smoothstep(0.12, 0.42, length(view_pos.xy) / d);
	float keep = smoothstep(1.5, 3.4, d) * mix(smoothstep(3.8, 5.2, d), 1.0, aside);
	return fract(52.9829189 * fract(dot(pixel + 17.0, vec2(0.06711056, 0.00583715)))) > keep - 0.001 && keep < 1.0;
}

// Chaque sujet a sa propre nuance.
vec3 tone_of(float seed) {
	vec3 t = mix(vec3(0.86, 0.95, 1.00), vec3(1.14, 1.05, 0.92), fract(seed * 5.13));
	return t * mix(0.84, 1.16, fract(seed * 17.7));
}

// Neige fraîche en plus des paquets sculptés : nulle par temps ordinaire, elle blanchit tout en tempête.
float fresh() {
	return smoothstep(0.62, 1.0, snow_cover) * 0.8;
}

// Passe d'ombre : projection sans perspective.
bool in_shadow_pass(mat4 projection) {
	return projection[3][3] > 0.5;
}

// Part de la neige posée qui a disparu : 0 quand il en reste beaucoup.
float bareness() {
	return 1.0 - clamp(0.25 + snow_cover * 1.35, 0.0, 1.0);
}

vec2 sway(vec3 p, float h, float seed) {
	float speed = length(wind.xy);
	float t = TIME * (0.9 + 0.35 * seed) + dot(p.xz, vec2(0.071, 0.053));
	float wave = 0.45 + 0.4 * sin(t) + 0.15 * sin(t * 2.7 + 1.3);
	return wind.xy * wave * (1.0 + wind.z * 2.2) * min(h * h, 260.0) * 0.00022 * min(1.0, 9.0 / max(speed, 0.1));
}
