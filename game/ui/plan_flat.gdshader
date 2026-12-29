shader_type canvas_item;
// La même peinture vue à plat, pour la petite carte. Le bord est mangé comme un coup de pinceau.
#include "plan.gdshaderinc"

uniform vec2 centre;          // mètres
uniform float span = 900.0;   // mètres visibles
uniform float turn = 0.0;     // cap du joueur
uniform float pixels = 220.0;

void fragment() {
	vec2 p = UV - 0.5;
	float c = cos(turn);
	float s = sin(turn);
	vec2 xz = centre + vec2(p.x * c + p.y * s, -p.x * s + p.y * c) * span;
	COLOR = vec4(plan_color(xz, span / pixels), COLOR.a);
}
