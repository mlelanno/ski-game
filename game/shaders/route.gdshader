shader_type spatial;
render_mode world_vertex_coords, cull_disabled;
// Route en hiver : neige tassée, traces de roues, bourrelets du chasse-neige.
// UV = (écart à l'axe, distance le long) en mètres, UV2.x = demi-largeur,
// COLOR.r = route salée (asphalte mouillé dans les traces), COLOR.g = bourrelet.
varying float g_brush;
varying float g_sun;
#include "water_common.gdshaderinc"

varying vec3 wpos;
varying vec3 g_up;
varying float g_noir;

void vertex() {
	wpos = VERTEX;
	// Tirée vers l'œil sans bouger à l'écran : le terrain simplifié au loin ne la perce pas.
	vec3 o = VERTEX - CAMERA_POSITION_WORLD;
	float d = length(o);
	VERTEX -= o / max(d, 0.01) * min(0.02 + d * 0.004, d * 0.2);
}

float roue(float x, float c) {
	float e = (abs(x - c) - 0.75) / 0.24;
	return exp(-e * e);
}

void fragment() {
	vec4 br = brush_at(wpos, vec3(0.0, 1.0, 0.0), 0.16);
	vec4 grain = texture(brush_tex, vec2(UV.x * 0.8, UV.y * 0.10));
	float x = UV.x + (br.b - 0.5) * 0.35;
	float voie = UV2.x > 2.2 ? UV2.x * 0.5 : 0.0;
	float trace = max(roue(x, voie), roue(x, -voie)) * (0.55 + 0.6 * grain.r);
	float bord = smoothstep(UV2.x - 0.5, UV2.x + 0.1, abs(x));
	vec3 tasse = snow_col * mix(vec3(0.70, 0.71, 0.74), vec3(0.84, 0.86, 0.89), grain.b);
	vec3 col = mix(tasse, snow_col * (0.93 + 0.07 * br.g), max(bord, COLOR.g));
	float loin = 1.0 - smoothstep(250.0, 900.0, distance(wpos, CAMERA_POSITION_WORLD));
	float net = smoothstep(0.35, 0.75, trace) * (1.0 - bord) * COLOR.r;
	col *= 1.0 - trace * (1.0 - bord) * 0.16 * loin;
	vec3 bitume = vec3(0.085, 0.09, 0.105) * (0.8 + 0.5 * grain.g);
	col = mix(col, bitume, net * 0.88);
	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.42, net);
	SPECULAR = 0.3;
	g_noir = net;
	g_brush = br.r;
	g_sun = far_sun(wpos.xz, 0.5);
	g_up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	vec3 bosse = vec3(grain.r - 0.5, 0.0, grain.b - 0.5) * 0.14 / (1.0 + length(VERTEX) * 0.05);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bosse, 0.0)).xyz);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float att = OMBRE_NETTE * (LIGHT_IS_DIRECTIONAL ? g_sun : 1.0);
	vec3 c = LUM_RECUE * (LIGHT_IS_DIRECTIONAL ? snow_gain(sun_dir.y) : vec3(1.0));
	vec3 neige = massif_light(ndl, ndl, dot(g_up, LIGHT), att, c, g_brush, 0.05);
	DIFFUSE_LIGHT += mix(neige, LUM_RECUE * att * max(ndl, 0.0) / PI, g_noir);
}
