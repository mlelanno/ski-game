shader_type canvas_item;
// Objet pas encore trouvé : sa forme seule, à l'encre claire.
uniform vec4 encre : source_color = vec4(0.36, 0.44, 0.66, 1.0);

void fragment() {
	COLOR = vec4(encre.rgb, texture(TEXTURE, UV).a * encre.a);
}
