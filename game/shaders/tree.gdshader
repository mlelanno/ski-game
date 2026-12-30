shader_type spatial;
render_mode world_vertex_coords, cull_disabled, specular_disabled, alpha_to_coverage;
// Végétation et rochers proches (outils/blender/taille.py). Sommets : couleur (a = accroche de la neige),
// UV.x = neige qui peut tomber (m), ou matière : -1 carte de rameau, -(2 + couche) écorce ; UV.y = souplesse
// au vent (2 = roche). UV2 = place dans la texture. Exemplaire : graine, 1 = suit son propre axe, couche de roche.
#include "vegetation.gdshaderinc"

uniform sampler2D twig_tint : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D twig_relief : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray bark_tint : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray bark_relief : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 rock_a : source_color = vec3(0.4);
uniform vec3 rock_b : source_color = vec3(0.6);
uniform bool detail = true;    // normales fines : inutiles au loin
uniform bool shrinks = false;  // dernier niveau d'un objet sans image lointaine : il rapetisse, sans trame
uniform bool lively = false;   // secousses : seulement pour ce qui est tout près
uniform vec4 shakes[8];        // x, z, instant, force

const float GREY = 0.214;      // gris moyen des textures, en linéaire
const float ROCK_STEP = 0.45;  // répétitions par mètre

varying float v_flex;
varying flat float v_lens;
varying flat float v_kind;     // 0 uni, -1 rameau, -2 et moins : couche
varying flat float v_layer;    // couche de roche, -1 sinon

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float seed = INSTANCE_CUSTOM.x;
	v_fade = fade_at(distance(origin, MAIN_CAM_INV_VIEW_MATRIX[3].xyz));
	v_tone = tone_of(seed);
	bool rock = UV.y > 1.5;
	v_lens = INSTANCE_CUSTOM.w > 0.5 ? 0.0 : 1.0;  // la caméra évite les objets durs : pas de trame
	v_kind = UV.x < -0.5 ? round(UV.x) : 0.0;
	v_layer = rock ? INSTANCE_CUSTOM.z : -1.0;
	if (in_shadow_pass(PROJECTION_MATRIX)) {  // pas de trame dans les ombres : elle s'y verrait en pointillés
		v_lens = 0.0;
		v_fade = step(0.5, v_fade);
	}
	v_flex = rock ? 0.0 : UV.y;
	float size = shrinks ? v_fade.y : 1.0;
	if (v_fade.x <= 0.0 || v_fade.y <= 0.0) {
		VERTEX = origin;  // triangle dégénéré
	} else {
		float h = max(VERTEX.y - origin.y, 0.0);
		float fall = bareness();
		if (lively) {
			for (int i = 0; i < 8; i++) {
				float age = TIME - shakes[i].z;
				float hit = shakes[i].w * step(distance(origin.xz, shakes[i].xy), 1.0) * step(0.0, age);
				if (hit > 0.0) {
					float wobble = exp(-age * 1.6) * sin(age * 13.0) * hit;
					VERTEX.xz += vec2(0.9, 0.5) * wobble * (v_flex * 0.16 + h * 0.012);
					VERTEX.y -= abs(wobble) * v_flex * 0.18;
					fall = max(fall, hit * smoothstep(0.0, 0.35, age) * (1.0 - smoothstep(25.0, 60.0, age)) * step(fract(seed * 31.0 + floor(h * 2.0) * 0.37), 0.75));
				}
			}
		}
		VERTEX.y -= max(UV.x, 0.0) * length(MODEL_MATRIX[1].xyz) * fall;
		if (!rock) {
			VERTEX.xz += sway(origin, h, seed);
			float flutter = sin(TIME * (2.6 + 2.0 * seed) + dot(VERTEX, vec3(1.7, 2.3, 1.3)));
			VERTEX.y += flutter * v_flex * 0.012 * length(wind.xy) * (1.0 + wind.z * 2.0);
		}
		if (INSTANCE_CUSTOM.y < 0.5 && h < 1.8) {  // le pied épouse la pente
			VERTEX.y += (height_at(VERTEX.xz) - height_at(origin.xz)) * (1.0 - smoothstep(0.5, 1.8, h));
		}
		if (shrinks) {
			VERTEX = mix(origin, VERTEX, size);
			v_fade.y = 1.0;
		}
	}
}

// Normale d'une texture posée selon `uv`, sans tangentes dans le modèle.
vec3 bumped(vec3 n, vec3 pos, vec2 uv, vec2 relief) {
	vec3 dp1 = dFdx(pos);
	vec3 dp2 = dFdy(pos);
	vec2 du1 = dFdx(uv);
	vec2 du2 = dFdy(uv);
	vec3 a = cross(dp2, n);
	vec3 b = cross(n, dp1);
	vec3 t = a * du1.x + b * du2.x;
	vec3 v = a * du1.y + b * du2.y;
	float size = inversesqrt(max(max(dot(t, t), dot(v, v)), 1e-20)) * sign(dot(cross(dp1, dp2), n) + 1e-20);
	return normalize(n + (t * relief.x - v * relief.y) * size);
}

void fragment() {
	if (faded(FRAGCOORD.xy) || (v_lens > 0.5 && blocks_lens(FRAGCOORD.xy, VERTEX))) {
		discard;
	}
	ALPHA = 1.0;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALPHA_ANTIALIASING_EDGE = 0.35;
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;  // les normales sont sculptées, pas celles des cartes
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = normalize(mat3(INV_VIEW_MATRIX) * n);
	vec3 col = COLOR.rgb;
	float laid = COLOR.a;
	g_shade = 0.0;
	g_brush = 0.5;
	if (v_layer >= 0.0) {
		vec3 w = pow(abs(wn), vec3(5.0));
		w /= w.x + w.y + w.z;
		vec3 p = wp * ROCK_STEP;
		vec3 t = texture(bark_tint, vec3(p.zy, v_layer)).rgb * w.x + texture(bark_tint, vec3(p.xz, v_layer)).rgb * w.y + texture(bark_tint, vec3(p.xy, v_layer)).rgb * w.z;
		if (detail) {
			vec2 rx = texture(bark_relief, vec3(p.zy, v_layer)).xy * 2.0 - 1.0;
			vec2 ry = texture(bark_relief, vec3(p.xz, v_layer)).xy * 2.0 - 1.0;
			vec2 rz = texture(bark_relief, vec3(p.xy, v_layer)).xy * 2.0 - 1.0;
			wn = normalize(wn + (vec3(0.0, -rx.y, rx.x) * w.x + vec3(ry.x, 0.0, -ry.y) * w.y + vec3(rz.x, -rz.y, 0.0) * w.z) * 0.9);
			n = normalize(mat3(VIEW_MATRIX) * wn);
		}
		float tone = pow(max(col.g, 0.0), 0.4545);
		vec3 stone = mix(rock_a, rock_b, smoothstep(0.20, 0.72, tone + (v_tone.x - 1.0) * 0.3));
		stone = mix(vec3(dot(stone, vec3(0.3, 0.6, 0.1))), stone, 0.55);
		col = stone * t / GREY * mix(0.62, 1.12, tone);
		g_brush = 0.3 + t.g;
	} else if (v_kind < -1.5) {
		vec3 at = vec3(UV2, -v_kind - 2.0);
		col *= texture(bark_tint, at).rgb / GREY * mix(vec3(1.0), v_tone, 0.5);
		if (detail) {
			n = bumped(n, VERTEX, UV2, texture(bark_relief, at).xy * 2.0 - 1.0);
		}
	} else if (v_kind < -0.5) {
		vec4 t = texture(twig_tint, UV2);
		// au loin, la moyenne des texels creuserait le feuillage : l'opacité est regonflée selon le niveau lu
		ALPHA = clamp(t.a * (1.0 + max(textureQueryLod(twig_tint, UV2).y, 0.0) * 0.25), 0.0, 1.0);
		vec3 r = texture(twig_relief, UV2).rgb;
		if (detail) {
			n = bumped(n, VERTEX, UV2, (r.xy * 2.0 - 1.0) * 0.7);
		}
		col *= t.rgb / GREY * v_tone;
		g_shade = r.b;
		laid *= fresh();
	} else if (UV.x < 0.004) {
		col *= mix(vec3(1.0), v_tone, 0.5);
		laid *= fresh();
	}
	wn = normalize(mat3(INV_VIEW_MATRIX) * n);
	float rime = v_flex * COLOR.a * fresh() * 0.5;
	ALBEDO = mix(col, snow_col * 0.93, clamp(snow_on(wn, laid, g_brush) + rime, 0.0, 1.0));
	NORMAL = n;
	ROUGHNESS = 1.0;
}

void light() {
	DIFFUSE_LIGHT += gouache_light(dot(NORMAL, LIGHT), ATTENUATION, LIGHT_COLOR, 0.5);
	// aiguilles et ramilles minces : la lumière les traverse à contre-jour
	float through = 0.45 * max(-dot(NORMAL, LIGHT), 0.0) + 0.9 * pow(clamp(dot(-VIEW, LIGHT), 0.0, 1.0), 4.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * g_shade * through / PI;
}
