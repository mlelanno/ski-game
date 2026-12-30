shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, specular_disabled;
// Sièges, cabines et perches : la boucle de la ligne est une texture, chaque véhicule y lit sa place.
#include "res://shaders/appareils.gdshaderinc"

uniform sampler2D trajet : filter_nearest, repeat_disable;  // échantillons à temps constant : x, y, z, cap
uniform int pas = 2048;
instance uniform float phase = 0.0;
uniform int nombre = 1;
instance uniform ivec3 fenetre = ivec3(0, 0, 0);  // véhicules proches : premier montant, premier descendant, taille (0 : tous)
instance uniform vec3 cam_pos = vec3(0.0);
uniform vec2 portee = vec2(-1.0, 1e9);
uniform vec2 teintes = vec2(0.0);
uniform float vent = 1.0;
uniform bool pris = false;               // le véhicule 0 porte le joueur : il ne balance pas
// Perches tirées, par numéro de véhicule : point d'appui dans le monde, puis « haut » du skieur (w = 0 : libre).
uniform vec4 tires[512];
uniform vec4 hauts[512];
uniform vec3 appui = vec3(0.0);          // dans le modèle : ce qui touche le skieur, bas de la tige
uniform vec3 coude = vec3(0.0);
uniform vec3 raide = vec3(0.0);          // sous x, le bas est d'un bloc ; y et z : ce qui ne s'allonge pas

// La tige va du câble au skieur : elle s'incline et s'allonge ; l'archet ou la rondelle reste contre lui.
vec3 tirer(int t, vec3 o, mat3 cap, vec3 p, inout vec3 q) {
	vec3 up = normalize(hauts[t].xyz);
	vec3 av = -cap[2];
	av = normalize(av - up * dot(av, up));
	mat3 corps = mat3(cross(av, up), up, -av);
	if (p.y < raide.x) {
		q = corps * q;
		return tires[t].xyz + corps * (p - appui);
	}
	vec3 haut = vec3(0.0, -0.1, 0.0);
	vec3 repos = coude - haut;
	float l0 = length(repos);
	vec3 vers = tires[t].xyz + corps * (coude - appui) - o - haut;
	float l1 = length(vers);
	float d = (haut.y - p.y) / (haut.y - coude.y) * l0;
	if (d <= 0.0) {
		q = cap * q;
		return o + cap * p;
	}
	vec3 ecart = cap * (p - haut - repos * d / l0);
	float e = d < raide.y ? d : (d > raide.z ? l1 - (l0 - d) : mix(raide.y, l1 - (l0 - raide.z), (d - raide.y) / (raide.z - raide.y)));
	vec3 a = cap * repos / l0;
	vec3 b = vers / l1;
	vec3 x = cross(a, b);
	mat3 r = mat3(vec3(0.0, x.z, -x.y), vec3(-x.z, 0.0, x.x), vec3(x.y, -x.x, 0.0));
	r = mat3(1.0) + r + r * r / (1.0 + max(dot(a, b), -0.9));
	q = r * (cap * q);
	return o + haut + b * e + r * ecart;
}

void vertex() {
	int i = INSTANCE_ID;
	if (fenetre.z > 0) i = i < fenetre.z ? fenetre.x + i : fenetre.y + i - fenetre.z;
	i = ((i % nombre) + nombre) % nombre;
	float u = fract(phase + float(i) / float(nombre)) * float(pas);
	int k = int(u);
	vec4 s = mix(texelFetch(trajet, ivec2(k, 0), 0), texelFetch(trajet, ivec2(min(k + 1, pas), 0), 0), fract(u));
	vec3 p = VERTEX + vec3(UV, UV2.x);
	vec3 q = NORMAL;
	v_local = p;
	float g = float(i);
	int tire = i < 512 && hauts[i].w > 0.5 ? i : -1;
	if (tire < 0 && !(pris && i == 0)) {
		float a = vent * (0.030 * sin(TIME * 1.13 + g * 2.4) + 0.016 * sin(TIME * 1.9 + g * 5.1));
		float b = vent * 0.022 * sin(TIME * 0.87 + g * 3.7);
		p.xy = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p.xy;
		q.xy = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * q.xy;
		p.zy = mat2(vec2(cos(b), sin(b)), vec2(-sin(b), cos(b))) * p.zy;
		q.zy = mat2(vec2(cos(b), sin(b)), vec2(-sin(b), cos(b))) * q.zy;
	}
	float c = cos(s.w);
	float n = sin(s.w);
	vec3 w = s.xyz + vec3(c * p.x + n * p.z, p.y, -n * p.x + c * p.z);
	v_normale = vec3(c * q.x + n * q.z, q.y, -n * q.x + c * q.z);
	if (tire >= 0) {
		w = tirer(tire, s.xyz, mat3(vec3(c, 0.0, -n), vec3(0.0, 1.0, 0.0), vec3(n, 0.0, c)), p, q);
		v_normale = q;
	}
	v_world = w;
	v_seed = g * 1.7 + 3.0;
	v_kind = ivec4(int(UV2.y + 0.5) & 15, int(teintes.x), int(teintes.y), 0);
	v_classe = lire_classe(UV2.y);
	float d = distance(s.xz, cam_pos.xz);
	if (d < portee.x || d >= portee.y) w = vec3(0.0, -9999.0, 0.0);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
}

void fragment() {
	vec3 n = normale_vue(VERTEX, VIEW, VIEW_MATRIX);
	vec3 nw = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
	vec4 b = brush_at(v_local, nw, 0.6);
	vec3 lueur;
	vec3 fini;
	ALBEDO = appareil(COLOR, VERTEX, nw, (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz, b, lueur, fini);
	EMISSION = lueur;
	NORMAL = n;
	ROUGHNESS = fini.x;
	METALLIC = fini.y;
	SPECULAR = fini.z;
}

void light() {
	DIFFUSE_LIGHT += gouache_light(dot(NORMAL, LIGHT), OMBRE_NETTE, LUM_RECUE, 0.5);
	vec3 teinte = mix(vec3(1.0), ALBEDO, METALLIC);
	SPECULAR_LIGHT += teinte * gouache_specular(NORMAL, LIGHT, VIEW, ROUGHNESS, mix(0.04, 1.0, METALLIC), OMBRE_NETTE, LUM_RECUE);
}
