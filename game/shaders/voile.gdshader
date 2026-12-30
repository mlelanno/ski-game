shader_type spatial;
render_mode cull_disabled;
// Toile et suspentes du parapente (outils/blender/engins_conduits.py). Modèle : avant vers +z, gauche vers +x.
// Matière 2 : toile, alpha = place dans la corde ; 3 : suspente de frein ; sinon suspente.

uniform float gonfle = 1.0;    // 0 = étalée et molle, 1 = en pression
uniform float frein_g = 0.0;
uniform float frein_d = 0.0;
uniform float flotte = 0.2;    // battement du tissu
uniform float serre = 0.0;     // bouts repliés contre un obstacle
uniform mat3 pilote = mat3(1.0);   // élévateurs, dans le repère de la voile
uniform vec3 main_g = vec3(0.30, 0.50, -0.10);
uniform vec3 main_d = vec3(-0.30, 0.50, -0.10);

const float HAUT = 6.35;

// Place réelle d'un point du modèle au repos ; genre : 2 toile, 3 commande, sinon suspente.
vec3 place(vec3 p, float genre, float corde) {
	vec3 repos = p;
	bool toile = abs(genre - 2.0) < 0.5;
	bool commande = abs(genre - 3.0) < 0.5;
	if (!toile && p.y < 0.75) {    // tenu par le pilote
		return commande ? (p.x > 0.0 ? main_g : main_d) + p - vec3(sign(p.x) * 0.30, 0.50, -0.10) : pilote * p;
	}
	float haut = toile ? 1.0 : clamp((p.y - 0.5) / 5.0, 0.0, 1.0);
	// Frein : le bord de fuite se courbe du côté tiré.
	if (toile || commande) {
		float f = mix(frein_d, frein_g, smoothstep(-0.8, 0.8, p.x));
		float w = smoothstep(0.55, 1.0, corde) * haut * smoothstep(5.1, 3.6, abs(p.x));
		p.y -= f * w * 0.50;
		p.z += f * w * 0.12;
	}
	// Molle : elle se couche à plat, se resserre et se froisse.
	float mou = 1.0 - gonfle;
	if (mou > 0.001) {
		vec3 d = p - vec3(0.0, HAUT, 0.0);
		float a = mou * 1.5 * haut;
		d.yz = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a))) * d.yz;
		d.x *= 1.0 - 0.35 * mou * haut;
		p = mix(p, d + vec3(0.0, HAUT, 0.0), haut);
		p.z += mou * haut * 0.16 * sin(p.x * 5.1 + corde * 3.0) * sin(corde * 9.0 + p.x);   // les deux peaux ensemble
	}
	float repli = serre * haut;
	p.y -= repli * p.x * p.x * 0.10;
	p.x *= 1.0 - 0.6 * repli;
	if (toile) {
		float libre = 0.25 + 0.75 * smoothstep(0.5, 1.0, corde);
		p.y += flotte * libre * 0.035 * (sin(TIME * 23.0 + repos.x * 4.0 - corde * 9.0) + 0.6 * sin(TIME * 37.0 - repos.x * 7.0));
	}
	return p;
}

void vertex() {
	if (abs(UV2.y - 2.0) < 0.5) {
		// Place dans la corde, tirée de la forme : continue d'un panneau à l'autre, sinon la toile se fend.
		vec3 p = VERTEX + vec3(UV, UV2.x);
		float t = min(abs(p.x) / 5.25 * (1.0 + 0.00944 * p.x * p.x), 1.0);
		float c = 2.79 * pow(max(1.0 - pow(t * 0.955, 2.35), 0.0), 0.62);
		VERTEX = place(p, 2.0, clamp((0.837 + (c - 2.79) * 0.42 - p.z) / max(c, 0.1), 0.0, 1.0));
	} else {
		// Fil : ruban tourné vers l'œil, jamais plus fin qu'un pixel, sinon il se casse en pointillés.
		vec3 p = place(VERTEX, UV2.y, 1.0);
		vec3 q = place(CUSTOM0.xyz, UV2.y, 1.0);
		vec3 oeil = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz - p;
		float pixel = length(oeil) * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
		vec3 bord = cross(q - p, oeil);
		VERTEX = p + bord / max(length(bord), 1e-5) * CUSTOM0.w * max(UV.x, IN_SHADOW_PASS ? 0.0 : pixel * 0.5);
		NORMAL = normalize(oeil);
	}
}

void fragment() {
	vec3 col = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	bool toile = abs(UV2.y - 2.0) < 0.5;
	vec3 n = dot(NORMAL, NORMAL) > 0.05 ? normalize(NORMAL) : VIEW;   // suspente plus fine qu'un pixel
	NORMAL = dot(n, VIEW) < 0.0 ? -n : n;
	ALBEDO = col;
	ROUGHNESS = 0.62;
	SPECULAR = 0.35;
	BACKLIGHT = toile ? col * 0.45 : vec3(0.0);   // le nylon laisse passer le soleil
}
