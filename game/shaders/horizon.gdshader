shader_type spatial;
render_mode world_vertex_coords, specular_disabled;
// Montagnes environnantes en grandes facettes.
uniform sampler2D height_map : filter_nearest, repeat_disable;
uniform vec2 inner_half;
uniform float treeline = 1000.0;
uniform float sea_level = -10000.0;
uniform vec3 snow_col : source_color = vec3(0.95, 0.96, 0.99);
uniform vec3 forest_col : source_color = vec3(0.36, 0.52, 0.53);
uniform vec3 rock_col : source_color = vec3(0.58, 0.53, 0.58);
uniform vec3 sea_col : source_color = vec3(0.45, 0.66, 0.80);
varying vec3 wpos;

void vertex() {
	ivec2 dim = textureSize(height_map, 0);
	ivec2 i = ivec2(round(UV * vec2(dim - 1)));
	VERTEX.y = texelFetch(height_map, clamp(i, ivec2(0), dim - 1), 0).r - 3.0;
	wpos = VERTEX;
}

void fragment() {
	if (abs(wpos.x) < inner_half.x - 40.0 && abs(wpos.z) < inner_half.y - 40.0) {
		discard;
	}
	vec3 n = normalize(cross(dFdy(wpos), dFdx(wpos)));
	n *= sign(n.y);
	float steep = 1.0 - n.y;
	vec3 col = mix(snow_col, rock_col, smoothstep(0.24, 0.34, steep));
	float wood = smoothstep(treeline + 90.0, treeline - 120.0, wpos.y + 220.0 * (n.x + n.z)) * smoothstep(0.012, 0.07, steep);
	col = mix(col, forest_col, wood * 0.85);
	col = mix(col, sea_col, step(wpos.y, sea_level));
	ALBEDO = col;
	ROUGHNESS = 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}

void light() {
	float wrap = clamp((dot(NORMAL, LIGHT) + 0.22) / 1.22, 0.0, 1.0);
	DIFFUSE_LIGHT += wrap * LIGHT_COLOR / PI;
}
