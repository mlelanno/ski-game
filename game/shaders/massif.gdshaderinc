// Matière des montagnes, commune au terrain et à l'horizon : roche projetée sur trois faces, lumière.
// À inclure après height.gdshaderinc et gouache.gdshaderinc.

uniform vec3 rock_a : source_color = vec3(0.42, 0.36, 0.40);
uniform vec3 rock_b : source_color = vec3(0.62, 0.52, 0.50);
uniform vec3 snow_col : source_color = vec3(1.0, 0.973, 0.918);
uniform vec3 forest_col : source_color = vec3(0.12, 0.29, 0.28);

// outils/roche.py : RG = normale, B = clarté (0,5 en moyenne), A = hauteur.
uniform sampler2D roche_paroi : filter_linear_mipmap_anisotropic, repeat_enable;   // 20 m
uniform sampler2D roche_grain : filter_linear_mipmap_anisotropic, repeat_enable;   // 2,7 m

// `gx` et `gz` sont dFdx et dFdy de la position, calculés hors de toute branche.

// Part de chaque face dans la projection.
vec3 faces(vec3 n) {
	vec3 w = max(abs(n) - 0.18, 0.0);
	w *= w;
	return w / (w.x + w.y + w.z);
}

// Rend le décalage de normale (monde) dans rgb et (clarté x 2) dans a ; `tall` reçoit la hauteur.
vec4 rock_layer(sampler2D tex, vec3 p, vec3 gx, vec3 gz, vec3 w, float tile, inout float tall) {
	vec4 sum = vec4(0.0);
	float h = 0.0;
	float k = 1.0 / tile;
	if (w.x > 0.02) {
		vec4 t = textureGrad(tex, vec2(p.z, -p.y) * k + 0.37, vec2(gx.z, -gx.y) * k, vec2(gz.z, -gz.y) * k);
		vec2 d = t.rg * 2.0 - 1.0;
		sum += w.x * vec4(0.0, -d.y, d.x, t.b * 2.0);
		h += w.x * t.a;
	}
	if (w.y > 0.02) {
		vec4 t = textureGrad(tex, p.xz * k, gx.xz * k, gz.xz * k);
		vec2 d = t.rg * 2.0 - 1.0;
		sum += w.y * vec4(d.x, 0.0, d.y, t.b * 2.0);
		h += w.y * t.a;
	}
	if (w.z > 0.02) {
		vec4 t = textureGrad(tex, vec2(p.x, -p.y) * k + 0.71, vec2(gx.x, -gx.y) * k, vec2(gz.x, -gz.y) * k);
		vec2 d = t.rg * 2.0 - 1.0;
		sum += w.z * vec4(d.x, -d.y, 0.0, t.b * 2.0);
		h += w.z * t.a;
	}
	tall = h / max(w.x + w.y + w.z, 0.01);
	return sum;
}

struct Rock {
	vec3 n;       // normale (monde)
	vec3 col;
	float tall;   // 0 = fissure, 1 = saillie
};

// Roche complète : la même paroi lue à trois échelles, bancs horizontaux, fissures sombres.
// `spots` : grande tache 0..1 propre au lieu ; `big` : largeur du plus grand motif (m).
Rock rock_at(vec3 p, vec3 gx, vec3 gz, vec3 n, float dist, float spots, float big) {
	Rock r;
	vec3 w = faces(n);
	float tall = 0.5;
	float far_tall = 0.5;
	// Le plus grand motif est lu de travers : ses répétitions ne s'alignent pas avec les autres.
	vec4 c = rock_layer(roche_paroi, p.zyx, gx.zyx, gz.zyx, w.zyx, big, far_tall);
	vec3 push = c.bgr * mix(0.9, 1.5, smoothstep(80.0, 900.0, dist));
	float lum = mix(1.0, c.a, mix(0.65, 1.3, smoothstep(80.0, 900.0, dist)));
	tall = far_tall;
	// De très loin, un motif plus large encore remplace les fissures : une paroi n'est pas un papier peint.
	float vast = smoothstep(big * 1.2, big * 5.0, dist);
	if (vast > 0.0) {
		float t = 0.5;
		vec4 v = rock_layer(roche_paroi, p.zyx + 311.0, gx.zyx, gz.zyx, w.zyx, big * 5.3, t);
		push = push * mix(1.0, 0.55, vast) + v.bgr * 1.3 * vast;
		lum *= mix(1.0, v.a, 0.7 * vast);
		tall = mix(tall, t, 0.45 * vast);
	}
	float near = 1.0 - smoothstep(big * 0.7, big * 3.2, dist);
	if (near > 0.0) {
		float t = 0.5;
		vec4 b = rock_layer(roche_paroi, p, gx, gz, w, big / 6.7, t);
		push += b.rgb * 1.5 * near;
		lum *= mix(1.0, b.a, 0.85 * near);
		tall = mix(tall, t, 0.65 * near);
	}
	float close = 1.0 - smoothstep(14.0, 60.0, dist);
	if (close > 0.0) {
		float t = 0.5;
		vec4 g = rock_layer(roche_grain, p, gx, gz, w, 2.7, t);
		push += g.rgb * 0.9 * close;
		lum *= mix(1.0, g.a, 0.8 * close);
		tall = mix(tall, t, 0.35 * close);
	}
	// Bancs : épaisseurs irrégulières, à peine inclinés, décalés d'un versant à l'autre.
	float level = p.y + dot(p.xz, vec2(0.10, -0.06)) + spots * 34.0;
	float beds = textureGrad(roche_paroi, vec2(0.13, level / 95.0), vec2(0.0, gx.y / 95.0), vec2(0.0, gz.y / 95.0)).a * 0.6
			+ textureGrad(roche_paroi, vec2(0.61, level / 270.0), vec2(0.0, gx.y / 270.0), vec2(0.0, gz.y / 270.0)).a * 0.4;
	r.col = mix(rock_a, rock_b, clamp(0.45 + (beds - 0.55) * 1.3 + (spots - 0.5) * 0.7, 0.0, 1.0)) * lum;
	r.col *= mix(0.62, 1.0, smoothstep(0.05, 0.45, tall));
	r.n = normalize(n + push);
	r.tall = tall;
	return r;
}

// La quantité de lumière vient du ciel et de l'exposition : plus rien à retenir ici.
vec3 snow_gain(float sun_y) {
	return vec3(1.0);
}

// Lumière physique, même signature qu'avant (l'eau s'en sert aussi).
vec3 massif_light(float ndl, float broad, float flat_, float att, vec3 light_col, float brush, float dry) {
	return light_col * max(ndl, 0.0) * shadow_edge(att) / PI;
}

// Neige : la lumière entre dans les premiers centimètres et ressort à côté, plus bleue. Le passage
// à l'ombre est doux, et une crête à contre-jour s'éclaire.
vec3 snow_glow(float ndl, float against, float att, vec3 light_col) {
	float lit = shadow_edge(att);
	float wrap = max((ndl + 0.16) / 1.16, 0.0);
	float rim = against * against * (1.0 - smoothstep(0.0, 0.5, abs(ndl)));
	return light_col * lit * (mix(max(ndl, 0.0), wrap, 0.7) * mix(vec3(0.93, 0.97, 1.0), vec3(1.0), smoothstep(0.0, 0.35, ndl)) + rim * vec3(0.05, 0.08, 0.11)) / PI;
}

// Éclat d'une surface plus ou moins lisse (GGX), pour la glace et la neige damée.
float sheen(vec3 n, vec3 l, vec3 v, float rough, float f0) {
	vec3 h = normalize(l + v);
	float a = rough * rough;
	float nh = max(dot(n, h), 0.0);
	float d = a / (PI * pow(nh * nh * (a * a - 1.0) + 1.0, 2.0)) * a;
	float f = f0 + (1.0 - f0) * pow(1.0 - clamp(dot(l, h), 0.0, 1.0), 5.0);
	return d * f * 0.25 * max(dot(n, l), 0.0) / max(mix(max(dot(n, l), 0.0) * max(dot(n, v), 0.0), 1.0, a * 0.5), 0.05);
}
