shader_type spatial;
// Public du stade : une instance = une personne. UV.x : bras (-1 gauche, 1 droit, 0 corps), UV2.x : matière.
// INSTANCE_CUSTOM : phase, entrain, teinte du bonnet, teinte du pantalon.

uniform float joie = 0.15;

varying flat vec3 bonnet;
varying flat vec3 bas;

vec3 teinte(float h, float s, float v) {
	return v * mix(vec3(1.0), clamp(abs(fract(h + vec3(0.0, 0.667, 0.333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0), s);
}

void vertex() {
	float ph = INSTANCE_CUSTOM.x * 6.283;
	float elan = clamp(joie * 1.5 - INSTANCE_CUSTOM.y * 0.8, 0.0, 1.0);
	float t = TIME * (4.6 + INSTANCE_CUSTOM.y * 1.6) + ph;
	if (UV.x != 0.0) {
		float salut = step(0.93, fract(TIME * 0.05 + INSTANCE_CUSTOM.x * 7.0)) * step(0.0, UV.x);
		float a = mix(0.22, 2.55 + 0.28 * sin(t * 1.7), max(elan, salut));
		float avant = 0.5 * (1.0 - elan);
		vec3 epaule = vec3(UV.x * 0.19, 1.36, 0.0);
		vec3 p = VERTEX - epaule;
		float c = cos(a * UV.x), s = sin(a * UV.x);
		p = vec3(c * p.x - s * p.y, s * p.x + c * p.y, p.z);
		p.z += avant * p.y * 0.8 * step(p.y, 0.0);
		VERTEX = epaule + p;
		NORMAL = vec3(c * NORMAL.x - s * NORMAL.y, s * NORMAL.x + c * NORMAL.y, NORMAL.z);
	}
	float h = clamp(VERTEX.y / 1.5, 0.0, 1.0);
	VERTEX.x += h * h * 0.05 * sin(TIME * 0.9 + ph);
	VERTEX.z -= h * h * 0.05 * sin(TIME * 0.6 + ph * 2.0);
	VERTEX.y += elan * 0.20 * abs(sin(t));
	bonnet = teinte(INSTANCE_CUSTOM.z, 0.75, 0.75);
	bas = teinte(0.6, 0.35, 0.05 + 0.18 * INSTANCE_CUSTOM.w);
}

void fragment() {
	vec3 c = COLOR.rgb;
	if (UV2.x > 2.5) {
		c = bonnet;
	} else if (UV2.x > 1.5) {
		c = vec3(0.80, 0.61, 0.51);
	} else if (UV2.x > 0.5) {
		c = bas;
	}
	c = mix(vec3(dot(c, vec3(0.3, 0.6, 0.1))), c, 0.78);
	ALBEDO = c * c;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
}
