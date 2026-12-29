// Surface de la neige au-dessus du relief réel, en mètres. Même calcul que SnowField.relief_at().
// À inclure après height.gdshaderinc et gouache.gdshaderinc.

// Formes répétables : R = vagues de vent, G = sastrugi, B = bosses, A = grain (outils/neige.py).
uniform sampler2D relief_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 wind_axis = vec2(1.0, 0.0);   // vent dominant : oriente vagues et sastrugi
uniform float loose = 0.3;                 // neige meuble hors piste (m)
uniform float piste_loose = 0.0;           // neige tombée depuis le dernier damage (m)
uniform vec2 drift = vec2(0.0);            // neige transportée (m), dans le sens du vent
uniform vec3 crust = vec3(0.0);            // regel : direction du soleil x intensité
uniform vec3 melt = vec3(0.0);             // chaleur reçue du soleil
uniform float glaze = 0.0;                 // glaçage des pistes 0..1

// Traces : R = creux (m), G = bourrelet (m), B = neige remuée 0..1.
uniform sampler2D track_near : filter_linear, repeat_disable;
uniform sampler2D track_far : filter_linear, repeat_disable;
uniform vec3 track_near_rect = vec3(0.0, 0.0, 1.0);  // centre x, z et côté (m)
uniform vec3 track_far_rect = vec3(0.0, 0.0, 1.0);

// Poids des formes en un point : variables lentes, calculées une fois par sommet ou par pixel.
struct Snow {
	float piste;   // 0 hors piste, 1 damé
	float level;   // épaisseur de neige meuble visible (m)
	float depth;   // neige meuble (m)
	float blades;  // sastrugi (m)
	float bumps;   // bosses (m)
	float powder;  // neige fraîche sur le damage (m)
	float scour;   // surface décapée par le vent 0..1
};

vec2 wind_uv(vec2 p) {
	return vec2(dot(p, wind_axis), dot(p, vec2(-wind_axis.y, wind_axis.x)));
}

// water : canal B de la carte de surface. n : normale du relief ; hollow : -1 crête .. +1 creux ; wood : forêt 0..1 ; sdf : bord de piste (m).
Snow snow_state(vec3 n, float hollow, float wood, float sdf, float mogul, float built, float water) {
	Snow s;
	float lake = smoothstep(0.42, 0.50, water);
	float open = 1.0 - wood * 0.85;
	float moved = (dot(n.xz, drift) * 1.6 + hollow * length(drift) * 0.7) * open;
	float hold = 1.0 - smoothstep(0.22, 0.42, 1.0 - n.y);  // le raide se purge
	s.depth = clamp(loose + moved, 0.0, 1.2) * hold * (1.0 - lake);
	s.scour = clamp(-moved * 5.0 + length(drift) * 0.7 - 0.05, 0.0, 1.0) * open;
	s.piste = smoothstep(-1.4, 0.6, sdf) * (1.0 - mogul);
	float mog = smoothstep(-1.4, 2.0, sdf) * mogul;
	s.level = s.depth * 0.36 / (0.55 + s.depth) * (1.0 - s.piste) * (1.0 - built * 0.8) * (1.0 - mog);
	s.level += 0.08 * smoothstep(0.05, 0.38, water) * (1.0 - lake) * (1.0 - s.piste);  // tranche de la berge
	s.blades = s.scour * 0.13 * hold * (1.0 - s.piste) * (1.0 - mog) * (1.0 - built) * (1.0 - lake);
	s.bumps = mog * hold * (0.10 + 0.30 * smoothstep(0.015, 0.07, 1.0 - n.y));
	s.powder = min(piste_loose, 0.4) * 0.5 * s.piste;
	return s;
}

float snow_height(vec2 p, Snow s) {
	vec2 w = wind_uv(p);
	float h = 0.0;
	if (s.level > 0.001) {
		h += s.level * (0.45 + 1.1 * textureLod(relief_tex, w / 61.0, 0.0).r);
	}
	if (s.powder > 0.001) {
		h += s.powder * (0.6 + 0.8 * textureLod(relief_tex, w / 23.0, 0.0).r);
	}
	if (s.blades > 0.001) {
		h += s.blades * textureLod(relief_tex, w / 19.0, 0.0).g;
	}
	if (s.bumps > 0.001) {
		h += s.bumps * textureLod(relief_tex, p / 37.0, 0.0).b;
	}
	return h;
}

vec4 tracks_at(sampler2D tex, vec3 rect, vec2 p) {
	vec2 uv = (p - rect.xy) / rect.z + 0.5;
	vec2 inside = smoothstep(vec2(0.5), vec2(0.47), abs(uv - 0.5));
	return textureLod(tex, uv, 0.0) * inside.x * inside.y;
}
