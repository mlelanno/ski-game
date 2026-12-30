shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, specular_disabled;
// Gares, pylônes, voies et tapis.
#include "res://shaders/appareils.gdshaderinc"

uniform vec3 cam_pos;                  // position de la caméra du joueur, posée par le script
uniform vec2 portee = vec2(-1.0, 1e9); // distances entre lesquelles la pièce existe

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	vec3 local;
	vec3 w = place_piece(MODEL_MATRIX, (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, UV, UV2, c, local);
	v_world = w;
	v_local = local;
	v_seed = c.z;
	v_kind = lire_teintes(mod(UV2.y + 0.5, 16.0) - 0.5, c.w);
	v_classe = lire_classe(UV2.y);
	v_normale = mat3(normalize(MODEL_MATRIX[0].xyz), normalize(MODEL_MATRIX[1].xyz), normalize(MODEL_MATRIX[2].xyz)) * NORMAL;
	float d = distance(c.xy, cam_pos.xz);
	if (d < portee.x || d >= portee.y) w = vec3(0.0, -9999.0, 0.0);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
}

void fragment() {
	vec3 n = normale_vue(VERTEX, VIEW, VIEW_MATRIX);
	vec3 nw = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
	vec4 b = brush_at(v_world, nw, 0.6);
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
	DIFFUSE_LIGHT += gouache_light(dot(NORMAL, LIGHT), ATTENUATION, LIGHT_COLOR, 0.5);
	vec3 teinte = mix(vec3(1.0), ALBEDO, METALLIC);
	SPECULAR_LIGHT += teinte * gouache_specular(NORMAL, LIGHT, VIEW, ROUGHNESS, mix(0.04, 1.0, METALLIC), ATTENUATION, LIGHT_COLOR);
}
