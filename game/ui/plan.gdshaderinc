// Le plan peint : gouache en trois valeurs, ombres cobalt portées, rocher haché dans le sens
// de la pente, forêts posées arbre par arbre. Tout vient du relief et des surfaces réels.
// Couleurs reçues et rendues en sRGB ; le nuanceur appelant convertit si besoin.
global uniform sampler2D brush_tex : filter_linear_mipmap_anisotropic, repeat_enable;

uniform sampler2D height_map : filter_linear, repeat_disable;
uniform sampler2D surface_map : filter_linear_mipmap, repeat_disable, hint_default_black;
uniform sampler2D water_map : filter_linear, repeat_disable, hint_default_black;
uniform float has_water = 0.0;    // 1 = lacs réels lus dans water.json
uniform vec2 half_size;
uniform float cell = 8.0;
uniform vec3 lit_col;
uniform vec3 half_col;
uniform vec3 shade_col;
uniform vec3 deep_col;
uniform vec3 rock_a;
uniform vec3 rock_b;
uniform vec3 pine_a;
uniform vec3 pine_b;
uniform vec3 birch_a;
uniform vec3 birch_b;
uniform vec3 ice_col;
uniform float birch = 0.0;        // part de feuillus nus dans la forêt
uniform float treeline = 900.0;   // en hauteur de jeu
uniform float far_land = 0.0;     // 1 = relief lointain, sans données de surface
uniform vec2 up_dir = vec2(0.0, -1.0);  // « haut » de l'image, posé au sol
uniform float squash = 0.8;       // écrasement du sol dû à l'inclinaison

const vec3 SUN = vec3(-0.742, 0.545, 0.390);

float ph21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec2 map_uv(vec2 xz) {
	return ((xz + half_size) / cell + 0.5) / vec2(textureSize(height_map, 0));
}

float h_lin(vec2 xz) {
	return textureLod(height_map, map_uv(xz), 0.0).r;
}

// B-spline cubique en quatre lectures : pas de facettes quand on s'approche.
float h_smooth(vec2 xz) {
	vec2 dim = vec2(textureSize(height_map, 0));
	vec2 p = (xz + half_size) / cell;
	vec2 i = floor(p);
	vec2 f = p - i;
	vec2 w0 = (1.0 - f) * (1.0 - f) * (1.0 - f) / 6.0;
	vec2 w1 = (3.0 * f * f * f - 6.0 * f * f + 4.0) / 6.0;
	vec2 w3 = f * f * f / 6.0;
	vec2 w2 = 1.0 - w0 - w1 - w3;
	vec2 g0 = w0 + w1;
	vec2 g1 = w2 + w3;
	vec2 a = (i - 1.0 + w1 / g0 + 0.5) / dim;
	vec2 b = (i + 1.0 + w3 / g1 + 0.5) / dim;
	return g0.y * (g0.x * textureLod(height_map, a, 0.0).r + g1.x * textureLod(height_map, vec2(b.x, a.y), 0.0).r)
		+ g1.y * (g0.x * textureLod(height_map, vec2(a.x, b.y), 0.0).r + g1.x * textureLod(height_map, b, 0.0).r);
}

vec2 grad(vec2 xz, float e) {
	return vec2(h_smooth(xz + vec2(e, 0.0)) - h_smooth(xz - vec2(e, 0.0)),
		h_smooth(xz + vec2(0.0, e)) - h_smooth(xz - vec2(0.0, e))) / (2.0 * e);
}

vec2 grad_big(vec2 xz, float e) {
	return vec2(h_lin(xz + vec2(e, 0.0)) - h_lin(xz - vec2(e, 0.0)),
		h_lin(xz + vec2(0.0, e)) - h_lin(xz - vec2(0.0, e))) / (2.0 * e);
}

// Pinceau à taille constante à l'écran : deux échelles voisines se fondent quand on zoome.
vec4 brush_px(vec2 xz, float mpp, float px) {
	float l = log2(mpp);
	float s = exp2(floor(l)) * px;
	return mix(texture(brush_tex, xz / s), texture(brush_tex, xz / (s * 2.0) + 0.37), fract(l));
}

float cast_shadow(vec2 xz, float y, float grain) {
	vec2 way = normalize(SUN.xz);
	float rise = 0.62;            // soleil à 32°
	float t = 24.0 * (0.7 + grain * 0.6);
	float hit = -100.0;
	for (int i = 0; i < 20; i++) {
		hit = max(hit, h_lin(xz + way * t) - (y + t * rise));
		t *= 1.27;
	}
	return smoothstep(-6.0, 10.0, hit + (grain - 0.5) * 14.0);
}

float woods(vec2 xz) {
	if (far_land > 0.5) {
		float y = h_lin(xz);
		vec2 g = grad_big(xz, 260.0);
		float n = texture(brush_tex, xz / 5200.0).b;
		return smoothstep(0.42, 0.6, n + (treeline - y) / 900.0) * step(y, treeline) * step(length(g), 1.0);
	}
	return textureLod(surface_map, map_uv(xz), 0.0).g;
}

// Une couche d'arbres peints. Renvoie rgb + couverture ; `size` = pas en mètres.
vec4 tree_layer(vec2 xz, float size, float light) {
	vec2 right = vec2(-up_dir.y, up_dir.x);
	vec2 q = vec2(dot(xz, right), dot(xz, up_dir)) / vec2(size, size * 0.8);
	vec2 base = floor(q);
	vec4 out_col = vec4(0.0);
	float shadow = 0.0;
	for (int r = 1; r >= -2; r--) {            // du fond vers l'avant
		for (int c = -1; c <= 1; c++) {
			vec2 id = base + vec2(float(c), float(r));
			vec2 rnd = vec2(ph21(id * 0.37 + 3.1), ph21(id * 0.53 + 9.7));
			vec2 foot = (id + 0.5 + (rnd - 0.5) * vec2(0.8, 0.7)) * vec2(size, size * 0.8);
			vec2 world = right * foot.x + up_dir * foot.y;
			if (woods(world) < 0.35 + rnd.x * 0.3) {
				continue;
			}
			vec2 d = (vec2(dot(xz, right), dot(xz, up_dir)) - foot) / size;
			d.y *= squash;
			float tall = 1.25 + rnd.y * 0.65;
			float is_birch = step(rnd.x * 0.98 + 0.01, birch);
			float inside;
			float side;
			if (is_birch > 0.5) {
				vec2 e = (d - vec2(0.0, tall * 0.42)) / vec2(0.44, tall * 0.42);
				inside = step(dot(e, e), 1.0 + (rnd.y - 0.5) * 0.3);
				side = e.x + e.y * -0.4;
			} else {
				float k = clamp(d.y / tall, 0.0, 1.0);
				float saw = (1.0 - k) * (0.46 + 0.10 * abs(fract(k * 3.0) - 0.5));
				inside = step(abs(d.x), saw) * step(0.0, d.y) * step(d.y, tall);
				side = d.x / 0.3;
			}
			float ground = step(length((d - vec2(0.45, -0.02)) / vec2(0.62, 0.17)), 1.0);
			shadow = max(shadow, ground * (1.0 - out_col.a));
			if (inside > 0.5) {
				vec3 dark = mix(pine_a, birch_a, is_birch);
				vec3 clear = mix(pine_b, birch_b, is_birch);
				vec3 t = mix(clear, dark, smoothstep(-0.25, 0.15, side + (rnd.y - 0.5) * 0.4));
				t = mix(t, half_col, step(0.80, d.y / tall) * step(side, 0.25) * 0.8);
				out_col = vec4(mix(t, mix(dark, deep_col, 0.35), (1.0 - light) * 0.6), 1.0);
			}
		}
	}
	if (out_col.a < 0.5 && shadow > 0.5) {
		return vec4(mix(shade_col, deep_col, 0.35), 0.75);
	}
	return out_col;
}

vec3 plan_color(vec2 xz, float mpp) {
	float y = h_smooth(xz);
	vec4 b = brush_px(xz, mpp, 512.0);
	vec4 wash = brush_px(xz.yx, mpp, 1600.0);
	vec2 g_fine = grad(xz, max(cell * 0.9, mpp * 1.6));
	vec2 g_big = grad_big(xz, max(cell * 5.0, mpp * 11.0));
	vec2 g = mix(g_fine, g_big, 0.42);
	vec3 n = normalize(vec3(-g.x, 0.92, -g.y));
	vec4 s = far_land > 0.5 ? vec4(0.0) : texture(surface_map, map_uv(xz));

	s.b = mix(s.b, textureLod(water_map, map_uv(xz), 0.0).r, has_water);

	// trois valeurs franches, au bord tremblé
	float cast = cast_shadow(xz, y, b.r);
	float k = dot(n, SUN) + (b.r - 0.5) * 0.20 + (wash.b - 0.5) * 0.10;
	float full = smoothstep(0.50, 0.57, k) * (1.0 - cast);
	float mid = smoothstep(0.24, 0.31, k) * (1.0 - cast * 0.92);
	float low = smoothstep(-0.02, 0.05, k);
	vec3 col = mix(deep_col, shade_col, max(low, 0.45));
	col = mix(col, shade_col, cast * low * 0.8);
	col = mix(col, half_col, mid);
	col = mix(col, lit_col, full);
	col *= 1.0 + (b.g - 0.5) * 0.05 + (wash.b - 0.5) * 0.07;

	// glace et eau
	col = mix(col, mix(col, ice_col, 0.42), smoothstep(0.4, 0.6, s.a + (b.r - 0.5) * 0.25) * 0.8);
	float water = smoothstep(0.42, 0.58, s.b);
	col = mix(col, ice_col * (0.93 + (b.r - 0.5) * 0.12), water);
	col = mix(col, deep_col, (smoothstep(0.30, 0.45, s.b) - smoothstep(0.5, 0.65, s.b)) * 0.45);

	// rocher : deux pigments, hachures dans le sens de la pente, neige sur les vires
	float steep = length(g_fine);
	float bare = smoothstep(0.86, 1.10, steep + (b.r - 0.5) * 0.55 + (wash.b - 0.5) * 0.5) * (1.0 - water);
	if (bare > 0.01) {
		float a = floor(atan(g_big.y, g_big.x) / 0.5236 + 0.5) * 0.5236;
		vec2 fall = vec2(cos(a), sin(a));
		vec2 turned = vec2(dot(xz, vec2(-fall.y, fall.x)), dot(xz, fall));
		float strokes = brush_px(turned, mpp, 300.0).a;
		vec3 rock = mix(rock_b, rock_a, smoothstep(0.35, 0.62, strokes + (1.0 - full) * 0.12));
		rock = mix(rock * mix(vec3(1.0), shade_col * 1.15, 0.55), rock, mix(0.15, 1.0, max(full, mid * 0.6)));
		rock = mix(rock, col, smoothstep(0.62, 0.78, brush_px(turned + 91.0, mpp, 420.0).r + (1.05 - steep) * 0.6));
		col = mix(col, rock, bare);
	}

	// piste damée : un velours clair, à sa vraie largeur
	float groomed = smoothstep(-1.5, 2.5, (s.r - 0.502) * 64.0) * (1.0 - far_land);
	col = mix(col, mix(half_col, lit_col, 0.35 + full * 0.5), groomed * 0.55);

	// forêt : fond sombre puis arbres, deux échelles fondues
	float w = woods(xz);
	if (w > 0.02 || mpp < 40.0) {
		float size0 = max(13.0, exp2(floor(log2(mpp * 14.0))));
		float size1 = max(13.0, size0 * 2.0);
		float blend = size0 <= 13.0 ? 0.0 : smoothstep(0.55, 0.95, fract(log2(mpp * 14.0)));
		float under = smoothstep(0.35, 0.65, w + (b.r - 0.5) * 0.2);
		float calm = smoothstep(1.5, 6.0, mpp);   // de loin, la forêt devient un aplat à peine ponctué
		vec3 body = mix(mix(pine_a, pine_b, full * 0.55), mix(birch_a, birch_b, full * 0.55), birch * 0.7);
		col = mix(col, mix(body, shade_col, 0.35 - calm * 0.17), under * mix(mix(0.55, 0.25, birch), 0.94, calm));
		vec4 t0 = tree_layer(xz, size0, full);
		vec4 t = blend > 0.01 ? mix(t0, tree_layer(xz, size1, full), blend) : t0;
		col = mix(col, t.rgb / max(t.a, 0.001) * step(0.001, t.a), t.a * mix(1.0, 0.3, calm));
	}
	return clamp(col, 0.0, 1.0);
}
