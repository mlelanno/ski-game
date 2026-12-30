// Matière commune de l'eau et de la glace : pigments, ciel et montagne reflétés, rides.
#include "gouache.gdshaderinc"

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

#include "massif.gdshaderinc"
#include "water_cut.gdshaderinc"

uniform sampler2D glace_tex : filter_linear_mipmap_anisotropic, repeat_enable; // fissures, fines, bulles, congères
uniform sampler2D height_lin : filter_linear, repeat_disable;
uniform sampler2D shade_map : filter_linear, repeat_disable;   // R = 1 au soleil, 0 à l'ombre d'une montagne
uniform sampler2D surface_lin : filter_linear, repeat_disable;
uniform vec2 relief_half = vec2(1000.0);
uniform sampler2D ripple_tex : filter_linear, repeat_disable;
uniform vec4 ripple_rect;              // centre x, z, côté, 1 = actif
uniform vec3 sky_zenith : source_color = vec3(0.2, 0.5, 0.9);
uniform vec3 sky_horizon : source_color = vec3(0.8, 0.9, 0.95);
uniform vec3 sun_dir = vec3(0.3, 0.5, 0.3);
uniform vec3 snow_blue : source_color = vec3(0.45, 0.60, 0.86);
uniform vec3 stone_col : source_color = vec3(0.42, 0.42, 0.48);
uniform vec3 ice_lit : source_color = vec3(0.80, 0.95, 0.96);
uniform vec3 ice_turquoise : source_color = vec3(0.27, 0.72, 0.78);
uniform vec3 ice_deep : source_color = vec3(0.08, 0.42, 0.62);
uniform vec3 water_night : source_color = vec3(0.04, 0.17, 0.34);
uniform vec3 foam_col : source_color = vec3(0.96, 0.99, 1.0);

// Soleil masqué par une montagne lointaine : même carte que le terrain.
float far_sun(vec2 p, float brush) {
	return smoothstep(0.30, 0.62, texture(shade_map, (p + relief_half) / (2.0 * relief_half)).r + (brush - 0.5) * 0.35);
}

// Ciel et vrai relief vus dans le miroir : quelques pas le long du rayon réfléchi.
vec3 mirror(vec3 from, vec3 dir, float dist) {
	float up = clamp(dir.y, 0.0, 1.0);
	vec3 sky = mix(sky_horizon, sky_zenith, smoothstep(0.0, 0.65, up));
	float t = 14.0 + dist * 0.04;
	vec3 seen = vec3(0.0);
	float left = 1.0;
	vec2 inv = 1.0 / (2.0 * relief_half);
	for (int i = 0; i < 13; i++) {
		vec3 q = from + dir * t;
		if (abs(q.x) > relief_half.x || abs(q.z) > relief_half.y) {
			break;
		}
		vec2 uv = (q.xz + relief_half) * inv;
		float h = textureLod(height_lin, uv, 0.0).r;
		float hit = smoothstep(0.0, 0.05, (h - q.y) / t) * left;   // crête adoucie, comme dans une glace dépolie
		if (hit > 0.01) {
			vec2 e = vec2(24.0) * inv;
			float hx = textureLod(height_lin, uv - vec2(e.x, 0.0), 0.0).r - textureLod(height_lin, uv + vec2(e.x, 0.0), 0.0).r;
			float hz = textureLod(height_lin, uv - vec2(0.0, e.y), 0.0).r - textureLod(height_lin, uv + vec2(0.0, e.y), 0.0).r;
			vec3 n = normalize(vec3(hx, 48.0, hz));
			float day = clamp(dot(sky_horizon, vec3(0.45)), 0.05, 1.0);
			vec3 land = mix(snow_blue * 0.75, snow_col, smoothstep(0.12, 0.42, dot(n, sun_dir)));
			land = mix(land, stone_col, smoothstep(0.24, 0.34, 1.0 - n.y));
			land = mix(land, forest_col, smoothstep(0.15, 0.5, textureLod(surface_lin, uv, 0.0).g) * 0.85);
			seen += mix(land * day, sky_horizon, clamp(t / 9000.0, 0.0, 0.8)) * hit;
			left -= hit;
			if (left < 0.02) {
				break;
			}
		}
		t *= 1.55;
	}
	return seen + sky * left;
}

// Au bord d'un triangle vu de profil, la facette peut être indéfinie : on garde la normale lisse.
vec3 safe_facet(vec3 smooth_n, vec3 pos, float amount) {
	vec3 c = cross(dFdy(pos), dFdx(pos));
	return dot(c, c) > 1e-18 && dot(smooth_n, smooth_n) > 0.01 ? facet_mix(smooth_n, pos, amount) : vec3(0.0, 0.0, 1.0);
}

float ripple_height(vec2 p) {
	vec2 uv = (p - ripple_rect.xy) / max(ripple_rect.z, 1.0) + 0.5;
	vec2 e = smoothstep(0.0, 0.06, uv) * (1.0 - smoothstep(0.94, 1.0, uv));
	return ripple_rect.w > 0.5 ? textureLod(ripple_tex, uv, 0.0).r * e.x * e.y : 0.0;
}

vec2 ripple_slope(vec2 p) {
	float e = 0.15;
	return vec2(ripple_height(p + vec2(e, 0.0)) - ripple_height(p - vec2(e, 0.0)),
		ripple_height(p + vec2(0.0, e)) - ripple_height(p - vec2(0.0, e))) / (2.0 * e);
}

// Éclat du soleil : taches franches, comme de la gouache blanche, et un halo doux autour.
vec3 sun_glint(vec3 n, vec3 l, vec3 v, float att, vec3 light_col, float brush, float tight) {
	float s = pow(max(dot(n, normalize(l + v)), 0.0), tight);
	return light_col * att * (smoothstep(0.30, 0.55, s + (brush - 0.5) * 0.25) * 1.5 + s * 0.35);
}

// Reflet du soleil sur l'eau et la glace (GGX, indice 1,33), borné pour ne pas scintiller.
float water_specular(vec3 n, vec3 l, vec3 v, float rough) {
	float nl = max(dot(n, l), 0.0);
	vec3 h = normalize(l + v);
	float a2 = pow(max(rough, 0.05), 4.0);
	float nh = max(dot(n, h), 0.0);
	float d = a2 / max(PI * pow(nh * nh * (a2 - 1.0) + 1.0, 2.0), 1e-5);
	float k = 0.5 / (nl + max(dot(n, v), 0.05) + 0.05);
	return min(d * k * (0.02 + 0.98 * pow(1.0 - max(dot(v, h), 0.0), 5.0)) * nl, 12.0);
}

// Neige au bord de l'eau : exactement la lumière du terrain. `up` : verticale vue de la caméra.
vec3 snow_light(float ndl, vec3 light, vec3 up, float att, vec3 light_col, float brush) {
	float flat_ = dot(up, light);
	return massif_light(ndl, flat_, flat_, att, light_col * snow_gain(sun_dir.y), brush, 0.05);
}

float fresnel(float nv) {
	return 0.045 + 0.955 * pow(1.0 - clamp(nv, 0.0, 1.0), 5.0);
}
