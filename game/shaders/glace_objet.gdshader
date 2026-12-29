shader_type spatial;
render_mode specular_disabled, cull_disabled;
// Objets de l'eau : rochers mouillés (glassy = 0), blocs, stalactites et draperies de glace (glassy = 1).
varying float g_brush;
varying float g_sun;
#include "water_common.gdshaderinc"

uniform float glassy = 0.0;
uniform float facets = 0.6;
uniform float frost = 1.0;             // part de neige gardée sur le dessus
varying vec3 wpos;
varying vec3 wn;
varying float g_snow;
varying vec3 g_up;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = dot(wn, wn) > 0.01 ? normalize(wn) : vec3(0.0, 1.0, 0.0);
	vec3 view = normalize(CAMERA_POSITION_WORLD - wpos);
	vec4 br = brush_at(wpos, n, 0.35);
	vec3 col = pigment(pow(clamp(COLOR.rgb, 0.0, 1.0), vec3(2.2)), br, mix(0.45, 0.2, glassy));
	if (glassy > 0.5) {
		// Voiles verticaux : la glace s'est construite goutte à goutte.
		float flute = texture(brush_tex, vec2(wpos.x + wpos.z, wpos.y * 0.12) * 0.31).b * 0.65 + br.r * 0.35;
		col = mix(col, ice_lit, smoothstep(0.50, 0.58, flute) * 0.40);
		col = mix(col, ice_deep, (1.0 - smoothstep(0.40, 0.47, flute)) * 0.30);
		float f = pow(1.0 - clamp(abs(dot(n, view)), 0.0, 1.0), 2.5);
		col = mix(col, ice_lit * 1.05, f * 0.65);
		EMISSION = mix(sky_horizon, sky_zenith, 0.4) * f * 0.12;
	} else {
		col = mix(col, col * vec3(0.55, 0.60, 0.72), smoothstep(0.58, 0.72, br.a) * 0.55);
	}
	float snow = snow_on(n, COLOR.a, br.r) * mix(smoothstep(0.55, 0.75, br.b + frost), 1.0, step(0.99, frost));
	if (glassy < 0.5) {
		snow = max(snow, smoothstep(0.55, 0.70, COLOR.g));   // chapeau de neige du modèle
	}
	ALBEDO = paper_grain(mix(col, snow_col, snow), wpos, n, 1.4);
	ROUGHNESS = 1.0;
	g_brush = br.r;
	g_sun = far_sun(wpos.xz, br.r);
	g_snow = snow;
	g_up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	NORMAL = safe_facet(NORMAL, VERTEX, facets * (1.0 - snow * 0.8));
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	vec3 hard = gouache_light(ndl, (ATTENUATION * g_sun), LIGHT_COLOR, g_brush);
	float back = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 3.0);
	vec3 soft = LIGHT_COLOR * mix(0.35, 1.0, (ATTENUATION * g_sun)) * (0.40 + 0.60 * smoothstep(-0.2, 0.5, ndl) + back * 0.8) / PI;
	DIFFUSE_LIGHT += mix(mix(hard, soft, glassy), snow_light(ndl, LIGHT, g_up, (ATTENUATION * g_sun), LIGHT_COLOR, g_brush), g_snow);
	SPECULAR_LIGHT += sun_glint(NORMAL, LIGHT, VIEW, (ATTENUATION * g_sun), LIGHT_COLOR, g_brush, 70.0) * glassy * (1.0 - g_snow) * 0.14;
}
