shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Dessine un lac dans la découpe du terrain : 0,7 = glace, 1 = eau libre.
uniform sampler2D lake_tex : filter_linear, repeat_disable;
uniform vec4 lake_rect;
uniform vec4 holes[16];
uniform int hole_count = 0;

void fragment() {
	vec4 l = texture(lake_tex, UV);
	if (l.r < -0.55 || l.b > 0.5) {
		discard;
	}
	vec2 p = lake_rect.xy + UV * lake_rect.zw;
	float open = step(0.72, l.g);
	for (int i = 0; i < hole_count; i++) {
		open = max(open, step(distance(p, holes[i].xy), holes[i].z));
	}
	COLOR = vec4(mix(0.7, 1.0, open), 0.5, 0.5, 1.0);
}
