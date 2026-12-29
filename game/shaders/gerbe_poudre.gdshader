shader_type spatial;
render_mode specular_disabled, cull_disabled, shadows_disabled, depth_draw_never;
// Bouffée de poudreuse : une touche de gouache au bord sec, qui s'effrite en vieillissant.
#include "res://shaders/gouache.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.97, 0.98, 1.0);
uniform float density = 0.8;
varying vec2 seed;
varying float age;
varying float round_up;

void vertex() {
	seed = INSTANCE_CUSTOM.yw;
	age = INSTANCE_CUSTOM.z;
	float s = length(MODEL_MATRIX[0].xyz);
	float a = seed.x * 6.28 + age * (seed.y - 0.5) * 1.5;
	vec2 q = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy;
	round_up = q.y;
	vec3 c = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	MODELVIEW_MATRIX = mat4(1.0);
	VERTEX = c + vec3(q * s, 0.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz * 0.6 + vec3(q, 0.6));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = dot(p, p);
	vec4 b = texture(brush_tex, UV * 0.55 + seed * 7.0);
	vec4 c = texture(brush_tex, UV.yx * 0.23 + seed.yx * 5.0);
	float body = 1.0 - r - (b.r - 0.5) * 0.12 - (c.b - 0.5) * 1.7 - (b.b - 0.5) * 0.7;
	float cut = mix(0.12, 0.95, pow(age, 0.8));
	float a = smoothstep(cut, cut + mix(0.10, 0.35, age), body);
	float close = smoothstep(0.4, 2.2, -VERTEX.z);   // jamais un mur blanc devant l'objectif
	ALPHA = a * density * close * (1.0 - age * age);
	if (ALPHA < 0.02) {
		discard;
	}
	// Dessous bleuté, dessus clair : la bouffée a un volume et se détache de la neige.
	ALBEDO = tint * mix(vec3(0.80, 0.86, 0.98), vec3(1.0), smoothstep(-0.55, 0.05, round_up + (c.b - 0.5) * 1.2));
	ROUGHNESS = 1.0;
}

void light() {
	DIFFUSE_LIGHT += gouache_light(dot(NORMAL, LIGHT) * 0.45 + 0.62, ATTENUATION, LIGHT_COLOR, 0.5);
}
