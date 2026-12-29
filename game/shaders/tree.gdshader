shader_type spatial;
render_mode world_vertex_coords, cull_disabled, specular_disabled;
// Végétation et rochers proches. Sommets : couleur (a = accroche de la neige), UV.x = épaisseur
// de neige qui peut tomber, UV.y = souplesse au vent (2 = roche, teintée selon la station).
#include "vegetation.gdshaderinc"

uniform vec3 rock_a : source_color = vec3(0.4);
uniform vec3 rock_b : source_color = vec3(0.6);
uniform float hug = 1.0;       // le pied épouse la pente
uniform bool lively = false;   // secousses : seulement pour ce qui est tout près
uniform vec4 shakes[8];        // x, z, instant, force

varying float v_flex;
varying flat float v_lens;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float seed = INSTANCE_CUSTOM.x;
	v_fade = fade_at(distance(origin, MAIN_CAM_INV_VIEW_MATRIX[3].xyz));
	v_tone = tone_of(seed);
	v_lens = 1.0;
	if (in_shadow_pass(PROJECTION_MATRIX)) {  // pas de trame dans les ombres : elle s'y verrait en pointillés
		v_lens = 0.0;
		v_fade = step(0.5, v_fade);
	}
	bool rock = UV.y > 1.5;
	v_flex = rock ? 0.0 : UV.y;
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
		float size = length(MODEL_MATRIX[1].xyz);
		VERTEX.y -= UV.x * size * fall;
		if (!rock) {
			VERTEX.xz += sway(origin, h, seed);
			float flutter = sin(TIME * (2.6 + 2.0 * seed) + dot(VERTEX, vec3(1.7, 2.3, 1.3)));
			VERTEX.y += flutter * v_flex * 0.012 * length(wind.xy) * (1.0 + wind.z * 2.0);
		}
		if (hug > 0.0 && h < 1.8) {
			VERTEX.y += (height_at(VERTEX.xz) - height_at(origin.xz)) * (1.0 - smoothstep(0.5, 1.8, h)) * hug;
		}
	}
}

void fragment() {
	if (faded(FRAGCOORD.xy) || (v_lens > 0.5 && blocks_lens(FRAGCOORD.xy, VERTEX))) {
		discard;
	}
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	bool rock = UV.y > 1.5;
	vec4 b = brush_at(wp, wn, rock ? 0.22 : 0.35);
	vec3 col = COLOR.rgb;
	if (rock) {
		col = mix(rock_a, rock_b, smoothstep(0.12, 0.62, col.g + (b.b - 0.5) * 0.35)) * (0.85 + col.g * 0.9) * mix(0.9, 1.1, b.a);
	} else {
		col *= UV.x > 0.01 ? vec3(1.0) : v_tone;
	}
	col = pigment(col, b, 0.28);
	bool packed = UV.x > 0.01;
	g_brush = packed ? mix(0.5, b.r, 0.45) : b.r;
	g_shade = 1.0;
	if (FRONT_FACING) {
		float laid = snow_on(wn, COLOR.a, g_brush) * (rock || packed ? 1.0 : fresh());
		float rime = v_flex * COLOR.a * fresh() * 0.5;
		col = mix(col, snow_col * 0.93, clamp(laid + rime, 0.0, 1.0));
	} else {
		col *= vec3(0.60, 0.68, 0.82);  // dessous des branches : sombre et froid
		g_shade = 0.5;
	}
	ALBEDO = col;
	ROUGHNESS = 1.0;
}

void light() {
	DIFFUSE_LIGHT += gouache_light(dot(NORMAL, LIGHT), ATTENUATION, LIGHT_COLOR, g_brush) * g_shade;
}
