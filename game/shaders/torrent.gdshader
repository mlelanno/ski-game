shader_type spatial;
render_mode world_vertex_coords, specular_disabled, cull_disabled;
// Eau vive : lit de galets vu par réfraction, absorption selon l'épaisseur, reflet de Fresnel, écume.
// UV = (travers en m, distance le long du courant en m), UV2 = (creux sous le relief, 0 ruisseau .. 1 torrent),
// COLOR : r = écume, g = vitesse / 5, b = 1 au bord, a = 1 au milieu de l'ouverture.
varying float g_sun;
#include "water_common.gdshaderinc"

uniform float distant = 0.0;           // 1 = version simple du lointain
uniform float upright = 0.0;           // 1 = filet d'eau d'une cascade

const vec3 ABSORB = vec3(0.62, 0.19, 0.20);        // eau froide et claire, par mètre
varying vec3 wpos;
varying float v_far;
varying float g_rough;
varying float g_white;

float swell(vec2 uv, float speed) {
	float t = TIME * (1.2 + speed);
	return sin(uv.y * 2.3 - t * 2.1 + sin(uv.x * 2.7)) * 0.5 + sin(uv.y * 4.9 - t * 3.7 + uv.x * 3.1) * 0.3 + sin(uv.x * 5.3 + uv.y * 1.1 - t) * 0.2;
}

void vertex() {
	float speed = COLOR.g * 5.0;
	float d = distance(VERTEX, CAMERA_POSITION_WORLD);
	float flat_water = 1.0 - upright;
	v_far = mix(water_far(VERTEX.xz), 1.0, distant) * flat_water;
	float amp = (0.012 + 0.022 * speed + 0.06 * COLOR.r) * (1.0 - COLOR.b) * (1.0 - v_far) * flat_water;
	VERTEX.y += swell(UV, speed) * amp + ripple_height(VERTEX.xz) * (1.0 - COLOR.b * 0.6) * flat_water;
	VERTEX.y += v_far * (UV2.x + 0.12) + flat_water * min(max(d - 90.0, 0.0) * 0.0035, 3.5);
	NORMAL *= NORMAL.y < 0.0 && upright < 0.5 ? -1.0 : 1.0;
	NORMAL = normalize(mix(vec3(0.0, 1.0, 0.0), NORMAL, max(upright, 1.0 - v_far)));
	wpos = VERTEX;
}

// Galets : cellules irrégulières. x = hauteur du galet, y = teinte propre à chacun.
vec2 pebbles(vec2 p) {
	vec2 c = floor(p);
	vec2 best = vec2(9.0, 0.0);
	float second = 9.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 q = c + vec2(float(i), float(j));
			vec2 o = vec2(hash21(q), hash21(q + 17.3));
			float d = length(q + 0.15 + 0.7 * o - p);
			if (d < best.x) {
				second = best.x;
				best = vec2(d, hash21(q + 5.1));
			} else {
				second = min(second, d);
			}
		}
	}
	return vec2(smoothstep(-0.10, 0.60, second - best.x), best.y);
}

// Texture entraînée par le courant : deux phases décalées, elle file sans s'étirer.
vec4 carried(vec2 uv, vec2 scale, float speed) {
	float a = fract(TIME * 0.55);
	float b = fract(a + 0.5);
	float run = speed * scale.y / 0.55;
	return mix(texture(brush_tex, uv * scale - vec2(0.0, (a - 0.5) * run)), texture(brush_tex, uv * scale + vec2(0.37, 0.61) - vec2(0.0, (b - 0.5) * run)), abs(a * 2.0 - 1.0));
}

void fragment() {
	// L'anticrénelage prolonge ces valeurs au-delà des bords : sans bornes, l'absorption s'emballe en points rouges.
	vec4 teinte = clamp(COLOR, 0.0, 1.0);
	float calme = clamp(UV2.y, 0.0, 1.0);
	float dist = distance(wpos, CAMERA_POSITION_WORLD);
	if (distant > 0.5 && dist < 215.0) {
		discard;
	}
	vec3 view = normalize(CAMERA_POSITION_WORLD - wpos);
	float speed = teinte.g * 5.0;
	float edge = teinte.b;
	float near = 1.0 - smoothstep(35.0, 110.0, dist);
	vec4 s = carried(UV, vec2(0.16, 0.075), speed);
	vec4 fine = carried(UV, vec2(0.40, 0.21), speed);
	vec4 tiny = carried(UV + 0.31, vec2(0.83, 0.61), speed);

	// ---- Surface : rides portées par le courant, plus creusées quand il accélère
	float rough_water = 0.05 + speed * 0.10 + teinte.r * 0.25;
	vec2 slope = ripple_slope(wpos.xz) * 1.4 + ((vec2(fine.b, tiny.b) - 0.5) + (vec2(tiny.g, s.b) - 0.5) * 0.7) * rough_water / (1.0 + dist * 0.02);
	vec3 base = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 n = normalize(base + vec3(-slope.x, 0.0, -slope.y));

	// ---- Dessous : lit vu par réfraction, puis absorbé par l'eau traversée
	float deep = (1.0 - edge * edge) * mix(0.30, 1.30, calme) * (0.75 + 0.5 * s.b) + 0.03;
	vec3 r = refract(-view, n, 0.75);
	vec2 slant = r.xz / max(-r.y, 0.45);
	vec2 at = wpos.xz + slant * deep;
	vec3 stone = stone_col * (0.42 + 0.30 * texture(brush_tex, at * 0.23).b);
	if (near > 0.0 && upright < 0.5) {
		// Contours tordus et ombres douces : des galets roulés, pas un pavage.
		vec2 warp = (texture(brush_tex, at * 0.37).rb - 0.5) * 0.9 + (texture(brush_tex, at * 1.3).gb - 0.5) * 0.25;
		vec2 big = pebbles((at + warp) * 1.7);
		vec2 small = pebbles((at + warp * 0.5) * 4.6 + 3.7);
		vec2 g = mix(small, big, smoothstep(0.35, 0.6, big.y));
		vec3 tint = mix(vec3(0.82, 0.86, 0.95), vec3(1.10, 1.0, 0.86), fract(g.y * 7.3));
		vec3 bed = stone_col * tint * (0.35 + 0.55 * g.y) * mix(0.55, 1.0, g.x) * (0.8 + 0.4 * texture(brush_tex, at * 0.9).b);
		stone = mix(stone, bed, near);
	}
	float path = deep * (1.0 + 1.0 / max(-r.y, 0.45));
	vec3 pass = exp(-ABSORB * path);
	vec3 scatter = mix(ice_deep, ice_turquoise, 0.45);              // farine de roche en suspension : gris-vert
	scatter = mix(vec3(dot(scatter, vec3(0.3, 0.55, 0.15))), scatter, 0.45) * 0.30;
	vec3 col = stone * pass + scatter * (1.0 - exp(-0.55 * path));
	col = mix(col, mix(ice_turquoise, foam_col, 0.55), upright * 0.9);

	// ---- Glace de rive translucide, prise sur les galets
	float shelf = smoothstep(0.66, 0.92, edge + (fine.b - 0.5) * 0.5) * (1.0 - upright) * (1.0 - teinte.r * 0.6);
	col = mix(col, mix(col, mix(ice_turquoise, ice_lit, 0.6 + 0.3 * tiny.b), 0.62), shelf);

	// ---- Écume : bulles serrées dans les ruptures, filets étirés ailleurs
	float foam = clamp(teinte.r + ripple_height(wpos.xz) * 2.2, 0.0, 1.0);
	vec4 thread = carried(UV + 0.17, vec2(1.10, 0.16), speed);      // filets étirés par le courant
	vec4 lace = carried(UV + 0.53, vec2(2.60, 0.95), speed);        // mousse
	float strands = thread.b * 0.40 + fine.b * 0.18 + tiny.b * 0.18 + lace.b * 0.24;
	float need = mix(0.76, 0.40, foam);
	float white = smoothstep(need - 0.04, need + 0.20, strands) * smoothstep(0.03, 0.22, foam + upright);
	white *= mix(0.62, 1.0, smoothstep(0.35, 0.9, foam)) * mix(0.75, 1.0, lace.g);
	white = mix(white, foam * foam * 0.75, smoothstep(60.0, 220.0, dist));
	white = max(white, upright * smoothstep(0.38, 0.62, strands));
	col = mix(col, foam_col * (0.66 + 0.30 * tiny.b), white * 0.92);

	// ---- Reflet
	float f = (0.02 + 0.98 * pow(1.0 - clamp(dot(n, view), 0.0, 1.0), 5.0)) * (1.0 - white * 0.9) * (1.0 - upright * 0.8);
	f *= 1.0 / (1.0 + rough_water * 0.8);
	vec3 rd = reflect(-view, n);
	rd.y = abs(rd.y) + 0.02;
	rd = normalize(rd);
	vec3 m = mix(sky_horizon, sky_zenith, smoothstep(0.0, 0.65, rd.y));
	// Les berges de neige bouchent le bas du ciel d'un torrent encaissé.
	float banks = (1.0 - v_far) * (1.0 - smoothstep(0.10, 0.60, rd.y)) * mix(0.8, 0.35, calme);
	m = mix(m, mix(snow_blue, snow_col, 0.35) * dot(sky_horizon, vec3(0.33)), banks);
	if (calme > 0.3 && f > 0.04 && dist < 700.0) {
		// Le relief se reflète dans la houle seule : les petites rides le feraient grésiller.
		vec3 soft = reflect(-view, normalize(base + vec3(-slope.x, 0.0, -slope.y) * 0.25));
		soft.y = abs(soft.y) + 0.02;
		soft = normalize(soft);
		m = mix(m, mirror(wpos + vec3(0.0, 0.8, 0.0), soft, dist), calme * (1.0 - banks));
	}
	float lit = mix(0.12, 1.0, teinte.a);       // sous le pont de neige l'eau s'éteint
	ALBEDO = col * (1.0 - f) * lit;
	EMISSION = m * f * teinte.a;
	ROUGHNESS = 1.0;
	g_rough = mix(0.10 + rough_water * 0.35 + min(dist * 0.0012, 0.2), 0.7, white);
	g_white = max(white, upright);
	g_sun = far_sun(wpos.xz, 0.5) * teinte.a;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float att = OMBRE_NETTE * (LIGHT_IS_DIRECTIONAL ? g_sun : 1.0);
	// L'écume diffuse aussi par l'arrière ; l'eau ne renvoie que ce qui y est entré.
	DIFFUSE_LIGHT += LUM_RECUE * att * mix(ndl, ndl * 0.7 + 0.3, g_white) / PI;
	SPECULAR_LIGHT += water_specular(NORMAL, LIGHT, VIEW, g_rough) * LUM_RECUE * att;
}
