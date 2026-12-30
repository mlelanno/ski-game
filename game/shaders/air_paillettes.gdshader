shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, fog_disabled;
// Paillettes d'une ascendance : elles montent à la vitesse de l'air, en spirale. Mêmes formules que ascendances.gd (dans).
#include "res://shaders/voile_brume.gdshaderinc"
uniform float clair = 1.0;     // 0 la nuit, 1 en plein jour
varying float alpha;
varying float eclat;

// Trait tourné dans le sens de la vitesse, jamais plus fin qu'un pixel.
vec3 trait(mat4 vue, vec3 o, vec3 v, vec2 q, float large, float long_, float loin) {
	vec3 c = (vue * vec4(o, 1.0)).xyz;
	vec2 d = (mat3(vue) * v).xy;
	d = length(d) > 0.01 ? normalize(d) : vec2(0.0, 1.0);
	float mini = loin * 0.0036;
	return c + vec3(d * q.y * max(long_, mini * 2.0) + vec2(d.y, -d.x) * q.x * max(large, mini), 0.0);
}
instance uniform float montee = 0.0;   // chemin de l'air, en part du plafond
instance uniform float force = 4.0;    // m/s au coeur
instance uniform float vu = 1.0;
instance uniform float graine = 0.0;
instance uniform vec2 penche = vec2(0.0);
const float PLAFOND = 900.0;

void vertex() {
	vec4 g = INSTANCE_CUSTOM;
	float d = sqrt(g.r) * 1.15;                    // distance au coeur, en rayons
	float k = exp(-d * d);
	float h = fract(g.g + montee * k) * PLAFOND - 20.0;
	float r = d * (50.0 + 0.02 * max(h, 0.0));
	float w = 4.5 / (r + 12.0);                    // le coeur tourne plus vite
	float a = (floor(g.b * 3.0) / 3.0 + (fract(g.b * 3.0) - 0.5) * 0.17 + graine) * TAU + h * 0.06 + TIME * w * 0.25;   // trois bras
	vec3 o = MODEL_MATRIX[3].xyz + vec3(cos(a) * r + penche.x * max(h, 0.0), h, sin(a) * r + penche.y * max(h, 0.0));
	vec3 v = vec3(-sin(a) * w * r, force * k, cos(a) * w * r);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float loin = distance(o, cam);
	eclat = pow(0.5 + 0.5 * sin(TIME * (2.0 + g.a * 3.0) + g.a * 90.0), 3.0);
	alpha = vu * sqrt(k) * smoothstep(-35.0, 25.0, h) * (1.0 - smoothstep(PLAFOND * 0.75, PLAFOND, h))
		* (0.65 + 0.35 * eclat) * smoothstep(5.0, 25.0, loin) * smoothstep(260.0, 120.0, loin) * reste_visible(cam, o);
	float gros = 0.7 + 0.6 * g.a;
	VERTEX = trait(VIEW_MATRIX, o, v, VERTEX.xy, 0.13 * gros, 0.75 * gros, loin);
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	ALBEDO = mix(vec3(0.20, 0.25, 0.36), mix(vec3(0.52, 0.17, 0.01), vec3(1.0, 0.58, 0.10), eclat), clair) * (1.0 + 0.5 * eclat * clair);   // ambre : se lit sur la neige comme sur le ciel
	ALPHA = alpha * (1.0 - smoothstep(0.5, 1.0, dot(q, q)));
}
