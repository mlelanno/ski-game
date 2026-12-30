shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix, skip_vertex_transform, fog_disabled;
// Neige arrachée aux crêtes par le vent : bouffées qui naissent sur l'arête, s'étirent et se dissolvent.
// Chaque instance est posée sur une crête réelle ; INSTANCE_CUSTOM = (naissance, taille, force, hasard).
#include "gouache.gdshaderinc"
uniform sampler2D nuage : filter_linear_mipmap, repeat_enable;
uniform float power = 0.0;
uniform float travel = 0.0;           // chemin parcouru par le vent (m)
uniform vec3 near_col : source_color = vec3(1.0);
varying float fade;
varying vec2 cloud;

void vertex() {
	vec4 k = INSTANCE_CUSTOM;
	float speed = length(wind.xy);
	float reach = 50.0 + 70.0 * k.w;
	float age = fract(travel / reach * (0.8 + 0.4 * k.z) + k.x);
	vec3 dir = vec3(wind.x, 0.0, wind.y) / max(speed, 0.1);
	vec3 p = MODEL_MATRIX[3].xyz + dir * age * reach + vec3(0.0, 1.2 + sin(age * 3.1416) * (2.0 + 5.0 * k.w), 0.0);
	float r = (3.5 + 17.0 * age) * k.y;
	vec3 c = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	vec2 axis = (mat3(VIEW_MATRIX) * dir).xy;
	float l = length(axis);
	axis = l > 0.05 ? axis / l : vec2(1.0, 0.0);
	vec2 q = UV * 2.0 - 1.0;
	c.xy += axis * q.x * r * (1.0 + 2.2 * l) + vec2(-axis.y, axis.x) * q.y * r * 0.60;
	VERTEX = c;
	NORMAL = vec3(0.0, 0.0, 1.0);
	cloud = vec2(UV.y * 0.35, UV.x * 0.16 - age * 0.12) + k.xw;   // filets couchés dans le vent
	fade = smoothstep(0.0, 0.12, age) * pow(1.0 - age, 1.4) * power * smoothstep(12.0, 45.0, -c.z);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float streak = texture(nuage, cloud).r * 0.6 + texture(nuage, cloud * 2.3).r * 0.4;
	float body = max(1.0 - dot(q, q), 0.0);
	float a = smoothstep(0.12, 0.80, streak * body * 1.35) * smoothstep(0.0, 0.35, body);
	ALBEDO = near_col;
	ALPHA = a * fade * 0.7;
}
