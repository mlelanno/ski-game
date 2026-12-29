shader_type spatial;
render_mode world_vertex_coords, specular_disabled, cull_disabled;
// Berge : corniche de neige, tranche en strates et pied de glace.
// UV.y = distance le long de la rive, COLOR : r = tranche, g = glace, b = occlusion.
varying float g_brush;
varying float g_sun;
#include "water_common.gdshaderinc"

varying vec3 wpos;
varying float g_wall;
varying vec3 g_up;

void vertex() {
	VERTEX.y -= water_far(VERTEX.xz) * 1.4;
	wpos = VERTEX;
}

void fragment() {
	if (water_far(wpos.xz) > 0.97) {
		discard;
	}
	vec3 n = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec4 br = brush_at(wpos, vec3(0.0, 1.0, 0.0), 0.16);
	vec3 col = pigment(snow_col, br, 0.10);
	// Strates : chaque chute de neige a laissé sa ligne.
	float bed = texture(brush_tex, vec2(UV.y * 0.021, wpos.y * 0.42 + (br.b - 0.5) * 0.10)).b * 0.7 + br.b * 0.3;
	vec3 wall = mix(mix(snow_blue, snow_col, 0.68), snow_col, smoothstep(0.44, 0.56, bed));
	wall = mix(wall, mix(ice_turquoise, snow_col, 0.45), COLOR.b * 0.55);
	col = mix(col, wall, COLOR.r);
	col = mix(col, mix(ice_turquoise, ice_lit, smoothstep(0.35, 0.7, br.r * 0.6 + bed * 0.4)), COLOR.g);
	ALBEDO = paper_grain(col, wpos, n, 1.4) * mix(1.0, 0.72, COLOR.b);
	ROUGHNESS = 1.0;
	g_brush = br.r;
	g_sun = far_sun(wpos.xz, br.r);
	g_up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	g_wall = max(COLOR.r, COLOR.g);
	NORMAL = safe_facet(NORMAL, VERTEX, mix(0.10, 0.45, g_wall));
}

void light() {
	// La tranche laisse passer un peu de lumière : jamais noire.
	vec3 soft = LIGHT_COLOR * mix(0.18, 1.0, (ATTENUATION * g_sun)) * (0.45 + 0.45 * smoothstep(-0.3, 0.6, dot(NORMAL, LIGHT))) / PI;
	DIFFUSE_LIGHT += mix(snow_light(dot(NORMAL, LIGHT), LIGHT, g_up, (ATTENUATION * g_sun), LIGHT_COLOR, g_brush), soft * snow_gain(sun_dir.y), g_wall);
}
