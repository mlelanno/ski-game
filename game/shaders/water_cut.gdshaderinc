// Trou du terrain sous l'eau : le vrai creux des torrents et des lacs, près de la caméra.
// Texture écrite par world/water_fx.gd : R > 0,5 = eau ou glace, GB = courant.
global uniform sampler2D water_cut : filter_linear, repeat_disable;
global uniform vec4 water_cut_rect;    // centre x, z, côté (m), 0 = éteint
global uniform vec4 water_cut_focus;   // caméra x, z, rayon (m)

vec4 water_cut_at(vec2 xz) {
	return texture(water_cut, (xz - water_cut_rect.xy) / max(water_cut_rect.z, 1.0) + 0.5);
}

bool water_hole(vec2 xz) {
	return water_cut_rect.w > 0.5 && distance(xz, water_cut_focus.xy) < water_cut_focus.z && water_cut_at(xz).r > 0.5;
}

// 0 près de la caméra (eau en creux), 1 au loin (eau posée sur le relief).
float water_far(vec2 xz) {
	return water_cut_rect.w < 0.5 ? 1.0 : smoothstep(water_cut_focus.z * 0.68, water_cut_focus.z * 0.97, distance(xz, water_cut_focus.xy));
}
