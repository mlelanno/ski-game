shader_type spatial;
render_mode world_vertex_coords, specular_disabled, cull_back;
// Terrain CDLOD : chaque instance est une dalle de 16 x 16 carrés, étirée selon son niveau.
#include "height.gdshaderinc"

uniform sampler2D normal_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D surface_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D detail_map : filter_linear, repeat_disable;
uniform vec3 cam_pos;
uniform float cam_agl = 5.0;
uniform float base_patch = 32.0;
uniform float base_range = 200.0;
uniform float tree_far = 5000.0;
uniform float snowfall = 0.0;
uniform vec3 snow_col : source_color = vec3(0.955, 0.962, 0.985);
uniform vec3 groomed_col : source_color = vec3(0.865, 0.915, 0.975);
uniform vec3 rock_a : source_color = vec3(0.50, 0.44, 0.50);
uniform vec3 rock_b : source_color = vec3(0.66, 0.57, 0.57);
uniform vec3 forest_col : source_color = vec3(0.25, 0.43, 0.43);
uniform vec3 ice_col : source_color = vec3(0.72, 0.90, 0.96);
uniform vec3 lake_col : source_color = vec3(0.60, 0.82, 0.92);

varying vec3 wpos;
varying float cam_dist;

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);        // taille d'un carré (m)
	vec2 origin = MODEL_MATRIX[3].xz;
	float range = base_range * size * 16.0 / base_patch;
	vec2 idx = (VERTEX.xz - origin) / size;
	float d = length(vec3(VERTEX.x - cam_pos.x, cam_agl, VERTEX.z - cam_pos.z));
	float m = clamp((d / range - 0.78) / 0.2, 0.0, 1.0);
	idx -= fract(round(idx) * 0.5) * 2.0 * m;
	vec2 xz = origin + idx * size;
	VERTEX = vec3(xz.x, height_at(xz), xz.y);
	NORMAL = vec3(0.0, 1.0, 0.0);
	wpos = VERTEX;
	cam_dist = distance(VERTEX, cam_pos);
}

void fragment() {
	if (abs(wpos.x) > half_size.x || abs(wpos.z) > half_size.y) {
		discard;
	}
	vec2 uv = ((wpos.xz + half_size) / cell + 0.5) / vec2(textureSize(height_map, 0));
	vec3 tn = texture(normal_map, uv).xyz * 2.0 - 1.0;
	vec3 smooth_n = normalize(vec3(tn.x, max(tn.z, 0.05), tn.y));
	vec3 facet = normalize(cross(dFdy(wpos), dFdx(wpos)));
	facet *= sign(facet.y);
	vec4 s = texture(surface_map, uv);
	vec4 det = texture(detail_map, uv);
	float sdf = (s.r - 0.5) * 64.0;
	float near = 1.0 - smoothstep(40.0, 160.0, cam_dist);
	float px = clamp(fwidth(sdf), 0.15, 6.0);
	float piste = smoothstep(-px, px, sdf);
	float steep = 1.0 - smooth_n.y;
	vec3 n = normalize(mix(smooth_n, facet, 0.30 + 0.25 * smoothstep(0.22, 0.4, steep)));

	// Neige : grandes nuances douces + petites congères près du joueur.
	float broad = value_noise(wpos.xz * 0.013) * 0.6 + value_noise(wpos.xz * 0.045) * 0.4;
	vec3 col = snow_col * mix(0.955, 1.0, broad);
	float ripples = value_noise(wpos.xz * vec2(0.55, 0.9)) - 0.5;
	n = normalize(n + vec3(ripples, 0.0, -ripples) * 0.10 * near * (1.0 - piste));

	// Glacier et lac gelé.
	col = mix(col, ice_col, s.a * 0.30 * smoothstep(0.35, 0.7, broad + steep));
	float lake = smoothstep(0.42, 0.55, s.b);
	col = mix(col, lake_col * mix(0.93, 1.06, value_noise(wpos.xz * 0.06)), lake);

	// Rocher sur les pentes raides, en aplats.
	float r_noise = value_noise(wpos.xz * 0.05) * 0.10 + value_noise(wpos.xz * 0.21) * 0.06;
	float rock = smoothstep(0.30, 0.335, steep + r_noise - 0.07) * (1.0 - piste);
	float strata = step(0.5, fract(wpos.y * 0.045 + r_noise * 3.0));
	col = mix(col, mix(rock_a, rock_b, strata * 0.6 + broad * 0.4), rock * (1.0 - snowfall * 0.25));

	// Sous-bois : sol ombré ; au loin la couleur remplace les arbres.
	float wood = smoothstep(0.12, 0.6, s.g) * (1.0 - piste) * (1.0 - lake);
	float far_wood = smoothstep(tree_far * 0.7, tree_far, cam_dist);
	col = mix(col, forest_col * mix(0.85, 1.2, value_noise(wpos.xz * 0.03)), wood * mix(0.16, 0.86, far_wood));

	// Piste damée : bord net, velours côtelé dans le sens de la descente.
	col = mix(col, groomed_col, piste * 0.85);
	float edge = smoothstep(1.6, 0.0, abs(sdf + 0.6)) * (1.0 - smoothstep(60.0, 500.0, cam_dist));
	col *= 1.0 - edge * 0.05;
	float ang = atan(det.g * 2.0 - 1.0, det.r * 2.0 - 1.0) * 0.5;
	float across = dot(wpos.xz, vec2(-sin(ang), cos(ang)));
	float cord_fade = piste * (1.0 - smoothstep(6.0, 38.0, cam_dist)) * (1.0 - snowfall);
	float cord = sin(across * 6.2832 / 0.42);
	col *= 1.0 - cord_fade * 0.045 * (cord * 0.5 + 0.5);
	float lanes = smoothstep(0.93, 1.0, abs(sin(across * 3.1416 / 5.5)));
	col *= 1.0 - lanes * 0.025 * piste * (1.0 - smoothstep(60.0, 260.0, cam_dist));

	// Village : neige tassée, un peu plus chaude.
	col = mix(col, vec3(0.86, 0.83, 0.83), det.b * 0.45 * (1.0 - piste));

	// Paillettes discrètes.
	float spark = step(0.9965, hash21(floor(wpos.xz * 9.0) + floor(cam_pos.xz * 0.6)));
	EMISSION = vec3(spark * near * 0.35 * (1.0 - rock) * (1.0 - lake));
	ALBEDO = col;
	ROUGHNESS = 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}

void light() {
	// Lumière enveloppante : ombres douces façon dessin animé.
	float wrap = clamp((dot(NORMAL, LIGHT) + 0.22) / 1.22, 0.0, 1.0);
	DIFFUSE_LIGHT += wrap * ATTENUATION * LIGHT_COLOR / PI;
}
