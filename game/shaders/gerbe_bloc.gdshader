shader_type spatial;
render_mode specular_disabled;
// Petits blocs anguleux de neige, éclats de glace ou gouttes, peints comme le reste.
#include "res://shaders/gouache.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.93, 0.95, 1.0);
uniform float lit = 0.35;    // la neige diffuse : elle n'est jamais noire

void fragment() {
	ALBEDO = tint;
	EMISSION = tint * lit * 0.12;
	ROUGHNESS = 1.0;
}

void light() {
	DIFFUSE_LIGHT += gouache_light(dot(NORMAL, LIGHT) * 0.6 + 0.48, ATTENUATION, LIGHT_COLOR, 0.5);
}
