shader_type spatial;
render_mode world_vertex_coords, cull_disabled, specular_disabled;
// Pièces sculptées posées dans le monde : villages, gares, objets.
#include "res://shaders/matiere.gdshaderinc"
#include "res://shaders/bati_relief.gdshaderinc"

uniform float enfonce = 0.0;           // abaisse une silhouette qui ne sert qu'à l'ombre
uniform vec3 cam_pos;                 // position de la caméra du joueur, posée par le script
uniform vec2 portee = vec2(-1.0, 1e9); // distances entre lesquelles la pièce existe

varying vec3 v_vue;                   // de la caméra vers le point, dans le repère de la pièce
varying flat vec2 v_demi;              // demi-largeurs d'un corps lointain (modèle de 1 m étiré)
varying float g_f0;
varying float g_rugueux;

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	vec3 local;
	vec3 e = max(vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz)), vec3(1e-5));
	mat3 tourne = mat3(MODEL_MATRIX[0].xyz / e.x, MODEL_MATRIX[1].xyz / e.y, MODEL_MATRIX[2].xyz / e.z);
	vec3 n = (transpose(tourne) * NORMAL) / e;
	if (abs(e.y - 1.0) + abs(e.z - 1.0) > 0.01) n /= e;  // toit étiré : sa pente change, sa normale aussi
	NORMAL = normalize(tourne * n + vec3(0.0, 1e-9, 0.0));
	v_demi = e.xz * 0.5;
	VERTEX = place_piece(MODEL_MATRIX, VERTEX, UV, UV2, c, local);
	VERTEX.y -= enfonce;
	v_world = VERTEX;
	v_local = local;
	v_vue = transpose(tourne) * (VERTEX - CAMERA_POSITION_WORLD);
	v_seed = c.z;
	v_kind = lire_teintes(UV2.y, c.w);
	float d = distance(c.xy, cam_pos.xz);
	if (d < portee.x || d >= portee.y) VERTEX = vec3(0.0, -9999.0, 0.0);
}

void fragment() {
	vec3 plate = cross(dFdx(VERTEX), dFdy(VERTEX));
	float ln = length(plate);
	plate = ln > 1e-12 ? plate / ln : VIEW;
	plate = dot(plate, VIEW) < 0.0 ? -plate : plate;
	// normale lissée du modèle quand elle suit la face ; les faces n'ont pas de sens imposé
	vec3 n = normalize(NORMAL + plate * 1e-4);
	n = dot(n, plate) < 0.0 ? -n : n;
	n = dot(n, plate) < 0.5 ? plate : n;
	vec3 nw = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
	vec4 b = brush_at(v_world, nw, 0.21);
	g_brush = 0.5;
	vec3 lueur;
	vec3 col = matiere(COLOR, nw, (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz, b, lueur);
	vec3 nl = abs(cross(dFdx(v_local), dFdy(v_local)));
	nl /= max(max(nl.x, nl.y), max(nl.z, 1e-9));
	float rugueux;
	float f0;
	float h = relief(nl, rugueux, f0);
	float neige = v_kind.x == NEIGE ? 1.0 : 0.0;
	n = bump_from_height(n, VERTEX, h);
	float lum;
	vec3 piece = interieur(nl, v_vue, lum);
	if (v_kind.x == VITRE) {
		float allume = step(0.40, hash1(vec2(v_seed, v_seed * 1.7)));
		vec3 ampoule = mix(vec3(1.0, 0.58, 0.26), vec3(1.0, 0.76, 0.48), hash1(vec2(v_seed, 2.7)));
		col = piece * 0.16;
		lueur = night_glow * piece * (allume * ampoule * lum * 2.2 + vec3(0.02, 0.025, 0.04));
	}
	if (v_kind.x == FACADE) {  // fenêtres peintes du lointain : moins nombreuses et d'éclats inégaux
		vec2 g = floor(plan_local(nl) / vec2(3.1, 2.9) + vec2(0.5, 0.0));
		float id = hash1(g + v_seed + 3.7);
		lueur *= step(0.35, id) * (0.35 + 0.65 * id);
		bool cote = nl.x > nl.z;
		vec2 p = plan_local(nl);
		float centre = floor(p.x / 3.1 + 0.5) * 3.1;
		bool balcon = v_kind.w >> 3 > 0 && p.y > 2.89 && fract(p.y / 2.9) < 0.36;
		if (nl.y < 0.5 && !balcon && abs(centre) + 1.15 > (cote ? v_demi.y : v_demi.x)) {  // pas de fenêtre coupée par l'angle
			int motif = v_kind.w & 7;
			col = tints_a[v_kind.y];
			if (motif == 1) col = planches(col, p, 0.27, v_seed);
			else if (motif == 2) col = planches(col, p.yx, 0.22, v_seed);
			else if (motif == 3) col = pierres(col, p, v_seed);
			lueur = vec3(0.0);
		}
	}
	ALBEDO = col;
	EMISSION = lueur * mix(1.0, LUEUR, night_glow);
	NORMAL = n;
	ROUGHNESS = mix(rugueux, 0.95, smoothstep(0.55, 0.8, min(col.r, col.b)) * (1.0 - neige) * step(0.5, nw.y));
	g_f0 = f0;
	g_rugueux = ROUGHNESS;
}

void light() {
	DIFFUSE_LIGHT += gouache_light(dot(NORMAL, LIGHT), ATTENUATION, LIGHT_COLOR, g_brush);
	SPECULAR_LIGHT += gouache_specular(NORMAL, LIGHT, VIEW, g_rugueux, g_f0, ATTENUATION, LIGHT_COLOR);
}
