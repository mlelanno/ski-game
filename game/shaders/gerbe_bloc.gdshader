shader_type spatial;
render_mode specular_disabled;
// Mottes de neige, éclats de glace ou gouttes.
uniform vec3 tint : source_color = vec3(0.93, 0.95, 1.0);
uniform float lit = 0.35;    // la lumière traverse les petites mottes : jamais noires

void fragment() {
	ALBEDO = tint * 0.94;
	ROUGHNESS = 1.0;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += LIGHT_COLOR * smoothstep(0.08, 0.92, ATTENUATION) * mix(max(ndl, 0.0), 0.7, lit) / PI;
}
