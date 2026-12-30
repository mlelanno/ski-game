shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, blend_mix;
// Colonne douce du repère : pleine en son cœur, effacée sur les bords et vers le haut.
uniform vec3 teinte : source_color = vec3(0.87, 0.23, 0.15);
uniform float force = 1.0;
varying float haut;        // 0 au sol, 1 au sommet

void vertex() {
	haut = clamp(VERTEX.y / 240.0 + 0.5, 0.0, 1.0);
}

void fragment() {
	float coeur = pow(abs(dot(normalize(NORMAL), normalize(vec3(VIEW.x, VIEW.y * 0.15, VIEW.z)))), 1.6);
	ALBEDO = mix(teinte, vec3(1.0, 0.93, 0.86), coeur * 0.35);
	ALPHA = coeur * pow(1.0 - haut, 1.7) * 0.62 * force;
}
