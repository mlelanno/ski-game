shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;
// Relief réel du plan, soulevé sur la carte graphique puis peint.
#include "plan.gdshaderinc"

uniform vec3 haze_col;
uniform float haze_from = 20000.0;
uniform float haze_to = 60000.0;
uniform vec2 hole = vec2(0.0);    // zone laissée libre au centre du relief lointain
uniform float view_size = 1000.0; // hauteur de l'image en pixels

varying vec2 v_xz;

void vertex() {
	v_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	VERTEX.y = textureLod(height_map, map_uv(v_xz), 0.0).r;
	if (hole.x > 0.0 && abs(v_xz.x) < hole.x && abs(v_xz.y) < hole.y) {
		VERTEX.y -= 60.0;
	}
}

vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void fragment() {
	if (hole.x > 0.0 && abs(v_xz.x) < hole.x - 170.0 && abs(v_xz.y) < hole.y - 170.0) {
		discard;
	}
	float dist = length(VERTEX);
	float mpp = 2.0 * -VERTEX.z / (abs(PROJECTION_MATRIX[1][1]) * view_size);
	vec3 col = plan_color(v_xz, max(mpp, 0.05));
	// au-delà du domaine, la peinture s'allège peu à peu : l'œil reste sur les pistes
	float out_m = max(abs(v_xz.x) - hole.x, abs(v_xz.y) - hole.y);
	col = mix(col, half_col, far_land * smoothstep(0.0, 4500.0, out_m) * 0.5);
	col = mix(col, haze_col, smoothstep(haze_from, haze_to, dist) * 0.9);
	ALBEDO = to_linear(col);
}
