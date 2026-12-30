// Relief réel autour du domaine, commun au sol lointain et à ses arbres.
// Au bord, il part exactement de la hauteur du domaine puis rejoint la grille lointaine en 900 m.
// `height_map`, `half_size` et `cell` décrivent le domaine ; `horizon_map` la grille de 160 m.
#include "height.gdshaderinc"
#include "gouache.gdshaderinc"

uniform sampler2D horizon_map : filter_nearest, repeat_disable;
uniform sampler2D horizon_lin : filter_linear, repeat_disable;
uniform sampler2D surface_map : filter_linear, repeat_disable;     // G = forêt du domaine
uniform sampler2D cretes_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float grid_step = 160.0;
uniform float grid_half = 32000.0;
uniform float treeline = 1000.0;
uniform float sea_level = -10000.0;
const float JOIN = 900.0;
const float CREST_TILE = 1700.0;
const float CREST_TALL = 26.0;

// Interpolation de Catmull-Rom : passe par les altitudes réelles, sans pli tous les 160 m.
float far_height(vec2 xz) {
	ivec2 dim = textureSize(horizon_map, 0);
	vec2 q = (xz + grid_half) / grid_step;
	ivec2 i = ivec2(floor(q));
	vec2 t = q - vec2(i);
	vec2 w0 = t * (-0.5 + t * (1.0 - 0.5 * t));
	vec2 w1 = 1.0 + t * t * (1.5 * t - 2.5);
	vec2 w2 = t * (0.5 + t * (2.0 - 1.5 * t));
	vec2 w3 = t * t * (0.5 * t - 0.5);
	vec4 wx = vec4(w0.x, w1.x, w2.x, w3.x);
	vec4 wy = vec4(w0.y, w1.y, w2.y, w3.y);
	float h = 0.0;
	for (int r = 0; r < 4; r++) {
		for (int c = 0; c < 4; c++) {
			h += texelFetch(horizon_map, clamp(i + ivec2(c - 1, r - 1), ivec2(0), dim - 1), 0).r * wx[c] * wy[r];
		}
	}
	return h;
}

vec3 normal_far(vec2 p, float e) {
	float dim = float(textureSize(horizon_lin, 0).x);
	vec2 uv = ((p + grid_half) / grid_step + 0.5) / dim;
	float t = e / grid_step / dim;
	return normalize(vec3(
		textureLod(horizon_lin, uv - vec2(t, 0.0), 0.0).r - textureLod(horizon_lin, uv + vec2(t, 0.0), 0.0).r, 2.0 * e,
		textureLod(horizon_lin, uv - vec2(0.0, t), 0.0).r - textureLod(horizon_lin, uv + vec2(0.0, t), 0.0).r));
}

// Distance au domaine (m), 0 à l'intérieur.
float outside(vec2 p) {
	return length(max(abs(p) - half_size, 0.0));
}

// Part des crêtes ajoutées : rien au raccord ni en plaine.
float crest_part(vec3 n, float d) {
	return smoothstep(0.02, 0.18, 1.0 - n.y) * smoothstep(0.0, 700.0, d);
}

float ground_out(vec2 p) {
	float d = outside(p);
	float h = far_height(p);
	if (d < JOIN) {
		vec2 q = clamp(p, -half_size, half_size);
		h += (height_at(q) - far_height(q)) * (1.0 - smoothstep(0.0, JOIN, d));
	}
	float k = crest_part(normal_far(p, grid_step), d);
	return h + (textureLod(cretes_tex, p.yx / CREST_TILE, 0.0).r - 0.42) * CREST_TALL * k;
}

// Densité de forêt 0..1 : prolonge celle du domaine, puis suit l'altitude, la pente et de grandes taches.
float wood_out(vec2 p, float y, vec3 n, float d) {
	float spots = textureLod(cretes_tex, p / 2300.0, 0.0).g * 0.6 + textureLod(cretes_tex, p.yx / 610.0, 0.0).g * 0.4;
	float steep = 1.0 - n.y;
	float alt = smoothstep(treeline + 90.0, treeline - 90.0, y + (spots - 0.5) * 260.0 + 90.0 * (n.x + n.z));
	// En plaine, des bosquets et des haies ; sur les versants, une forêt continue trouée de clairières.
	float wood = alt * smoothstep(mix(0.60, 0.30, smoothstep(0.006, 0.05, steep)), mix(0.66, 0.42, smoothstep(0.006, 0.05, steep)), spots);
	wood *= 1.0 - smoothstep(0.26, 0.38, steep);
	if (d < 850.0) {
		// Reflet du domaine dans son bord, et non son bord étiré : la lisière reste irrégulière.
		vec2 q = clamp(p, -half_size, half_size);
		vec2 uv = ((q + (q - p) * 0.8 + (vec2(spots, textureLod(cretes_tex, p / 330.0, 0.0).g) - 0.5) * min(d, 200.0) + half_size) / cell + 0.5) / vec2(textureSize(surface_map, 0));
		wood = mix(smoothstep(0.12, 0.6, textureLod(surface_map, uv, 0.0).g), wood, smoothstep(60.0, 700.0, d + (spots - 0.5) * 300.0));
	}
	return wood * step(sea_level, y);
}
