shader_type canvas_item;
render_mode blend_disabled, unshaded;
// Équation des ondes sur une grille autour du joueur : R = hauteur (m), G = hauteur précédente.
// Les rives et la glace renvoient les vagues, le courant les emporte.
uniform sampler2D before : filter_linear, repeat_disable;
uniform sampler2D cut : filter_linear, repeat_disable;
uniform vec4 cut_rect;
uniform vec2 center;
uniform vec2 shift;                    // déplacement de la fenêtre, en part de texture
uniform float side = 36.0;
uniform vec4 hits[12];                 // x, z, rayon, hauteur
uniform int hit_count = 0;

vec4 mask(vec2 uv) {
	vec2 p = center + (uv - 0.5) * side;
	return texture(cut, (p - cut_rect.xy) / cut_rect.z + 0.5);
}

void fragment() {
	vec4 m = mask(UV);
	vec2 px = vec2(1.0 / 256.0);
	vec2 flow = (m.gb - 0.5) * 10.0;
	vec2 uv = UV + shift - flow / 60.0 / side;
	vec2 c = texture(before, uv).rg;
	float sum = 0.0;
	vec2 dirs[4] = { vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0) };
	for (int i = 0; i < 4; i++) {
		vec2 o = dirs[i] * px;
		sum += mask(UV + o).r > 0.85 ? texture(before, uv + o).r : c.r;
	}
	float h = (c.r + (c.r - c.g) * 0.992 + (sum - 4.0 * c.r) * 0.16) * 0.994;
	vec2 p = center + (UV - 0.5) * side;
	for (int i = 0; i < hit_count; i++) {
		float d = distance(p, hits[i].xy) / hits[i].z;
		h += hits[i].w * (1.0 - 1.6 * d * d) * exp(-d * d * 1.6);
	}
	vec2 rim = smoothstep(0.0, 0.05, UV) * (1.0 - smoothstep(0.95, 1.0, UV));
	float keep = (m.r > 0.85 ? 1.0 : 0.0) * rim.x * rim.y;
	COLOR = vec4(clamp(h, -0.6, 0.6) * keep, c.r * keep, 0.0, 1.0);
}
