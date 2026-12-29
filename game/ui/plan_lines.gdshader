shader_type canvas_item;
// Encre des pistes et des torrents : le maillage garde les tracés en mètres, la carte
// graphique les projette et leur donne une épaisseur constante à l'écran.

uniform mat4 view;
uniform vec2 screen;
uniform float focal = 1.0;
uniform float width = 3.0;
uniform float metres_px = 5.0;
uniform float reveal = 1.0;
uniform float ink = 1.0;            // opacité des pistes
uniform float streams = 0.0;        // 0 sans eau, 1 rivières, 2 rivières et torrents
uniform bool under = false;         // couche du dessous : torrents et liseré clair des pistes
uniform vec4 colors[8] : source_color;
uniform vec4 halo : source_color;
uniform vec4 water : source_color;
uniform vec4 link : source_color;

varying float across;
varying float half_w;
varying float along;
varying float behind;
varying flat vec4 tint;
varying flat vec2 dash;

void vertex() {
	int kind = int(CUSTOM1.w + 0.5); // 0 à 7 : difficulté, 8 torrent, 9 rivière
	vec3 a = (view * vec4(CUSTOM0.xyz, 1.0)).xyz;
	vec3 b = (view * vec4(CUSTOM0.xyz + CUSTOM1.xyz, 1.0)).xyz;
	behind = a.z > -1.0 || b.z > -1.0 ? 1.0 : 0.0;
	vec2 pa = vec2(a.x, -a.y) / max(-a.z, 1.0) * focal;
	vec2 pb = vec2(b.x, -b.y) / max(-b.z, 1.0) * focal;
	vec2 d = pb - pa;
	d = length(d) > 1e-4 ? normalize(d) : vec2(1.0, 0.0);
	float w = width;
	dash = vec2(0.0);
	bool shown = UV.y <= reveal;
	if (kind >= 8) {
		shown = under && streams > (kind == 9 ? 0.5 : 1.5);
		w = mix(1.2, 3.0, clamp((width - 2.4) / 4.6, 0.0, 1.0)) * (kind == 9 ? 1.6 : 1.0);
		tint = water;
	} else if (kind == 7) {
		shown = shown && !under;
		w = max(1.4, width * 0.35);
		dash = vec2(3.0, 5.0);
		tint = vec4(link.rgb, link.a * ink);
	} else if (under) {
		w = width + 2.6;
		tint = vec4(halo.rgb, halo.a * ink);
	} else {
		tint = vec4(colors[kind].rgb, ink);
		if (kind == 6) {
			w = width * 0.9;
			dash = vec2(width * 2.6 + 3.0, width * 1.5 + 2.0);
		}
	}
	half_w = w * 0.5;
	across = UV.x * (half_w + 1.0);
	along = CUSTOM0.w / metres_px;
	VERTEX = shown ? screen * 0.5 + pa + vec2(-d.y, d.x) * across : vec2(-1e4);
}

void fragment() {
	if (behind > 0.0) {
		discard;
	}
	float px = max(fwidth(across), 1e-4);
	float a = clamp((half_w - abs(across)) / px + 0.5, 0.0, 1.0);
	if (dash.x > 0.0) {
		float m = mod(along, dash.x + dash.y);
		float ax = max(fwidth(along), 1e-4);
		a *= clamp(min(m, dash.x - m) / ax + 0.5, 0.0, 1.0);
	}
	COLOR = vec4(tint.rgb, tint.a * a);
}
