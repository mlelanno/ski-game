shader_type spatial;
render_mode world_vertex_coords, cull_disabled;
// Mobilier, engins et panneaux : matières physiques, normales lissées (voir outils/blender/moulage.py).
#include "res://shaders/matiere.gdshaderinc"

const int GALVA = 12;
const int GOMME = 13;
const int BOIS = 14;    // 14, 15, 16 : fil du bois selon x, y ou z
const int PEINT = 17;
const int TOILE = 18;
const int ACIER = 19;

uniform vec3 cam_pos;
uniform vec2 portee = vec2(-1.0, 1e9);
uniform bool roule = false;    // voitures en marche : INSTANCE_CUSTOM.x tourne les roues, .y braque celles de l'avant

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	vec3 local;
	// les pièces étirées gardent leurs détails : la normale ne suit que la rotation
	vec3 n = transpose(mat3(MODEL_MATRIX)) * NORMAL;
	vec3 ecart = vec3(UV, UV2.x);
	int code = int(UV2.y + 0.5);
	if (code >= 64 && roule) {    // roue : son écart part du centre de l'essieu (outils/blender/vehicules.py)
		float t = c.x;
		float d = code >= 128 ? c.y : 0.0;
		mat3 r = mat3(vec3(cos(d), 0.0, -sin(d)), vec3(0.0, 1.0, 0.0), vec3(sin(d), 0.0, cos(d)))
				* mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(t), sin(t)), vec3(0.0, -sin(t), cos(t)));
		ecart = r * ecart;
		n = r * n;
	}
	NORMAL = normalize(normalize(MODEL_MATRIX[0].xyz) * n.x + normalize(MODEL_MATRIX[1].xyz) * n.y + normalize(MODEL_MATRIX[2].xyz) * n.z);
	VERTEX = place_piece(MODEL_MATRIX, VERTEX, ecart.xy, vec2(ecart.z, UV2.y), c, local);
	v_world = VERTEX;
	v_local = local;
	v_seed = c.z;
	v_kind = lire_teintes(float(code & 63), c.w);
}

// Incline la normale selon un relief en mètres.
vec3 bosse(vec3 n, vec3 pos, float h) {
	vec3 dx = dFdx(pos);
	vec3 dy = dFdy(pos);
	vec3 a = cross(dy, n);
	vec3 b = cross(n, dx);
	float det = dot(dx, a);
	if (abs(det) < 1e-12) return n;
	vec3 g = sign(det) * (dFdx(h) * a + dFdy(h) * b);
	return normalize(abs(det) * n - g);
}

void fragment() {
	vec3 f = cross(dFdx(VERTEX), dFdy(VERTEX));
	float lf = length(f);
	f = lf > 1e-12 ? f / lf : VIEW;
	f = dot(f, VIEW) < 0.0 ? -f : f;
	vec3 n = dot(NORMAL, NORMAL) > 1e-12 ? normalize(NORMAL) : f;
	n = dot(n, f) < 0.0 ? -n : n;
	n = dot(n, f) < 0.25 ? f : n;
	vec3 nw = (INV_VIEW_MATRIX * vec4(n, 0.0)).xyz;
	vec4 b = brush_at(v_world, nw, 0.21);
	int k = v_kind.x;
	vec3 lueur;
	vec3 col = matiere(COLOR, nw, (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz, b, lueur);
	float rug = 0.62;
	float metal = 0.0;
	float h = 0.0;
	float pres = 1.0 - smoothstep(12.0, 45.0, -VERTEX.z);  // le détail fin s'éteint avant de scintiller
	float seche = clamp(COLOR.a, 0.0, 1.0);
	float neige = k == NEIGE ? 1.0 : (k == LAMPE ? 0.0 : snow_on(nw, seche, k == TOLE || k == LAUZE ? 0.5 : b.r));
	// même neige que le terrain (terrain.gdshader), pour que le tas et la piste se confondent
	col = mix(col, snow_col * (1.0 + (b.g - 0.5) * 0.06), neige);
	vec4 fin = brush_at(v_local, nw, 1.7);
	if (k >= BOIS && k < PEINT) {
		vec3 q = k == BOIS ? v_local.yzx : (k == BOIS + 1 ? v_local.xzy : v_local.xyz);  // q.z suit le fil
		vec2 uv = vec2(q.x + q.y, q.z * 0.16);
		float veine = texture(brush_tex, uv * 1.9 + v_seed).r;
		float pore = texture(brush_tex, uv * vec2(6.5, 5.0) + 0.4).r;
		float fibre = veine * 0.6 + pore * 0.4;
		col *= mix(1.0, 0.72 + 0.56 * fibre, 1.0 - neige);
		col = mix(col, vec3(dot(col, vec3(0.33))) * vec3(1.02, 1.0, 0.97), 0.28 * (1.0 - neige) * b.b);  // bois grisé
		h = fibre * 0.0035;
		rug = 0.80 - veine * 0.12;
	} else if (k == PLANCHES || k == BARDAGE || k == PIERRE) {
		h = (fin.r + fin.g) * 0.003;
		rug = 0.86;
	} else if (k == GALVA) {
		col *= 0.86 + 0.28 * fin.b;  // fleurage du zinc
		metal = 0.72;
		rug = 0.42 + 0.22 * fin.b;
	} else if (k == ACIER) {
		metal = 0.45;
		rug = 0.46 + 0.2 * fin.r;
	} else if (k == GOMME) {
		rug = 0.78;
		h = fin.g * 0.0015;
	} else if (k == PEINT || k == TEINTE_B || k == TOLE) {
		rug = 0.34 + 0.16 * b.b;
	} else if (k == TOILE) {
		rug = 0.95;
		h = (sin(v_local.x * 520.0) + sin(v_local.y * 520.0 + v_local.z * 520.0)) * 0.00025 * step(-VERTEX.z, 6.0);
	} else if (k == VITRE) {
		rug = 0.07;
	}
	h *= (1.0 - neige) * pres;
	rug = mix(rug, 0.80, neige);
	metal *= 1.0 - neige;
	ALBEDO = col;
	EMISSION = lueur * mix(1.0, 0.42, night_glow);  // même facteur que LUEUR (bati_relief.gdshaderinc)
	ROUGHNESS = rug;
	METALLIC = metal;
	SPECULAR = k == VITRE ? 0.7 : mix(0.5, 0.25, neige);
	NORMAL = bosse(n, VERTEX, h);
}
