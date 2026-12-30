shader_type spatial;
render_mode specular_disabled, cull_disabled, depth_draw_never;
// Nuage de neige soulevé par la coulée. INSTANCE_CUSTOM : force, hasard, âge, hasard.
uniform sampler2D nuage : filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 tint : source_color = vec3(0.97, 0.98, 1.0);
varying vec2 seed;
varying float age;
varying float force;

void vertex() {
	force = INSTANCE_CUSTOM.x;
	seed = INSTANCE_CUSTOM.yw;
	age = INSTANCE_CUSTOM.z;
	float s = length(MODEL_MATRIX[0].xyz);
	float a = seed.x * 6.28 + age * (seed.y - 0.5) * 1.2;
	vec2 q = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy;
	vec3 c = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	MODELVIEW_MATRIX = mat4(1.0);
	VERTEX = c + vec3(q * s, 0.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz * 0.6 + vec3(q, 0.6));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = 1.0 - dot(p, p);
	float cloud = texture(nuage, UV * 0.30 + seed * 7.0).r * 0.65 + texture(nuage, UV.yx * 0.83 + seed.yx * 5.0).r * 0.35;
	float a = smoothstep(0.0, 0.9, r) * smoothstep(mix(0.05, 0.45, age), mix(0.55, 0.95, age), cloud + r * 0.35);
	float z = texture(depth_tex, SCREEN_UV).r;
	vec4 back = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	a *= smoothstep(0.0, 2.2, VERTEX.z - back.z / back.w);   // fondu large : les voiles font plusieurs mètres
	a *= smoothstep(4.0, 20.0, -VERTEX.z);      // on garde de vue le skieur
	ALPHA = a * force * smoothstep(0.0, 0.08, age) * (1.0 - age);
	ALBEDO = tint * mix(0.84, 1.0, smoothstep(-0.7, 0.6, -p.y + cloud - 0.5));
	ROUGHNESS = 1.0;
}

void light() {
	float against = max(-dot(VIEW, LIGHT), 0.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * smoothstep(0.08, 0.92, ATTENUATION) * (0.62 + 0.18 * dot(NORMAL, LIGHT) + 0.4 * against * against) / PI;
}
