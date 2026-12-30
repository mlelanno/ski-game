shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, fog_disabled;
// Filets de neige soulevés le long d'une pente face au vent (ascendances.gd, _filer) : vitesse et naissance dans CUSTOM.
#include "res://shaders/voile_brume.gdshaderinc"
uniform float clair = 1.0;     // 0 la nuit, 1 en plein jour
varying float alpha;
varying float eclat;

// Trait tourné dans le sens de la vitesse, jamais plus fin qu'un pixel.
vec3 trait(mat4 vue, vec3 o, vec3 v, vec2 q, float large, float long_, float loin) {
	vec3 c = (vue * vec4(o, 1.0)).xyz;
	vec2 d = (mat3(vue) * v).xy;
	d = length(d) > 0.01 ? normalize(d) : vec2(0.0, 1.0);
	float mini = loin * 0.0024;
	return c + vec3(d * q.y * max(long_, mini * 1.4) + vec2(d.y, -d.x) * q.x * max(large, mini), 0.0);
}
uniform float horloge = 0.0;

void vertex() {
	vec3 v = INSTANCE_CUSTOM.xyz;
	float age = (horloge - INSTANCE_CUSTOM.w) / 6.0;
	float fort = length(MODEL_MATRIX[0].xyz);
	vec3 o = MODEL_MATRIX[3].xyz + v * age * 6.0;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float loin = distance(o, cam);
	eclat = 0.35 + 0.35 * sin(horloge * 3.0 + INSTANCE_CUSTOM.w * 40.0);
	alpha = age > 1.0 || age < 0.0 ? 0.0 : fort * 0.75 * smoothstep(0.0, 0.15, age) * smoothstep(1.0, 0.6, age)
		* smoothstep(2.0, 8.0, loin) * reste_visible(cam, o);
	VERTEX = trait(VIEW_MATRIX, o, v, VERTEX.xy, 0.09, 1.8, loin) * (alpha > 0.0 ? 1.0 : 0.0);
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	ALBEDO = mix(vec3(0.20, 0.25, 0.36), mix(vec3(0.52, 0.17, 0.01), vec3(1.0, 0.58, 0.10), eclat), clair) * (1.0 + 0.8 * eclat * clair);
	ALPHA = alpha * (1.0 - smoothstep(0.5, 1.0, dot(q, q)));
}
