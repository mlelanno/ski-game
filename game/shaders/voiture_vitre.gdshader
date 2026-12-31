shader_type spatial;
render_mode cull_back, depth_draw_opaque;
// Vitre teintée : on voit dedans de face, le ciel s'y couche en biais.
#include "res://shaders/gouache.gdshaderinc"

void fragment() {
	vec3 n = normalize(NORMAL);
	float f = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 2.5);
	vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz;
	vec3 ciel = mix(vec3(0.42, 0.50, 0.60), vec3(0.16, 0.30, 0.55), smoothstep(0.0, 0.5, r.y));
	ALBEDO = mix(vec3(0.015, 0.025, 0.030), ciel, 0.12 + 0.60 * f);
	ALPHA = clamp(0.30 + 0.55 * f, 0.0, 0.92);
	ROUGHNESS = 0.12;
	SPECULAR = 0.5;
}

void light() {
	DIFFUSE_LIGHT += gouache_light(dot(NORMAL, LIGHT), OMBRE_NETTE, LUM_RECUE, 0.2);
	SPECULAR_LIGHT += gouache_specular(NORMAL, LIGHT, VIEW, ROUGHNESS, 0.05, OMBRE_NETTE, LUM_RECUE);
}
