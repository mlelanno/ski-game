shader_type spatial;
render_mode cull_disabled;
// Toile et suspentes du parapente (outils/blender/engins_conduits.py). Modèle : avant vers +z, gauche vers +x.
// Matière 2 : toile, alpha = place dans la corde ; 3 : suspente de frein ; sinon suspente.

uniform float gonfle = 1.0;    // 0 = étalée et molle, 1 = en pression
uniform float frein_g = 0.0;
uniform float frein_d = 0.0;
uniform float flotte = 0.2;    // battement du tissu

const float HAUT = 6.35;

void vertex() {
	vec3 p = VERTEX + vec3(UV, UV2.x);
	bool toile = abs(UV2.y - 2.0) < 0.5;
	float corde = toile ? COLOR.a : 1.0;
	float haut = toile ? 1.0 : clamp((p.y - 0.5) / 5.0, 0.0, 1.0);
	// Frein : le bord de fuite se courbe du côté tiré.
	float f = mix(frein_d, frein_g, smoothstep(-0.8, 0.8, p.x));
	if (toile || abs(UV2.y - 3.0) < 0.5) {
		float w = smoothstep(0.55, 1.0, corde) * haut * smoothstep(5.1, 3.6, abs(p.x));
		p.y -= f * w * 0.42;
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
	if (toile) {
		float libre = 0.25 + 0.75 * smoothstep(0.5, 1.0, corde);
		p.y += flotte * libre * 0.035 * (sin(TIME * 23.0 + p.x * 4.0 - corde * 9.0) + 0.6 * sin(TIME * 37.0 - p.x * 7.0));
	}
	VERTEX = p;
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
