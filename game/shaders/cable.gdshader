shader_type spatial;
render_mode world_vertex_coords, unshaded, cull_disabled, shadows_disabled, depth_draw_never;
// Câble : ruban tourné vers la caméra, jamais plus fin qu'un pixel mais de plus en plus transparent.
#include "res://shaders/gouache.gdshaderinc"
#include "res://shaders/voile_brume.gdshaderinc"

uniform vec3 encre : source_color = vec3(0.11, 0.145, 0.278);

varying float v_part;
varying float v_loin;
varying float v_air;

void vertex() {
	vec3 vers = CAMERA_POSITION_WORLD - VERTEX;
	float d = length(vers);
	float pixel = d * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float large = max(UV.y, pixel * 1.15);
	v_loin = d;
	v_air = reste_visible(CAMERA_POSITION_WORLD, VERTEX);
	v_part = clamp(UV.y / large, 0.0, 1.0);
	VERTEX += normalize(cross(NORMAL, vers)) * UV.x * large * 0.5;
}

void fragment() {
	ALBEDO = encre * (1.0 - 0.65 * night_glow);
	ALPHA = mix(0.28, 0.95, v_part) * smoothstep(4.0, 11.0, v_loin) * v_air;  // ne barre pas l'écran vu du siège
}
