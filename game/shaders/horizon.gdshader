shader_type spatial;
render_mode world_vertex_coords, specular_disabled;
// Montagnes environnantes : mêmes pigments et mêmes hachures que le domaine, en plus large.
#include "height.gdshaderinc"
#include "gouache.gdshaderinc"
#include "massif.gdshaderinc"

uniform vec2 inner_half;
uniform float treeline = 1000.0;
uniform float sea_level = -10000.0;
uniform float grid_step = 160.0;
uniform float grid_half = 32000.0;
uniform vec3 cam_pos;
uniform vec3 to_sun = vec3(0.3, 0.5, 0.3);
uniform vec3 sea_col : source_color = vec3(0.42, 0.58, 0.74);
uniform sampler2D height_lin : filter_linear, repeat_disable;
varying vec3 wpos;
varying float g_brush;
varying vec3 g_gain;
varying vec3 g_up;

vec3 normal_far(vec2 p, float e) {
	float dim = float(textureSize(height_lin, 0).x);
	vec2 uv = ((p + grid_half) / grid_step + 0.5) / dim;
	float t = e / grid_step / dim;
	return normalize(vec3(
		textureLod(height_lin, uv - vec2(t, 0.0), 0.0).r - textureLod(height_lin, uv + vec2(t, 0.0), 0.0).r, 2.0 * e,
		textureLod(height_lin, uv - vec2(0.0, t), 0.0).r - textureLod(height_lin, uv + vec2(0.0, t), 0.0).r));
}

void vertex() {
	ivec2 dim = textureSize(height_map, 0);
	ivec2 i = ivec2(round(UV * vec2(dim - 1)));
	VERTEX.y = texelFetch(height_map, clamp(i, ivec2(0), dim - 1), 0).r - 3.0;
	wpos = VERTEX;
}

void fragment() {
	vec3 fx = dFdx(wpos);   // empreinte du pixel, avant toute branche
	vec3 fz = dFdy(wpos);
	if (abs(wpos.x) < inner_half.x - 40.0 && abs(wpos.z) < inner_half.y - 40.0) {
		discard;
	}
	vec2 p = wpos.xz;
	float dist = distance(wpos, cam_pos);
	vec3 base_n = normal_far(p, grid_step);
	vec3 facet = normal_far(facet_seed(p, 210.0), grid_step * 0.6);
	vec3 n = normalize(mix(base_n, facet, 0.65));
	vec2 down = base_n.xz / max(length(base_n.xz), 0.001);
	vec4 br = brush_screen(p, fx.xz, fz.xz, dist, 0.45);
	vec4 big = along_slope(wpos, fx, fz, down, 0.0, 900.0);
	float steep = 1.0 - n.y;
	float need = 0.215 - (big.r - 0.5) * 0.20 - (br.r - 0.5) * 0.08;
	float rock = smoothstep(need - 0.015, need + 0.015, steep) * smoothstep(treeline - 500.0, treeline + 200.0, wpos.y);
	vec3 col = pigment(snow_col, br, 0.12);
	if (rock > 0.0) {
		vec4 h1 = hachure(wpos, fx, fz, down, 0.0, dist);
		float tone = 0.62 - dot(n, to_sun) * 0.55 + (big.b - 0.5) * 0.5;
		float ink = smoothstep(0.98 - tone, 1.12 - tone, h1.a * 0.85 + h1.r * 0.15);
		vec3 r = mix(pigment(mix(rock_b, rock_a, big.b), big, 0.4), rock_a * vec3(0.50, 0.50, 0.66), ink * 0.7);
		col = mix(col, r, rock);
	}
	float wood = smoothstep(treeline + 60.0, treeline - 60.0, wpos.y + 160.0 * (br.b - 0.5) + 90.0 * (n.x + n.z)) * smoothstep(0.008, 0.05, steep + (br.r - 0.5) * 0.03);
	col = mix(col, forest_col * mix(0.7, 1.35, br.r), wood * smoothstep(0.22, 0.42, br.b * 0.6 + big.r * 0.5));
	col = mix(col, sea_col, step(wpos.y, sea_level));
	ALBEDO = col;
	ROUGHNESS = 1.0;
	g_brush = br.r;
	g_gain = mix(snow_gain(to_sun.y), vec3(1.0), max(rock, wood));
	g_up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}

void light() {
	DIFFUSE_LIGHT += massif_light(dot(NORMAL, LIGHT), dot(NORMAL, LIGHT), dot(g_up, LIGHT), 1.0, LIGHT_COLOR * g_gain, g_brush, 0.34);
}
