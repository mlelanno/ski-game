// Lumière et matière communes : tout objet du monde passe par ces fonctions (les noms datent de la V2).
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
// Dans light() : le bord net ne vaut que pour l'ombre du soleil ; une lampe, elle, faiblit avec la distance.
#define OMBRE_NETTE (LIGHT_IS_DIRECTIONAL ? ATTENUATION : 1.0)
#define LUM_RECUE (LIGHT_COLOR * (LIGHT_IS_DIRECTIONAL ? 1.0 : ATTENUATION))
float shadow_edge(float att) {
	return smoothstep(0.08, 0.92, att);
}

// Lumière directe du soleil, continue (Lambert). L'ombre reçoit l'ambiance du ciel, ajoutée par Godot.
// `brush` ne sert plus : gardé pour les shaders qui le passent.
vec3 gouache_light(float ndl, float att, vec3 light_col, float brush) {
	return light_col * max(ndl, 0.0) * shadow_edge(att) / PI;
}

// Reflet du soleil (GGX), à ajouter à SPECULAR_LIGHT dans light(). f0 : 0.04 = bois, pierre, verre, plastique ;
// 0.5 et plus = métal nu. Tout en repère caméra, comme NORMAL, LIGHT et VIEW.
vec3 gouache_specular(vec3 n, vec3 l, vec3 v, float rough, float f0, float att, vec3 light_col) {
	float nl = max(dot(n, l), 0.0);
	vec3 h = normalize(l + v);
	float nh = max(dot(n, h), 0.0);
	float a = max(rough * rough, 0.002);
	float d = nh * nh * (a * a - 1.0) + 1.0;
	float k = a * 0.5;
	float vis = 0.25 / ((nl * (1.0 - k) + k) * (max(dot(n, v), 0.001) * (1.0 - k) + k));
	float f = f0 + (1.0 - f0) * pow(1.0 - clamp(dot(l, h), 0.0, 1.0), 5.0);
	return light_col * min(a * a / (d * d) * vis * f, 24.0) * nl * shadow_edge(att) / PI;
}

// Normale perturbée par une hauteur procédurale `h` en mètres. `n` et `pos` en repère caméra (NORMAL, VERTEX) ;
// à appeler hors de toute branche, dans fragment().
vec3 bump_from_height(vec3 n, vec3 pos, float h) {
	vec3 px = dFdx(pos);
	vec3 py = dFdy(pos);
	vec3 r1 = cross(py, n);
	vec3 r2 = cross(n, px);
	float det = dot(px, r1);
	vec3 g = (dFdx(h) * r1 + dFdy(h) * r2) * sign(det);
	return normalize(abs(det) * n - g + n * 1e-9);
}

// Neige posée sur une face : `catch_` 0..1 dit si la pièce peut en porter.
float snow_on(vec3 world_n, float catch_, float brush) {
	float need = mix(0.80, 0.18, snow_cover);
	return smoothstep(need - 0.10, need + 0.14, world_n.y + (brush - 0.5) * 0.35) * catch_;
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
	vec3 f = cross(dFdy(pos), dFdx(pos));
	f = dot(f, f) > 1e-24 ? normalize(f) : smooth_n;
	f *= sign(dot(f, smooth_n) + 1e-5);
	return normalize(mix(smooth_n, f, amount));
}
