shader_type spatial;
render_mode specular_disabled, cull_disabled;
// Neige d'avalanche : plaques, blocs, cassure et dépôt. COLOR : teinte ; UV.y : hauteur qui se dresse avec `monte`.
uniform float monte = 1.0;
uniform float grain = 0.0;     // 1 = surface chaotique du dépôt
varying vec3 v_monde;

void vertex() {
	VERTEX.y += UV.y * monte;
	v_monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hasard(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hasard(i), hasard(i + vec2(1.0, 0.0)), f.x), mix(hasard(i + vec2(0.0, 1.0)), hasard(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float t = bruit(v_monde.xz * 1.7) * 0.6 + bruit(v_monde.zx * 4.3) * 0.4;
	// Bord du dépôt : la neige s'effiloche au lieu de finir en feuille.
	if (grain > 0.0 && UV.x < 0.45 * bruit(v_monde.xz * 2.6) - 0.02) {
		discard;
	}
	ALBEDO = COLOR.rgb * (1.0 - grain * 0.13 * smoothstep(0.35, 0.75, t));
	if (grain > 0.0) {
		// Bosses : la pente du bruit incline la normale.
		vec3 bosse = vec3(bruit(v_monde.xz * 1.7 + vec2(0.3, 0.0)) - bruit(v_monde.xz * 1.7), 0.0, bruit(v_monde.xz * 1.7 + vec2(0.0, 0.3)) - bruit(v_monde.xz * 1.7));
		NORMAL = normalize(NORMAL - (VIEW_MATRIX * vec4(bosse, 0.0)).xyz * 1.1 * grain * UV.x);
	}
	ROUGHNESS = 1.0;
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * smoothstep(0.08, 0.92, ATTENUATION) * mix(max(dot(NORMAL, LIGHT), 0.0), 0.7, 0.18) / PI;
}
