// Brume pour les surfaces transparentes : brume.gdshader ne voit que le décor plein (profondeur).
global uniform vec4 brume;        // densité, fond de vallée, épaisseur, force de la mer de nuages
global uniform float brume_mer;   // sommet de la mer de nuages

// Part de la surface encore visible à travers l'air, 1 = air pur. Mêmes formules que brume.gdshader.
float reste_visible(vec3 cam, vec3 p) {
	float len = distance(cam, p);
	float dy = (p.y - cam.y) / brume.z;
	float colonne = abs(dy) < 0.01 ? 1.0 : (1.0 - exp(-dy)) / dy;
	float fond = exp(-max(cam.y - brume.y, 0.0) / brume.z);
	float a = len * (brume.x + min(brume.x, 0.0002) * 3.2 * fond * clamp(colonne, 0.0, 40.0));
	float haut = max(cam.y, p.y);
	float bas = min(cam.y, p.y);
	float dedans = len * clamp((brume_mer - (1.0 - brume.w) * 260.0 - bas) / max(haut - bas, 0.01), 0.0, 1.0);
	return exp(-a - dedans * 0.0085 * brume.w);
}
