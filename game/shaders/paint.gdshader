shader_type spatial;
render_mode specular_disabled;
// Couleur de sommet x teinte d'instance ; les fenêtres (alpha < 0.5) s'allument la nuit.
global uniform float night_glow;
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
	float wrap = clamp((dot(NORMAL, LIGHT) + 0.3) / 1.3, 0.0, 1.0);
	DIFFUSE_LIGHT += wrap * mix(0.12, 1.0, ATTENUATION) * LIGHT_COLOR / PI;
}
