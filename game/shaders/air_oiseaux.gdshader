shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, skip_vertex_transform, fog_disabled;
// Quelques oiseaux qui planent en rond dans une ascendance.
#include "res://shaders/voile_brume.gdshaderinc"
uniform float clair = 1.0;
instance uniform float montee = 0.0;
instance uniform float force = 4.0;
instance uniform float vu = 1.0;
instance uniform float graine = 0.0;
instance uniform vec2 penche = vec2(0.0);

void vertex() {
	vec4 g = INSTANCE_CUSTOM;
	float h = 130.0 + 330.0 * fract(graine * 7.0 + g.r * 0.25) + 35.0 * sin(TIME * 0.05 + g.g * 6.0);
	float r = 16.0 + 16.0 * g.b;
	float w = 8.5 / r;
	float a = g.a * TAU + TIME * w;
	vec3 o = MODEL_MATRIX[3].xyz + vec3(cos(a) * r + penche.x * h, h, sin(a) * r + penche.y * h);
	vec3 av = vec3(-sin(a), 0.0, cos(a));
	vec3 dedans = -vec3(cos(a), 0.0, sin(a));
	vec3 haut = normalize(vec3(0.0, 1.0, 0.0) + dedans * 0.45);     // incliné dans le virage
	vec3 cote = cross(av, haut);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float loin = distance(o, cam);
	float bat = smoothstep(0.6, 0.9, sin(TIME * 0.7 + g.g * 50.0)) * sin(TIME * 22.0 + g.g * 9.0) * 0.5 + 0.13;
	vec3 p = VERTEX * max(1.9, loin * 0.013) * step(0.3, vu);
	p.y += UV.x * UV.x * abs(p.x) * bat * 1.6;
	o += cote * p.x + haut * p.y - av * p.z;
	VERTEX = (VIEW_MATRIX * vec4(o, 1.0)).xyz;
}

void fragment() {
	ALBEDO = vec3(0.035, 0.037, 0.045);
	float v = reste_visible(CAMERA_POSITION_WORLD, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	if (v < 0.25) discard;
}
