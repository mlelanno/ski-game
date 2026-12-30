shader_type spatial;
render_mode world_vertex_coords, specular_disabled, cull_disabled, shadows_disabled, depth_draw_never;
// Câble : ruban tourné vers la caméra, jamais plus fin qu'un pixel mais de plus en plus transparent.
#include "res://shaders/gouache.gdshaderinc"
#include "res://shaders/voile_brume.gdshaderinc"

uniform vec3 acier : source_color = vec3(0.30, 0.31, 0.33);  // toron galvanisé, graissé

varying vec3 v_cote;    // travers du ruban, repère monde
varying float v_u;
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
	v_cote = normalize(cross(NORMAL, vers) + vec3(1e-6, 0.0, 1e-6));   // câble vu par le bout
	v_u = UV.x;
	VERTEX += v_cote * UV.x * large * 0.5;
}

void fragment() {
	vec3 cote = (VIEW_MATRIX * vec4(v_cote, 0.0)).xyz;
	NORMAL = normalize(cote * v_u + normalize(VIEW - cote * dot(VIEW, cote)) * sqrt(max(1.0 - v_u * v_u, 0.02)));  // ruban plat, éclairé comme un rond
	ALBEDO = acier;
	ROUGHNESS = 0.55;
	METALLIC = 0.4;
	ALPHA = mix(0.28, 0.95, v_part) * smoothstep(4.0, 11.0, v_loin) * v_air;  // ne barre pas l'écran vu du siège
}

void light() {
	DIFFUSE_LIGHT += gouache_light(dot(NORMAL, LIGHT), OMBRE_NETTE, LUM_RECUE, 0.5);
	SPECULAR_LIGHT += gouache_specular(NORMAL, LIGHT, VIEW, ROUGHNESS, 0.25, OMBRE_NETTE, LUM_RECUE);
}
