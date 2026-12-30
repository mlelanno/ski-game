shader_type spatial;
// Tenue et matériel du skieur : une teinte par zone (UV.x), l'ombre de contact dans UV.y et les sommets.
// Coupe des vestes, marques en lettres et dessus des skis se posent d'après la position au repos.

uniform vec3 slots[23] : source_color;   // même ordre que SLOTS dans outils/blender/skieur.py
uniform vec3 teinte2 : source_color = vec3(1.0);
uniform vec3 teinte3 : source_color = vec3(1.0);
uniform int coupe = 0;                   // veste : 0 unie, 1 haut et bas, 2 trois bandes, 3 course
uniform float powder = 0.0;              // neige collée au skieur, 0..1
uniform float flex = 0.0;                // flexion du ski (m aux extrémités)
uniform float flutter = 0.0;             // le vent fait battre le tissu, 0..1
uniform float cache_haut = 9.0;          // pantalon : rien au-dessus, sous la veste (m au repos)
uniform vec4 cache_bras = vec4(0.0, 0.0, 0.0, 1.0);   // manche : rien au-delà de ce plan, sous la manchette du gant
uniform sampler2D dessus : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform vec3 dessus_cadre = vec3(0.0);   // longueur, largeur couverte, recul du montage (m)
uniform sampler2D marques : repeat_disable, filter_linear_mipmap_anisotropic;
uniform float marque_ligne[3];           // ligne dans la planche des noms, -1 : rien
uniform vec4 marque_ou[3];               // centre au repos, hauteur de la ligne (m)
uniform vec3 marque_sens[3];             // sens de lecture
uniform vec3 marque_haut[3];             // haut des lettres
uniform vec3 marque_teinte[3] : source_color;

// Par teinte : tissu, rugosité, métal, pli.
const vec4 MATTER[23] = vec4[](
	vec4(1.0, 0.72, 0.0, 1.0), vec4(1.0, 0.72, 0.0, 1.0), vec4(1.0, 0.78, 0.0, 1.0), vec4(1.0, 0.80, 0.0, 0.6), vec4(0.0, 0.38, 0.0, 0.0), vec4(0.0, 0.45, 0.0, 0.0), vec4(0.0, 0.05, 0.9, 0.0), vec4(0.0, 0.55, 0.0, 0.0),
	vec4(0.0, 0.34, 0.0, 0.0), vec4(0.6, 0.62, 0.0, 0.5), vec4(0.0, 0.24, 0.0, 0.0), vec4(0.0, 0.40, 0.0, 0.0), vec4(0.0, 0.30, 0.9, 0.0), vec4(1.0, 0.75, 0.0, 0.8), vec4(1.4, 0.92, 0.0, 0.5), vec4(0.3, 0.62, 0.0, 0.0),
	vec4(0.0, 0.42, 0.0, 0.0), vec4(0.4, 0.70, 0.0, 0.0), vec4(0.8, 0.95, 0.0, 0.2), vec4(0.0, 0.32, 0.7, 0.0), vec4(0.1, 0.60, 0.0, 0.0), vec4(0.0, 0.35, 0.1, 0.0), vec4(0.0, 0.38, 0.0, 0.0));

varying vec3 rest_pos;                   // position au repos (UV2, CUSTOM0) : le squelette a déjà déplacé VERTEX
varying vec3 world_n;
varying flat int slot;

void vertex() {
	slot = int(UV.x * 32.0);
	rest_pos = vec3(UV2, CUSTOM0.x);
	VERTEX.y += flex * VERTEX.z * VERTEX.z * 1.3;
	float cloth = MATTER[slot].w > 0.9 ? 1.0 : 0.0;
	// Une direction tirée du seul point au repos : les facettes voisines bougent ensemble, sans jour entre elles.
	VERTEX += sin(rest_pos.yzx * 11.0 + 1.0) * cloth * flutter * 0.0035 * sin(dot(rest_pos, vec3(31.0, 47.0, 23.0)) - TIME * 41.0) * (0.6 + 0.4 * sin(TIME * 17.0 + rest_pos.y * 9.0));
	world_n = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float grain(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// Coupe des vestes d'après les photos des modèles : panneaux au repos, bras écartés du corps.
vec3 panneaux(vec3 p, float px) {
	float x = abs(p.x);
	float w = max(px, 0.0008);
	float bras = smoothstep(-w, w, x - 0.212 - 0.10 * max(1.30 - p.y, 0.0) * step(p.y, 1.10));
	vec3 c = slots[0];
	if (coupe == 1) {
		c = mix(teinte2, c, max(bras, smoothstep(-w, w, p.y - 1.215)));
	} else if (coupe == 2) {
		vec3 t = mix(teinte3, teinte2, smoothstep(-w, w, p.y - 1.045));
		c = mix(t, c, max(bras, smoothstep(-w, w, p.y - 1.262)));
	} else if (coupe == 3) {
		float flanc = smoothstep(-w, w, x - 0.085 - 0.42 * abs(p.y - 1.215)) * smoothstep(-w, w, p.y - 1.02) * smoothstep(w, -w, p.y - 1.335);
		float epaule = smoothstep(-w, w, x - 0.105 - 0.55 * max(1.335 - p.y, 0.0) - 0.9 * max(p.y - 1.36, 0.0)) * smoothstep(-w, w, p.y - 1.29);
		c = mix(c, teinte3, flanc);
		c = mix(c, teinte2, max(epaule, bras));
		c = mix(c, slots[0], bras * smoothstep(-w, w, x - 0.40 + 0.5 * p.z));
	}
	return c;
}

void fragment() {
	if (rest_pos.y > cache_haut || (abs(rest_pos.x) > 0.30 && dot(vec3(abs(rest_pos.x), rest_pos.yz), cache_bras.xyz) > cache_bras.w)) {
		discard;
	}
	vec4 m = MATTER[slot];
	float px = length(fwidth(rest_pos));
	vec3 rest_n = normalize(cross(dFdy(rest_pos), dFdx(rest_pos)) + 1e-12);
	rest_n *= sign(dot(cross(dFdy(VERTEX), dFdx(VERTEX)), NORMAL));
	float shade = pow(max(COLOR.g, 0.0), 0.4545) * 1.5;   // le lissage des bords prolonge la teinte sous zéro
	vec3 col = slots[slot];
	float rough = m.y;
	float metal = m.z;
	if (slot == 0) {
		col = panneaux(rest_pos, px);
	}
	if (slot == 10 && dessus_cadre.x > 0.0) {
		col = texture(dessus, vec2((rest_pos.z - dessus_cadre.z) / dessus_cadre.x + 0.5, 0.5 - rest_pos.x / dessus_cadre.y)).rgb;
	}
	float gros = grain(rest_pos * 34.0);
	float fin = mix(0.5, grain(rest_pos * 210.0), smoothstep(0.0045, 0.0015, px));

	// Relief : plis mous du tissu, trame fine, peau d'orange des coques.
	float bump = (gros - 0.5) * 0.0004 + (fin - 0.5) * 0.00003;
	if (m.x > 0.0) {
		vec3 q = rest_pos * vec3(15.0, 8.0, 15.0);
		float pli = abs(grain(q + 3.0 * grain(q * 0.6)) - 0.5) * 2.0;
		bump += m.w * pli * 0.0034 + (fin - 0.5) * 0.00016 * m.x;
		vec3 an = abs(rest_n);
		vec2 flatp = (an.z > max(an.x, an.y) ? rest_pos.xy : (an.x > an.y ? rest_pos.zy : rest_pos.xz)) * 900.0;
		float w = sin(flatp.x + flatp.y) * sin(flatp.x - flatp.y) * smoothstep(1.4, 0.3, px * 900.0);
		col *= 1.0 + 0.05 * w * m.x + (gros - 0.5) * 0.07 * m.x;
		rough += 0.06 * w;
	}
	if (slot == 14) {   // côtes du tricot
		float rib = sin(atan(rest_pos.x, -rest_pos.z) * 64.0);
		bump += rib * 0.0006 * smoothstep(0.006, 0.0015, px);
	}
	if (slot == 7) {    // peau : joues et nez rougis par le froid
		float froid = smoothstep(0.055, 0.0, length((rest_pos - vec3(0.0, 1.60, -0.10)) * vec3(0.8, 1.6, 0.5)));
		col = mix(col, col * vec3(1.10, 0.78, 0.74), froid * 0.6);
		bump += (fin - 0.5) * 0.0001;
		float levres = smoothstep(1.05, 0.70, length(vec2(rest_pos.x / 0.0225, (rest_pos.y - 1.566) / 0.0100))) * step(rest_pos.z, -0.05);
		col = mix(col, slots[16], levres * 0.55);
		shade = mix(shade, 1.0, 0.6);
		rough -= 0.12 * levres;
	}
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	vec3 grad = sign(det) * (dFdx(bump) * r1 + dFdy(bump) * r2);
	vec3 bosse = abs(det) * NORMAL - grad * smoothstep(0.010, 0.002, px);
	NORMAL = normalize(dot(bosse, bosse) > 1e-24 ? bosse : NORMAL);

	for (int i = 0; i < 3; i++) {
		if (marque_ligne[i] < 0.0 || slot == 6) {
			continue;
		}
		vec3 d = rest_pos - marque_ou[i].xyz;
		vec3 n = cross(marque_sens[i], marque_haut[i]);
		float h = marque_ou[i].w;
		vec2 q = vec2(dot(d, marque_sens[i]) / (h * 16.0) + 0.5, 0.5 - dot(d, marque_haut[i]) / h);
		if (dot(rest_n, n) > 0.25 && abs(dot(d, n)) < 0.09 && abs(q.x - 0.5) < 0.49 && abs(q.y - 0.5) < 0.49) {
			float lod = max(log2(px / h * 64.0), 0.0);
			float a = textureLod(marques, vec2(q.x, (q.y + marque_ligne[i]) * 64.0 / float(textureSize(marques, 0).y)), min(lod, 3.0)).r;
			col = mix(col, marque_teinte[i], a);
		}
	}
	if (slot == 6) {    // écran miroir : la teinte vire sur les bords
		float bord = 1.0 - max(dot(NORMAL, VIEW), 0.0);
		col = mix(col, mix(col.gbr, col, 0.35) + 0.10, smoothstep(0.35, 0.95, bord) * 0.7);
		col = mix(col, col.rbg * 1.2, 0.25 * smoothstep(1.62, 1.70, rest_pos.y));
	}
	float need = mix(1.25, 0.05, powder);
	float snowy = smoothstep(need - 0.05 - px * 12.0, need + 0.08 + px * 12.0, normalize(world_n).y * 0.7 + (gros - 0.5) * 0.9 + (fin - 0.5) * 0.6) * clamp(COLOR.a, 0.0, 1.0) * step(0.02, powder);
	ALBEDO = mix(col * mix(1.0, shade, 0.8), vec3(0.90, 0.93, 0.97), snowy);
	ROUGHNESS = clamp(mix(rough, 0.95, snowy), 0.04, 1.0);
	METALLIC = metal * (1.0 - snowy);
	SPECULAR = m.x > 0.5 ? 0.3 : 0.5;
	AO = clamp(0.25 + 0.80 * UV.y, slot == 7 ? 0.8 : 0.0, 1.0);   // la peau diffuse la lumière
	AO_LIGHT_AFFECT = 0.25;
}
