shader_type spatial;
render_mode cull_disabled;
// Drapeaux des pays : une instance = un drapeau, INSTANCE_CUSTOM = case de la planche (x, y), phase, 0.

uniform sampler2D planche : source_color, filter_linear_mipmap;
uniform vec2 cases = vec2(6.0, 6.0);

void vertex() {
	float l = UV.x;
	float t = TIME * 5.0 + INSTANCE_CUSTOM.z * 6.283;
	VERTEX.z += l * 0.16 * sin(l * 7.0 - t + UV.y * 0.8);
	VERTEX.y -= l * l * 0.10 + l * 0.03 * sin(t * 0.6);
	NORMAL = normalize(vec3(-0.9 * l * cos(l * 7.0 - t + UV.y * 0.8), 0.0, 1.0));
	UV = (INSTANCE_CUSTOM.xy + clamp(UV, vec2(0.02), vec2(0.98))) / cases;
}

void fragment() {
	ALBEDO = texture(planche, UV).rgb;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	ROUGHNESS = 0.8;
	SPECULAR = 0.1;
	BACKLIGHT = vec3(0.25);
}
