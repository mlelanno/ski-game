shader_type spatial;
// Foule : une instance = une personne. Voir world/silhouettes.gd pour les trois poses clés et les teintes.

varying flat vec3 veste;
varying flat vec3 pantalon;
varying flat vec3 casque;
varying flat vec3 ski;

vec3 rvb(float n) {
	return vec3(floor(n / 65536.0), floor(mod(n, 65536.0) / 256.0), mod(n, 256.0)) / 255.0;
}

vec3 court(float n) {
	return vec3(floor(n / 256.0), floor(mod(n, 256.0) / 16.0), mod(n, 16.0)) / 15.0;
}

vec3 lineaire(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

vec3 normale(float n) {
	vec2 f = vec2(floor(n / 4096.0), mod(n, 4096.0)) / 4095.0 * 2.0 - 1.0;
	vec3 r = vec3(f, 1.0 - abs(f.x) - abs(f.y));
	float t = clamp(-r.z, 0.0, 1.0);
	r.xy += mix(vec2(t), vec2(-t), step(vec2(0.0), r.xy));
	return normalize(r);
}

void vertex() {
	float g = clamp(INSTANCE_CUSTOM.w, -1.0, 1.0);
	vec4 cle = g < 0.0 ? CUSTOM0 : CUSTOM1;
	VERTEX = mix(VERTEX, cle.xyz, abs(g));
	NORMAL = normalize(mix(NORMAL, normale(cle.w), abs(g)));
	veste = lineaire(rvb(INSTANCE_CUSTOM.x));
	pantalon = lineaire(rvb(INSTANCE_CUSTOM.y));
	casque = lineaire(court(floor(INSTANCE_CUSTOM.z / 4096.0)));
	ski = lineaire(court(mod(INSTANCE_CUSTOM.z, 4096.0)));
}

void fragment() {
	int s = int(COLOR.r * 32.0);
	float repos = COLOR.b * 2.0;
	vec3 c = vec3(0.02);
	float r = 0.75;
	if (s == 0) {
		c = mix(veste, pantalon, 0.75 * step(1.262, repos) * step(0.5, fract(dot(veste, vec3(7.3, 3.1, 5.7)))));
	} else if (s == 1) {
		c = veste * 0.35;
	} else if (s == 2 || s == 3) {
		c = pantalon;
	} else if (s == 4 || s == 24) {
		c = casque;
		r = s == 4 ? 0.38 : 0.95;
	} else if (s == 6) {
		c = vec3(0.30, 0.13, 0.03);
		r = 0.12;
	} else if (s == 7) {
		c = vec3(0.64, 0.35, 0.24);
	} else if (s == 10) {
		c = ski;
		r = 0.3;
	} else if (s == 14) {
		c = casque * 0.5;
	}
	float ombre = pow(clamp(COLOR.g, 0.0, 1.0), 0.4545) * 1.5;
	ALBEDO = c * mix(1.0, ombre, 0.7);
	ROUGHNESS = r;
	SPECULAR = 0.35;
	AO = clamp(0.25 + 0.8 * COLOR.a, 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.25;
}
