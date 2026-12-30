shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// Creuse une trace dans la carte de neige. R = creux (m), G = bourrelet (m), B = neige remuée.
// L'opacité dit combien le passage efface ce qui était là : rien ne s'additionne sans fin.
// UV : distance au milieu du ski (m), distance parcourue (m).
// CUSTOM0 : demi-largeur du creux (m), profondeur (m), hauteur du bourrelet (m), côté du bourrelet -1..1.
// CUSTOM1 : neige tombée quand la trace a été faite (m), dérapage 0..1, distance au-delà du bout du ruban.
uniform sampler2D brush : filter_linear_mipmap, repeat_enable;
global uniform float snow_total;
varying vec4 cut;
varying vec4 more;
varying vec2 world;

void vertex() {
	cut = CUSTOM0;
	more = CUSTOM1;
	world = VERTEX;
}

void fragment() {
	float px = length(vec2(dFdx(UV.x), dFdy(UV.x)));
	float skid = more.y;
	float x = length(vec2(UV.x, more.z));
	float side = UV.x < 0.0 ? -1.0 : 1.0;
	vec4 b = texture(brush, world * 0.43);
	vec4 comb = texture(brush, vec2(UV.x * 1.9, UV.y * 0.10) + more.x);   // stries laissées par les carres
	float w = max(cut.x + (b.b - 0.5) * 0.10 * skid, px * 0.5);
	float thin = min(cut.x / w, 1.0);   // trace plus fine qu'un pixel : elle pâlit au lieu de s'élargir
	float left = 1.0 - clamp(max(snow_total - more.x, 0.0) / (cut.y * 0.9 + 0.05), 0.0, 1.0);

	float soft = mix(0.60, 0.30, smoothstep(0.06, 0.15, cut.y));          // en poudreuse, le fond est rond
	float inside = 1.0 - smoothstep(w * soft, w * 1.12 + px, x);
	// Dérapage : la neige est poussée, le creux s'approfondit du côté où elle part.
	float push = 1.0 + skid * (0.45 * clamp(cut.w * UV.x / w, -1.0, 1.0) + (comb.r - 0.5) * 1.1);
	float rim_w = max(0.022 + cut.z * 0.75, px);
	float rim = exp(-pow((x - w - rim_w * 0.75) / rim_w * 1.25, 2.0));
	rim *= clamp(1.0 + cut.w * side, 0.08, 1.9) * mix(1.0, 0.25 + 1.5 * b.b * b.b + 0.5 * b.r, 0.25 + 0.6 * skid);

	float keep = left * thin;
	COLOR = vec4(inside * cut.y * push, rim * cut.z, inside + rim * 0.5, clamp(inside + rim * 0.9, 0.0, 1.0)) * keep;
}
