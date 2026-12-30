shader_type spatial;
render_mode world_vertex_coords, specular_disabled, cull_back;
// Lac gelé : glace translucide (absorption selon l'épaisseur), fissures et bulles en profondeur, neige soufflée, eau libre.
varying float g_brush;
varying float g_sun;
#include "water_common.gdshaderinc"

const int HOLES = 16;
uniform sampler2D lake_tex : filter_linear, repeat_disable;  // R = distance à la rive (m), G = ouverture, B = piste
uniform vec4 lake_rect;                // coin x, z, largeur, hauteur (m)
uniform vec4 holes[HOLES];             // x, z, rayon
uniform int hole_count = 0;
uniform float lift = 0.3;              // au loin, la glace passe au-dessus du relief
uniform vec2 drift_axis = vec2(0.93, 0.37);
uniform float cover = 0.5;             // part du lac sous la neige, calculée par water.gd

uniform sampler2D plane_tex : filter_linear, repeat_disable;     // reflet planaire (water_mirror.gd)
uniform float plane_on = 0.0;

varying vec3 wpos;
varying float v_far;
varying float g_snow;
varying float g_tight;
varying vec3 g_up;

vec2 axis(vec2 p) {
	return vec2(dot(p, drift_axis), dot(p, vec2(-drift_axis.y, drift_axis.x)));
}

float drift_at(vec2 q) {
	return texture(glace_tex, q / vec2(1100.0, 640.0)).a * 0.42 + texture(glace_tex, q / vec2(330.0, 150.0)).a * 0.38 + texture(glace_tex, q / vec2(74.0, 37.0) + 0.37).a * 0.20;
}

void vertex() {
	float d = distance(VERTEX, CAMERA_POSITION_WORLD);
	v_far = water_far(VERTEX.xz);
	VERTEX.y += v_far * lift + min(max(d - 90.0, 0.0) * 0.0022, 2.0);
	NORMAL = vec3(0.0, 1.0, 0.0);
	wpos = VERTEX;
}

void fragment() {
	vec2 p = wpos.xz;
	vec4 lake = texture(lake_tex, (p - lake_rect.xy) / lake_rect.zw);
	float shore = lake.r;
	if (shore < mix(-1.5, 0.0, v_far) || lake.b > 0.5) {
		discard;
	}
	float dist = distance(wpos, CAMERA_POSITION_WORLD);
	float near = 1.0 - smoothstep(60.0, 230.0, dist);
	vec3 view = normalize(CAMERA_POSITION_WORLD - wpos);
	vec4 br = brush_at(wpos, vec3(0.0, 1.0, 0.0), 0.11);
	vec4 wide = brush_at(wpos, vec3(0.0, 1.0, 0.0), 0.017);
	vec2 q = axis(p);

	// ---- Eau libre : embouchures et trous
	float hole = lake.g + (br.r - 0.5) * 0.06;
	for (int i = 0; i < hole_count; i++) {
		float r = holes[i].z + (texture(glace_tex, p / 9.0).a - 0.5) * 0.9 + (br.r - 0.5) * 0.12;
		hole = max(hole, 0.72 + (r - distance(p, holes[i].xy)) * 0.30);
	}
	float open = smoothstep(0.715, 0.725, hole);
	float thin = smoothstep(0.34, 0.66, hole);

	// ---- Neige soufflée
	float dr = drift_at(q);
	float line = 1.0 - cover - exp(-max(shore, 0.0) / 2.2) * 0.22 + (br.r - 0.5) * 0.05 + thin * 0.5;
	float snow = smoothstep(line - 0.03 - (1.0 - near) * 0.05, line + 0.03 + fwidth(dr), dr);
	snow = max(snow, smoothstep(0.35, 0.6, lake.b + (br.r - 0.5) * 0.3)) * (1.0 - open);

	// ---- Corps de la glace
	vec3 r = refract(-view, vec3(0.0, 1.0, 0.0), 0.76);
	vec2 slant = r.xz / max(-r.y, 0.45);
	float deep = clamp(shore * 0.20, 0.0, 7.0) + (wide.b - 0.5) * 2.2;
	// La lumière descend et remonte dans la glace puis dans l'eau : le rouge s'éteint d'abord.
	float path = max(deep, 0.15) * (1.0 + 1.0 / max(-r.y, 0.45));
	vec4 bed = texture(brush_tex, (p + slant * max(deep, 0.2)) * 0.21);
	vec3 body = stone_col * (0.45 + 0.6 * bed.b) * exp(-vec3(0.95, 0.30, 0.22) * path);
	body += mix(ice_deep, ice_turquoise, 0.30) * 0.42 * (1.0 - exp(-0.35 * path));
	body = mix(body, mix(ice_turquoise, snow_blue, 0.55) * 0.75, (1.0 - near) * 0.35);
	// Glace blanche, pleine de bulles, par grandes masses diffuses.
	float cloud = texture(glace_tex, (q + slant * 0.5) / 61.0).a * 0.6 + wide.r * 0.3 + br.b * 0.1;
	body = mix(body, mix(ice_turquoise, ice_lit, 0.6) * 0.8, smoothstep(0.48, 0.74, cloud) * 0.45 * (1.0 - thin));
	body = mix(body, water_night * 0.6, thin * 0.75);

	float detail_far = 1.0 - smoothstep(150.0, 900.0, dist);
	vec3 ice = body;
	if (near > 0.0 && snow < 0.99) {
		// Chaque fissure est un voile qui descend dans la glace.
		float veil = 0.0;
		float bub = 0.0;
		for (int i = 0; i < 6; i++) {
			float k = float(i) / 5.0;
			vec2 s = p + slant * (0.05 + k * k * 1.05);
			veil += texture(glace_tex, s / 26.0).r * (1.0 - k * 0.82);
			if ((i & 1) == 1) {
				bub += texture(glace_tex, (s.yx + float(i) * 3.1) / 9.0, 1.8).b * (1.0 - k * 0.55);
			}
		}
		float solid = (1.0 - thin * 0.7) * near;
		ice = mix(ice, mix(ice_turquoise, ice_lit, 0.35), clamp(veil * 0.20, 0.0, 0.5) * solid);
		ice = mix(ice, ice_lit, clamp(bub * 0.40, 0.0, 0.55) * solid);
	}
	float top = texture(glace_tex, p / 26.0).r;
	float fine = texture(glace_tex, p.yx / 34.0 + 0.3).g * 0.7;
	vec2 bend = (vec2(texture(glace_tex, p / 210.0).a, texture(glace_tex, p.yx / 170.0 + 0.4).a) - 0.5) * 5.0;
	float puff = texture(glace_tex, (q + bend) / vec2(23.0, 9.0)).a * 0.6 + texture(glace_tex, (q + bend).yx / vec2(5.3, 7.9) + 0.21).a * 0.4;
	ice = mix(ice, foam_col, clamp(smoothstep(0.60, 0.98, top) * 0.55 + fine * 0.35, 0.0, 0.7) * mix(0.35, 1.0, near) * detail_far);
	// Givre et poudre traînée par le vent.
	float film = dr + (puff - 0.5) * 0.20 * mix(0.35, 1.0, near) + (br.r - 0.5) * 0.035;
	float soft = 0.02 + fwidth(film);
	float dust = smoothstep(line - 0.105 - soft, line - 0.105 + soft, film) * 0.55 + smoothstep(line - 0.045 - soft, line - 0.045 + soft, film) * 0.45;
	ice = mix(ice, mix(ice_lit, snow_col, 0.5), dust * 0.42 * (1.0 - thin * 0.6));
	// ---- Eau libre
	float lip = smoothstep(0.66, 0.715, hole) * (1.0 - open);
	ice = mix(ice, ice_lit * 0.9, lip * 0.5);
	vec2 slope = vec2(0.0);
	if (open > 0.0) {
		vec3 water = mix(water_night * 0.35, ice_deep * 0.35, smoothstep(0.3, 0.8, wide.r));
		water *= mix(0.45, 1.0, smoothstep(0.725, 0.80, hole));   // ombre sous le bord de glace
		slope = ripple_slope(p) * 1.5;
		slope += (vec2(texture(brush_tex, p * 0.16 + TIME * 0.02).r, texture(brush_tex, p.yx * 0.16 - TIME * 0.017).r) - 0.5) * (0.05 + length(wind.xy) * 0.012);
		water = mix(water, foam_col, smoothstep(0.05, 0.13, ripple_height(p)) * 0.55);
		ice = mix(ice, water, open);
	}

	// ---- Relief de surface
	float e = max(0.25, dist * 0.004);
	vec2 dg = vec2(drift_at(q + vec2(e, 0.0)) - dr, drift_at(q + vec2(0.0, e)) - dr) / e;
	vec2 wg = vec2(dg.x * drift_axis.x - dg.y * drift_axis.y, dg.x * drift_axis.y + dg.y * drift_axis.x);
	float bank = snow * (1.0 - smoothstep(line + 0.02, line + 0.16, dr));
	vec2 sn = wg * (1.1 + bank * 2.6) + (br.rb - 0.5) * 0.10 + (texture(brush_tex, (q + bend) * vec2(0.22, 0.42)).rb - 0.5) * 0.14 * near;
	vec2 ig = (br.gr - 0.5) * 0.034 + (wide.br - 0.5) * 0.050 + (vec2(top, fine) - 0.2) * 0.05;
	ig /= 1.0 + dist * 0.045;   // au loin le miroir redevient lisse, sans poussière de pixels
	vec2 g = mix(mix(ig, slope, open), sn, snow);
	vec3 n = normalize(vec3(-g.x, 1.0, -g.y));

	vec3 white = pigment(snow_col, br, 0.10);
	white = mix(white, mix(snow_blue, ice_lit, 0.5), bank * 0.22);
	ALBEDO = mix(ice, white, snow);

	// ---- Reflets
	float gloss = (1.0 - snow) * (1.0 - dust * 0.55 * (1.0 - open));
	float f = fresnel(dot(n, view)) * gloss;
	if (f > 0.02) {
		vec3 rd = reflect(-view, n);
		rd.y = abs(rd.y);
		vec3 seen;
		if (plane_on > 0.5) {
			// L'image du miroir est tête en bas ; les rides et le grain de la glace la déplacent.
			vec2 uv = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + vec2(n.x, -n.z) * 0.35 / (1.0 + dist * 0.01);
			vec2 e = vec2(0.0015 + dust * 0.006) * (1.0 - open * 0.7);
			seen = texture(plane_tex, uv).rgb * 0.4;
			seen += (texture(plane_tex, uv + e).rgb + texture(plane_tex, uv - e).rgb + texture(plane_tex, uv + vec2(e.x, -e.y)).rgb + texture(plane_tex, uv - vec2(e.x, -e.y)).rgb) * 0.15;
			seen = min(seen, vec3(4.0));
		} else {
			seen = mirror(wpos + vec3(0.0, 0.6, 0.0), normalize(rd), dist);
		}
		EMISSION = seen * f * 0.92;
		ALBEDO *= 1.0 - f * 0.92;
	}
	ROUGHNESS = 1.0;
	g_brush = br.r;
	g_sun = far_sun(wpos.xz, mix(wide.r, br.r, near));
	g_snow = snow;
	g_up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	g_tight = mix(mix(0.12, 0.32, dust), 0.10, open) + min(dist * 0.0006, 0.15);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	vec3 matte = snow_light(ndl, LIGHT, g_up, (OMBRE_NETTE * (LIGHT_IS_DIRECTIONAL ? g_sun : 1.0)), LUM_RECUE, g_brush);
	// La glace diffuse la lumière dans sa masse : ombre moins dure.
	vec3 glassy = LUM_RECUE * OMBRE_NETTE * (LIGHT_IS_DIRECTIONAL ? g_sun : 1.0) * clamp((ndl + 0.2) / 1.2, 0.0, 1.0) / PI;
	DIFFUSE_LIGHT += mix(glassy, matte, g_snow);
	SPECULAR_LIGHT += water_specular(NORMAL, LIGHT, VIEW, g_tight) * LUM_RECUE * OMBRE_NETTE * (LIGHT_IS_DIRECTIONAL ? g_sun : 1.0) * (1.0 - g_snow);
}
