shader_type spatial;
render_mode world_vertex_coords, cull_disabled;
// Animaux sculptés (outils/blender/faune.py). La même allure sert ici et dans world/faune.gd : un sabot
// posé recule exactement à la vitesse de la bête, il ne glisse donc pas sur la neige.
#include "res://shaders/matiere.gdshaderinc"

instance uniform float pas = 0.0;      // phase du pas, en tours
instance uniform float marche = 0.0;   // ampleur des pas, 0 immobile
instance uniform float allure = 0.0;   // 0 au pas, 1 en fuite
instance uniform float taille = 1.0;   // hauteur au garrot, en mètres ; 0 = rapace
instance uniform float broute = 0.0;   // 1 = tête baissée
instance uniform float cou = 0.45;     // longueur du cou, en part du garrot : il plie peu à peu jusque-là
instance uniform float tourne = 0.0;   // tête tournée, en radians
instance uniform float gratte = 0.0;   // un antérieur creuse la neige
instance uniform float aile = 0.0;     // rapace : montée du bout de l'aile, par mètre
instance uniform vec2 pente = vec2(0.0);   // neige sous la bête : montée par mètre, de côté et en long

void vertex() {
	vec3 local;
	vec3 base = place_piece(MODEL_MATRIX, VERTEX, UV, UV2, INSTANCE_CUSTOM, local);
	float part = COLOR.a;
	vec3 q = local;
	if (taille <= 0.0) {
		q.y += aile * abs(q.x) * smoothstep(0.1, 0.5, abs(q.x));
	} else {
		float bond = sin(pas * TAU) * marche * allure;
		if (part > 0.2 && part < 0.8) {
			bool avant = local.z < 0.0;
			// au pas : arrière gauche, avant gauche, arrière droit, avant droit ; en fuite : bonds, arrière puis avant
			float lent = (local.x > 0.0 ? 0.5 : 0.0) + (avant ? 0.25 : 0.0);
			float vite = (local.x > 0.0 ? 0.12 : 0.0) + (avant ? 0.5 : 0.0);
			if (taille < 0.215) lent = vite = part > 0.5 ? 0.5 : 0.0;   // oiseau : deux pattes
			float appui = mix(0.65, 0.30, allure);
			float ampli = mix(0.32, 0.46, allure) * taille * marche;
			float leve = mix(0.13, 0.24, allure) * taille * marche;
			if (gratte > 0.0 && avant && local.x > 0.0) {
				ampli = 0.24 * taille * gratte;
				leve = 0.16 * taille * gratte;
				lent = 0.0;
			}
			float u = fract(pas + mix(lent, vite, allure));
			float s = clamp((u - appui) / (1.0 - appui), 0.0, 1.0);
			float hanche = taille * 0.62;
			float t = clamp((hanche - q.y) / hanche, 0.0, 1.0);
			float haut = sin(s * PI) * leve;
			q.z += (u < appui ? mix(-ampli, ampli, u / appui) : mix(ampli, -ampli, smoothstep(0.0, 1.0, s))) * t;
			q.z += (avant ? -0.9 : 0.9) * haut * sin(t * PI);      // genou vers l'avant, jarret vers l'arrière
			q.y += haut * t + bond * 0.10 * local.z * (1.0 - t);
			q.y += pente.x * q.x * t;
		} else {
			if (part >= 0.8) {
				vec3 pivot = vec3(0.0, taille * 0.86, -taille * 0.42);
				vec3 r = q - pivot;
				float loin = taille < 0.215 ? max(dot(r, vec3(0.0, 0.8, -0.6)), 0.0) : length(r);   // oiseau : cou aussi large que long
				float plie = smoothstep(0.12, 1.0, loin / (cou * taille));   // nul à l'épaule, entier à la nuque
				float a = (-broute * 1.32 + sin(pas * TAU * 2.0) * 0.04 * marche) * plie;
				r.yz = vec2(r.y * cos(a) - r.z * sin(a), r.y * sin(a) + r.z * cos(a));
				float c = tourne * smoothstep(0.0, taille * 0.35, length(r));   // le cou se tord, il ne casse pas
				r.xz = vec2(r.x * cos(c) + r.z * sin(c), -r.x * sin(c) + r.z * cos(c));
				// le cou s'étire et l'encolure descend : le museau atteint la neige
				r *= 1.0 + 0.14 * broute * plie;
				q = pivot + r;
				q.y -= broute * taille * 0.16 * plie;
			}
			q.y += bond * 0.10 * local.z;
		}
		q.y += pente.y * q.z;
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
