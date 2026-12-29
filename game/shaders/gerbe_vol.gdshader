shader_type particles;
// Vol des gerbes : départ le long des carres, projection en éventail, air et vent, puis le sol.

uniform vec3 seat;                 // milieu des skis, au ras de la neige
uniform vec3 up = vec3(0.0, 1.0, 0.0);
uniform vec3 along = vec3(0.0, 0.0, -1.0);
uniform vec3 out_dir = vec3(1.0, 0.0, 0.0);
uniform vec3 travel;               // chemin parcouru pendant l'image
uniform vec3 carry;                // élan repris au skieur
uniform vec3 air;                  // vent
uniform vec2 throw_out = vec2(1.0, 4.0);
uniform vec2 throw_up = vec2(0.5, 2.0);
uniform float both = 0.0;          // 0 = du côté de la carre, 1 = des deux côtés
uniform float spread = 0.6;
uniform float half_len = 0.8;
uniform float width = 0.2;
uniform vec2 size = vec2(0.02, 0.06);
uniform float grow = 0.0;          // les bouffées gonflent
uniform float drag = 0.6;
uniform float weight = 9.8;
uniform float bounce = 0.15;
uniform float settle = 1.0;        // 1 = les blocs retombent sur la neige et y restent

float rnd(inout uint s) {
	s = s * 747796405u + 2891336453u;
	uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
	return float((w >> 22u) ^ w) / 4294967295.0;
}

mat3 spin(vec3 axis, float a) {
	float c = cos(a);
	float s = sin(a);
	vec3 t = axis * (1.0 - c);
	return mat3(vec3(t.x * axis.x + c, t.x * axis.y + s * axis.z, t.x * axis.z - s * axis.y),
			vec3(t.x * axis.y - s * axis.z, t.y * axis.y + c, t.y * axis.z + s * axis.x),
			vec3(t.x * axis.z + s * axis.y, t.y * axis.z - s * axis.x, t.z * axis.z + c));
}

void start() {
	uint s = NUMBER * 1973u + RANDOM_SEED * 9277u + 17u;
	float side = rnd(s) < 0.5 * both ? -1.0 : 1.0;
	vec3 o = out_dir * side;
	float k = rnd(s);
	vec3 p = seat - travel * rnd(s) + along * (rnd(s) * 2.0 - 1.0) * half_len + o * (width * (0.4 + 0.6 * rnd(s)));
	TRANSFORM = mat4(1.0);
	TRANSFORM[3].xyz = p + up * 0.03;
	vec3 jit = vec3(rnd(s), rnd(s), rnd(s)) - 0.5;
	VELOCITY = carry * (0.6 + 0.6 * rnd(s)) + (o * mix(throw_out.x, throw_out.y, k * k)
			+ up * mix(throw_up.x, throw_up.y, rnd(s)) * (0.4 + k)) + jit * spread * (1.0 + length(throw_out));
	float big = rnd(s);
	CUSTOM = vec4(mix(size.x, size.y, big * big), rnd(s), 0.0, rnd(s));   // taille, hasard, âge, hasard
	COLOR = vec4(1.0);
}

void process() {
	float life = CUSTOM.z + DELTA / LIFETIME;
	CUSTOM.z = life;
	vec3 p = TRANSFORM[3].xyz;
	VELOCITY += vec3(0.0, -weight, 0.0) * DELTA;
	VELOCITY = mix(air, VELOCITY, exp(-drag * DELTA));
	// La neige autour du départ sert de sol : assez juste sur la seconde que dure le vol.
	float h = dot(p - seat, up);
	if (settle > 0.5 && h < 0.0 && dot(VELOCITY, up) < 0.0) {
		vec3 n = up * dot(VELOCITY, up);
		VELOCITY = (VELOCITY - n) * 0.35 - n * bounce;
		TRANSFORM[3].xyz -= up * h;
	}
	float s = CUSTOM.x * (1.0 + grow * sqrt(life)) * smoothstep(0.0, 0.04, life) * (settle > 0.5 ? smoothstep(1.0, 0.75, life) : 1.0);
	float turn = (CUSTOM.y - 0.5) * (6.0 + 22.0 * settle) * life;
	mat3 m = spin(normalize(vec3(CUSTOM.y - 0.5, CUSTOM.w - 0.5, 0.31)), turn + CUSTOM.w * 6.0);
	TRANSFORM[0].xyz = m[0] * s;
	TRANSFORM[1].xyz = m[1] * s;
	TRANSFORM[2].xyz = m[2] * s;
	if (life >= 1.0) {
		ACTIVE = false;
	}
}
