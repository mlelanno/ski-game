shader_type spatial;
render_mode specular_disabled, cull_disabled;
// Objets de l'eau : rochers mouillés (glassy = 0), blocs, stalactites et draperies de glace (glassy = 1).
varying float g_brush;
varying float g_sun;
#include "water_common.gdshaderinc"

uniform float glassy = 0.0;
uniform float frost = 1.0;             // part de neige gardée sur le dessus
varying vec3 wpos;
varying vec3 wn;
varying float g_snow;
varying float g_wet;
varying float g_thin;
varying vec3 g_up;

// Grain minéral sans direction : la texture au pinceau croisait ses traits comme un tissu.
float grain3(vec3 p) {
	vec3 i = floor(p);
	vec3 t = fract(p);
	t = t * t * (3.0 - 2.0 * t);
	vec4 a = vec4(hash21(i.xz + i.y * 37.7), hash21(i.xz + vec2(1.0, 0.0) + i.y * 37.7), hash21(i.xz + vec2(0.0, 1.0) + i.y * 37.7), hash21(i.xz + 1.0 + i.y * 37.7));
	vec4 b = vec4(hash21(i.xz + (i.y + 1.0) * 37.7), hash21(i.xz + vec2(1.0, 0.0) + (i.y + 1.0) * 37.7), hash21(i.xz + vec2(0.0, 1.0) + (i.y + 1.0) * 37.7), hash21(i.xz + 1.0 + (i.y + 1.0) * 37.7));
	vec4 c = mix(a, b, t.y);
	return mix(mix(c.x, c.y, t.x), mix(c.z, c.w, t.x), t.z);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = dot(wn, wn) > 0.01 ? normalize(wn) : vec3(0.0, 1.0, 0.0);
	vec3 view = normalize(CAMERA_POSITION_WORLD - wpos);
	vec4 br = brush_at(wpos, n, 0.35);
	vec4 fine = brush_at(wpos, n, 1.7);
	if (glassy < 0.5) {
		vec3 q = mod(wpos, 512.0);
		float large = grain3(q * 2.3) * 0.65 + grain3(q * 5.9 + 7.0) * 0.35;
		float small = grain3(q * 14.0) * 0.6 + grain3(q * 37.0 + 3.0) * 0.4;
		br = vec4(large, 1.0 - small, grain3(q * 4.1 + 19.0) * 0.6 + small * 0.4, 1.0);
		fine = vec4(small, large, grain3(q * 19.0 + 11.0), 1.0);
	}
	vec3 col = pow(clamp(COLOR.rgb, 0.0, 1.0), vec3(2.2));
	float nv = clamp(abs(dot(n, view)), 0.0, 1.0);
	float f = 0.02 + 0.98 * pow(1.0 - nv, 5.0);
	g_thin = 1.0 - nv;
	if (glassy > 0.5) {
		// Glace : bleue dans l'épaisseur, claire où elle est mince, blanchie par les bulles.
		float flute = texture(brush_tex, vec2(wpos.x + wpos.z, wpos.y * 0.12) * 0.31).b * 0.6 + fine.r * 0.4;
		col = mix(mix(ice_deep, ice_turquoise, 0.5), ice_lit, 0.62 + 0.30 * g_thin);
		col = mix(vec3(dot(col, vec3(0.3, 0.55, 0.15))), col, 0.62);   // glace d'eau douce : à peine bleutée
		col = mix(col, foam_col * 0.92, smoothstep(0.40, 0.75, flute) * 0.55);
	} else {
		col *= 0.70 + 0.45 * br.b + 0.35 * (fine.r - 0.5);
		col = mix(col, col * vec3(1.08, 0.98, 0.86), smoothstep(0.4, 0.8, br.r) * 0.5);
	}
	float snow = snow_on(n, COLOR.a, br.r) * mix(smoothstep(0.45, 0.85, br.b + frost), 1.0, step(0.99, frost));
	if (glassy < 0.5) {
		snow = max(snow, smoothstep(0.45, 0.80, COLOR.g + (fine.b - 0.5) * 0.3));   // chapeau de neige du modèle
	}
	g_wet = (1.0 - snow) * mix(0.75, 1.0, glassy);
	ALBEDO = mix(col * (1.0 - f), snow_col, snow);
	vec3 rd = reflect(-view, n);
	EMISSION = mix(sky_horizon, sky_zenith, smoothstep(0.0, 0.7, abs(rd.y))) * f * g_wet * mix(0.35, 0.7, glassy);
	ROUGHNESS = 1.0;
	g_brush = br.r;
	g_sun = far_sun(wpos.xz, 0.5);
	g_snow = snow;
	g_up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	vec3 bump = (vec3(fine.r, fine.b, br.r) - 0.5) * mix(0.45, 0.20, max(glassy, snow)) / (1.0 + length(VERTEX) * 0.04);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bump, 0.0)).xyz);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float att = OMBRE_NETTE * (LIGHT_IS_DIRECTIONAL ? g_sun : 1.0);
	float back = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 4.0) * g_thin;
	float body = mix(clamp(ndl, 0.0, 1.0), clamp((ndl + 0.4) / 1.4, 0.0, 1.0) + back * 0.6, glassy);
	DIFFUSE_LIGHT += mix(LUM_RECUE * att * body / PI, snow_light(ndl, LIGHT, g_up, att, LUM_RECUE, g_brush), g_snow);
	SPECULAR_LIGHT += water_specular(NORMAL, LIGHT, VIEW, mix(0.38, 0.16, glassy)) * LUM_RECUE * att * g_wet;
}
