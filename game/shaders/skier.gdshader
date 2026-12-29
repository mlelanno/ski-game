shader_type spatial;
// Tenue, casque et matériel : une teinte par zone (UV.x), l'ombre de contact dans les sommets.
// Le tissu est mat et tissé, la coque satinée, l'écran du masque reflète le ciel.
#include "res://shaders/gouache.gdshaderinc"

uniform vec3 slots[22] : source_color;   // même ordre que SLOTS dans outils/blender/skieur.py
uniform float powder = 0.0;              // neige collée au skieur, 0..1
uniform float flex = 0.0;                // flexion du ski (m aux extrémités)
uniform float flutter = 0.0;             // le vent fait battre le tissu, 0..1

// Par teinte : grain du tissu, rugosité, brillance.
const vec3 MATTER[22] = vec3[](
	vec3(1.0, 0.86, 0.10), vec3(1.0, 0.84, 0.10), vec3(1.0, 0.90, 0.08), vec3(1.0, 0.88, 0.08), vec3(0.0, 0.42, 0.45), vec3(0.0, 0.50, 0.30), vec3(0.0, 0.10, 1.0), vec3(0.15, 0.72, 0.14),
	vec3(0.0, 0.40, 0.42), vec3(0.8, 0.75, 0.14), vec3(0.0, 0.34, 0.50), vec3(0.35, 0.60, 0.22), vec3(0.0, 0.32, 0.80), vec3(1.0, 0.86, 0.10), vec3(1.6, 0.96, 0.02), vec3(0.5, 0.78, 0.12),
	vec3(0.05, 0.60, 0.16), vec3(0.6, 0.80, 0.10), vec3(0.9, 0.96, 0.02), vec3(0.0, 0.36, 0.60), vec3(0.2, 0.70, 0.16), vec3(0.0, 0.40, 0.42));

varying vec3 rest_pos;
varying vec3 rest_n;
varying vec3 world_n;
varying flat int slot;
varying float g_brush;
varying float g_shine;
varying float g_rough;

void vertex() {
	slot = int(UV.x * 32.0);
	rest_pos = VERTEX;
	rest_n = NORMAL;
	VERTEX.y += flex * VERTEX.z * VERTEX.z * 1.3;
	float cloth = MATTER[slot].x > 0.9 && slot != 13 && slot != 14 ? 1.0 : 0.0;
	VERTEX += NORMAL * cloth * flutter * 0.0035 * sin(dot(rest_pos, vec3(31.0, 47.0, 23.0)) - TIME * 41.0) * (0.6 + 0.4 * sin(TIME * 17.0 + rest_pos.y * 9.0));
	world_n = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

// Trame du tissu : armure croisée fine, qui s'efface avant de scintiller au loin.
float weave(vec2 p, float px) {
	vec2 q = p * 620.0;
	float w = sin(q.x + q.y) * sin(q.x - q.y);
	return w * smoothstep(1.6, 0.4, px * 620.0);
}

void fragment() {
	vec4 b = brush_at(rest_pos, rest_n, 1.7);
	vec3 m = MATTER[slot];
	float px = length(fwidth(rest_pos));
	g_brush = mix(0.5, b.r, 0.30);
	float shade = pow(COLOR.g, 0.4545) * 1.5;
	vec3 col = slots[slot];

	// Dessin du ski : courbes de niveau à l'encre, comme sur un plan.
	if (slot == 10) {
		float relief = rest_pos.x * 26.0 + sin(rest_pos.z * 9.0) * 1.5 + sin(rest_pos.z * 21.0 + rest_pos.x * 40.0) * 0.55 + rest_pos.z * 7.0;
		float line = abs(fract(relief) - 0.5);
		float w = fwidth(relief);
		float band = smoothstep(0.30, 0.42, abs(rest_pos.z + 0.02)) * (1.0 - smoothstep(0.80, 0.84, abs(rest_pos.z)));
		float ink = (1.0 - smoothstep(0.07, 0.07 + w * 1.2, line)) * smoothstep(0.7, 0.25, w);
		col = mix(col, slots[11], max(ink * band, step(0.0, -rest_pos.z - 0.60) * step(rest_pos.z + 0.60, 0.0) * step(-rest_pos.z, 0.655)));
	}
	// Tour de cou tricoté : côtes verticales.
	if (slot == 14) {
		float rib = sin(atan(rest_pos.x, -rest_pos.z) * 64.0);
		shade *= 1.0 + 0.10 * rib * smoothstep(0.006, 0.0015, px);
	}
	col = pigment(col * shade, b, 0.10 + 0.05 * m.x);
	vec3 an = abs(rest_n);
	vec2 flatp = an.z > max(an.x, an.y) ? rest_pos.xy : (an.x > an.y ? rest_pos.zy : rest_pos.xz);
	float w = weave(flatp, px) * m.x;
	col *= 1.0 + 0.055 * w + (b.g - 0.5) * 0.10 * min(m.x, 1.0);
	// Frisson du tissu et peau d'orange des coques : une petite bosse, jamais lisse.
	float bump = b.g * mix(0.0006, 0.0022, min(m.x, 1.0)) + w * 0.00012;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	vec3 grad = sign(det) * (dFdx(bump) * r1 + dFdy(bump) * r2);
	NORMAL = normalize(abs(det) * NORMAL - grad * smoothstep(0.008, 0.002, px) + NORMAL * 1e-9);

	if (slot == 6) {
		// Écran : ciel en haut, neige en bas, un trait de soleil en biais.
		vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
		float sky = smoothstep(-0.10, 0.16, r.y);
		col = mix(slots[6] * 0.42, slots[6] * 1.20, sky) * mix(0.85, 1.0, shade);
		col += slots[6].gbr * 0.18 * smoothstep(0.25, 0.9, r.y);
		float glint = smoothstep(0.05, 0.0, abs(r.x * 0.8 + r.y * 0.5 - 0.42)) + 0.5 * smoothstep(0.02, 0.0, abs(r.x * 0.8 + r.y * 0.5 - 0.52));
		col = mix(col, vec3(0.96, 0.97, 0.94), glint * 0.55 * smoothstep(0.0, 0.2, r.y));
	}
	float need = mix(1.25, 0.05, powder);
	float snowy = smoothstep(need - 0.05, need + 0.08, normalize(world_n).y * 0.7 + (b.r - 0.5) * 0.5 + (b.b - 0.5) * 0.9) * COLOR.a * step(0.02, powder);
	ALBEDO = mix(col, vec3(0.93, 0.95, 1.0), snowy);
	g_shine = m.z * (1.0 - snowy);
	g_rough = m.y;
	ROUGHNESS = mix(m.y, 1.0, snowy);
	SPECULAR = 0.5 * g_shine;
	METALLIC = slot == 12 ? 0.35 : 0.0;
	AO = clamp(0.35 + 0.75 * UV.y, 0.0, 1.0);
	AO_LIGHT_AFFECT = 0.15;
}

void light() {
	DIFFUSE_LIGHT += gouache_light(dot(NORMAL, LIGHT), ATTENUATION, LIGHT_COLOR, g_brush);
	// Reflet du soleil : net sur la coque et le métal, à peine un lustre sur le tissu.
	float power = mix(260.0, 10.0, g_rough);
	float s = pow(max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0), power);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * s * g_shine * 0.22 * step(0.0, dot(NORMAL, LIGHT));
}
