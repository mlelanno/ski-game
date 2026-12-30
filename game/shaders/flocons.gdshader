shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix, skip_vertex_transform, fog_disabled;
// Flocons sans simulation : chaque flocon a une place fixe dans une boîte qui se répète autour de la
// caméra. Le déplacement cumulé (vent + chute) vient du jeu ; la vitesse relative étire le flocon.
uniform vec3 travel = vec3(0.0);      // chemin parcouru par l'air (m)
uniform vec3 streak = vec3(0.0);      // déplacement relatif à la caméra pendant la pose (m)
uniform float box = 34.0;
uniform float size = 0.026;
uniform float ratio = 0.0;            // part des flocons visibles
uniform vec3 near_col : source_color = vec3(1.0);
uniform float opacity = 0.9;
varying float fade;

void vertex() {
	vec3 seed = VERTEX;                   // 0..1
	float rnd = UV2.x;
	if (rnd > ratio) {
		VERTEX = vec3(0.0, 0.0, 1000.0);      // derrière la caméra
		fade = 0.0;
	} else {
		vec3 sway = vec3(sin(TIME * 1.3 + rnd * 91.0), 0.0, cos(TIME * 1.1 + rnd * 57.0)) * 0.35;
		vec3 p = seed * box + travel * (0.8 + 0.4 * fract(rnd * 13.0)) + sway;
		p = CAMERA_POSITION_WORLD + mod(p - CAMERA_POSITION_WORLD, box) - box * 0.5;
		vec3 c = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		vec3 s = mat3(VIEW_MATRIX) * streak;
		float r = size * (0.6 + 0.9 * fract(rnd * 7.0));
		r = max(r, -c.z * 0.0011);            // jamais plus fin qu'un pixel
		vec2 axis = s.xy;
		float l = length(axis);
		axis = l > 1e-4 ? axis / l : vec2(0.0, 1.0);
		vec2 q = UV * 2.0 - 1.0;
		c.xy += axis * q.y * (r + min(l, 1.6) * 0.5) + vec2(-axis.y, axis.x) * q.x * r;
		c.z += s.z * q.y * 0.5;
		float d = length(c);
		fade = smoothstep(2.5, 7.0, d) * (1.0 - smoothstep(box * 0.36, box * 0.5, d)) / (1.0 + l / r * 0.10);
		VERTEX = c;
	}
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	ALBEDO = near_col;
	ALPHA = (1.0 - smoothstep(0.35, 1.0, dot(q, q))) * fade * opacity;
}
