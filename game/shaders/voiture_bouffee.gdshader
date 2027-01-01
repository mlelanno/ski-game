shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Fumée et neige soulevée par la Logan : un disque flou toujours face à la caméra.

void vertex() {
	float taille = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * taille, INV_VIEW_MATRIX[1] * taille, INV_VIEW_MATRIX[2] * taille, MODEL_MATRIX[3]);
}

void fragment() {
	float bord = clamp(1.0 - length(UV - 0.5) * 2.0, 0.0, 1.0);
	ALBEDO = clamp(COLOR.rgb, 0.0, 1.0);
	ALPHA = clamp(COLOR.a, 0.0, 1.0) * bord * bord * (3.0 - 2.0 * bord);
}
