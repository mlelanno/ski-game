shader_type spatial;
render_mode world_vertex_coords, specular_disabled, cull_disabled;
// Eau vive. UV = (travers en m, distance le long du courant en m), UV2 = (creux sous le relief, 0 ruisseau .. 1 torrent),
// COLOR : r = écume, g = vitesse / 5, b = 1 au bord, a = 1 au milieu de l'ouverture.
varying float g_brush;
varying float g_sun;
#include "water_common.gdshaderinc"

uniform float distant = 0.0;           // 1 = version simple du lointain
uniform float upright = 0.0;           // 1 = filet d'eau d'une cascade

varying vec3 wpos;
varying float v_far;

float swell(vec2 uv, float speed) {
	float t = TIME * (1.2 + speed);
	return sin(uv.y * 2.3 - t * 2.1 + sin(uv.x * 2.7)) * 0.5 + sin(uv.y * 4.9 - t * 3.7 + uv.x * 3.1) * 0.3 + sin(uv.x * 5.3 + uv.y * 1.1 - t) * 0.2;
}

void vertex() {
	float speed = COLOR.g * 5.0;
	float d = distance(VERTEX, CAMERA_POSITION_WORLD);
	float flat_water = 1.0 - upright;
	v_far = mix(water_far(VERTEX.xz), 1.0, distant) * flat_water;
	float amp = (0.018 + 0.030 * speed + 0.06 * COLOR.r) * (1.0 - COLOR.b) * (1.0 - v_far) * flat_water;
	VERTEX.y += swell(UV, speed) * amp + ripple_height(VERTEX.xz) * (1.0 - COLOR.b * 0.6) * flat_water;
	VERTEX.y += v_far * (UV2.x + 0.12) + flat_water * min(max(d - 90.0, 0.0) * 0.0035, 3.5);
	NORMAL *= NORMAL.y < 0.0 && upright < 0.5 ? -1.0 : 1.0;
	NORMAL = normalize(mix(vec3(0.0, 1.0, 0.0), NORMAL, max(upright, (1.0 - UV2.y) * (1.0 - v_far))));
	wpos = VERTEX;
}

void fragment() {
	float dist = distance(wpos, CAMERA_POSITION_WORLD);
	if (distant > 0.5 && dist < 215.0) {
		discard;
	}
	vec3 view = normalize(CAMERA_POSITION_WORLD - wpos);
	float speed = COLOR.g * 5.0;
	float edge = COLOR.b;
	// Deux phases décalées : le motif file sans jamais s'étirer.
	float a = fract(TIME * 0.55);
	float b = fract(a + 0.5);
	float w = abs(a * 2.0 - 1.0);
	vec2 st = UV * vec2(0.16, 0.075);
	vec4 s = mix(texture(brush_tex, st - vec2(0.0, a * speed * 0.137)), texture(brush_tex, st + vec2(0.37, 0.61) - vec2(0.0, b * speed * 0.137)), w);
	vec2 st2 = UV * vec2(0.40, 0.21);
	vec4 fine = mix(texture(brush_tex, st2 - vec2(0.0, a * speed * 0.38)), texture(brush_tex, st2 + vec2(0.21, 0.43) - vec2(0.0, b * speed * 0.38)), w);

	vec3 r = refract(-view, vec3(0.0, 1.0, 0.0), 0.75);
	vec2 slant = r.xz / max(-r.y, 0.4);
	float deep = (1.0 - edge) * 0.55;
	vec4 bed = texture(brush_tex, (wpos.xz + slant * deep) * 0.55);
	vec3 col = mix(ice_turquoise * 0.62, ice_deep * 0.72, smoothstep(0.05, 0.40, deep));
	col = mix(col, water_night * 0.85, smoothstep(0.40, 0.56, deep + (s.b - 0.5) * 0.3));
	col = mix(col, stone_col * 0.42, smoothstep(0.50, 0.62, bed.b) * (1.0 - smoothstep(0.1, 0.5, deep)) * 0.7 * (1.0 - upright));
	col = mix(col, ice_turquoise * 0.9, smoothstep(0.52, 0.58, s.b) * 0.40);

	col = mix(col, mix(ice_turquoise, ice_lit, 0.55), upright * 0.95);

	// Écume en filets, plus serrée dans les ruptures et contre les rochers.
	float foam = clamp(COLOR.r * 0.95 + speed * 0.028 + ripple_height(wpos.xz) * 2.2, 0.0, 1.0);
	float need = mix(0.70, 0.41, foam) + smoothstep(0.35, 0.95, edge) * 0.13 * (1.0 - upright);
	float strands = fine.b * 0.50 + fine.r * 0.22 + s.b * 0.28;
	float white = smoothstep(need, need + 0.05 + fwidth(strands), strands);
	white = max(white, smoothstep(0.80, 0.96, edge + (fine.r - 0.5) * 0.5) * 0.45 * (1.0 - upright));
	white = mix(white, foam * 0.7, smoothstep(60.0, 260.0, dist));
	col = mix(col, mix(ice_lit, foam_col, smoothstep(need + 0.04, need + 0.16, strands)), white * 0.94);

	// Le bord se perd dans la glace de fond, sans découpe nette.
	float shelf = smoothstep(0.62, 0.86, edge + (fine.b - 0.5) * 0.9) * (1.0 - upright);
	col = mix(col, mix(ice_turquoise, ice_deep, s.r) * 0.95, shelf * 0.75);

	vec2 slope = ripple_slope(wpos.xz) * 1.4 + (fine.rb - 0.5) * (0.10 + speed * 0.07);
	vec3 base = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 n = normalize(base + vec3(-slope.x, 0.0, -slope.y));
	if (upright < 0.5 && dist < 70.0) {
		vec3 facet = normalize(cross(dFdy(wpos), dFdx(wpos)));
		facet *= facet.y < 0.0 ? -1.0 : 1.0;
		n = normalize(mix(n, facet, mix(0.06, 0.45, UV2.y)));
	}
	float f = fresnel(dot(n, view)) * (1.0 - white) * (1.0 - upright);
	vec3 rd = normalize(reflect(-view, n));
	vec3 m = mix(sky_horizon, sky_zenith, smoothstep(0.0, 0.7, abs(rd.y)));
	m = mix(m, snow_blue * dot(sky_horizon, vec3(0.33)), 0.35 * (1.0 - v_far));
	// Sous le pont de neige l'eau s'éteint.
	float lit = mix(0.35, 1.0, COLOR.a);
	ALBEDO = col * (1.0 - f) * lit;
	EMISSION = m * f * 0.85 * COLOR.a;
	ROUGHNESS = 1.0;
	g_brush = fine.r;
	g_sun = far_sun(wpos.xz, fine.r);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += LIGHT_COLOR * mix(0.30, 1.0, (ATTENUATION * g_sun)) * (0.45 + 0.55 * smoothstep(0.1, 0.45, ndl + (g_brush - 0.5) * 0.2)) / PI;
	SPECULAR_LIGHT += sun_glint(NORMAL, LIGHT, VIEW, (ATTENUATION * g_sun), LIGHT_COLOR, g_brush, 160.0) * 0.22;
}
