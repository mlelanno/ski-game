shader_type spatial;
render_mode world_vertex_coords, cull_disabled;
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
	vec3 f = cross(dFdx(VERTEX), dFdy(VERTEX));
	f = dot(f, f) > 1e-24 ? normalize(f) : VIEW;   // triangle vu par la tranche : aucune valeur invalide
	f = dot(f, VIEW) < 0.0 ? -f : f;
	vec3 n = dot(NORMAL, NORMAL) > 1e-12 ? normalize(NORMAL) : f;
	n = dot(n, f) < 0.0 ? -n : n;
	n = dot(n, f) < 0.25 ? f : n;
	vec3 nw = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
	// poils : traits serrés, couchés vers l'arrière et vers le bas
	vec2 q = vec2(v_local.y + v_local.x * 0.7, v_local.z + v_local.y * 0.35);
	float poil = texture(brush_tex, q * vec2(4.6, 1.5) + v_seed).r * 0.55 + texture(brush_tex, q * vec2(13.0, 4.0)).r * 0.45;
	float touffe = texture(brush_tex, q * 0.8 + v_seed).b;
	float pres = 1.0 - smoothstep(10.0, 40.0, -VERTEX.z);
	vec3 col = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	ALBEDO = col * mix(1.0, 0.66 + 0.68 * poil, 0.35 + 0.65 * pres) * (0.88 + 0.24 * touffe);
	float rasant = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(ALBEDO, ALBEDO * 1.5 + 0.02, rasant * 0.6);  // duvet éclairé en bordure
	NORMAL = n;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
}
