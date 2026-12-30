shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Lueur autour d'une ampoule. INSTANCE_CUSTOM = (couleur, taille en mètres).
global uniform float night_glow;
varying vec3 teinte;

void vertex() {
	vec3 o = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float d = length(o);
	float t = INSTANCE_CUSTOM.a * (0.8 + d * 0.006);     // au loin, le point garde une taille visible
	o -= o / max(d, 0.01) * min(0.35, d * 0.3);           // devant son globe
	POSITION = PROJECTION_MATRIX * vec4(o + vec3(VERTEX.xy * t, 0.0), 1.0);
	teinte = INSTANCE_CUSTOM.rgb * smoothstep(2.0, 9.0, d) * exp(-d / 2600.0);
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float f = max(1.0 - r, 0.0);
	ALBEDO = teinte * (f * f * f * 0.55 + smoothstep(0.16, 0.05, r) * 0.9) * smoothstep(0.1, 0.6, night_glow);
}
