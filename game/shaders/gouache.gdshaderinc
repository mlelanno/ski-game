// Matière commune « plan peint » : tout objet du monde passe par ces fonctions.
// Usage : dans fragment(), poser g_brush = brush_at(...).r, puis dans light() :
//   DIFFUSE_LIGHT += gouache_light(dot(NORMAL, LIGHT), ATTENUATION, LIGHT_COLOR, g_brush);
// (déclarer `varying float g_brush;` dans le shader).

// brush_tex, répétable : R = coup de pinceau sec (allongé en y), G = grain du papier,
// B = lavis (grandes taches), A = hachures de rocher (traits en y).
global uniform sampler2D brush_tex : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform vec3 wind;          // vent en m/s (x, z) et rafale 0..1
global uniform float snow_cover;   // neige fraîche posée sur les objets, 0..1
global uniform float snow_air;     // neige qui tombe, 0..1
global uniform float night_glow;

// Pinceau projeté selon la face dominante, avec un second pas pour casser la répétition.
vec4 brush_at(vec3 p, vec3 n, float scale) {
	vec3 a = abs(n);
	vec2 uv = a.y > a.x && a.y > a.z ? p.xz : (a.x > a.z ? p.zy : p.xy);
	return mix(texture(brush_tex, uv * scale), texture(brush_tex, uv.yx * scale * 0.37 + 0.31), 0.35);
}

// Bord d'une ombre portée. Le filtre de Godot tire ses points au hasard : passer son résultat dans un
// seuil étroit fait ressortir la trame et l'escalier. On le resserre donc à peine, sans pinceau.
float shadow_edge(float att) {
	return smoothstep(0.08, 0.92, att);
}

// Trois valeurs franches (ombre, demi-teinte, lumière) au bord irrégulier, comme posées au pinceau.
// La teinte de l'ombre vient de la lumière ambiante, réglée par le ciel.
vec3 gouache_light(float ndl, float att, vec3 light_col, float brush) {
	float k = ndl + (brush - 0.5) * 0.24;
	float half_tone = smoothstep(0.02, 0.13, k);
	float full = smoothstep(0.37, 0.53, k);
	return light_col * (half_tone * 0.58 + full * 0.42) * shadow_edge(att) / PI;
}

// Neige posée sur une face : `catch_` 0..1 dit si la pièce peut en porter.
float snow_on(vec3 world_n, float catch_, float brush) {
	float need = mix(0.80, 0.18, snow_cover);
	return smoothstep(need - 0.05, need + 0.07, world_n.y + (brush - 0.5) * 0.35) * catch_;
}

// Pigment inégal : la couleur n'est jamais un aplat numérique parfait.
vec3 pigment(vec3 col, vec4 b, float amount) {
	float v = (b.r - 0.5) * 0.7 + (b.b - 0.5) * 0.9;
	vec3 shifted = col * (1.0 + v * amount);
	return mix(shifted, shifted * vec3(0.97, 0.99, 1.05), clamp(-v * amount * 3.0, 0.0, 1.0));
}

// Grain fin type papier : évite l'aspect plastique. `amount` 1 = discret, 2 = marqué.
// p et n en repère monde (ou objet pour un modèle qui bouge) ; à appeler dans fragment().
vec3 paper_grain(vec3 col, vec3 p, vec3 n, float amount) {
	vec3 a = abs(n);
	vec2 uv = a.y > a.x && a.y > a.z ? p.xz : (a.x > a.z ? p.zy : p.xy);
	float g = texture(brush_tex, uv * 0.83).g * 0.6 + texture(brush_tex, uv.yx * 0.29 + 0.17).g * 0.4;
	return col * (1.0 + (g - 0.5) * 0.11 * amount);
}

// Mélange normale lissée / facette. `pos` et `smooth_n` dans le même repère (VERTEX et NORMAL
// dans fragment()) ; `amount` 0 = lissé, 1 = facette franche. Bon départ : 0.6 bois et roche, 0.35 végétal.
vec3 facet_mix(vec3 smooth_n, vec3 pos, float amount) {
	vec3 f = normalize(cross(dFdy(pos), dFdx(pos)));
	f *= sign(dot(f, smooth_n) + 1e-5);
	return normalize(mix(smooth_n, f, amount));
}
