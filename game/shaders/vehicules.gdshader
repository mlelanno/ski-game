shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, specular_disabled;
// Sièges, cabines et perches : la boucle de la ligne est une texture, chaque véhicule y lit sa place.
#include "res://shaders/matiere.gdshaderinc"

uniform sampler2D trajet : filter_nearest, repeat_disable;  // échantillons à temps constant : x, y, z, cap
uniform int pas = 2048;
instance uniform float phase = 0.0;
uniform int nombre = 1;
instance uniform ivec3 fenetre = ivec3(0, 0, 0);  // véhicules proches : premier montant, premier descendant, taille (0 : tous)
instance uniform vec3 cam_pos = vec3(0.0);
uniform vec2 portee = vec2(-1.0, 1e9);
uniform vec2 teintes = vec2(0.0);
uniform float vent = 1.0;
uniform float etire = 1.0;               // perche tirée par le joueur
uniform bool pris = false;               // le véhicule 0 porte le joueur : il ne balance pas

void vertex() {
	int i = INSTANCE_ID;
	if (fenetre.z > 0) i = i < fenetre.z ? fenetre.x + i : fenetre.y + i - fenetre.z;
	i = ((i % nombre) + nombre) % nombre;
	float u = fract(phase + float(i) / float(nombre)) * float(pas);
	int k = int(u);
	vec4 s = mix(texelFetch(trajet, ivec2(k, 0), 0), texelFetch(trajet, ivec2(min(k + 1, pas), 0), 0), fract(u));
	vec3 p = VERTEX + vec3(UV, UV2.x);
	v_local = p;
	float g = float(i);
	if (pris && i == 0) {
		p.y *= etire;
	} else {
		float a = vent * (0.030 * sin(TIME * 1.13 + g * 2.4) + 0.016 * sin(TIME * 1.9 + g * 5.1));
		float b = vent * 0.022 * sin(TIME * 0.87 + g * 3.7);
		p.xy = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p.xy;
		p.zy = mat2(vec2(cos(b), sin(b)), vec2(-sin(b), cos(b))) * p.zy;
	}
	float c = cos(s.w);
	float n = sin(s.w);
	vec3 w = s.xyz + vec3(c * p.x + n * p.z, p.y, -n * p.x + c * p.z);
	v_world = w;
	v_seed = g * 1.7 + 3.0;
	v_kind = ivec4(int(UV2.y + 0.5), int(teintes.x), int(teintes.y), 0);
	float d = distance(s.xz, cam_pos.xz);
	if (d < portee.x || d >= portee.y) w = vec3(0.0, -9999.0, 0.0);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
}

void fragment() {
	vec3 n = cross(dFdx(VERTEX), dFdy(VERTEX));
	float ln = length(n);
	n = ln > 1e-12 ? n / ln : VIEW;
	n = dot(n, VIEW) < 0.0 ? -n : n;
	vec3 nw = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
	vec4 b = brush_at(v_local, nw, 0.21);  // le pinceau suit le véhicule
	g_brush = mix(0.5, b.r, 0.4);
	vec3 lueur;
	ALBEDO = matiere(COLOR, nw, (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz, b, lueur);
	EMISSION = lueur * 0.35;
	NORMAL = n;
	ROUGHNESS = 1.0;
}

void light() {
	DIFFUSE_LIGHT += gouache_light(dot(NORMAL, LIGHT), ATTENUATION, LIGHT_COLOR, g_brush);
}
