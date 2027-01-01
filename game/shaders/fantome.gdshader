shader_type spatial;
render_mode blend_mix, unshaded, depth_prepass_alpha, shadows_disabled, fog_disabled;
// Silhouette translucide : claire sur les bords, presque vide au centre, effacée tout près de la caméra.

uniform vec3 teinte : source_color = vec3(0.5, 0.83, 1.0);

void fragment() {
	float bord = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 1.6);
	ALBEDO = mix(teinte, vec3(1.0), bord * 0.4);
	ALPHA = (0.26 + 0.5 * bord) * smoothstep(3.0, 7.0, length(VERTEX));
}
