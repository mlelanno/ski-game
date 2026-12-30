shader_type spatial;
render_mode world_vertex_coords, cull_disabled;
// Route en hiver : neige tassée, traces de roues, bourrelets du chasse-neige.
// UV = (écart à l'axe, distance le long) en mètres, UV2 = (demi-largeur, 0 au bout qui meurt),
// COLOR.r = route salée (asphalte mouillé dans les traces), COLOR.g = bourrelet,
// COLOR.b = carrefour : ni sens de marche ni traces, les branches s'y confondent.
varying float g_brush;
varying float g_sun;
#include "water_common.gdshaderinc"

uniform sampler2D track_near : filter_linear, repeat_disable;
uniform sampler2D track_mid : filter_linear, repeat_disable;
uniform vec3 track_near_rect = vec3(0.0, 0.0, 1.0);
uniform vec3 track_mid_rect = vec3(0.0, 0.0, 1.0);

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

// Mêmes cartes de traces que le terrain, qui passe dessous : creux moins bourrelet, puis leur pente.
vec2 passage(sampler2D tex, vec3 rect, vec2 p) {
	vec2 uv = (p - rect.xy) / rect.z + 0.5;
	vec2 dedans = smoothstep(vec2(0.5), vec2(0.47), abs(uv - 0.5));
	return texture(tex, uv).rg * dedans.x * dedans.y;
}

vec3 traces(sampler2D tex, vec3 rect, vec2 p, float e) {
	vec2 a = passage(tex, rect, p + vec2(e, 0.0));
	vec2 b = passage(tex, rect, p - vec2(e, 0.0));
	vec2 c = passage(tex, rect, p + vec2(0.0, e));
	vec2 d = passage(tex, rect, p - vec2(0.0, e));
	return vec3(vec2(a.g - a.r - b.g + b.r, c.g - c.r - d.g + d.r) / (2.0 * e), (a.r + b.r + c.r + d.r) * 0.25);
}

float roue(float x, float c) {
	float e = (abs(x - c) - 0.75) / 0.24;
	return exp(-e * e);
}

void fragment() {
	vec4 br = brush_at(wpos, vec3(0.0, 1.0, 0.0), 0.16);
	vec4 grain = mix(texture(brush_tex, vec2(UV.x * 0.8, UV.y * 0.10)), texture(brush_tex, wpos.xz * 0.31), COLOR.b);
	float x = UV.x + (br.b - 0.5) * 0.35;
	float voie = UV2.x > 2.2 ? UV2.x * 0.5 : 0.0;
	float trace = max(roue(x, voie), roue(x, -voie)) * (0.55 + 0.6 * grain.r);
	float bord = smoothstep(UV2.x - 0.5, UV2.x + 0.1, abs(x));
	vec3 tasse = snow_col * mix(vec3(0.70, 0.71, 0.74), vec3(0.84, 0.86, 0.89), grain.b);
	vec3 col = mix(tasse, snow_col * (0.93 + 0.07 * br.g), max(max(bord, COLOR.g), 1.0 - smoothstep(0.2, 0.9, UV2.y)));
	col = mix(col, snow_col * (0.84 + 0.08 * br.g), COLOR.b * (1.0 - bord) * smoothstep(0.2, 0.9, UV2.y));
	float loin = 1.0 - smoothstep(250.0, 900.0, distance(wpos, CAMERA_POSITION_WORLD));
	float net = smoothstep(0.35, 0.75, trace) * (1.0 - bord) * COLOR.r * UV2.y;
	col *= 1.0 - trace * (1.0 - bord) * 0.16 * loin * UV2.y * (1.0 - COLOR.b);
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
	float loin_trace = length(VERTEX);
	if (loin_trace < 90.0) {
		vec2 au_bord = abs(wpos.xz - track_near_rect.xy) / track_near_rect.z;
		vec3 t = max(au_bord.x, au_bord.y) < 0.46 ? traces(track_near, track_near_rect, wpos.xz, track_near_rect.z / float(textureSize(track_near, 0).x))
			: traces(track_mid, track_mid_rect, wpos.xz, track_mid_rect.z / float(textureSize(track_mid, 0).x));
		t *= 1.0 - smoothstep(50.0, 90.0, loin_trace);
		t.xy *= 0.8 / (1.0 + length(t.xy) * 0.45);
		bosse -= vec3(t.x, 0.0, t.y);
		ALBEDO *= 1.0 - clamp(t.z * 1.6, 0.0, 0.30);
	}
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bosse, 0.0)).xyz);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float att = OMBRE_NETTE * (LIGHT_IS_DIRECTIONAL ? g_sun : 1.0);
	vec3 c = LUM_RECUE * (LIGHT_IS_DIRECTIONAL ? snow_gain(sun_dir.y) : vec3(1.0));
	vec3 neige = massif_light(ndl, ndl, dot(g_up, LIGHT), att, c, g_brush, 0.05);
	DIFFUSE_LIGHT += mix(neige, LUM_RECUE * att * max(ndl, 0.0) / PI, g_noir);
}
