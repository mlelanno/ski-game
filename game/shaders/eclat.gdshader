shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// Reflet d'un objet rare : une petite étoile qui s'allume un instant, face à la caméra.

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	float bat = pow(max(sin(TIME * 1.7), 0.0), 6.0);
	float branches = max(0.0, 1.0 - p.x * 14.0 - p.y * 1.3) + max(0.0, 1.0 - p.y * 14.0 - p.x * 1.3);
	float halo = pow(max(0.0, 1.0 - length(p)), 3.0) * 0.35;
	ALBEDO = vec3(1.0, 0.86, 0.55) * (branches + halo) * bat;
}
