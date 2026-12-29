shader_type spatial;
render_mode world_vertex_coords, cull_disabled, specular_disabled;
// Pièces sculptées posées dans le monde : villages, gares, objets.
#include "res://shaders/matiere.gdshaderinc"

uniform float enfonce = 0.0;           // abaisse une silhouette qui ne sert qu'à l'ombre
uniform vec3 cam_pos;                 // position de la caméra du joueur, posée par le script
uniform vec2 portee = vec2(-1.0, 1e9); // distances entre lesquelles la pièce existe

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	vec3 local;
	VERTEX = place_piece(MODEL_MATRIX, VERTEX, UV, UV2, c, local);
	VERTEX.y -= enfonce;
	v_world = VERTEX;
	v_local = local;
	v_seed = c.z;
	v_kind = lire_teintes(UV2.y, c.w);
	float d = distance(c.xy, cam_pos.xz);
	if (d < portee.x || d >= portee.y) VERTEX = vec3(0.0, -9999.0, 0.0);
}

void fragment() {
	vec3 n = cross(dFdx(VERTEX), dFdy(VERTEX));
	float ln = length(n);
	n = ln > 1e-12 ? n / ln : VIEW;
	n = dot(n, VIEW) < 0.0 ? -n : n;
	vec3 nw = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
	vec4 b = brush_at(v_world, nw, 0.21);
	g_brush = mix(0.5, b.r, v_kind.x == NEIGE ? 0.12 : 0.4);  // bord de lumière plus net que sur le terrain
	vec3 lueur;
	ALBEDO = matiere(COLOR, nw, (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz, b, lueur);
	EMISSION = lueur;
	NORMAL = n;
	ROUGHNESS = 1.0;
}

void light() {
	DIFFUSE_LIGHT += gouache_light(dot(NORMAL, LIGHT), ATTENUATION, LIGHT_COLOR, g_brush);
}
