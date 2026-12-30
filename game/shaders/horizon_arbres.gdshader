shader_type spatial;
render_mode world_vertex_coords, specular_disabled;
// Forêt au-delà du domaine : une grille de conifères simples suit la caméra, chacun reste à sa place.
// Rien n'est calculé par le processeur ; un arbre absent est réduit à un point.
#include "horizon.gdshaderinc"

uniform vec3 cam_pos;
uniform int side_count = 150;
uniform float spacing = 7.0;
uniform vec3 forest_col : source_color = vec3(0.12, 0.29, 0.28);
uniform vec3 snow_col : source_color = vec3(1.0, 0.973, 0.918);
varying float v_tone;
varying float v_high;
varying vec3 v_world_n;

void vertex() {
	vec2 slot = vec2(float(INSTANCE_ID % side_count), float(INSTANCE_ID / side_count)) - float(side_count) * 0.5;
	vec2 id = floor(cam_pos.xz / spacing) + slot;
	vec2 seed = mod(id, 911.0);
	vec2 p = (id + 0.15 + 0.7 * vec2(hash21(seed), hash21(seed + 13.7))) * spacing;
	float d = outside(p);
	float size = 0.0;
	float y = 0.0;
	float reach = float(side_count) * 0.5 * spacing;
	float away = distance(p, cam_pos.xz);
	if (d > 1.0 && away < reach) {
		y = ground_out(p);
		vec3 n = normal_far(p, grid_step);
		float grow = hash21(seed + 71.3);
		if (hash21(seed + 5.1) < wood_out(p, y, n, d) * 1.15) {
			// Plus petits près de la limite des arbres, et repris par la couleur du sol au loin.
			size = mix(0.65, 1.3, grow) * mix(1.0, 0.55, smoothstep(treeline - 220.0, treeline + 60.0, y)) * (1.0 - smoothstep(reach * 0.88, reach, away));
		}
	}
	v_tone = hash21(seed + 3.3);
	v_high = VERTEX.y;
	v_world_n = NORMAL;
	VERTEX = vec3(p.x, y, p.y) + VERTEX * vec3(2.6, 15.0, 2.6) * size - vec3(0.0, 0.5, 0.0);
}

void fragment() {
	vec3 col = forest_col * mix(0.65, 1.15, v_tone) * mix(0.45, 1.0, v_high);
	col = mix(col, snow_col * 0.85, smoothstep(0.45, 1.05, v_high * 0.5 + snow_cover * 0.75 + (v_tone - 0.5) * 0.4) * 0.45);
	ALBEDO = col;
	ROUGHNESS = 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(v_world_n), 0.0)).xyz);
}

void light() {
	DIFFUSE_LIGHT += gouache_light(dot(NORMAL, LIGHT), 1.0, LIGHT_COLOR, 0.5);
}
