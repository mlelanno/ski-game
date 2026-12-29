shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mul, shadows_disabled;
// Assombrit légèrement la neige : fonctionne de jour comme de nuit.

void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v.xyz *= 1.0 - 0.0035 - 0.05 / max(-v.z, 8.0) * 0.1;  // rapproché : évite le clignotement
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	float e = 1.0 - smoothstep(0.75, 1.0, abs(UV.x));
	float far = smoothstep(220.0, 90.0, -VERTEX.z);
	ALBEDO = mix(vec3(1.0), vec3(0.80, 0.86, 0.95), e * far);
}
