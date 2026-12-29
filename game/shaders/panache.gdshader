shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix, skip_vertex_transform, fog_disabled;
// Neige arrachée aux crêtes par le vent : bouffées qui naissent sur l'arête, s'étirent et se dissolvent.
// Chaque instance est posée sur une crête réelle ; INSTANCE_CUSTOM = (naissance, taille, force, hasard).
#include "gouache.gdshaderinc"
uniform float power = 0.0;
uniform float travel = 0.0;           // chemin parcouru par le vent (m)
uniform vec3 near_col : source_color = vec3(1.0);
varying float fade;
varying vec2 cloud;

void vertex() {
	vec4 k = INSTANCE_CUSTOM;
	float speed = length(wind.xy);
	float reach = 34.0 + 46.0 * k.w;
	float age = fract(travel / reach * (0.8 + 0.4 * k.z) + k.x);
	vec3 dir = vec3(wind.x, 0.0, wind.y) / max(speed, 0.1);
	vec3 p = MODEL_MATRIX[3].xyz + dir * age * reach + vec3(0.0, 1.2 + sin(age * 3.1416) * (2.0 + 5.0 * k.w), 0.0);
	float r = (2.2 + 8.5 * age) * k.y;
	vec3 c = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	vec2 axis = (mat3(VIEW_MATRIX) * dir).xy;
	float l = length(axis);
	axis = l > 0.05 ? axis / l : vec2(1.0, 0.0);
	vec2 q = UV * 2.0 - 1.0;
	c.xy += axis * q.x * r * (1.0 + 1.3 * l) + vec2(-axis.y, axis.x) * q.y * r * 0.62;
	VERTEX = c;
	NORMAL = vec3(0.0, 0.0, 1.0);
	cloud = UV * vec2(0.22, 0.13) + k.xw;
	fade = smoothstep(0.0, 0.12, age) * pow(1.0 - age, 1.4) * power * smoothstep(3.0, 14.0, -c.z);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float puff = texture(brush_tex, cloud).b * 0.6 + texture(brush_tex, cloud * 3.1).b * 0.4;
	float a = smoothstep(0.30, 0.72, puff + 0.45 - dot(q, q) * 0.75);
	ALBEDO = near_col;
	ALPHA = a * fade * 0.62;
}
