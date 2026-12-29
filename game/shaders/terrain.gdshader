shader_type spatial;
render_mode world_vertex_coords, specular_disabled, cull_back;
// Terrain CDLOD : chaque instance est une dalle de 16 x 16 carrés, étirée selon son niveau.
// Le relief réel ne bouge pas ; la neige ajoute quelques décimètres au plus, près de la caméra.
#include "height.gdshaderinc"
#include "water_cut.gdshaderinc"
#include "gouache.gdshaderinc"
#include "snow_relief.gdshaderinc"
#include "massif.gdshaderinc"

uniform sampler2D height_lin : filter_linear, repeat_disable;  // même relief, lu avec interpolation
uniform sampler2D surface_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D detail_map : filter_linear, repeat_disable;
uniform sampler2D form_map : filter_linear, repeat_disable;    // R = creux/crête, G = occlusion
uniform sampler2D shade_map : filter_linear, repeat_disable;   // R = soleil caché par la montagne
uniform float has_maps = 0.0;
uniform vec3 cam_pos;
uniform float cam_agl = 5.0;
uniform float base_patch = 32.0;
uniform float base_range = 200.0;
uniform float tree_far = 5000.0;
uniform float detail = 1.0;            // 0 = qualité basse, 1 = tout le détail
uniform float treeline = 2000.0;
uniform vec3 to_sun = vec3(0.3, 0.5, 0.3);
uniform vec3 groomed_col : source_color = vec3(0.945, 0.965, 0.965);
uniform vec3 ice_col : source_color = vec3(0.62, 0.80, 0.90);
uniform vec3 shade_col : source_color = vec3(0.50, 0.59, 0.85);

varying vec3 wpos;
varying float cam_dist;
varying float g_brush;
varying float g_sun;
varying vec3 g_up;
varying vec3 g_broad;
varying float g_dry;
varying vec3 g_gain;

vec2 grid_uv(vec2 p) {
	return ((p + half_size) / cell + 0.5) / vec2(textureSize(height_map, 0));
}

vec3 normal_lin(vec2 uv, float st) {
	vec2 e = st / vec2(textureSize(height_map, 0));
	float hx = textureLod(height_lin, uv - vec2(e.x, 0.0), 0.0).r - textureLod(height_lin, uv + vec2(e.x, 0.0), 0.0).r;
	float hz = textureLod(height_lin, uv - vec2(0.0, e.y), 0.0).r - textureLod(height_lin, uv + vec2(0.0, e.y), 0.0).r;
	return normalize(vec3(hx, 2.0 * st * cell, hz));
}

float hollow_at(vec2 p) {
	return (textureLod(form_map, (p + half_size) / (2.0 * half_size), 0.0).r * 2.0 - 1.0) * has_maps;
}

Snow snow_at(vec2 p, vec2 uv, vec3 n) {
	vec4 s = textureLod(surface_map, uv, 0.0);
	vec4 d = textureLod(detail_map, uv, 0.0);
	return snow_state(n, hollow_at(p), s.g, (s.r - 0.5) * 64.0, d.a, d.b, s.b);
}

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);        // taille d'un carré (m)
	vec2 origin = MODEL_MATRIX[3].xz;
	float range = base_range * size * 16.0 / base_patch;
	vec2 idx = (VERTEX.xz - origin) / size;
	float d = length(vec3(VERTEX.x - cam_pos.x, cam_agl, VERTEX.z - cam_pos.z));
	float m = clamp((d / range - 0.78) / 0.2, 0.0, 1.0);
	idx -= fract(round(idx) * 0.5) * 2.0 * m;
	vec2 xz = origin + idx * size;
	float y = height_at(xz);
	float fade = 1.0 - smoothstep(90.0, 170.0, d);
	if (fade > 0.0 && !IN_SHADOW_PASS) {  // l'ombre portée suit le relief réel
		vec2 uv = grid_uv(xz);
		vec3 n = normal_lin(uv, 1.0);
		float h = snow_height(xz, snow_at(xz, uv, n));
		if (d < 24.0) {
			vec4 t = vec4(0.0);
			for (int i = 0; i < 4; i++) {
				t += tracks_at(track_near, track_near_rect, xz + (vec2(float(i & 1), float(i >> 1)) - 0.5) * 0.09) * 0.25;
			}
			h = max(h - t.r, min(h, 0.0)) + t.g;
		}
		y += h * fade;
	}
	VERTEX = vec3(xz.x, y, xz.y);
	NORMAL = vec3(0.0, 1.0, 0.0);
	wpos = VERTEX;
	cam_dist = distance(VERTEX, cam_pos);
}

// snow_height() vue par un pixel : `gx` et `gz` = empreinte du pixel au sol. En vue rasante elle s'étire
// sur plusieurs mètres ; sans ce filtre, sastrugi et congères se réduisent à des points isolés.
float snow_height_seen(vec2 p, Snow s, vec2 gx, vec2 gz) {
	vec2 w = wind_uv(p);
	vec2 wx = wind_uv(gx);
	vec2 wz = wind_uv(gz);
	float h = 0.0;
	if (s.level > 0.001) {
		h += s.level * 1.1 * textureGrad(relief_tex, w / 61.0, wx / 61.0, wz / 61.0).r;
	}
	if (s.powder > 0.001) {
		h += s.powder * 0.8 * textureGrad(relief_tex, w / 23.0, wx / 23.0, wz / 23.0).r;
	}
	if (s.blades > 0.001) {
		h += s.blades * textureGrad(relief_tex, w / 19.0, wx / 19.0, wz / 19.0).g;
	}
	if (s.bumps > 0.001) {
		h += s.bumps * textureGrad(relief_tex, p / 37.0, gx / 37.0, gz / 37.0).b;
	}
	return h;
}

// Roche : deux pigments, hachures dans la pente, neige sur les vires.
vec3 paint_rock(vec3 n, vec3 fn, vec4 h1, vec4 big, float dist) {
	float lit = dot(fn, to_sun);
	float tone = 0.62 - lit * 0.55 + (big.b - 0.5) * 0.5;      // l'ombre serre les traits
	float ink = smoothstep(0.98 - tone, 1.12 - tone, h1.a * 0.85 + h1.r * 0.15);
	// Bancs de roche : lignes de niveau brisées, propres à chaque versant.
	float beds = sin((wpos.y + big.b * 60.0 + n.x * 30.0) * 0.21) * 0.5 + 0.5;
	vec3 col = mix(rock_b, rock_a, clamp(beds * 0.45 + big.r * 0.5 - 0.12, 0.0, 1.0));
	col = pigment(col, big, 0.45);
	return mix(col, rock_a * vec3(0.50, 0.50, 0.66), ink * 0.72);
}

void fragment() {
	vec3 fx = dFdx(wpos);   // empreinte du pixel, avant toute branche
	vec3 fz = dFdy(wpos);
	if (water_hole(wpos.xz)) {
		discard;
	}
	vec2 p = wpos.xz;
	if (abs(p.x) > half_size.x || abs(p.y) > half_size.y) {
		discard;
	}
	vec2 uv = grid_uv(p);
	float st = clamp(cam_dist / 420.0, 1.0, 4.0);
	vec3 base_n = normal_lin(uv, st);
	vec4 surf = texture(surface_map, uv);
	vec4 det = texture(detail_map, uv);
	vec2 whole = (p + half_size) / (2.0 * half_size);
	vec4 form = texture(form_map, whole);
	float hollow = (form.r * 2.0 - 1.0) * has_maps;
	float sdf = (surf.r - 0.5) * 64.0;
	float lake = smoothstep(0.42, 0.55, surf.b);
	vec4 br = brush_screen(p, fx.xz, fz.xz, cam_dist, 0.45);

	// Facettes taillées, stables dans le monde : franches sur la roche, à peine sensibles sur la neige.
	float fsize = cam_dist > 900.0 ? 46.0 : 17.0;
	float far = smoothstep(120.0, 500.0, cam_dist);
	float steep = 1.0 - base_n.y;
	vec3 facet = base_n;
	if (cam_dist > 120.0 || steep > 0.11) {
		facet = normal_lin(grid_uv(facet_seed(p + (br.b - 0.5) * 3.0, fsize)), 1.0);
	}
	vec2 down = base_n.xz / max(length(base_n.xz), 0.001);

	// ---- Roche ou neige : pente, courbure, altitude, orientation, chute récente
	vec4 h1 = vec4(0.5);
	vec4 big = vec4(0.5);
	float rock = 0.0;
	if (steep > 0.11) {
		float wall = smoothstep(0.20, 0.36, steep);
		big = along_slope(wpos, fx, fz, down, wall, 210.0);
		float slope = mix(steep, 1.0 - facet.y, 0.45);
		float need = 0.265 + hollow * 0.075 - (big.r - 0.5) * 0.17 - (br.r - 0.5) * 0.05;
		need += clamp(loose - 0.25, -0.2, 0.6) * 0.10 - base_n.z * -0.03;
		need -= smoothstep(treeline, treeline + 900.0, wpos.y) * 0.02;
		rock = smoothstep(need - 0.012, need + 0.012, slope) * (1.0 - max(smoothstep(-3.0, 1.0, sdf), smoothstep(0.35, 0.6, det.a + (br.r - 0.5) * 0.3))) * (1.0 - lake);
		if (rock > 0.0) {
			h1 = hachure(wpos, fx, fz, down, wall, cam_dist);
			// Vires et langues : la neige reste là où une facette s'aplatit. Le bord est découpé au pinceau,
			// jamais fondu ; il ne s'adoucit qu'au loin, de quoi ne pas scintiller.
			float soft = mix(0.012, 0.045, smoothstep(300.0, 2500.0, cam_dist));
			float hold = big.b * 0.55 + h1.b * 0.25 + facet.y * 0.45 + loose * 0.18 + hollow * 0.2 + (h1.r - 0.5) * 0.14;
			rock *= 1.0 - smoothstep(0.71 - soft, 0.71 + soft, hold);
			rock = smoothstep(0.5 - soft * 3.0, 0.5 + soft * 3.0, rock + (h1.r - 0.5) * 0.5);
		}
	}

	// ---- Surface de la neige : vraie pente du micro-relief et des traces
	Snow sn = snow_state(base_n, hollow, surf.g, sdf, det.a, det.b, surf.b);
	vec3 n = normalize(mix(base_n, facet, 0.42 * far));
	vec3 broad = n;
	vec2 grad = vec2(0.0);
	float stir = 0.0;
	float dig = 0.0;
	float near = 1.0 - smoothstep(70.0, 190.0, cam_dist);
	float px = max(cam_dist * 0.0016, 0.03);
	if (near > 0.0) {
		float e = max(px, 0.10);
		float h0 = snow_height_seen(p, sn, fx.xz, fz.xz);
		grad = vec2(snow_height_seen(p + vec2(e, 0.0), sn, fx.xz, fz.xz) - h0, snow_height_seen(p + vec2(0.0, e), sn, fx.xz, fz.xz) - h0) / e * near;
	}
	// Longues ondulations de vent, visibles jusqu'à l'autre versant.
	vec2 w = wind_uv(p);
	float open = (1.0 - sn.piste) * (1.0 - surf.g * 0.8) * (1.0 - lake * 0.85);
	float roll = texture(relief_tex, w / 330.0).r;
	vec2 rg = vec2(texture(relief_tex, (w + vec2(2.5, 0.0)) / 330.0).r - roll, texture(relief_tex, (w + vec2(0.0, 2.5)) / 330.0).r - roll) / 2.5;
	rg = vec2(rg.x * wind_axis.x - rg.y * wind_axis.y, rg.x * wind_axis.y + rg.y * wind_axis.x);
	grad += rg * (2.3 + 1.2 * smoothstep(0.0, 0.35, length(drift))) * open;
	// Congères et bosses choisissent elles aussi la valeur : leur dessin est appuyé, comme au pinceau.
	vec3 slope_n = n;
	broad = normalize(vec3(n.x - grad.x * 1.8 * n.y, n.y, n.z - grad.y * 1.8 * n.y));
	n = broad;
	grad = vec2(0.0);

	float close = (1.0 - smoothstep(9.0, 34.0, cam_dist)) * detail;
	if (cam_dist < 230.0) {
		vec4 t = tracks_at(track_far, track_far_rect, p);
		float e = track_far_rect.z / float(textureSize(track_far, 0).x);
		float edge = 1.0 - smoothstep(track_near_rect.z * 0.40, track_near_rect.z * 0.46, max(abs(p.x - track_near_rect.x), abs(p.y - track_near_rect.y)));
		vec2 tg;
		if (edge > 0.0) {
			t = mix(t, tracks_at(track_near, track_near_rect, p), edge);
			e = max(track_near_rect.z / float(textureSize(track_near, 0).x), px * 0.8);
			vec4 tx = tracks_at(track_near, track_near_rect, p + vec2(e, 0.0)) - tracks_at(track_near, track_near_rect, p - vec2(e, 0.0));
			vec4 tz = tracks_at(track_near, track_near_rect, p + vec2(0.0, e)) - tracks_at(track_near, track_near_rect, p - vec2(0.0, e));
			tg = vec2(tx.g - tx.r, tz.g - tz.r) / (2.0 * e);
		} else {
			vec4 tx = tracks_at(track_far, track_far_rect, p + vec2(e, 0.0)) - tracks_at(track_far, track_far_rect, p - vec2(e, 0.0));
			vec4 tz = tracks_at(track_far, track_far_rect, p + vec2(0.0, e)) - tracks_at(track_far, track_far_rect, p - vec2(0.0, e));
			tg = vec2(tx.g - tx.r, tz.g - tz.r) / (2.0 * e);
		}
		stir = clamp(t.b, 0.0, 1.0);
		dig = t.r;
		grad = clamp(tg, vec2(-1.6), vec2(1.6));
	}
	// Le sillon choisit la valeur d'ombre ; le grain, ajouté plus bas, ne fait que la nuancer.
	vec2 furrow = grad * clamp(to_sun.y / 0.30, 0.35, 1.0);
	vec3 cut_n = normalize(vec3(broad.x - furrow.x * broad.y, broad.y, broad.z - furrow.y * broad.y));

	// ---- Couleurs de la neige
	vec3 col = pigment(snow_col, br, 0.10);
	float wet = clamp(dot(base_n, melt), 0.0, 1.0) * (1.0 - sn.piste * 0.5);
	float shell = clamp(dot(base_n, crust), 0.0, 1.0) * (1.0 - smoothstep(0.05, 0.25, sn.depth));
	float ice_patch = smoothstep(0.60, 0.72, br.b * 0.35 + big.b * 0.1 + texture(relief_tex, w / 47.0).g * 0.5 + max(shell, sn.scour) * 0.35);
	col = mix(col, ice_col, ice_patch * (0.12 + 0.35 * shell) * (1.0 - sn.piste));
	col *= mix(vec3(1.0), vec3(0.93, 0.945, 0.955), wet);
	// Glacier : la glace affleure sur les bosses et dans les ruptures de pente.
	float serac = smoothstep(0.50, 0.62, surf.a * (0.35 + steep * 1.6 - hollow * 0.35) + (br.r - 0.5) * 0.25);
	col = mix(col, ice_col, serac * 0.75 * (1.0 - sn.piste));
	// Les creux gardent un pigment plus froid, les crêtes sont plus blanches.
	col *= mix(vec3(1.0), vec3(0.90, 0.925, 0.985), clamp(hollow * 0.9 + (0.5 - form.g) * 0.9 * has_maps, 0.0, 1.0));

	// Sous l'eau et la glace (dessinées par water.gd) : simple neige froide.
	col = mix(col, shade_col, lake * 0.10);

	// Sous-bois : sol ombré ; au loin la couleur remplace les arbres.
	float wood = smoothstep(0.12, 0.6, surf.g) * (1.0 - smoothstep(-2.0, 1.0, sdf)) * (1.0 - lake);
	float far_wood = smoothstep(tree_far * 0.7, tree_far, cam_dist);
	col = mix(col, shade_col, wood * 0.20 * smoothstep(0.35, 0.6, br.b));
	vec3 trees = forest_col * mix(0.75, 1.25, br.r);
	col = mix(col, trees, wood * far_wood * smoothstep(0.18, 0.5, surf.g + (br.r - 0.5) * 0.8));

	// ---- Piste damée : passages de machine de 5,2 m, velours, bord net
	float groomed = sn.piste * (1.0 - smoothstep(0.01, 0.07, piste_loose));
	float edge_px = clamp(fwidth(sdf), 0.05, 5.0);
	float on = smoothstep(-0.5 - edge_px, 0.3 + edge_px, sdf + (br.r - 0.5) * 1.3) * (1.0 - det.a);
	col = mix(col, groomed_col, on * 0.9 * (1.0 - smoothstep(0.03, 0.12, piste_loose)));
	if (on > 0.0) {
		// Le cap est arrondi : deux passages de cap différent se recouvrent par une couture, comme en vrai.
		float ang = atan(det.g * 2.0 - 1.0, det.r * 2.0 - 1.0) * 0.5 + (big.b - 0.5) * 0.02;
		ang = round(ang / 0.13090) * 0.13090;
		float across = dot(p, vec2(-sin(ang), cos(ang)));
		float lane = across / 5.2 + hash21(vec2(ang, 3.0)) * 7.0;
		float side = step(0.5, fract(lane * 0.5));
		float seam = 1.0 - smoothstep(0.0, 0.016 + edge_px * 0.05, abs(fract(lane) - 0.5) - 0.484 + 0.016);
		float mid = 1.0 - smoothstep(120.0, 480.0, cam_dist);
		col *= mix(1.0, mix(0.970, 1.008, side), groomed * mid);
		seam = smoothstep(0.482 - edge_px * 0.02, 0.494, abs(fract(lane) - 0.5)) * mid;
		col *= 1.0 - seam * 0.035 * groomed;
		float cord = across * 6.28318 / 0.12;
		float ribs = groomed * (1.0 - stir) * (1.0 - smoothstep(4.0, 15.0, cam_dist)) * (0.65 + 0.35 * side);
		grad += vec2(-sin(ang), cos(ang)) * cos(cord) * mix(0.05, 0.14, smoothstep(0.08, 0.40, to_sun.y)) * ribs;
		col *= 1.0 - ribs * 0.05 * (0.5 - 0.5 * sin(cord));
		// Plaques gelées, étirées par le vent. Même calcul que SnowField._ice_patch() : ce qui brille glisse.
		float ic = smoothstep(0.78, 1.02, texture(relief_tex, w / vec2(230.0, 170.0)).g + glaze * 0.32) * smoothstep(0.05, 0.4, glaze);
		col = mix(col, ice_col, ic * 0.42 * on);
	}
	float rim = smoothstep(1.5 + edge_px, 0.0, abs(sdf + 0.5)) * (1.0 - smoothstep(500.0, 2500.0, cam_dist));
	col = mix(col, shade_col, rim * 0.16 * (1.0 - det.a));

	// Village : neige tassée, un peu plus chaude.
	col = mix(col, vec3(0.80, 0.765, 0.75), det.b * 0.35 * (1.0 - on) * smoothstep(0.3, 0.6, br.b));

	// Trace : neige remuée, plus froide au fond.
	col = mix(col, shade_col * vec3(1.05, 1.18, 1.30), clamp(stir * 0.12 + dig * 2.0, 0.0, 0.50));

	// ---- Grain à moins de 30 m : croûte, petits paquets, cristaux
	if (close > 0.0) {
		float rough = mix(1.0, 0.25, on * (1.0 - stir));
		vec2 gp = p / 2.7;
		float g0 = texture(relief_tex, gp).a;
		vec2 gg = vec2(texture(relief_tex, gp + vec2(0.006, 0.0)).a - g0, texture(relief_tex, gp + vec2(0.0, 0.006)).a - g0);
		vec2 g2 = vec2(texture(relief_tex, gp.yx * 0.31 + vec2(0.004, 0.0)).a, texture(relief_tex, gp.yx * 0.31 + vec2(0.0, 0.004)).a) - texture(relief_tex, gp.yx * 0.31).a;
		vec2 grain = (gg * 0.32 + g2.yx * 0.55) * rough * close * (0.8 + shell + stir * 0.7);
		grad += grain / (1.0 + length(grain) * 2.0);
		col *= 1.0 + (g0 - 0.5) * 0.10 * rough * close;
		col *= 1.0 + (texture(brush_tex, p * 0.9).g - 0.5) * 0.045 * close;
	}

	n = normalize(vec3(n.x - grad.x * n.y, n.y, n.z - grad.y * n.y));

	// Modelé sous le ciel : même à l'ombre, le creux et le bourrelet se lisent.
	vec3 key = normalize(vec3(to_sun.x, 0.55, to_sun.z));
	col *= 1.0 + clamp(dot(n - broad, key) * 0.80, -0.38, 0.14);

	// ---- Roche par-dessus
	if (rock > 0.0) {
		vec3 fn = facet;
		if (cam_dist < 130.0) {  // de près : blocs taillés
			vec2 q = facet_seed(p + base_n.xz * wpos.y * 0.4, 1.9);
			fn.xz += (vec2(hash21(q), hash21(q + 31.7)) - 0.5) * 0.95 * (1.0 - smoothstep(50.0, 130.0, cam_dist));
			fn = normalize(fn);
		}
		col = mix(col, paint_rock(base_n, fn, h1, big, cam_dist), rock);
		n = normalize(mix(n, normalize(mix(base_n, fn, 0.82)), rock));
		broad = normalize(mix(broad, n, rock));
		cut_n = normalize(mix(cut_n, n, rock));
	}
	col *= mix(1.0, mix(0.80, 1.0, smoothstep(0.15, 0.75, form.g)), has_maps);

	// Neige soulevée par le vent : filets qui courent au ras du sol.
	float air = length(wind.xy);
	float veil = smoothstep(7.0, 16.0, air + wind.z * 4.0) * smoothstep(0.02, 0.12, sn.depth + piste_loose) * (1.0 - smoothstep(60.0, 260.0, cam_dist));
	if (veil > 0.0) {
		vec2 wd = wind.xy / max(air, 0.1);
		vec2 q = vec2(dot(p, wind_axis), dot(p, vec2(-wind_axis.y, wind_axis.x)));
		float s1 = texture(relief_tex, vec2(q.x - TIME * air * 0.8, q.y + sin(q.x * 0.05 + TIME * 0.4) * 1.5) / vec2(90.0, 34.0)).g;
		float s2 = texture(relief_tex, vec2(q.x - TIME * air * 1.1, q.y * 1.3) / vec2(47.0, 21.0)).r;
		float s = smoothstep(0.30, 0.75, s1 * 0.8 + s2 * 0.45) * veil * smoothstep(0.5, 1.0, dot(wd, wind_axis) + 0.6);
		col = mix(col, snow_col, s * 0.65);
		n = normalize(mix(n, vec3(0.0, 1.0, 0.0), s * 0.6));
	}

	// Paillettes : un cristal sur deux cents, qui s'allume selon l'angle.
	float spark = 0.0;
	if (cam_dist < 26.0) {
		vec2 sp = p * 21.0;
		vec2 sc = floor(sp);
		float dot_ = 1.0 - smoothstep(0.08, 0.30, length(fract(sp) - 0.5));
		float turn = hash21(mod(sc, 733.0)) + dot(cam_pos, vec3(0.043, 0.02, 0.061));
		spark = step(0.988, fract(turn)) * dot_ * (1.0 - smoothstep(8.0, 26.0, cam_dist)) * (1.0 - wet) * (1.0 - rock) * (1.0 - night_glow);
	}
	g_sun = smoothstep(0.30, 0.62, texture(shade_map, whole).r + (br.r - 0.5) * 0.35);
	g_sun = mix(1.0, g_sun, has_maps);
	// Trois valeurs dans l'ombre aussi : creux profond, cobalt, reflet du ciel.
	float dim = 1.0 - g_sun * smoothstep(0.16, 0.32, dot(broad, to_sun) / max(to_sun.y, 0.13));
	// Pente face au soleil : aucune ombre propre n'y dessine les congères, le lavis prend le relais.
	float facing = smoothstep(1.05, 1.60, dot(slope_n, to_sun) / max(to_sun.y, 0.13)) * (1.0 - rock);
	{
		float tone = 0.5 + dot(broad - slope_n, key) * mix(2.4, 4.2, facing * open) + (roll - 0.5) * mix(0.45, 0.8 + 0.5 * facing, open) + (br.b - 0.5) * 0.30;
		vec3 wash = mix(vec3(0.76, 0.83, 0.95), vec3(1.0), smoothstep(0.38, 0.43, tone));
		wash = mix(wash, vec3(1.16, 1.13, 1.05), smoothstep(0.59, 0.64, tone));
		// Au soleil, le même lavis en plus clair : creux bleutés, dos de congère ivoire.
		vec3 sunny = mix(mix(vec3(0.90, 0.94, 1.0), vec3(0.80, 0.86, 0.99), facing * open), vec3(1.02, 1.01, 1.0), smoothstep(0.30, 0.42, tone));
		sunny = mix(sunny, vec3(1.05, 1.03, 1.0), smoothstep(0.58, 0.66, tone));
		col *= mix(vec3(1.0), mix(sunny, wash, dim), (1.0 - rock) * (1.0 - wood * far_wood));
	}
	g_brush = br.r * 0.7 + br.b * 0.3;
	g_dry = mix(mix(0.05, 0.30, smoothstep(25.0, 400.0, cam_dist)), 0.34, rock);
	g_gain = mix(snow_gain(to_sun.y), vec3(1.0), max(rock, wood * far_wood));
	// Pente face au soleil : on garde de la marge sous le blanc, sinon le bleu sature seul et la neige jaunit.
	g_gain *= mix(vec3(1.0), vec3(0.885, 0.88, 0.935), facing);
	g_broad = normalize((VIEW_MATRIX * vec4(cut_n, 0.0)).xyz);
	g_up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	EMISSION = vec3(spark * 0.55 * g_sun);
	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}

void light() {
	DIFFUSE_LIGHT += massif_light(dot(NORMAL, LIGHT), dot(g_broad, LIGHT), dot(g_up, LIGHT), ATTENUATION * g_sun, LIGHT_COLOR * g_gain, g_brush, g_dry);
}
