shader_type spatial;
render_mode world_vertex_coords, cull_disabled, specular_disabled;
// Animaux sculptés (outils/blender/faune.py) : pattes en diagonale, tête qui broute ou guette.
#include "res://shaders/matiere.gdshaderinc"

instance uniform float pas = 0.0;      // phase de marche, en radians
instance uniform float allure = 0.0;   // 0 immobile, 1 course
instance uniform float taille = 1.0;   // hauteur au garrot, en mètres
instance uniform float broute = 0.0;   // 1 = tête baissée

void vertex() {
	vec3 local;
	vec3 base = place_piece(MODEL_MATRIX, VERTEX, UV, UV2, INSTANCE_CUSTOM, local);
	float part = COLOR.a;
	vec3 q = local;
	if (part > 0.2 && part < 0.8) {
		float hanche = taille * 0.62;
		float a = sin(pas + (part > 0.5 ? PI : 0.0)) * 0.62 * allure;
		float bras = max(hanche - q.y, 0.0);
		q.z += sin(a) * bras;
		q.y += (1.0 - cos(a)) * bras;
	} else if (part >= 0.8) {
		vec3 pivot = vec3(0.0, taille * 0.86, -taille * 0.42);
		float a = -broute * 1.15 + sin(pas) * 0.05 * allure;
		vec2 r = q.yz - pivot.yz;
		q.yz = pivot.yz + vec2(r.x * cos(a) - r.y * sin(a), r.x * sin(a) + r.y * cos(a));
	}
	VERTEX = base + normalize(MODEL_MATRIX[0].xyz) * (q.x - local.x) + normalize(MODEL_MATRIX[1].xyz) * (q.y - local.y) + normalize(MODEL_MATRIX[2].xyz) * (q.z - local.z);
	v_world = VERTEX;
	v_local = local;
	v_seed = INSTANCE_CUSTOM.z;
	v_kind = ivec4(FIXE, 0, 0, 0);
}

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	n = dot(n, VIEW) < 0.0 ? -n : n;
	vec3 nw = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
	vec4 b = brush_at(v_world, nw, 0.21);
	g_brush = mix(0.5, b.r, 0.3);
	vec3 lueur;
	ALBEDO = matiere(vec4(COLOR.rgb, 0.0), nw, (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz, b, lueur);
	NORMAL = n;
	ROUGHNESS = 1.0;
}

void light() {
	DIFFUSE_LIGHT += gouache_light(dot(NORMAL, LIGHT), ATTENUATION, LIGHT_COLOR, g_brush);
}
