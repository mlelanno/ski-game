shader_type spatial;
render_mode world_vertex_coords, cull_back;
// Terrain CDLOD : chaque instance est une dalle de 16 x 16 carrés, étirée selon son niveau.
// Le relief réel ne bouge pas ; la neige et les crêtes rocheuses ajoutent un mètre au plus, près de la caméra.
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
uniform sampler2D neige_grain : filter_linear_mipmap_anisotropic, repeat_enable;  // 2 m : RG = normale, B = clarté
uniform float has_maps = 0.0;
uniform vec3 cam_pos;
uniform float cam_agl = 5.0;
uniform float base_patch = 32.0;
uniform float base_range = 200.0;
uniform float tree_far = 5000.0;
uniform float detail = 1.0;            // 0 = qualité basse, 1 = tout le détail
uniform vec3 groomed_col : source_color = vec3(0.945, 0.965, 0.965);
uniform vec3 ice_col : source_color = vec3(0.62, 0.80, 0.90);

varying vec3 wpos;
varying float cam_dist;
varying float g_sun;     // 0 à l'ombre d'une montagne lointaine
varying float g_snow;    // 1 neige, 0 roche ou forêt
varying float g_gloss;   // reflet vu de face
varying vec3 g_spark;    // orientation d'un cristal (vue)
varying float g_glint;   // force de son éclat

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
	// Lu dans le relief et non dans form_map, trop large : la glisse fait le même calcul.
	vec2 uv = grid_uv(p);
	vec2 e = 40.0 / cell / vec2(textureSize(height_map, 0));
	float ring = textureLod(height_lin, uv + vec2(e.x, 0.0), 0.0).r + textureLod(height_lin, uv - vec2(e.x, 0.0), 0.0).r
		+ textureLod(height_lin, uv + vec2(0.0, e.y), 0.0).r + textureLod(height_lin, uv - vec2(0.0, e.y), 0.0).r;
	return clamp((ring * 0.25 - textureLod(height_lin, uv, 0.0).r) / 5.0, -1.0, 1.0);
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
	// La vraie normale : Godot s'en sert pour écarter l'ombre de la surface qui la reçoit.
	vec2 uv = grid_uv(xz);
	vec3 n = normal_lin(uv, 1.0);
	float fade = 1.0 - smoothstep(90.0, 170.0, d);
	float ridges = 1.0 - smoothstep(240.0, 460.0, d);   // les crêtes se voient de plus loin que les congères
	if (ridges > 0.0) {
		Snow s = snow_at(xz, uv, n);
		float rock = ridge_height(xz, s);
		float h = rock * ridges;
		if (fade > 0.0) {
			h += (snow_height(xz, s) - rock) * fade;
		}
		if (d < 24.0) {
			// Seules les traces profondes changent la forme ; les sillons fins vivent dans la normale.
			// Moyenne sur toute la maille : un bourrelet plus fin qu'elle donnerait une crête en dents de scie.
			vec4 t = vec4(0.0);
			float wide = max(size, 0.0625) * (1.0 + m) * 0.75;
			for (int i = 0; i < 16; i++) {
				t += tracks_at(track_near, track_near_rect, xz + (vec2(float(i & 3), float(i >> 2)) - 1.5) * wide) * 0.0625;
			}
			t.rg *= smoothstep(vec2(0.02, 0.015), vec2(0.07, 0.05), t.rg) * (1.0 - smoothstep(12.0, 24.0, d));
			h = max(h - t.r, min(h, 0.0)) + t.g;
		}
		y += h;
	}
	VERTEX = vec3(xz.x, y, xz.y);
	NORMAL = n;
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

// Une carte de traces au point p : creux, bourrelet, neige remuée, et pente dans `slope`.
// L'écart de mesure couvre au moins un point de la carte et l'empreinte du pixel.
vec4 track_slope(sampler2D tex, vec3 rect, vec2 p, float seen, out vec2 slope) {
	float e = max(rect.z / float(textureSize(tex, 0).x), seen * 0.7);
	vec4 a = tracks_at(tex, rect, p + vec2(e, 0.0));
	vec4 b = tracks_at(tex, rect, p - vec2(e, 0.0));
	vec4 c = tracks_at(tex, rect, p + vec2(0.0, e));
	vec4 d = tracks_at(tex, rect, p - vec2(0.0, e));
	slope = vec2(a.g - a.r - b.g + b.r, c.g - c.r - d.g + d.r) / (2.0 * e);
	return (a + b + c + d) * 0.125 + tracks_at(tex, rect, p) * 0.5;
}

float in_rect(vec3 rect, vec2 p) {
	return 1.0 - smoothstep(rect.z * 0.40, rect.z * 0.46, max(abs(p.x - rect.x), abs(p.y - rect.y)));
}

void fragment() {
	vec3 fx = dFdx(wpos);   // empreinte du pixel, avant toute branche
	vec3 fz = dFdy(wpos);
	vec2 p = wpos.xz;
	if (water_hole(p) || abs(p.x) > half_size.x || abs(p.y) > half_size.y) {
		discard;
	}
	vec2 uv = grid_uv(p);
	vec3 base_n = normal_lin(uv, clamp(cam_dist / 420.0, 1.0, 4.0));
	vec4 surf = texture(surface_map, uv);
	vec4 det = texture(detail_map, uv);
	vec2 whole = (p + half_size) / (2.0 * half_size);
	vec4 form = texture(form_map, whole);
	float hollow = hollow_at(p);
	float sdf = (surf.r - 0.5) * 64.0;
	float lake = smoothstep(0.42, 0.55, surf.b);
	float steep = 1.0 - base_n.y;
	vec4 crest = texture(cretes_tex, p / ROCK_TILE);
	vec4 wide = texture(cretes_tex, p.yx / 1270.0);
	float spot = texture(cretes_tex, p.yx / 23.0).g;   // bords irréguliers
	vec2 w = wind_uv(p);
	Snow sn = snow_state(base_n, hollow, surf.g, sdf, det.a, det.b, surf.b);
	float open = (1.0 - sn.piste) * (1.0 - surf.g * 0.8) * (1.0 - lake * 0.85);

	// ---- Surface de la neige : vraie pente du micro-relief
	vec2 grad = crest.ba * sn.ridge / ROCK_TILE;
	float near = 1.0 - smoothstep(70.0, 190.0, cam_dist);
	if (near > 0.0) {
		float e = max(cam_dist * 0.0016, 0.10);
		float h0 = snow_height_seen(p, sn, fx.xz, fz.xz);
		grad += vec2(snow_height_seen(p + vec2(e, 0.0), sn, fx.xz, fz.xz) - h0, snow_height_seen(p + vec2(0.0, e), sn, fx.xz, fz.xz) - h0) / e * near;
	}
	// Longues ondulations de vent, visibles jusqu'à l'autre versant, et arêtes de haute montagne.
	float roll = texture(relief_tex, w / 330.0).r;
	vec2 rg = vec2(texture(relief_tex, (w + vec2(2.5, 0.0)) / 330.0).r - roll, texture(relief_tex, (w + vec2(0.0, 2.5)) / 330.0).r - roll) / 2.5;
	rg = vec2(rg.x * wind_axis.x - rg.y * wind_axis.y, rg.x * wind_axis.y + rg.y * wind_axis.x);
	grad += rg * (1.8 + smoothstep(0.0, 0.35, length(drift))) * open;
	grad += wide.ab / 1270.0 * mix(2.0, 16.0, smoothstep(0.06, 0.30, steep)) * open;
	vec3 n = normalize(vec3(base_n.x - grad.x * base_n.y, base_n.y, base_n.z - grad.y * base_n.y));
	grad = vec2(0.0);

	// ---- Traces : la carte la plus fine que le pixel peut encore distinguer
	float stir = 0.0;
	float dig = 0.0;
	float seen = sqrt(max(length(fx.xz), 1e-4) * max(length(fz.xz), 1e-4));
	if (cam_dist < 230.0) {
		float a = in_rect(track_near_rect, p) * (1.0 - smoothstep(0.035, 0.08, seen));
		float b = (1.0 - a) * in_rect(track_mid_rect, p) * (1.0 - smoothstep(0.12, 0.30, seen));
		float c = (1.0 - a - b) * (1.0 - smoothstep(150.0, 225.0, cam_dist));
		vec4 t = vec4(0.0);
		vec2 slope;
		if (a > 0.0) {
			t += track_slope(track_near, track_near_rect, p, seen, slope) * a;
			grad += slope * a;
		}
		if (b > 0.0) {
			t += track_slope(track_mid, track_mid_rect, p, seen, slope) * b;
			grad += slope * b;
		}
		if (c > 0.0) {
			t += track_slope(track_far, track_far_rect, p, seen, slope) * c;
			grad += slope * c;
		}
		stir = clamp(t.b, 0.0, 1.0);
		dig = t.r;
		grad /= 1.0 + length(grad) * 0.45;
	}

	// ---- Couleurs de la neige
	vec3 col = mix(snow_col, vec3(0.90, 0.94, 0.98), 0.75) * (0.84 + (roll - 0.5) * 0.05 + (wide.g - 0.5) * 0.04);
	float wet = clamp(dot(base_n, melt), 0.0, 1.0) * (1.0 - sn.piste * 0.5);
	float shell = clamp(dot(base_n, crust), 0.0, 1.0) * (1.0 - smoothstep(0.05, 0.25, sn.depth));
	float ice = smoothstep(0.52, 0.72, spot * 0.35 + texture(relief_tex, w / 47.0).g * 0.5 + max(shell, sn.scour) * 0.35) * (0.15 + 0.45 * shell);
	col *= mix(vec3(1.0), vec3(0.93, 0.945, 0.955), wet);
	// Glacier : la glace affleure sur les bosses et dans les ruptures de pente.
	ice = max(ice, smoothstep(0.46, 0.64, surf.a * (0.35 + steep * 1.6 - hollow * 0.35) + (spot - 0.5) * 0.25 + (crest.r - 0.42) * 0.35) * 0.5) * (1.0 - sn.piste);
	col = mix(col, ice_col * 0.85, lake * 0.08);   // sous l'eau et la glace, dessinées par water.gd

	// Sous-bois : aiguilles et brindilles ; au loin la couleur remplace les arbres.
	float wood = smoothstep(0.12, 0.6, surf.g) * (1.0 - smoothstep(-2.0, 1.0, sdf)) * (1.0 - lake);
	float far_wood = wood * smoothstep(tree_far * 0.7, tree_far, cam_dist) * smoothstep(0.18, 0.5, surf.g + (crest.g - 0.5) * 0.8);
	col *= 1.0 - wood * 0.14 * smoothstep(0.35, 0.8, spot);

	// ---- Piste damée : passages de machine de 5,2 m, velours, bord net
	float groomed = sn.piste * (1.0 - smoothstep(0.01, 0.07, piste_loose));
	float edge_px = clamp(fwidth(sdf), 0.05, 5.0);
	float on = smoothstep(-0.5 - edge_px, 0.3 + edge_px, sdf + (spot - 0.5) * 1.3) * (1.0 - det.a);
	col = mix(col, groomed_col * 0.83, on * 0.7 * (1.0 - smoothstep(0.03, 0.12, piste_loose)));
	if (on > 0.0) {
		// Le cap est arrondi : deux passages de cap différent se recouvrent par une couture, comme en vrai.
		float ang = atan(det.g * 2.0 - 1.0, det.r * 2.0 - 1.0 + 1e-5) * 0.5 + (wide.g - 0.5) * 0.02;
		ang = round(ang / 0.13090) * 0.13090;
		float across = dot(p, vec2(-sin(ang), cos(ang)));
		float lane = across / 5.2 + hash21(vec2(ang, 3.0)) * 7.0;
		float side = step(0.5, fract(lane * 0.5));
		float mid = 1.0 - smoothstep(120.0, 480.0, cam_dist);
		col *= mix(1.0, mix(0.965, 1.0, side), groomed * mid);
		float seam = smoothstep(0.482 - edge_px * 0.02, 0.494, abs(fract(lane) - 0.5)) * mid;
		col *= 1.0 - seam * 0.05 * groomed * (1.0 - stir);
		float cord = across * 6.28318 / 0.12;
		float ribs = groomed * (1.0 - stir) * (1.0 - smoothstep(0.012, 0.04, seen)) * (0.65 + 0.35 * side);
		grad += vec2(-sin(ang), cos(ang)) * cos(cord) * 0.24 * ribs;
		col *= 1.0 - ribs * 0.07 * (0.5 - 0.5 * sin(cord));
		// Plaques gelées, étirées par le vent. Même calcul que SnowField._ice_patch() : ce qui brille glisse.
		float patch_ = smoothstep(0.78, 1.02, texture(relief_tex, w / vec2(230.0, 170.0)).g + glaze * 0.32) * smoothstep(0.05, 0.4, glaze);
		ice = max(ice, patch_ * 0.6 * on);
	}
	ice *= 1.0 - stir * 0.7;
	// Glace vive bleutée au glacier ; plaque de piste grise, à peine teintée.
	col = mix(col, mix(ice_col * 0.88, vec3(0.70, 0.745, 0.775), on), ice);
	float rough = mix(0.80, 0.30, ice);
	float gloss = mix(0.02, 0.05, ice);

	// Village : neige tassée, salie.
	col = mix(col, vec3(0.66, 0.65, 0.64), det.b * 0.40 * (1.0 - on) * smoothstep(0.3, 0.75, spot));

	// Trace : neige retournée, fond plus sombre parce que ses bords lui cachent le ciel.
	col *= 1.0 - clamp(dig * 1.6, 0.0, 0.32) - stir * 0.025;

	// ---- Grain à moins de 34 m : croûte, petits paquets
	float close = (1.0 - smoothstep(9.0, 34.0, cam_dist)) * detail;
	if (close > 0.0) {
		float amount = mix(1.0, 0.30, on * (1.0 - stir)) * close;
		vec4 g0 = texture(neige_grain, p / 2.1);
		vec4 g1 = texture(neige_grain, p.yx / 0.63 + 0.4);
		grad -= ((g0.rg * 2.0 - 1.0) * 0.55 + (g1.gr * 2.0 - 1.0) * mix(0.30, 0.65, stir)) * amount;
		col *= 1.0 + ((g0.b - 0.5) * 0.35 + (texture(relief_tex, p / 2.7).a - 0.5) * 0.07) * amount;
	}
	n = normalize(vec3(n.x - grad.x * n.y, n.y, n.z - grad.y * n.y));

	// ---- Roche ou neige : même décision que SnowField.rock_at(), bord dessiné par la pierre elle-même
	float rock = 0.0;
	if (steep > 0.12) {
		float need = rock_need(base_n, hollow, crest, wide);
		float blur = clamp(cam_dist / 9000.0, 0.0, 0.05);
		float bare = (1.0 - max(smoothstep(-5.0, -1.0, sdf), smoothstep(0.35, 0.6, det.a))) * (1.0 - lake) * (1.0 - smoothstep(0.02, 0.2, det.b));
		if (bare > 0.0 && steep > need - 0.10) {
			Rock r = rock_at(wpos, fx, fz, normalize(mix(base_n, n, min(sn.ridge, 1.0))), cam_dist, wide.g * 0.6 + crest.g * 0.4, 134.0);
			rock = smoothstep(need - 0.035 - blur, need + 0.035 + blur, steep + (r.tall - 0.5) * 0.10) * bare;
			// La neige tient sur les replats et dans les fissures. De loin, la normale filtrée perd
			// ses petites vires ; la hauteur garde son contraste et prend le relais.
			float hold = r.n.y + (0.45 - r.tall) * mix(0.22, 0.60, smoothstep(60.0, 500.0, cam_dist)) + (loose - 0.3) * 0.30 + hollow * 0.10 + (spot - 0.5) * 0.12;
			rock *= 1.0 - smoothstep(0.66 - blur, 0.76 + blur, hold);
			r.col = mix(r.col, vec3(0.80, 0.84, 0.90), smoothstep(0.45, 0.80, hold) * 0.30);   // givre
			col = mix(col, r.col, rock);
			n = normalize(mix(n, r.n, rock));
			rough = mix(rough, 0.85, rock);
			gloss = mix(gloss, 0.03, rock);
		}
	}
	col = mix(col, forest_col * mix(0.55, 1.05, crest.g), far_wood);
	n = normalize(mix(n, normalize(base_n + vec3(crest.b, 0.0, crest.a) * 0.03), far_wood));

	// Neige soulevée par le vent : filets qui courent au ras du sol.
	float air = length(wind.xy);
	float veil = smoothstep(7.0, 16.0, air + wind.z * 4.0) * smoothstep(0.02, 0.12, sn.depth + piste_loose) * (1.0 - smoothstep(60.0, 260.0, cam_dist));
	if (veil > 0.0) {
		vec2 wd = wind.xy / max(air, 0.1);
		float s1 = texture(relief_tex, vec2(w.x - TIME * air * 0.8, w.y + sin(w.x * 0.05 + TIME * 0.4) * 1.5) / vec2(90.0, 34.0)).g;
		float s2 = texture(relief_tex, vec2(w.x - TIME * air * 1.1, w.y * 1.3) / vec2(47.0, 21.0)).r;
		float s = smoothstep(0.30, 0.75, s1 * 0.8 + s2 * 0.45) * veil * smoothstep(0.5, 1.0, dot(wd, wind_axis) + 0.6);
		col = mix(col, vec3(0.93, 0.95, 0.97), s * 0.6);
		n = normalize(mix(n, vec3(0.0, 1.0, 0.0), s * 0.6));
	}

	g_sun = mix(1.0, smoothstep(0.22, 0.78, texture(shade_map, whole).r), has_maps);
	g_snow = (1.0 - rock) * (1.0 - far_wood);
	g_gloss = gloss * (1.0 - far_wood);

	// Paillettes : chaque cristal a sa propre orientation et ne s'allume que si elle renvoie le soleil.
	// Leur taille suit la distance : un éclat reste un point à l'écran.
	g_glint = 0.0;
	g_spark = vec3(0.0, 0.0, 1.0);
	if (cam_dist < 40.0 && detail > 0.0) {
		float lv = log2(max(cam_dist, 1.0) * 0.0045);
		vec2 q = p / exp2(floor(lv));
		vec2 id = mod(floor(q), 719.0);
		vec2 h = vec2(hash21(id), hash21(id + 37.3)) * 2.0 - 1.0;
		float point = 1.0 - smoothstep(0.10, 0.34, length(fract(q) - 0.5 - h * 0.15));
		g_spark = normalize((VIEW_MATRIX * vec4(normalize(n + vec3(h.x, 0.0, h.y) * 0.9), 0.0)).xyz);
		g_glint = point * sin(fract(lv) * PI) * (1.0 - smoothstep(20.0, 40.0, cam_dist)) * (1.0 - wet) * g_snow * (1.0 - stir * 0.6) * (1.0 - 0.5 * on);
	}
	ALBEDO = clamp(col, vec3(0.0), vec3(0.94));
	ROUGHNESS = rough;
	SPECULAR = g_gloss * 6.0;
	AO = mix(1.0, mix(0.55, 1.0, smoothstep(0.10, 0.80, form.g)), has_maps);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}

void light() {
	vec3 c = LUM_RECUE * (LIGHT_IS_DIRECTIONAL ? g_sun : 1.0);   // une lampe éclaire aussi à l'ombre des montagnes
	float ndl = dot(NORMAL, LIGHT);
	vec3 stone = massif_light(ndl, ndl, 1.0, OMBRE_NETTE, c, 0.5, 0.0);
	DIFFUSE_LIGHT += mix(stone, snow_glow(ndl, max(-dot(VIEW, LIGHT), 0.0), OMBRE_NETTE, c), g_snow);
	float shine = sheen(NORMAL, LIGHT, VIEW, ROUGHNESS, g_gloss);
	if (g_glint > 0.0) {
		shine += g_glint * smoothstep(0.9975, 0.9995, dot(g_spark, normalize(LIGHT + VIEW))) * 1.6;
	}
	SPECULAR_LIGHT += c * OMBRE_NETTE * shine;
}
