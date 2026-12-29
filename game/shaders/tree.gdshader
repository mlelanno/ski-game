shader_type spatial;
render_mode skip_vertex_transform, specular_disabled, cull_back;
// Les arbres sont lus dans une texture : aucun tableau de transformations côté processeur.
#include "height.gdshaderinc"

uniform sampler2D tree_data : filter_nearest, repeat_disable;
uniform vec3 cam_pos;
uniform float dist_min = 0.0;
uniform float dist_max = 1e9;
uniform float grow = 1.0;
instance uniform vec2 chunk_origin;
instance uniform int first = 0;
instance uniform int count = 0;

varying vec3 tint;

void vertex() {
	vec4 d = texelFetch(tree_data, ivec2((first + INSTANCE_ID) % 2048, (first + INSTANCE_ID) / 2048), 0) * 255.0;
	vec2 xz = chunk_origin + d.xy;
	int code = int(d.w + 0.5);
	float rnd = float(code % 64) / 64.0;
	float dist = distance(xz, cam_pos.xz) * mix(0.93, 1.07, rnd);
	bool hide = INSTANCE_ID >= count || dist < dist_min || dist >= dist_max;
	if (hide) {
		VERTEX = vec3(0.0, 0.0, 1e6);  // derrière la caméra : triangle dégénéré
		NORMAL = vec3(0.0, 1.0, 0.0);
	} else {
		vec3 v = VERTEX;
		float s = mix(0.72, 1.5, d.z / 255.0) * grow;
		float a = rnd * 6.2832 * 3.0;
		mat2 rot = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
		float sway = sin(TIME * 1.1 + xz.x * 0.13 + xz.y * 0.09) * 0.012 * v.y;
		v.xz = rot * v.xz * mix(0.9, 1.12, fract(rnd * 7.0));
		v = v * s;
		v.x += sway;
		vec3 world = vec3(xz.x + v.x, height_at(xz) - 0.25 + v.y, xz.y + v.z);
		vec3 n = NORMAL;
		n.xz = rot * n.xz;
		VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	}
	tint = COLOR.rgb * mix(vec3(0.90, 0.95, 0.97), vec3(1.08, 1.05, 0.98), fract(rnd * 5.0));
}

void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 1.0;
}

void light() {
	float wrap = clamp((dot(NORMAL, LIGHT) + 0.35) / 1.35, 0.0, 1.0);
	DIFFUSE_LIGHT += wrap * mix(0.35, 1.0, ATTENUATION) * LIGHT_COLOR / PI;
}
