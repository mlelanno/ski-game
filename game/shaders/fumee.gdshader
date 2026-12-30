shader_type spatial;
render_mode depth_draw_never, cull_disabled, skip_vertex_transform;
// Fumée de cheminée : quelques bouffées qui montent et dérivent au vent, éclairées par le jour.
#include "res://shaders/gouache.gdshaderinc"
#include "res://shaders/voile_brume.gdshaderinc"
uniform vec3 col : source_color;
varying float age;
varying float graine;
varying float loin;
varying float air;

void vertex() {
	graine = INSTANCE_CUSTOM.r;
	age = fract(TIME * 0.085 + INSTANCE_CUSTOM.g + graine * 3.0);
	vec3 o = MODEL_MATRIX[3].xyz;
	o.y += age * 7.5 - age * age * 2.0;
	o.xz += wind.xy * age * age * 1.6 + vec2(sin(age * 7.0 + graine * 40.0), cos(age * 5.0 + graine * 30.0)) * age * 0.45;
	loin = distance(o, INV_VIEW_MATRIX[3].xyz);
	air = reste_visible(INV_VIEW_MATRIX[3].xyz, o);
	float t = (0.5 + age * 2.6) * step(loin, 900.0);
	VERTEX = (VIEW_MATRIX * vec4(o, 1.0)).xyz + vec3(VERTEX.xy * t, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float b = texture(brush_tex, UV * 0.22 + graine + age * 0.1).b;
	float d = length(UV - 0.5) * 2.0 + (b - 0.5) * 0.9;
	ALBEDO = col;
	ROUGHNESS = 1.0;
	ALPHA = (1.0 - smoothstep(0.5, 0.9, d)) * smoothstep(0.0, 0.1, age) * (1.0 - age) * 0.42 * (1.0 - smoothstep(500.0, 900.0, loin)) * air;
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * 0.6 / PI;   // la bouffée laisse passer la lumière : pas de face sombre
}
