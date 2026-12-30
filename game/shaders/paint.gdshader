shader_type spatial;
render_mode specular_disabled;
// Couleur de sommet x teinte d'instance ; les fenêtres (alpha < 0.5) s'allument la nuit.
#include "res://shaders/gouache.gdshaderinc"
uniform vec4 tint : source_color = vec4(1.0);
varying float lamp;

void vertex() {
	lamp = step(COLOR.a, 0.5);
}

void fragment() {
	ALBEDO = COLOR.rgb * tint.rgb;
	EMISSION = lamp * night_glow * vec3(1.0, 0.68, 0.32) * 1.4;
	ROUGHNESS = 1.0;
}

void light() {
	DIFFUSE_LIGHT += gouache_light(dot(NORMAL, LIGHT), ATTENUATION, LIGHT_COLOR, 0.5);
}
