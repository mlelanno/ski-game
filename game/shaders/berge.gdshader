shader_type spatial;
render_mode world_vertex_coords, specular_disabled, cull_disabled;
// Berge : corniche de neige, tranche tassée et pied de glace translucide.
// UV = (hauteur de la rive, distance le long de la rive), COLOR : r = tranche, g = glace, b = occlusion, a = lumière (0 au fond d'une voûte).
varying float g_brush;
varying float g_sun;
#include "water_common.gdshaderinc"

varying vec3 wpos;
varying float g_wall;
varying float g_ice;
varying vec3 g_up;
varying vec3 g_broad;
varying float g_rock;

void vertex() {
	VERTEX.y -= water_far(VERTEX.xz) * 1.4;
	wpos = VERTEX;
}

void fragment() {
	vec4 teinte = clamp(COLOR, 0.0, 1.0);   // l'anticrénelage déborde des bornes aux arêtes
	if (water_far(wpos.xz) > 0.97) {
		discard;
	}
	vec4 br = brush_at(wpos, vec3(0.0, 1.0, 0.0), 0.16);
	vec4 grain = texture(brush_tex, vec2(UV.y, wpos.y * 1.6) * 0.9);
	vec3 col = pigment(snow_col, br, 0.06);
	// Dessus : même grain que la neige voisine, pour que la berge ne se détache pas.
	float close = (1.0 - smoothstep(8.0, 30.0, distance(wpos, CAMERA_POSITION_WORLD))) * (1.0 - max(teinte.r, teinte.g));
	vec2 gp = wpos.xz * 0.9;
	float g0 = texture(brush_tex, gp).b;
	vec2 grain_up = (vec2(texture(brush_tex, gp + vec2(0.012, 0.0)).b, texture(brush_tex, gp + vec2(0.0, 0.012)).b) - g0) * 0.7 * close;
	col *= 1.0 + (g0 - 0.5) * 0.05 * close;
	// Couches de neige tassée : à peine plus grises et plus bleues, au bord diffus.
	float bed = texture(brush_tex, vec2(UV.y * 0.021, wpos.y * 0.42 + (br.b - 0.5) * 0.10)).b;
	vec3 wall = snow_col * mix(vec3(0.80, 0.86, 0.94), vec3(0.97, 0.98, 1.0), smoothstep(0.30, 0.70, bed * 0.75 + grain.b * 0.25));
	// Au creux du surplomb, la lumière a traversé la neige : elle ne garde que le bleu.
	wall *= mix(vec3(1.0), vec3(0.50, 0.70, 0.88), teinte.b * 0.75);
	col = mix(col, wall, teinte.r);
	// Rive haute : la neige ne tient pas, le rocher de la gorge affleure par bancs, coiffé de blanc.
	vec4 face = texture(brush_tex, vec2(UV.y * 0.09, wpos.y * 0.33 + (br.b - 0.5) * 0.25));
	float bare = smoothstep(1.5, 2.8, UV.x) * smoothstep(0.55, 0.95, teinte.r + (br.r - 0.5) * 0.5) * smoothstep(0.30, 0.44, face.b * 0.6 + br.r * 0.4);
	vec3 cliff = mix(rock_a, rock_b, smoothstep(0.35, 0.65, face.r)) * (0.70 + 0.35 * grain.b);
	col = mix(col, cliff, bare);
	vec3 ice = mix(ice_deep, ice_lit, 0.45 + 0.35 * smoothstep(0.3, 0.7, grain.r * 0.5 + br.r * 0.5));
	col = mix(col, ice, teinte.g * 0.85);
	ALBEDO = col * teinte.a;
	ROUGHNESS = 1.0;
	g_brush = br.r;
	g_sun = far_sun(wpos.xz, 0.5) * teinte.a;
	g_up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	g_broad = NORMAL;
	g_rock = bare;
	g_wall = max(teinte.r, teinte.g);
	g_ice = teinte.g;
	AO = teinte.a;
	vec3 bump = vec3(grain.r - 0.5, grain.b - 0.5, br.r - 0.5) * mix(0.10, 0.22, g_wall) / (1.0 + length(VERTEX) * 0.05);
	bump -= vec3(grain_up.x, 0.0, grain_up.y);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bump, 0.0)).xyz);
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float att = OMBRE_NETTE * (LIGHT_IS_DIRECTIONAL ? g_sun : 1.0);
	// La tranche laisse passer un peu de lumière : son terminateur est doux.
	vec3 soft = LUM_RECUE * snow_gain(sun_dir.y) * att * clamp((ndl + 0.25) / 1.25, 0.0, 1.0) / PI;
	DIFFUSE_LIGHT += mix(massif_light(ndl, dot(g_broad, LIGHT), dot(g_up, LIGHT), att, LUM_RECUE * snow_gain(sun_dir.y), g_brush, 0.05), mix(soft, LUM_RECUE * att * max(ndl, 0.0) / PI, g_rock), g_wall);
	SPECULAR_LIGHT += water_specular(NORMAL, LIGHT, VIEW, 0.28) * LUM_RECUE * att * g_ice;
}
