class_name Volumes
extends RefCounted
## Ce que le mobilier a de dur, et la forme de ses pieds.
## Une boîte : [x, z, long, large, bas, haut] ; un cylindre : [x, z, rayon, bas, haut] (mètres, repère du modèle).
## Un objet absent de DURS est souple ou sans danger : balise, jalon, bambou, fanions, piquets de slalom.

const DURS := {
	"clio": ["Une voiture", [[0.0, 0.0, 1.77, 4.12, 0.0, 0.97], [0.0, -0.54, 1.52, 2.20, 0.97, 1.45]]],
	"p208": ["Une voiture", [[0.0, 0.0, 1.75, 4.05, 0.0, 0.97], [0.0, -0.55, 1.50, 2.15, 0.97, 1.43]]],
	"duster": ["Une voiture", [[0.0, 0.0, 1.81, 4.34, 0.0, 1.10], [0.0, -0.58, 1.56, 2.50, 1.10, 1.66]]],
	"logan": ["Une voiture", [[0.0, 0.0, 1.78, 4.40, 0.0, 1.00], [0.0, -0.30, 1.53, 2.00, 1.00, 1.50]]],
	"nbox": ["Une voiture", [[0.0, 0.0, 1.48, 3.40, 0.0, 1.00], [0.0, -0.35, 1.27, 2.50, 1.00, 1.79]]],
	"jimny": ["Une voiture", [[0.0, 0.0, 1.48, 3.40, 0.0, 1.08], [0.0, -0.55, 1.27, 2.00, 1.08, 1.73]]],
	"hiace": ["Une voiture", [[0.0, 0.0, 1.70, 4.70, 0.0, 1.12], [0.0, -0.23, 1.46, 4.05, 1.12, 1.98]]],
	"forester": ["Une voiture", [[0.0, 0.0, 1.83, 4.66, 0.0, 1.08], [0.0, -0.62, 1.57, 2.70, 1.08, 1.73]]],
	"f150": ["Une voiture", [[0.0, 0.0, 2.03, 5.89, 0.0, 1.27], [0.0, 0.02, 1.74, 1.95, 1.27, 1.96]]],
	"4runner": ["Une voiture", [[0.0, 0.0, 1.98, 4.95, 0.0, 1.20], [0.0, -0.70, 1.70, 2.95, 1.20, 1.84]]],
	"stimbo": ["Une voiture", [[0.0, 0.0, 1.40, 4.00, 0.0, 0.95], [0.0, -0.08, 1.20, 3.75, 0.95, 2.00]]],
	"ebus": ["Une navette", [[0.0, 0.0, 2.15, 6.60, 0.0, 1.15], [0.0, -0.08, 1.85, 6.35, 1.15, 2.60]]],
	"projecteur": ["Un mât d'éclairage", [[0.0, 0.0, 0.13, -1.5, 9.2]]],
	"panneau_a": ["Un panneau", [[-1.22, 0.0, 0.1, -1.2, 2.8], [1.22, 0.0, 0.1, -1.2, 2.8], [0.0, 0.05, 2.75, 0.14, 1.6, 2.8]]],
	"panneau_b": ["Un panneau", [[-0.62, -0.08, 0.05, -1.2, 2.5], [0.62, -0.08, 0.05, -1.2, 2.5], [0.0, 0.0, 2.75, 0.12, 1.55, 2.6]]],
	"panneau_c": ["Un panneau", [[0.0, -0.05, 0.14, -1.2, 2.75], [0.05, 0.14, 2.6, 0.14, 1.9, 2.55]]],
	"poteau_lieu": ["Un panneau", [[0.0, 0.0, 0.1, -1.2, 2.8], [0.25, 0.1, 2.7, 0.08, 1.74, 2.5]]],
	"plan_pistes": ["Le plan des pistes", [[-2.15, 0.0, 0.13, -1.2, 3.3], [2.15, 0.0, 0.13, -1.2, 3.3], [0.0, 0.05, 4.3, 0.2, 0.78, 3.12], [0.0, 0.05, 4.95, 1.6, 3.12, 3.7]]],
	"barriere": ["Une barrière", [[0.0, 0.0, 2.15, 0.1, 0.0, 1.08]]],
	"filet": ["Un filet", [[0.0, 0.0, 1.0, 0.1, -0.8, 1.6]]],
	"enneigeur_perche": ["Un enneigeur", [[0.0, 0.0, 0.8, 0.8, -0.4, 0.4], [0.0, 0.0, 0.13, 0.4, 1.4], [-0.27, 0.0, 0.25, 0.36, 0.55, 1.02], [0.35, 0.0, 0.42, 1.4, 4.2], [1.13, 0.0, 0.42, 4.2, 7.17]]],
	"enneigeur_canon": ["Un enneigeur", [[0.0, 0.0, 1.1, 1.1, -0.45, 0.45], [0.0, 0.0, 0.12, 0.45, 2.75], [0.1, 0.0, 1.0, 0.42, 1.55, 2.5], [0.0, 0.0, 1.22, 1.78, 2.75, 4.1]]],
	"motoneige": ["Une motoneige", [[0.0, -0.1, 1.05, 3.1, 0.0, 0.5], [0.0, 0.62, 0.84, 1.15, 0.5, 0.95], [0.0, -0.45, 0.4, 1.2, 0.5, 0.8], [0.0, 0.3, 0.7, 0.6, 0.9, 1.5]]],
	"dameuse": ["Une dameuse", [[0.0, 0.0, 4.21, 4.95, 0.0, 1.3], [0.0, 0.6, 2.2, 2.6, 1.3, 2.88], [0.0, -0.62, 2.14, 0.9, 1.3, 2.0], [0.0, -1.72, 1.95, 1.4, 1.3, 1.65],
		[0.0, 3.55, 3.9, 0.55, 0.0, 1.17], [-2.27, 3.8, 0.75, 0.65, 0.0, 1.17], [2.27, 3.8, 0.75, 0.65, 0.0, 1.17], [0.0, 2.8, 1.5, 1.0, 0.35, 1.05], [0.0, -3.4, 5.5, 0.8, 0.0, 0.62], [0.0, -4.2, 5.48, 0.85, 0.0, 0.25], [0.0, -2.6, 0.6, 1.0, 0.45, 1.05]]],
	"table_ronde": ["Une table", [[0.0, 0.0, 0.47, 0.0, 0.8], [0.27, 0.73, 0.45, 0.45, 0.0, 0.9], [0.45, -0.64, 0.45, 0.45, 0.0, 0.9], [-0.77, -0.11, 0.45, 0.45, 0.0, 0.9]]],
	"table_bancs": ["Une table", [[0.0, 0.0, 1.9, 1.85, 0.0, 0.5], [0.0, 0.0, 1.9, 0.8, 0.5, 0.8]]],
	"parasol_ferme": ["Un parasol", [[0.0, 0.0, 0.16, 0.0, 2.75]]],
	"parasol_ouvert": ["Un parasol", [[0.0, 0.0, 0.05, 0.0, 2.1], [0.0, 0.0, 1.5, 2.1, 2.85]]],
	"transat": ["Un transat", [[0.0, 0.0, 0.64, 1.1, 0.0, 0.6]]],
	"banc_a": ["Un banc", [[0.0, 0.0, 1.95, 0.46, -0.35, 0.52], [0.0, -0.28, 1.95, 0.12, 0.52, 0.98]]],
	"banc_b": ["Un banc", [[0.0, 0.0, 2.1, 0.46, -0.3, 0.5]]],
	"porte_skis": ["Un râtelier à skis", [[0.0, 0.0, 2.45, 0.6, -0.3, 1.1], [-0.05, 0.08, 1.9, 0.2, 1.1, 1.65]]],
	"ardoise": ["Une ardoise", [[0.0, 0.0, 0.66, 0.5, 0.0, 1.12]]],
	"tonneau": ["Un tonneau", [[0.0, 0.0, 0.37, 0.0, 1.0]]],
	"brasero": ["Un brasero", [[0.0, 0.0, 0.42, 0.0, 0.7]]],
	"lampadaire": ["Un lampadaire", [[0.0, 0.0, 0.1, -1.0, 3.5], [0.45, 0.0, 0.22, 2.95, 3.6]]],
	"luge": ["Une luge", [[0.0, 0.0, 0.48, 1.2, 0.0, 0.31]]],
	"cairn_a": ["Un cairn", [[0.0, 0.0, 0.95, -0.5, 0.45], [0.0, 0.0, 0.6, 0.45, 1.1], [0.0, 0.0, 0.25, 1.1, 1.7]]],
	"cairn_b": ["Un cairn", [[0.0, 0.0, 0.5, -0.2, 0.55], [0.0, 0.0, 0.3, 0.55, 0.95]]],
	"croix_sommet": ["La croix du sommet", [[0.0, 0.0, 1.15, -0.6, 0.4], [0.0, 0.0, 0.6, 0.4, 0.75], [0.0, 0.0, 0.12, 0.75, 4.95], [0.0, 0.0, 2.1, 0.2, 3.65, 3.85]]],
	"croix_bois": ["Une croix", [[0.0, 0.0, 0.7, -0.4, 0.35], [0.0, 0.0, 0.16, 0.35, 3.7], [0.0, 0.04, 1.6, 0.2, 2.72, 2.98]]],
	"orientation": ["Une table d'orientation", [[0.0, 0.0, 0.62, -0.4, 0.75], [0.0, 0.0, 0.78, 0.7, 1.05]]],
	"longue_vue": ["Une longue-vue", [[0.0, 0.0, 0.09, -0.6, 1.05], [0.0, 0.02, 0.24, 0.62, 1.05, 1.42]]],
	"oratoire": ["Un oratoire", [[0.0, 0.0, 1.05, 0.86, -0.6, 1.85], [0.0, 0.0, 1.4, 1.1, 1.75, 2.35]]],
	"abri": ["Un abri", [[0.0, 0.0, 5.2, 4.0, -1.2, 2.75], [0.0, 0.0, 6.0, 5.1, 2.55, 3.4], [0.0, 0.0, 6.0, 2.4, 3.4, 4.3], [2.75, 0.4, 0.45, 1.7, -0.35, 1.15]]],
	"deck": ["Une terrasse", [[0.0, 0.0, 6.05, 5.1, -1.8, 0.29]]],
	"deck_rambarde": ["Une rambarde", [[0.0, 0.0, 6.0, 0.16, 0.1, 1.38]]],
	"deck_garde": ["Une rambarde", [[0.0, 0.0, 2.4, 0.16, 0.1, 1.38]]],
	"deck_marche": ["Une terrasse", [[0.0, 0.0, 1.6, 0.42, -1.8, 0.0]]],
	"depart": ["Le portique de départ", [[-5.0, 0.0, 0.98, 2.3, -5.8, 0.03], [5.0, 0.0, 0.98, 2.3, -5.8, 0.03], [-5.0, 0.0, 0.62, 0.62, 0.0, 1.1], [5.0, 0.0, 0.62, 0.62, 0.0, 1.1], [-5.0, 0.0, 0.16, 1.1, 4.4], [5.0, 0.0, 0.16, 1.1, 4.4],
		[-5.0, 0.0, 0.16, 1.9, 0.0, 0.7], [5.0, 0.0, 0.16, 1.9, 0.0, 0.7], [0.0, 0.0, 10.8, 0.3, 3.0, 4.9]]],
	"bonhomme_a": ["Un bonhomme de neige", [[0.0, 0.0, 0.75, 0.0, 1.05], [0.0, 0.0, 0.52, 1.05, 2.75]]],
	"bonhomme_b": ["Un bonhomme de neige", [[0.0, 0.0, 0.75, 0.0, 1.05], [0.0, 0.0, 0.52, 1.05, 2.75]]],
	"bonhomme_c": ["Un bonhomme de neige", [[0.0, 0.0, 0.75, 0.0, 1.05], [0.0, 0.0, 0.52, 1.05, 2.6]]],
	"pont_travee": ["La rambarde du pont", [[-0.5, 0.0, 0.0, 1.0, -0.5, 1.25], [0.5, 0.0, 0.0, 1.0, -0.5, 1.25]]],
}
## Pièces étirées par leur matrice : une épaisseur constante s'ajoute à leur largeur.
const ETIRES := {"filet": 0.0, "pont_travee": 0.3}
## Ce qui plie au passage.
const SOUPLES := ["balise_g", "balise_d", "jalon", "bambou"]

static var _pieds := {}


## Emprise des pieds et profondeur sous la neige, lues dans le modèle : [Rect2, bas].
static func pieds(nom: StringName) -> Array:
	if _pieds.has(nom):
		return _pieds[nom]
	var bas := 0.0
	var emprise := Rect2()
	var vu := false
	var a := Modeles.mesh(nom).surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var u: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var w: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
	for i in v.size():
		if roundi(w[i].y) == 4:  # la neige amassée au pied ne porte rien
			continue
		bas = minf(bas, v[i].y + u[i].y)
	for i in v.size():
		if roundi(w[i].y) == 4 or v[i].y + u[i].y > bas + 0.08:
			continue
		var p := Vector2(v[i].x + u[i].x, v[i].z + w[i].x)
		emprise = emprise.expand(p) if vu else Rect2(p, Vector2.ZERO)
		vu = true
	_pieds[nom] = [emprise, bas]
	return _pieds[nom]


## Volumes d'un exemplaire dans le monde : {rond, x, z, long, large, angle, bas, haut, nom}.
static func monde(nom: StringName, xf: Transform3D) -> Array[Dictionary]:
	var r: Array[Dictionary] = []
	if not DURS.has(String(nom)):
		return r
	var ex := Vector2(xf.basis.x.x, xf.basis.x.z).length()
	var ez := Vector2(xf.basis.z.x, xf.basis.z.z).length()
	var angle := atan2(xf.basis.x.z, xf.basis.x.x)
	for v: Array in DURS[String(nom)][1]:
		var o := xf * Vector3(v[0], 0, v[1])
		var d := {"rond": v.size() == 5, "x": o.x, "z": o.z, "angle": angle, "nom": DURS[String(nom)][0]}
		var pente := 0.0
		if d.rond:
			d.long = float(v[2]) * 2.0 * ex
			d.large = d.long
		else:
			d.long = float(v[2]) * ex + ETIRES.get(String(nom), 0.0)
			d.large = float(v[3]) * ez
			if nom in ETIRES:  # la pièce suit la pente d'un bout à l'autre
				pente = maxf(absf(xf.basis.x.y) * float(v[2]), absf(xf.basis.z.y) * float(v[3])) * 0.5
		d.bas = o.y + float(v[-2]) * xf.basis.y.y - pente
		d.haut = o.y + float(v[-1]) * xf.basis.y.y + (pente * 0.5)
		r.append(d)
	return r


static func contour(v: Dictionary, marge := 0.0) -> PackedVector2Array:
	var r := PackedVector2Array()
	var c := Vector2(v.x, v.z)
	if v.rond:
		for k in 10:
			r.append(c + Vector2.from_angle(k * TAU / 10.0) * (float(v.long) * 0.5 + marge))
		return r
	for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		r.append(c + (s * (Vector2(v.long, v.large) * 0.5 + Vector2(marge, marge))).rotated(v.angle))
	return r


static func solide(s: Solids.Solid) -> Dictionary:
	return {"rond": s.kind == Solids.Kind.ROUND, "x": s.center.x, "z": s.center.y, "long": s.half.x * 2.0, "large": s.half.y * 2.0,
		"angle": s.angle, "bas": s.bottom, "haut": s.top, "nom": s.label}


## Vrai si deux volumes se pénètrent de plus de quelques centimètres.
static func croise(a: Dictionary, b: Dictionary) -> bool:
	if minf(a.haut, b.haut) - maxf(a.bas, b.bas) < 0.06:
		return false
	var portee := Vector2(a.long, a.large).length() + Vector2(b.long, b.large).length()
	if Vector2(float(a.x) - float(b.x), float(a.z) - float(b.z)).length() * 2.0 > portee:
		return false
	return not Geometry2D.intersect_polygons(contour(a, -0.02), contour(b, -0.02)).is_empty()
