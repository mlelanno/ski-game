shader_type spatial;
render_mode world_vertex_coords, unshaded, cull_disabled, blend_mix, depth_draw_never;
// Fissure ouverte par le joueur : un trait en surface et un voile qui plonge dans la glace.
// UV = (distance au point d'impact, profondeur 0..1), COLOR : r = 1 pour le voile, a = force.
uniform vec3 crack_col : source_color = vec3(0.95, 1.0, 1.0);
uniform vec3 veil_col : source_color = vec3(0.35, 0.8, 0.86);
uniform float light_level = 1.0;
instance uniform float reach = 0.0;
varying float v_dist;

void vertex() {
	// Le bas du voile est projeté sur la surface, là où l'oeil le voit à travers la glace.
	if (UV.y > 0.01) {
		vec3 r = refract(-normalize(CAMERA_POSITION_WORLD - VERTEX), vec3(0.0, 1.0, 0.0), 0.76);
		VERTEX.xz += r.xz / max(-r.y, 0.45) * UV.y * 0.55;
	}
	v_dist = distance(VERTEX, CAMERA_POSITION_WORLD);
	VERTEX.y += v_dist * 0.0012;
}

void fragment() {
	if (UV.x > reach) {
		discard;
	}
	float tip = 1.0 - smoothstep(reach - 0.7, reach, UV.x);
	float veil = step(0.5, COLOR.r);
	ALBEDO = mix(crack_col, veil_col, veil) * light_level;
	ALPHA = COLOR.a * tip * mix(0.95, 0.50 * (1.0 - UV.y), veil) * (1.0 - smoothstep(60.0, 110.0, v_dist));
}
