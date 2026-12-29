shader_type spatial;
render_mode specular_disabled;
// Tenue, casque et matériel : une teinte par zone (UV.x), l'ombre peinte dans les sommets.
#include "res://shaders/gouache.gdshaderinc"

uniform vec3 slots[16] : source_color;
uniform float powder = 0.0;   // neige collée au skieur, 0..1
uniform float flex = 0.0;     // flexion du ski (m aux extrémités)

varying vec3 rest_pos;
varying vec3 rest_n;
varying vec3 world_n;
varying flat int slot;
varying float g_brush;

void vertex() {
	slot = int(UV.x * 16.0);
	rest_pos = VERTEX;
	rest_n = NORMAL;
	VERTEX.y += flex * VERTEX.z * VERTEX.z * 1.3;
	world_n = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec4 b = brush_at(rest_pos, rest_n, 1.7);
	g_brush = b.r;
	float shade = pow(COLOR.g, 0.4545) * 1.5;
	vec3 col = pigment(slots[slot] * shade, b, 0.42);
	if (slot == 6) {
		// Écran du masque : le ciel et la neige s'y reflètent en deux aplats.
		vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
		col = mix(col * 0.55, col * 1.15, smoothstep(-0.02, 0.03, r.y + (b.r - 0.5) * 0.2));
		col = mix(col, vec3(1.0, 0.97, 0.9), smoothstep(0.52, 0.56, r.y) * smoothstep(0.80, 0.74, r.y) * 0.75);
	}
	float need = mix(1.25, 0.05, powder);
	float snowy = smoothstep(need - 0.05, need + 0.08, normalize(world_n).y * 0.7 + (b.r - 0.5) * 0.5 + (b.b - 0.5) * 0.9) * COLOR.a;
	ALBEDO = mix(col, vec3(0.93, 0.95, 1.0), snowy * step(0.02, powder));
	ROUGHNESS = 1.0;
}

void light() {
	DIFFUSE_LIGHT += gouache_light(dot(NORMAL, LIGHT), ATTENUATION, LIGHT_COLOR, g_brush);
}
