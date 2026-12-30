shader_type spatial;
render_mode world_vertex_coords;
// Montagnes environnantes : même roche et même neige que le domaine, en plus large.
#include "horizon.gdshaderinc"
#include "massif.gdshaderinc"

uniform vec3 cam_pos;
uniform float wood_near = 1000.0;      // en deçà, de vrais arbres : horizon_arbres.gdshader
uniform vec3 sea_col : source_color = vec3(0.10, 0.20, 0.30);
varying vec3 wpos;
varying vec3 v_normal;
varying float g_snow;

void vertex() {
	vec2 p = VERTEX.xz;
	vec2 gap = half_size - abs(p);
	bool inner = gap.x > 0.0 && gap.y > 0.0;
	float drop = NORMAL.y < 0.5 ? 70.0 : 0.0;       // jupe : bouche les fentes entre dalles de finesse différente
	if (inner && gap.x < 45.0 && gap.x <= gap.y) {  // la première rangée se pose sur la limite du domaine
		p.x = half_size.x * sign(p.x);
		inner = false;
	} else if (inner && gap.y < 45.0) {
		p.y = half_size.y * sign(p.y);
		inner = false;
	}
	float y = ground_out(p);
	float e = 30.0;
	v_normal = normalize(vec3(y - ground_out(p + vec2(e, 0.0)), e, y - ground_out(p + vec2(0.0, e))));
	VERTEX = vec3(p.x, y - drop - (inner ? 12.0 : 0.0), p.y);
	NORMAL = v_normal;
	wpos = VERTEX;
}

void fragment() {
	vec3 fx = dFdx(wpos);   // empreinte du pixel, avant toute branche
	vec3 fz = dFdy(wpos);
	vec2 p = wpos.xz;
	if (abs(p.x) < half_size.x - 60.0 && abs(p.y) < half_size.y - 60.0) {
		discard;
	}
	float dist = distance(wpos, cam_pos);
	float d = outside(p);
	vec4 crest = texture(cretes_tex, p.yx / CREST_TILE);
	vec4 wide = texture(cretes_tex, p / 7100.0);
	vec4 small = texture(cretes_tex, p / 160.0);
	vec3 far_n = normal_far(p, grid_step);
	vec3 base_n = normalize(mix(v_normal, far_n, smoothstep(300.0, JOIN, d) * 0.7));
	// Arêtes : celles du maillage, et de plus fines que lui.
	vec2 grad = crest.ab * CREST_TALL / CREST_TILE * crest_part(far_n, d) * 0.6 + small.ba * 0.5 / 160.0 * (1.0 - smoothstep(600.0, 3000.0, dist));
	vec3 n = normalize(vec3(base_n.x - grad.x, base_n.y, base_n.z - grad.y));
	float steep = 1.0 - base_n.y;

	vec3 col = mix(snow_col, vec3(0.90, 0.94, 0.98), 0.55) * (0.90 + (wide.g - 0.5) * 0.07 + (small.g - 0.5) * 0.03);
	// Plaines et fonds de vallée : prés, chemins et labours sous une neige inégale.
	float plain = (1.0 - smoothstep(0.004, 0.03, steep)) * smoothstep(treeline, treeline - 300.0, wpos.y);
	col *= mix(1.0, mix(0.74, 1.0, smoothstep(0.30, 0.62, crest.g * 0.6 + small.g * 0.4)), plain);
	float rock = 0.0;
	float need = mix(0.27, 0.19, smoothstep(0.0, 1500.0, d)) - (crest.r - 0.42) * 0.18 - (wide.g - 0.5) * 0.12 - n.z * 0.03;
	float high = smoothstep(treeline - 600.0, treeline + 200.0, wpos.y);
	if (steep > need - 0.10 && high > 0.0) {
		Rock r = rock_at(wpos, fx, fz, n, dist, wide.g * 0.5 + crest.g * 0.5, 620.0);
		float blur = clamp(dist / 60000.0, 0.02, 0.08);
		rock = smoothstep(need - blur, need + blur, steep + (r.tall - 0.5) * 0.12) * high;
		rock *= 1.0 - smoothstep(0.70 - blur, 0.80 + blur, r.n.y + (0.45 - r.tall) * 0.25);
		col = mix(col, r.col, rock);
		n = normalize(mix(n, r.n, rock));
	}
	float wood = wood_out(p, wpos.y, far_n, d) * (1.0 - rock);
	// Sous les vrais arbres, un sol d'ombre ; plus loin, le dessus des houppiers.
	float away = smoothstep(wood_near * 0.75, wood_near, dist);
	vec4 top = texture(cretes_tex, p / 71.0);
	col = mix(col, forest_col * mix(0.45, 1.15, top.r) + 0.05 * top.g, wood * mix(0.35, 0.90, away));
	n = normalize(mix(n, normalize(base_n + vec3(top.b, 0.0, top.a) * -0.035), wood * away));
	if (wpos.y < sea_level) {
		col = sea_col;
		n = vec3(0.0, 1.0, 0.0);
	}
	g_snow = (1.0 - rock) * (1.0 - wood) * step(sea_level, wpos.y);
	ALBEDO = clamp(col, vec3(0.0), vec3(0.94));
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += mix(massif_light(ndl, ndl, 1.0, 1.0, LIGHT_COLOR, 0.5, 0.0), snow_glow(ndl, max(-dot(VIEW, LIGHT), 0.0), 1.0, LIGHT_COLOR), g_snow);
}
