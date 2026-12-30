shader_type spatial;
render_mode specular_disabled, cull_disabled;
// Plaque qui se brise. Un sommet connaît le centre de son éclat (CUSTOM0.xy), son hasard (z) et son morceau (w).
uniform sampler2D etats : filter_nearest, repeat_disable;   // ligne 0 : position, chemin parcouru ; ligne 1 : normale du sol
uniform float e = 0.5;        // épaisseur (m)
uniform float efface = 0.0;   // le dépôt recouvre les restes

mat3 tourne(vec3 a, float t) {
	float c = cos(t);
	float s = sin(t);
	vec3 d = a * (1.0 - c);
	return mat3(vec3(d.x * a.x + c, d.x * a.y + s * a.z, d.x * a.z - s * a.y),
			vec3(d.y * a.x - s * a.z, d.y * a.y + c, d.y * a.z + s * a.x),
			vec3(d.z * a.x + s * a.y, d.z * a.y - s * a.x, d.z * a.z + c));
}

void vertex() {
	int i = int(CUSTOM0.w + 0.5);
	vec4 p = texelFetch(etats, ivec2(i, 0), 0);
	vec3 n = texelFetch(etats, ivec2(i, 1), 0).xyz;
	n /= max(n.y, 0.3);
	float h = CUSTOM0.z;
	float k = fract(h * 7.31);
	float rompt = smoothstep(0.4 + 3.0 * h, 8.0 + 9.0 * h, p.w);
	float taille = (1.0 - 0.5 * rompt) * (1.0 - smoothstep(10.0 + 8.0 * k, 24.0 + 16.0 * k, p.w)) * (1.0 - efface);
	mat3 r = tourne(vec3(0.0, 1.0, 0.0), (h - 0.5) * 2.8 * rompt) * tourne(vec3(cos(k * 6.283), 0.0, sin(k * 6.283)), (0.25 + 0.6 * k) * rompt);
	vec3 l = r * (vec3(VERTEX.x - CUSTOM0.x, (VERTEX.y - 0.5) * e, VERTEX.z - CUSTOM0.y) * taille);
	vec3 m = r * NORMAL;
	vec2 c = CUSTOM0.xy * (1.0 + 0.45 * rompt) + l.xz;
	float leve = mix(-0.45, 0.3 - 0.35 * rompt, smoothstep(0.0, 3.0, p.w)) * e + (0.04 + 0.1 * k) * smoothstep(0.0, 0.6, p.w);
	VERTEX = vec3(p.x + c.x, p.y - n.x * c.x - n.z * c.y + l.y + leve + UV.x * (1.0 - smoothstep(1.0, 7.0, p.w)), p.z + c.y);
	NORMAL = normalize(vec3(m.x + m.y * n.x, m.y, m.z + m.y * n.z));
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * smoothstep(0.08, 0.92, ATTENUATION) * mix(max(dot(NORMAL, LIGHT), 0.0), 0.7, 0.18) / PI;
}
