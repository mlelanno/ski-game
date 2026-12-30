shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, specular_disabled;
// Arbres lointains : une image par sujet, choisie parmi huit angles, éclairée comme les vrais.
// Les positions sont lues dans une texture (x, z, taille + rotation, modèle + nuance).
#include "vegetation.gdshaderinc"

const int BATCH = 64;                  // images par exemplaire du maillage
const vec2 GRID = vec2(32.0, 15.0);     // cases de l'atlas
const vec2 TILE = vec2(128.0, 256.0);
const vec2 PAD = 4.0 / TILE;
const float SINK = 0.4;

uniform sampler2D tree_data : filter_nearest, repeat_disable;
uniform sampler2D atlas_tint : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D atlas_relief : filter_linear_mipmap, repeat_disable;
uniform vec4 frames[32];               // première case, demi-largeur, hauteur
uniform float grow = 1.0;
uniform float cast_from = 60.0;        // en deçà, les vrais arbres portent leur ombre
instance uniform int first = 0;
instance uniform int count = 0;

varying flat vec3 v_right;
varying flat vec3 v_front;
varying flat vec2 v_tile;

void vertex() {
	int index = INSTANCE_ID * BATCH + VERTEX_ID / 4;
	VERTEX = vec3(0.0, 0.0, 1e6);
	NORMAL = vec3(0.0, 1.0, 0.0);
	if (index < count) {
		index += first;
		vec4 d = texelFetch(tree_data, ivec2(index % 2048, index / 2048), 0) * 255.0;
		vec2 xz = MODEL_MATRIX[3].xz + d.xy;
		vec3 eye = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
		if (distance(xz, eye.xz) < band.w) {
			vec3 foot = vec3(xz.x, height_at(xz), xz.y);
			bool shadow = in_shadow_pass(PROJECTION_MATRIX);
			v_fade = fade_at(distance(foot, eye));
			if (shadow) {
				v_fade.x = step(cast_from, distance(foot, eye));
			}
			if (v_fade.x > 0.0 && v_fade.y > 0.0) {
				int c = int(d.z + 0.5);
				int m = int(d.w + 0.5);
				float yaw = float(c % 16) / 16.0 * TAU;
				float seed = float((c % 16) * 8 + m % 8) / 128.0;
				float size = mix(0.70, 1.30, float(c / 16) / 15.0) * grow;
				vec4 f = frames[m / 8];
				// passe d'ombre : l'image fait face au soleil
				vec3 look = shadow ? INV_VIEW_MATRIX[2].xyz : eye - foot;
				v_front = normalize(vec3(look.x, 0.0, look.z));
				v_right = vec3(v_front.z, 0.0, -v_front.x);
				float turn = (atan(v_front.x, v_front.z) - yaw) / TAU * 8.0;
				float view = mod(floor(0.5 - turn), 8.0);
				float tile = f.x + view;
				vec2 in_tile = mix(PAD, 1.0 - PAD, vec2(UV.x, 1.0 - UV.y));
				vec3 p = foot + v_right * (UV.x * 2.0 - 1.0) * f.y * size + vec3(0.0, (UV.y * (f.z + SINK) - SINK) * size, 0.0);
				p.xz += sway(foot, UV.y * f.z * size, seed);
				v_tile = vec2(mod(tile, GRID.x), floor(tile / GRID.x));
				UV = (v_tile + in_tile) / GRID;
				v_tone = tone_of(seed);
				VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
			}
		}
	}
}

void fragment() {
	// lecture bornée à sa case, à chaque niveau : sinon la neige du voisin fait un tiret au-dessus de la cime
	float mip = max(textureQueryLod(atlas_tint, UV).y, 0.0);
	vec2 inset = min(exp2(ceil(mip)) * 0.5 / TILE, vec2(0.5));
	vec2 at = (v_tile + clamp(UV * GRID - v_tile, inset, 1.0 - inset)) / GRID;
	vec4 t = textureLod(atlas_tint, at, mip);
	// seuil propre à chaque texel lu, fixe sur l'arbre : un houppier à demi vide reste à demi vide de loin
	vec2 texel = floor(at * GRID * TILE / exp2(floor(mip + 0.5)));
	float grain = fract(52.9829189 * fract(dot(texel, vec2(0.06711056, 0.00583715))));
	if (t.a < mix(0.2, 0.8, grain) || faded(FRAGCOORD.xy)) {
		discard;
	}
	vec3 r = textureLod(atlas_relief, at, mip).rgb;
	vec2 n = r.xy * 2.0 - 1.0;
	vec3 wn = normalize(v_right * n.x + vec3(0.0, n.y, 0.0) + v_front * sqrt(max(1.0 - dot(n, n), 0.02)));
	g_brush = 0.5;
	vec3 col = t.rgb * mix(v_tone, vec3(1.0), r.b);
	col = mix(col, col * vec3(0.12, 0.16, 0.13), r.b * bareness());
	col = mix(col, snow_col * 0.93, clamp(snow_on(wn, 0.8, g_brush) * fresh() + fresh() * 0.25, 0.0, 1.0) * (1.0 - r.b));
	ALBEDO = col;
	ROUGHNESS = 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}

void light() {
	DIFFUSE_LIGHT += gouache_light(dot(NORMAL, LIGHT), ATTENUATION, LIGHT_COLOR, g_brush);
	float through = 0.25 * max(-dot(NORMAL, LIGHT), 0.0) + 0.3 * pow(clamp(dot(-VIEW, LIGHT), 0.0, 1.0), 4.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * through / PI;
}
