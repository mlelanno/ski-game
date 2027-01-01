shader_type spatial;
render_mode cull_disabled;
// Voiture : couleur de sommet ; l'alpha du sommet dit la matière (1 laque, 0,75 chrome, 0,5 plastique).
// Le ciel et la neige se devinent dans la laque : c'est ce qui la garde bleue à l'ombre.
#include "res://shaders/gouache.gdshaderinc"
uniform vec3 lueur = vec3(0.0);      // feux allumés
varying float laque;
varying float chrome;

void vertex() {
	laque = step(0.9, COLOR.a);
	chrome = step(0.6, COLOR.a) * (1.0 - laque);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	if (!FRONT_FACING) {      // garnitures : l'intérieur de la tôle
		ALBEDO = vec3(0.022, 0.023, 0.028);
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
	} else {
		float f = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
		vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz;
		vec3 ciel = mix(vec3(0.50, 0.56, 0.64), vec3(0.10, 0.24, 0.62), smoothstep(-0.02, 0.55, r.y));
		ciel = mix(vec3(0.16, 0.21, 0.36), ciel, smoothstep(-0.12, 0.04, r.y));
		float part = laque * (0.03 + 0.30 * f) + chrome * 0.45;
		ALBEDO = mix(COLOR.rgb, ciel, part);
		ROUGHNESS = mix(0.85, 0.22, max(laque, chrome));
		SPECULAR = 0.22 * laque + 0.5 * chrome;
	}
	EMISSION = lueur * COLOR.rgb;
}

void light() {
	DIFFUSE_LIGHT += gouache_light(dot(NORMAL, LIGHT), OMBRE_NETTE, LUM_RECUE, 0.5);
	SPECULAR_LIGHT += gouache_specular(NORMAL, LIGHT, VIEW, ROUGHNESS, 0.02 + 0.06 * laque + 0.5 * chrome, OMBRE_NETTE, LUM_RECUE);
}
