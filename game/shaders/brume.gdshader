shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled, blend_mix, fog_disabled;
// Brume en couches peintes : air lointain bleuté, vallée voilée, mer de nuages, rafales de tempête.
#include "gouache.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 far_col : source_color = vec3(0.85, 0.90, 0.96);
uniform vec3 mid_col : source_color = vec3(0.60, 0.68, 0.88);
uniform vec3 sun_col : source_color = vec3(1.0, 0.9, 0.7);
uniform vec3 shade_col : source_color = vec3(0.5, 0.58, 0.85);
uniform vec3 sun_dir = vec3(0.3, 0.5, 0.3);
uniform float haze = 0.00003;     // densité à mi-pente (1/m)
uniform float low_y = 0.0;        // fond de vallée (altitude de jeu)
uniform float thickness = 300.0;  // hauteur sur laquelle la brume de vallée s'éclaircit
uniform float sea_y = 800.0;      // sommet de la mer de nuages
uniform float sea = 0.0;
uniform float veil = 0.0;
uniform float glow = 1.0;
uniform float dark = 0.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float raw = texture(depth_tex, SCREEN_UV).r;
	bool sky = raw < 1e-7;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, max(raw, 1e-7), 1.0);
	vec3 view = v.xyz / v.w;
	vec3 dir = normalize(mat3(INV_VIEW_MATRIX) * view);
	float len = sky ? 60000.0 : length(view);
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 hit = cam + dir * len;

	// Air : densité double en vallée, intégrale exacte d'une couche exponentielle.
	float dy = (hit.y - cam.y) / thickness;
	float base = exp(-max(cam.y - low_y, 0.0) / thickness);
	float column = abs(dy) < 0.01 ? 1.0 : (1.0 - exp(-dy)) / dy;
	float clear_haze = min(haze, 0.0002);
	float amount = haze * (sky ? len * clamp(0.10 - dir.y * 0.30, 0.02, 0.35) : len) + clear_haze * 3.2 * base * clamp(column, 0.0, 40.0) * (sky ? 9000.0 : len);

	// Tempête et brouillard : nappes qui défilent avec le vent.
	float air = length(wind.xy);
	if (veil > 0.01) {
		vec2 wd = wind.xy / max(air, 0.1);
		float reach = min(len, 70.0);
		vec3 q = cam + dir * reach;
		vec2 u = vec2(dot(q.xz, wd) - TIME * air * 1.1, dot(q.xz, vec2(-wd.y, wd.x)) + q.y * 0.8);
		float sheet = texture(brush_tex, u / vec2(260.0, 120.0)).b * 0.6 + texture(brush_tex, u / vec2(97.0, 41.0) + 0.4).b * 0.4;
		amount *= mix(1.0, 0.55 + sheet * 0.95 + wind.z * 0.35, veil);
	}
	float f = 1.0 - exp(-amount);

	// Plans successifs : l'air s'épaissit par paliers au bord tremblé, comme des lavis superposés.
	float edge = texture(brush_tex, vec2(SCREEN_UV.x * 1.7, SCREEN_UV.y * 1.0) + 0.13).b - 0.5;
	float steps = f * 7.0 + edge * 0.9;
	float banded = (floor(steps) + smoothstep(0.25, 0.75, fract(steps))) / 7.0;
	f = clamp(mix(f, banded, 0.55 * smoothstep(0.05, 0.25, f) * (1.0 - smoothstep(0.8, 1.0, f))), 0.0, 1.0);

	float toward = pow(max(dot(dir, normalize(sun_dir)), 0.0), 5.0) * glow;
	vec3 col = mix(mid_col, far_col, smoothstep(0.15, 0.85, f));
	col = mix(col, sun_col, toward * 0.45);
	float a = f;

	// Mer de nuages : un plancher ondulé ; dessous, le brouillard.
	if (sea > 0.01) {
		vec2 flow = wind.xy * TIME * 0.4;
		float top = sea_y;
		float t = dir.y < -0.0005 ? (top - cam.y) / dir.y : (cam.y < top ? 0.0 : 1e6);
		vec2 at = cam.xz + dir.xz * clamp(t, 0.0, 26000.0) - flow;
		vec4 c0 = texture(brush_tex, at / 5200.0);
		vec4 c1 = texture(brush_tex, at.yx / 1700.0 + 0.3);
		float bulge = c0.b * 0.65 + c1.b * 0.35;
		top += (bulge - 0.5) * 150.0 - (1.0 - sea) * 260.0;
		float inside = 0.0;
		if (cam.y > top && hit.y < top) {
			inside = len * (top - hit.y) / max(cam.y - hit.y, 0.01);
		} else if (cam.y <= top) {
			inside = hit.y < top ? len : len * (top - cam.y) / max(hit.y - cam.y, 0.01);
		}
		float s = 1.0 - exp(-inside * 0.0085 * sea);
		float lit = smoothstep(0.40, 0.56, bulge + (c1.r - 0.5) * 0.12 + dot(normalize(sun_dir.xz + 1e-4), dir.xz) * 0.04);
		vec3 deck = mix(mix(shade_col, far_col, 0.45), mix(far_col, sun_col, 0.35) * 1.02, lit);
		deck = mix(deck, mix(far_col, sun_col, toward * 0.5), smoothstep(3000.0, 22000.0, t < 1e5 ? t : 0.0) * 0.8);
		if (cam.y < top) {
			deck = mix(far_col, shade_col, 0.25);
		}
		deck *= mix(1.0, 0.45, dark);
		col = mix(col * a, deck, s) / max(a + s - a * s, 1e-3);
		a = a + s - a * s;
		col = min(col, vec3(1.05));
	}
	ALBEDO = col;
	ALPHA = clamp(a, 0.0, 1.0);
}
