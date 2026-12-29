shader_type canvas_item;
render_mode unshaded, blend_add;
// Creuse une trace dans la carte de neige. R = creux (m), G = bourrelet (m), B = neige remuée.
// CUSTOM0 : demi-largeur du creux (m), profondeur (m), hauteur du bourrelet (m), côté du bourrelet -1..1.
// CUSTOM1.x : total de neige tombée (m) quand la trace a été faite.
uniform sampler2D brush : filter_linear_mipmap, repeat_enable;
global uniform float snow_total;
varying vec4 cut;
varying float born;
varying vec2 world;

void vertex() {
	cut = CUSTOM0;
	born = CUSTOM1.x;
	world = VERTEX;
}

void fragment() {
	float px = fwidth(UV.x);
	float x = UV.x;
	vec4 b = texture(brush, world * 0.31);
	float w = max(cut.x + (b.r - 0.5) * 0.05 * smoothstep(0.1, 0.3, cut.x), px * 0.5);
	float thin = min(cut.x / w, 1.0);   // trace plus fine qu'un pixel : elle pâlit au lieu de s'élargir
	float fresh = max(snow_total - born, 0.0);
	float left = 1.0 - clamp(fresh / (cut.y * 0.9 + 0.05), 0.0, 1.0);
	float inside = 1.0 - smoothstep(w * 0.55, w + px, abs(x));
	float rim_w = max(0.05 + cut.z * 0.9, px);
	float rim = exp(-pow((abs(x) - w - rim_w * 0.55) / rim_w * 1.6, 2.0));
	rim *= clamp(1.0 + cut.w * sign(x), 0.12, 2.0) * (0.55 + 0.9 * b.b * b.g + 0.35 * b.r);
	COLOR = vec4(inside * cut.y * left, rim * cut.z * left, (inside + rim * 0.35) * left * smoothstep(0.0, 0.02, cut.y + cut.z), 1.0) * vec4(vec3(thin), 1.0);
}
