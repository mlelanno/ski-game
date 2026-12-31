class_name GrilleOmbre
## Tourne le soleil sans faire sauter les ombres. Le moteur cale leur grille sur l'origine du monde, à des
## kilomètres du skieur : la moindre rotation la décale au hasard sous ses pieds, d'où un à-coup sur tous les bords.
## Parmi les orientations presque identiques, on garde celle qui laisse la grille en place près de la caméra.

const PORTEE := 60            ## décalages essayés de chaque côté, en texels de la deuxième cascade
const GARDES := 16


## Base du soleil éclairant depuis `vers`, la plus proche de `base` dont la grille coïncide autour de la caméra.
static func tourner(base: Basis, vers: Vector3, cam: Camera3D, soleil: DirectionalLight3D, atlas: int) -> Basis:
	var axe := base.z.cross(vers)
	if axe.length() < 1e-9 or base.z.dot(vers) < 0.999:
		return Basis.looking_at(-vers, Vector3.UP)
	var neuve := (Basis(axe.normalized(), base.z.signed_angle_to(vers, axe.normalized())) * base).orthonormalized()
	if cam == null:
		return neuve
	var ici := cam.global_position - cam.global_basis.z * 15.0
	var pas := _texels(cam, soleil, atlas)
	var x := ici.dot(neuve.x)
	var y := ici.dot(neuve.y)
	var z := ici.dot(neuve.z)
	var rayon := x * x + y * y
	if rayon < 100.0 or absf(z) < 1.0:
		return neuve
	var en_x := _decalages(ici.dot(base.x) - x, pas)
	var en_y := _decalages(ici.dot(base.y) - y, pas)
	var meilleur := INF
	var roulis := 0.0
	var ecart := Vector2.ZERO
	for a: Vector2 in en_x:
		for b: Vector2 in en_y:
			var r := (a.x * y - b.x * x) / rayon
			var reste := Vector2(a.x - r * y, b.x + r * x) / z   # ce que le roulis ne rattrape pas : soleil dévié
			# Tout est compté en texels : grille, rotation vue à 40 m, ombre d'un objet de 20 m.
			var cout := a.y + b.y + pow(400.0 * r, 2.0) + reste.length_squared() * 40000.0
			if cout < meilleur:
				meilleur = cout
				roulis = r
				ecart = reste
	var axe2 := neuve.x * ecart.y - neuve.y * ecart.x + neuve.z * roulis
	if axe2.length() < 1e-9:
		return neuve
	return (Basis(axe2.normalized(), axe2.length()) * neuve).orthonormalized()


## Décalages qui remettent la grille en place : (mètres, erreur en texels au carré), les meilleurs d'abord.
static func _decalages(retour: float, pas: PackedFloat64Array) -> Array[Vector2]:
	var tous: Array[Vector2] = []
	var centre := roundf(-retour / pas[1])
	for n in range(-PORTEE, PORTEE + 1):
		var total := (centre + n) * pas[1]
		var e := 0.0
		for i in [0, 2, 3]:
			var k: float = total / pas[i]
			e += pow(k - roundf(k), 2.0)
		tous.append(Vector2(retour + total, e))
	tous.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
	return tous.slice(0, GARDES)


## Côté d'un texel de chaque cascade, en mètres : même calcul que le moteur.
static func _texels(cam: Camera3D, soleil: DirectionalLight3D, atlas: int) -> PackedFloat64Array:
	var loin := minf(soleil.directional_shadow_max_distance, cam.far)
	var etendue := loin - cam.near
	var bornes := [cam.near, cam.near + soleil.directional_shadow_split_1 * etendue,
		cam.near + soleil.directional_shadow_split_2 * etendue, cam.near + soleil.directional_shadow_split_3 * etendue, loin]
	var vue := cam.get_viewport().get_visible_rect().size
	var ty := tan(deg_to_rad(cam.fov) * 0.5)
	var coin := ty * ty * (1.0 + pow(vue.x / vue.y, 2.0))
	var cote := atlas / 2.0
	var out := PackedFloat64Array()
	for i in 4:
		var a: float = bornes[maxi(i - 1, 0)]
		var b: float = bornes[i + 1]
		out.append(sqrt(pow((b - a) * 0.5, 2.0) + b * b * coin) * 2.0 / (cote - 2.0))
	return out