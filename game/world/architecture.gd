class_name Architecture
extends RefCounted
## Compose un bâtiment réel (emprise, hauteur) avec les modules de sa station.
## Un bâtiment = volumes (blocs, ailes, pignons) ; un volume = murs, travées, balcons, toit, abords.

const ETAGE := 2.9
const COINS := [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
const COINS_ANGLE := [0.0, -PI / 2, PI, PI / 2]
## Pièces trop petites pour être vues à plus de 60 m.
const FINS := {&"zer_angle": 1, &"jac_angle": 1, &"nis_angle": 1, &"glacons_0": 1, &"glacons_1": 1, &"bois_0": 1, &"bois_1": 1,
	&"ratelier": 1, &"enseigne": 1, &"nis_escalier": 1, &"poi_angle": 1, &"tig_angle": 1, &"mar_angle": 1, &"congere_coin": 1}
const PROFILS := {
	&"pignon": [[-0.5, 0.0], [0.0, 1.0], [0.5, 0.0]],
	&"croupe": [[-0.5, 0.0], [0.0, 1.0], [0.5, 0.0]],
	&"quatre_pans": [[-0.5, 0.0], [0.0, 1.0], [0.5, 0.0]],
	&"mansarde": [[-0.5, 0.0], [-0.36, 0.62], [0.0, 1.0], [0.36, 0.62], [0.5, 0.0]],
	&"mono": [[-0.5, 0.0], [0.5, 1.0]],
	&"papillon": [[-0.5, 1.0], [0.12, 0.0], [0.5, 0.72]],
	&"plat": [[-0.5, 0.0], [0.5, 0.0]],
}

const ENCASTRE := 0.8     ## un volume adossé plus profond que cela se prolonge dans le mur
## Entrées : largeur et profondeur du perron.
const PERRONS := {&"zer_porte": Vector2(1.9, 1.4), &"jac_porte": Vector2(3.3, 2.1), &"poi_porte": Vector2(2.6, 1.7), &"nis_porte": Vector2(2.5, 1.9),
	&"mar_porte": Vector2(1.9, 1.4), &"hall": Vector2(3.1, 2.4), &"egl_porte": Vector2(2.6, 1.7), &"porte_simple": Vector2(1.6, 1.1)}
## Annexes : largeur, profondeur, hauteur.
const ANNEXES := {&"nis_escalier": Vector3(1.8, 1.0, 1.6), &"bois_0": Vector3(3.0, 1.0, 1.6), &"bois_1": Vector3(1.9, 1.0, 1.6), &"ratelier": Vector3(2.8, 1.0, 1.7)}
const PENTE_EGLISE := {"tignes_val_disere": 0.85, "zermatt": 0.95, "poiana_brasov": 1.1, "niseko": 1.0, "markstein": 1.0}

## Réglages par station. fen : façade ; petite : pignons et arrières ; baie : derrière un balcon ;
## bois : motif des murs de bois ; deb : débord du toit ; bas_pierre, tout_bois : proportions.
const STYLES := {
	"zermatt": {"fen": [&"zer_fen_a", &"zer_fen_a", &"zer_fen_b"], "petite": [&"zer_fen_c"], "baie": [&"zer_baie"], "porte": &"zer_porte",
		"balcon": [&"zer_balcon", &"zer_balcon", &"zer_balcon_b"], "joue": &"zer_joue", "angle": &"zer_angle", "angle_bas": &"tig_angle",
		"bois": 1, "pente": [0.38, 0.5], "deb": 1.35, "toits": [&"pignon"], "couv": ["lauze"], "chem": [&"chem_pierre", &"chem_enduit"],
		"lucarne": &"lucarne_rampante", "bas_pierre": 0.35, "tout_bois": 0.25, "enduit": 0.25},
	"tignes_val_disere": {"fen": [&"tig_fen_c", &"tig_fen_a", &"tig_fen_b"], "petite": [&"tig_fen_a", &"tig_fen_b"], "baie": [&"zer_baie"], "porte": &"zer_porte",
		"balcon": [&"tig_balcon_1", &"tig_balcon_0", &"zer_balcon"], "joue": &"zer_joue", "angle": &"", "angle_bas": &"tig_angle",
		"bois": 2, "pente": [0.34, 0.46], "deb": 1.2, "toits": [&"pignon", &"pignon", &"pignon", &"mono"], "couv": ["lauze"], "chem": [&"chem_pierre", &"chem_tole"],
		"lucarne": &"lucarne_rampante", "bas_pierre": 0.65, "tout_bois": 0.0, "enduit": 0.3},
	"jackson_hole": {"fen": [&"jac_fen_a", &"jac_fen_b", &"jac_fen_c"], "petite": [&"jac_fen_c"], "baie": [&"jac_baie"], "porte": &"jac_porte",
		"balcon": [&"jac_balcon"], "joue": &"jac_joue", "angle": &"jac_angle", "angle_bas": &"tig_angle",
		"bois": 1, "pente": [0.5, 0.72], "deb": 1.0, "toits": [&"pignon"], "couv": ["lauze", "tole"], "chem": [&"chem_pierre"],
		"lucarne": &"lucarne_bois", "bas_pierre": 0.9, "tout_bois": 0.45, "enduit": 0.12},
	"poiana_brasov": {"fen": [&"poi_fen_a", &"poi_fen_b", &"poi_fen_c"], "petite": [&"poi_fen_c"], "baie": [&"poi_fen_b", &"poi_baie"], "porte": &"poi_porte",
		"balcon": [&"poi_balcon", &"poi_balcon_b"], "joue": &"poi_joue", "angle": &"", "angle_bas": &"poi_angle",
		"bois": 2, "pente": [0.8, 1.05], "deb": 0.8, "toits": [&"pignon", &"croupe", &"croupe", &"quatre_pans"], "couv": ["tole", "lauze"], "chem": [&"chem_enduit"],
		"lucarne": &"lucarne_bois", "bas_pierre": 0.6, "tout_bois": 0.1, "enduit": 0.35},
	"niseko": {"fen": [&"nis_fen_a", &"nis_fen_b", &"nis_fen_c", &"nis_fen_c"], "petite": [&"nis_fen_c", &"nis_fen_b"], "baie": [&"nis_baie"], "porte": &"nis_porte",
		"balcon": [&"nis_balcon", &"nis_balcon_b"], "joue": &"nis_joue", "angle": &"nis_angle", "angle_bas": &"",
		"bois": 2, "pente": [0.42, 0.7], "deb": 0.3, "toits": [&"pignon", &"mansarde", &"mansarde", &"pignon", &"mono", &"plat"], "couv": ["tole", "epais"], "chem": [&"chem_tole"],
		"lucarne": &"lucarne_tole", "bas_pierre": 0.0, "tout_bois": 0.35, "enduit": 0.3},
	"markstein": {"fen": [&"mar_fen_a", &"mar_fen_a", &"mar_fen_c"], "petite": [&"mar_fen_b"], "baie": [&"mar_fen_c"], "porte": &"mar_porte",
		"balcon": [&"mar_balcon"], "joue": &"mar_joue", "angle": &"", "angle_bas": &"mar_angle",
		"bois": 2, "pente": [0.55, 0.75], "deb": 0.9, "toits": [&"croupe", &"pignon", &"croupe"], "couv": ["lauze"], "chem": [&"chem_chapeau"],
		"lucarne": &"lucarne_rampante", "bas_pierre": 0.5, "tout_bois": 0.0, "enduit": 0.0},
}

var data: StationData
var style: Dictionary
var id := ""
var cases := {}                  ## Vector2i(64 m) -> bâtiments de la station, pour ne pas entrer chez le voisin
var _verrou := Mutex.new()
var _appuis := {}                ## fenêtre -> hauteur de son point le plus bas
var fumees: Array[Vector4] = []   ## x, y, z, graine ; rempli avec les silhouettes


func _init(station: StationData) -> void:
	data = station
	id = Palette.modele(station.id)
	style = STYLES.get(id, STYLES["tignes_val_disere"])
	for nom: StringName in Modeles.noms():
		if "_fen_" in nom:
			var s := Modeles.mesh(nom).surface_get_arrays(0)
			var bas := INF
			for i in s[Mesh.ARRAY_VERTEX].size():
				bas = minf(bas, s[Mesh.ARRAY_VERTEX][i].y + s[Mesh.ARRAY_TEX_UV][i].y)
			_appuis[nom] = bas


## Deux gammes de huit : murs (0-3 bois, 4-6 enduits, 7 pierre) puis 0-3 volets, 4-7 toits.
static func gammes(station: String) -> Array:
	var vieux := Palette.WOOD_OLD
	var neuf := Palette.WOOD_NEW
	var papier := Palette.PAPER
	var vert := Palette.SPRUCE.lerp(Palette.SPRUCE_LIT, 0.5)
	var rouge := Palette.VERMILION.lerp(vieux, 0.35)
	var bleu := Palette.SNOW_DEEP
	var acier := Palette.STEEL
	match station:
		"zermatt":
			return [[vieux.darkened(0.42), vieux.darkened(0.18), vieux.lerp(neuf, 0.28), vieux.lerp(Palette.INK, 0.35),
				papier, papier.lerp(Palette.YELLOW, 0.14), papier.lerp(neuf, 0.16), Palette.STONE],
				[rouge, vert, papier.darkened(0.08), rouge.darkened(0.25), acier.darkened(0.4), acier, vieux, acier.darkened(0.2)]]
		"jackson_hole":
			return [[neuf.lerp(Palette.YELLOW, 0.16), neuf.lerp(vieux, 0.35), vieux.lerp(neuf, 0.2), Palette.STONE.lerp(neuf, 0.45),
				papier.lerp(neuf, 0.32), Palette.SPRUCE.lerp(Palette.STONE, 0.45), rouge.lerp(vieux, 0.35), Palette.STONE.lerp(neuf, 0.15)],
				[Palette.SPRUCE, rouge.darkened(0.2), vieux, acier.darkened(0.4), Palette.SPRUCE.darkened(0.1), rouge.lerp(vieux, 0.6), acier.darkened(0.35), vieux.darkened(0.2)]]
		"poiana_brasov":
			return [[vieux.lerp(neuf, 0.5), neuf.lerp(vieux, 0.25), vieux, neuf.lerp(Palette.YELLOW, 0.1),
				papier, papier.lerp(Palette.YELLOW, 0.26), papier.lerp(Palette.VERMILION, 0.16), Palette.STONE.lightened(0.15)],
				[vert, vieux.lerp(neuf, 0.4), rouge, papier, rouge.lerp(vieux, 0.25), Palette.VERMILION.lerp(vieux, 0.2), rouge.lerp(vieux, 0.6), vert.darkened(0.25)]]
		"niseko":
			var cedre := neuf.lerp(Palette.STONE, 0.6)
			return [[cedre, cedre.darkened(0.35), Palette.INK.lerp(Palette.STONE, 0.3), neuf.lerp(Palette.STONE, 0.25),
				papier.darkened(0.05), papier.lerp(Palette.YELLOW, 0.13), papier.lerp(bleu, 0.22), Palette.STONE],
				[acier, bleu, vieux, papier, Palette.VERMILION.lerp(vieux, 0.12), bleu.lerp(acier, 0.15), vert, acier.lerp(Palette.INK, 0.5)]]
		"markstein":
			var gres := Palette.VERMILION.lerp(papier, 0.6)
			return [[vieux.lerp(neuf, 0.25), vieux, vieux.lerp(Palette.STONE, 0.35), vieux.lerp(neuf, 0.5),
				papier, papier.lerp(Palette.YELLOW, 0.22), papier.lerp(gres, 0.4), Palette.STONE.lerp(neuf, 0.12)],
				[vert, rouge, bleu.lerp(acier, 0.4), vieux.lerp(neuf, 0.4), vieux, rouge, acier, vieux]]
	return [[vieux.lerp(neuf, 0.4), vieux.lerp(neuf, 0.12), neuf.lerp(vieux, 0.2), vieux.darkened(0.15),
		papier, papier.lerp(neuf, 0.14), papier.darkened(0.08), Palette.STONE.lerp(neuf, 0.1)],
		[vieux.lerp(neuf, 0.3), rouge, vert, Palette.VERMILION, acier.darkened(0.3), acier.lerp(neuf, 0.35), acier, acier.lerp(Palette.INK, 0.45)]]


# --- découpe en volumes -------------------------------------------------------

## Fiche d'un bâtiment, la même pour l'aspect proche et pour la silhouette.
func fiche(b: Array) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = hash(Vector2i(roundi(float(b[0]) * 10.0), roundi(float(b[1]) * 10.0)))
	var l := float(b[2])
	var w := float(b[3])
	var usage := int(b[6]) if b.size() > 6 else 0
	var base := Basis(Vector3.UP, -float(b[4]))
	var e := data.footprint(b[0], b[1], l + 0.5, w + 0.5, b[4])
	var bas := e.x
	var haut := e.y
	var sol := minf(haut + 0.22, bas + 1.9)
	var f := {"xf": Transform3D(base, Vector3(b[0], sol, b[1])), "centre": Vector2(b[0], b[1]), "bas": bas - sol - 1.0, "haut": haut - sol,
		"angle": float(b[4]), "r": r, "graine": r.randf() * 97.0, "volumes": [], "autour": _voisins(b)}
	var murs := PackedFloat32Array()  # x, z, demi-longueur, demi-largeur, cos, sin de chaque voisin
	for a: Array in f.autour:
		murs.append_array([a[0], a[1], a[2] * 0.5, a[3] * 0.5, cos(a[4]), sin(a[4])])
	f.murs = murs
	var n := clampi(roundi((float(b[5]) - 1.0) / ETAGE), 1, 13)
	f.mur_haut = [r.randi_range(0, 3), int(style.bois)]
	f.mur_bas = [7, 3] if r.randf() < float(style.bas_pierre) else [r.randi_range(4, 6), 0]
	if r.randf() < float(style.tout_bois):
		f.mur_bas = f.mur_haut
	f.volet = r.randi_range(0, 3)
	f.couverture = r.randi_range(4, 7)
	for cle: String in ["fen", "petite", "balcon", "couv", "baie"]:
		f[cle] = style[cle][r.randi() % style[cle].size()]
	f.pente = r.randf_range(style.pente[0], style.pente[1])
	f.petit = l * w < 46.0 or usage == 3
	f.grand = maxf(l, w) > 30.0 or l * w > 420.0
	f.clocher = usage == 4
	if r.randf() < float(style.enduit):
		f.mur_haut = [r.randi_range(4, 6), 0]
	if id == "niseko":  # maisons d'une seule matière
		if r.randf() < 0.6 and not f.grand:
			f.mur_bas = f.mur_haut
	elif id == "markstein":
		f.mur_haut = f.mur_bas
	var genre: StringName = style.toits[r.randi() % style.toits.size()]
	if usage == 5 and minf(l, w) > 18.0:
		genre = &"plat"
	if f.clocher:
		_eglise(f, l, w, n)
	elif f.petit:
		f.mur_haut = [r.randi_range(0, 3), int(style.bois)]
		f.mur_bas = f.mur_haut
		_volume(f, Vector3.ZERO, 0.0 if l >= w else PI / 2, maxf(l, w), minf(l, w), 1 if n < 3 else 2, &"pignon")
	elif f.grand and id == "tignes_val_disere":
		_barre(f, l, w, n)
	elif f.grand:
		_hotel(f, l, w, n, genre)
	else:
		_chalet(f, l, w, n, genre)
	for v: Dictionary in f.volumes:
		v.xf = f.xf * Transform3D(Basis(Vector3.UP, v.angle), v.o)
		v.inv = (v.xf as Transform3D).affine_inverse()
		v.faite = v.n * ETAGE + v.w * 0.5 * _pente(f, v.genre) * (0.6 if v.genre != &"plat" else 0.0)
	return f


## Bâtiments assez proches pour gêner un balcon ou une annexe.
func _voisins(b: Array) -> Array:
	var r := []
	var p := Vector2(b[0], b[1])
	var c := Vector2i((p / 64.0).floor())
	var d := Vector2(b[2], b[3]).length() * 0.5 + 4.0
	for i in range(-3, 4):  # le centre d'un grand immeuble peut être à deux cases
		for j in range(-3, 4):
			for a: Array in cases.get(c + Vector2i(i, j), []):
				if a != b and p.distance_to(Vector2(a[0], a[1])) < d + Vector2(a[2], a[3]).length() * 0.5:
					r.append(a)
	return r


## Vrai si ce point du monde est dans une autre aile ou chez un voisin.
func _occupe(f: Dictionary, v: Dictionary, m: Vector3, marge := 0.0, chez := -1.0) -> bool:
	for a: Dictionary in f.volumes:
		if is_same(a, v):
			continue
		var q: Vector3 = a.inv * m
		if absf(q.x) < a.l * 0.5 + marge and absf(q.z) < a.w * 0.5 + marge and q.y < a.faite:
			return true
	return _chez_un_voisin(f, m, marge if chez < 0.0 else chez)


func _chez_un_voisin(f: Dictionary, m: Vector3, marge: float) -> bool:
	var t: PackedFloat32Array = f.murs
	for i in range(0, t.size(), 6):
		var dx := m.x - t[i]
		var dz := m.z - t[i + 1]
		if absf(dx * t[i + 4] + dz * t[i + 5]) < t[i + 2] + marge and absf(dz * t[i + 4] - dx * t[i + 5]) < t[i + 3] + marge:
			return true
	return false


## Débord de toit possible sur chaque face (0 avant, 1 droite, 2 arrière, 3 gauche) : jamais au-delà de la moitié
## de la ruelle, pour que deux toits voisins ne se coupent pas.
func _debords(f: Dictionary, v: Dictionary, deb: float) -> PackedFloat32Array:
	var r := PackedFloat32Array([deb, deb, deb, deb])
	if f.autour.is_empty():
		return r
	for k in 4:
		var large: float = v.l if k % 2 == 0 else v.w
		var prof: float = v.w if k % 2 == 0 else v.l
		var tour := Basis(Vector3.UP, k * PI / 2)
		var angle := atan2((v.xf.basis * tour).x.z, (v.xf.basis * tour).x.x)
		for part: float in [1.0, 0.75, 0.5, 0.25, 0.0]:
			r[k] = maxf(deb * part, 0.04)
			var m: Vector3 = v.xf * (tour * Vector3(0, 0, prof * 0.5 + r[k]))
			var bande := Village._contour([m.x, m.z, large + deb * part * 2.0, r[k] * 2.0, angle])
			if not f.autour.any(func(a: Array) -> bool: return not Geometry2D.intersect_polygons(bande, Village._contour(a)).is_empty()):
				break
	return r


## Église : une nef d'un seul tenant et sa tour au bout, dans l'emprise ; une chapelle n'a qu'un clocheton.
func _eglise(f: Dictionary, l: float, w: float, n: int) -> void:
	var a := 0.0 if l >= w else PI / 2
	var gl := maxf(l, w)
	var gw := minf(l, w)
	f.mur_haut = [4 + int(f.graine) % 3, 0]
	f.mur_bas = f.mur_haut
	f.pente = PENTE_EGLISE.get(id, 0.9)
	f.grand = false
	if gw < 6.0 or gl < 10.0:
		_volume(f, Vector3.ZERO, a, gl, gw, 1, &"pignon")
		return
	f.tour = clampf(gw * 0.5, 3.2, 4.6)
	_volume(f, Vector3(f.tour * 0.4, 0, 0), a, gl - f.tour * 0.8, gw, clampi(n, 2, 3), &"pignon")


## `clos` : faces accolées à un autre volume (0 avant, 1 droite, 2 arrière, 3 gauche).
func _volume(f: Dictionary, o: Vector3, angle: float, l: float, w: float, n: int, genre: StringName, clos := [], barre := false) -> void:
	f.volumes.append({"o": o if barre else Basis(Vector3.UP, angle) * o, "angle": angle, "l": l, "w": w, "n": n, "genre": genre, "clos": clos, "barre": barre})


func _chalet(f: Dictionary, l: float, w: float, n: int, genre: StringName) -> void:
	var r: RandomNumberGenerator = f.r
	var long := l >= w
	if maxf(l, w) / minf(l, w) < 1.3 and r.randf() < 0.45:
		long = not long
	var a := 0.0 if long else PI / 2
	var gl := l if long else w
	var gw := w if long else l
	if gw > 17.0:  # deux nefs accolées
		_volume(f, Vector3(0, 0, -gw * 0.25), a, gl, gw * 0.5, n, genre, [0])
		_volume(f, Vector3(-gl * 0.04, 0, gw * 0.25), a, gl * 0.92, gw * 0.5, maxi(n - r.randi_range(0, 1), 1), genre, [2])
	elif gl > 13.0 and gl / gw > 1.25 and r.randf() < 0.6:  # corps principal et aile plus basse
		var k := r.randf_range(0.58, 0.7)
		var s := 1.0 if r.randf() < 0.5 else -1.0
		_volume(f, Vector3(-s * gl * (1.0 - k) * 0.5, 0, 0), a, gl * k, gw, n, genre)
		_volume(f, Vector3(s * gl * k * 0.5, 0, -gw * 0.07), a, gl * (1.0 - k), gw * 0.84, maxi(n - 1, 1), genre, [3 if s > 0.0 else 1])
	else:
		_volume(f, Vector3.ZERO, a, gl, gw, n, genre)


## Hôtel : long corps à deux pans et pignons transversaux.
func _hotel(f: Dictionary, l: float, w: float, n: int, genre: StringName) -> void:
	var r: RandomNumberGenerator = f.r
	var a := 0.0 if l >= w else PI / 2
	var gl := maxf(l, w)
	var gw := minf(l, w)
	f.pente = minf(f.pente, 0.8)
	if genre == &"mono" or genre == &"mansarde":
		genre = &"pignon"
	if genre == &"plat" or gw > 34.0:
		_volume(f, Vector3.ZERO, a, gl, gw, n, &"plat")
		return
	var nefs := maxi(ceili(gw / 17.0), 1)
	var gn := gw - 1.8  # la nef recule derrière les pignons transversaux, qui tiennent dans l'emprise
	for i in nefs:
		var clos := []
		if i > 0:
			clos.append(2)
		if i < nefs - 1:
			clos.append(0)
		_volume(f, Vector3(0, 0, (float(i) + 0.5) / nefs * gn - gn * 0.5), a, gl * (1.0 if i % 2 == 0 else 0.94), gn / nefs, n, genre, clos)
	var travers := clampi(int(gl / 22.0), 1, 4)
	for i in travers:
		var x := (float(i) + 0.5) / travers * gl - gl * 0.5 + r.randf_range(-1.0, 1.0)
		var o := Basis(Vector3.UP, -PI / 2) * Vector3(x, 0, 0)
		_volume(f, o, a + PI / 2, gw, clampf(gw * 0.7, 7.0, 12.0), n, &"pignon" if genre == &"quatre_pans" else genre)


## Grand ensemble savoyard : tranches en gradins, chacune sous son pan de toit.
func _barre(f: Dictionary, l: float, w: float, n: int) -> void:
	var r: RandomNumberGenerator = f.r
	var a := 0.0 if l >= w else PI / 2
	var gl := maxf(l, w)
	var gw := minf(l, w)
	f.mur_haut = [r.randi_range(4, 6), 0]
	f.mur_bas = [7, 3]
	var k := r.randi() % 3
	f.loggia = [&"tig_loggia_0", &"tig_loggia_1", &"tig_loggia_2"][k]
	f.balcon = [[&"tig_balcon_0", &"tig_balcon_3"], [&"tig_balcon_1", &"tig_balcon_0"], [&"tig_balcon_2", &"tig_balcon_1"]][k][r.randi() % 2]
	f.fen = &"tig_fen_a" if r.randf() < 0.5 else &"tig_fen_b"
	if gw > 30.0:
		_volume(f, Vector3.ZERO, a, gl, gw, n, &"plat", [], true)
		return
	var blocs := clampi(roundi(gl / 15.0), 1, 9)
	var genres := [&"mono", &"papillon", &"mono", &"pignon"] if n > 3 else [&"pignon", &"mono"]
	var sommet := r.randi_range(0, blocs - 1)
	for i in blocs:
		var clos := []
		if i > 0:
			clos.append(3)
		if i < blocs - 1:
			clos.append(1)
		var pair := i % 2 == 0
		var o := Basis(Vector3.UP, a) * Vector3((float(i) + 0.5) / blocs * gl - gl * 0.5, 0, 0.0 if pair else -gw * 0.05)
		_volume(f, o, a, gl / blocs, gw * (1.0 if pair else 0.9), maxi(n - (absi(i - sommet) if n > 3 else 0), maxi(n - 4, 1)),
			genres[r.randi() % genres.size()], clos, true)


# --- pose -----------------------------------------------------------------------

static func hauteur(genre: StringName, z: float) -> float:
	var p: Array = PROFILS[genre]
	for i in p.size() - 1:
		if z <= p[i + 1][0]:
			return lerpf(p[i][1], p[i + 1][1], (z - p[i][0]) / (p[i + 1][0] - p[i][0]))
	return p[-1][1]


func _pente(f: Dictionary, genre: StringName) -> float:
	match genre:
		&"mono": return minf(f.pente, 0.24)
		&"mansarde": return 1.15
		&"papillon": return 0.22
	return f.pente


## Pose un bâtiment. `detail` : 2 tous les modules, 1 modules allégés, 0 silhouette aux fenêtres peintes.
## Sans lot, ne fait que relever dans `durs` les volumes : [x, z, longueur, largeur, angle, bas, haut, nom].
func construire(lot: Modeles.Lot, b: Array, detail: int, durs: Variant = null) -> void:
	var f := fiche(b)
	var proche := detail > 0
	f.fin = detail == 2
	f.durs = durs
	if f.petit and id == "zermatt" and not f.clocher:
		_raccard(lot, f, proche)
		return
	for i in f.volumes.size():
		_monter(lot, f, f.volumes[i], i, proche)
	if f.clocher:
		_clocher(lot, f)


func _clocher(lot: Modeles.Lot, f: Dictionary) -> void:
	var v: Dictionary = f.volumes[0]
	var teinte := Modeles.teintes(f.mur_haut[0], 0)
	if not f.has("tour"):
		var faite: float = v.n * ETAGE + 0.2 + v.w * 0.5 * f.pente
		_pose(lot, f, &"clocheton", v.xf * Transform3D(Basis(), Vector3(-v.l * 0.3, faite, 0)), teinte)
		return
	var c: float = f.tour
	var k := c / 4.2
	var xf: Transform3D = v.xf * Transform3D(Basis(), Vector3(-v.l * 0.5 - c * 0.3, 0, 0))
	_pose(lot, f, &"socle_mur", xf * _bloc(c, 0.35 - f.bas, c, Vector3(0, f.bas, 0)))
	_pose(lot, f, &"clocher", xf * _bloc(k, k, k, Vector3(0, 0.9 * k, 0)), teinte)
	_dur(f, xf, Vector3.ZERO, c, c, f.bas, 14.5 * k, "Un clocher")
	_dur(f, xf, Vector3.ZERO, c * 0.6, c * 0.6, 14.5 * k, 20.0 * k, "Un clocher")


func _pose(lot: Modeles.Lot, f: Dictionary, nom: StringName, xf: Transform3D, t := 0.0) -> void:
	if lot == null:
		return
	if not f.fin:
		if FINS.has(nom):
			return
		var leger := StringName(nom + "_m")
		if Modeles.mesh(leger):
			nom = leger
	lot.pose(nom, xf, f.centre, fposmod(f.graine + xf.origin.x * 3.7 + xf.origin.y * 5.3 + xf.origin.z * 2.9, 97.0), t)


## Volume plein, dans le repère `xf` (tourné, sans échelle) : `l` le long de x, `w` le long de z, hauteurs relatives.
func _dur(f: Dictionary, xf: Transform3D, c: Vector3, l: float, w: float, bas: float, haut: float, nom: String) -> void:
	if f.durs == null:
		return
	var m := xf * c
	(f.durs as Array).append([m.x, m.z, l, w, atan2(xf.basis.x.z, xf.basis.x.x), xf.origin.y + bas, xf.origin.y + haut, nom])


## Volume adossé à un mur (le plan z = 0), profond de `prof`. Il se prolonge dans le mur : qui s'y trouve pris est
## repoussé dehors, jamais contre le mur qui le renverrait.
func _adosse(f: Dictionary, xf: Transform3D, x: float, l: float, prof: float, bas: float, haut: float, nom: String) -> void:
	var dans := maxf(prof - ENCASTRE, 0.0)
	_dur(f, xf, Vector3(x, 0, (prof - dans) * 0.5), l, prof + dans, bas, haut, nom)


## Bloc de pierre de `haut` (relatif) jusque sous le point le plus bas de son emprise. `dans` : ce que son volume plein
## prend en plus vers le mur (voir _adosse).
func _dalle(lot: Modeles.Lot, f: Dictionary, xf: Transform3D, c: Vector3, l: float, w: float, haut: float, nom: String, dans := 0.0) -> void:
	var m := xf * c
	var bas := data.footprint(m.x, m.z, l, w, atan2(xf.basis.x.z, xf.basis.x.x)).x - xf.origin.y - 0.4
	bas = minf(bas, haut - 0.3)
	_pose(lot, f, &"dalle", xf * _bloc(l, haut - bas, w, Vector3(c.x, bas, c.z)))
	_dur(f, xf, c - Vector3(0, 0, dans * 0.5), l, w + dans, bas, haut, nom)


## Fenêtre dont l'appui dépasse de la neige : la petite du style à défaut de la grande, sinon un mur nu.
## `sol` : hauteur de la neige au pied de la travée, comptée depuis le plancher.
func _fenetre(lot: Modeles.Lot, f: Dictionary, noms: Array, xf: Transform3D, t: float, sol: float) -> void:
	for nom: StringName in noms:
		if float(_appuis[nom]) > sol:
			_pose(lot, f, nom, xf, t)
			return


static func _bloc(x: float, y: float, z: float, o: Vector3) -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3(x, y, z)), o)


func _monter(lot: Modeles.Lot, f: Dictionary, v: Dictionary, rang: int, proche: bool) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash([f.graine, rang])
	var l: float = v.l
	var w: float = v.w
	var n: int = v.n
	var genre: StringName = v.genre
	var barre: bool = v.barre
	var xf: Transform3D = v.xf
	f.centre = Vector2(xf.origin.x, xf.origin.z)  # chaque aile change de niveau de détail pour elle-même
	var mb: Array = f.mur_bas
	var mh: Array = f.mur_haut
	var tb := Modeles.teintes(mb[0], f.volet, mb[1])
	var th := Modeles.teintes(mh[0], f.volet, mh[1], not proche and not f.petit and n > 1)
	var mur := &"corps" if proche else &"corps_loin"
	var bas: float = f.bas
	_pose(lot, f, &"socle_beton" if id == "niseko" else &"socle_mur", xf * _bloc(l, 0.35 - bas, w, Vector3(0, bas, 0)))
	# rez-de-chaussée d'une matière, étages d'une autre, en léger surplomb
	var bois_des := 1 if barre or (n > 1 and mb != mh) else 0
	var h := n * ETAGE
	var h_bas := bois_des * ETAGE
	if bois_des > 0:
		_pose(lot, f, mur, xf * _bloc(l, h_bas, w, Vector3.ZERO), tb)
	var saillie := 0.24 if bois_des > 0 and not barre else 0.0
	var lm := l + saillie
	var wm := w + saillie
	if n > bois_des:
		_pose(lot, f, mur, xf * _bloc(lm, h - h_bas, wm, Vector3(0, h_bas, 0)), th)
	# --- toit
	var deb: float = 0.45 if barre else (0.35 if genre == &"mansarde" else float(style.deb))
	if f.clocher:
		deb = 0.5
	elif 0 in v.clos or 2 in v.clos:
		deb = 0.12  # nefs accolées : leurs égouts se rejoignent sans se traverser
	var pente := _pente(f, genre)
	var debs := _debords(f, v, deb)
	deb = minf(debs[0], debs[2])
	var rive := Vector2(debs[3], debs[1])  # débord au-dessus de chaque pignon
	if barre and not v.clos.is_empty():
		rive = rive.min(Vector2(0.2, 0.2))
	var wt := wm + deb * 2.0
	var lt := lm + rive.x + rive.y
	var xt := (rive.y - rive.x) * 0.5
	var rise: float = wt * pente * {&"mono": 1.0, &"papillon": 0.62, &"plat": 0.0}.get(genre, 0.5)
	var bord := hauteur(genre, -0.5 + deb / wt) if genre != &"papillon" else 0.0
	var y0 := h - bord * rise + 0.2
	var t_toit := Modeles.teintes(0, f.couverture)
	var k_toit := wm / wt
	if genre == &"plat":
		_pose(lot, f, &"terrasson", xf * _bloc(lm, 1, wm, Vector3(0, h, 0)), t_toit)
	else:
		_pose(lot, f, StringName("toit_%s_%s" % [genre, f.couv if proche else "loin"]), xf * _bloc(lt, rise, wt, Vector3(xt, y0, 0)), t_toit)
		var tp := th if mh[1] != 0 or barre else Modeles.teintes(int(f.graine) % 4, f.volet, 2)
		if id == "markstein":
			tp = Modeles.teintes(int(f.graine) % 4, f.volet, 2)
		for s: float in [-1.0, 1.0]:
			_pose(lot, f, StringName("pointe_%s" % genre), xf * _bloc(1, rise * k_toit, wm, Vector3(s * lm * 0.5, h, 0)), tp)
		if genre == &"papillon":
			_pose(lot, f, mur, xf * _bloc(l, rise * k_toit, 0.3, Vector3(0, h, 0.15 - w * 0.5)), th)
		if genre == &"papillon" or genre == &"mono":
			_pose(lot, f, mur, xf * _bloc(l, rise * k_toit * (1.0 if genre == &"mono" else 0.72), 0.3, Vector3(0, h, w * 0.5 - 0.15)), th)
	_dur(f, xf, Vector3.ZERO, lm, wm, bas, h, "Un mur")
	if genre == &"plat":
		_dur(f, xf, Vector3.ZERO, lm, wm, h, h + 0.5, "Un toit")
	else:
		var ct := Vector3(xt, 0, 0)
		_dur(f, xf, ct, lt, wt, y0 - 0.25, y0 + maxf(rise * 0.3, 0.35), "Un toit")
		var k := 0.85 if genre in [&"mono", &"papillon"] else 0.7
		_dur(f, xf, ct, lt, wt * k, y0, y0 + rise * 0.62, "Un toit")
		_dur(f, xf, ct, lt, wt * (k - 0.33), y0, y0 + rise, "Un toit")
	# --- cheminées et édicules
	var foyers := 1 if not f.grand else 1 + int(l / 18.0)
	if f.petit or f.clocher or (rang > 0 and r.randf() < 0.5):
		foyers = 0
	for i in foyers:
		var zc := r.randf_range(0.1, 0.2) * (1.0 if r.randf() < 0.5 else -1.0)
		var course: float = {&"croupe": 0.55, &"quatre_pans": 0.3}.get(genre, 0.7)  # le faîte est plus court sous une croupe
		var pc := Vector3(((i + 0.5) / foyers - 0.5) * l * course + l * 0.12 * course, y0 + rise * hauteur(genre, zc) + 0.5, zc * wt)
		var cx := xf * Transform3D(Basis(Vector3.UP, 0.0 if r.randf() < 0.5 else PI / 2), pc)
		var nom: StringName = &"technique" if genre == &"plat" and i % 2 == 0 else style.chem[r.randi() % style.chem.size()]
		_pose(lot, f, nom, cx, tb if mb[0] > 3 and mb[1] == 0 else Modeles.teintes(4, f.volet))
		_dur(f, cx, Vector3.ZERO, 3.2 if nom == &"technique" else 0.95, 2.6 if nom == &"technique" else 0.75, -0.6, 1.9, "Une cheminée")
		var fume: bool = r.randf() < 0.45 and nom != &"technique"
		if not proche and fume:
			_verrou.lock()
			fumees.append(Vector4(cx.origin.x, cx.origin.y + 1.9, cx.origin.z, r.randf()))
			_verrou.unlock()
	if not proche:
		return
	var entree := _entree(f, v, rang)
	for k in 4:
		if not k in v.clos:
			var tour := Basis(Vector3.UP, k * PI / 2)
			var face := xf * Transform3D(tour, tour * Vector3(0, 0, (w if k % 2 == 0 else l) * 0.5))
			_facade(lot, f, v, face, k, l if k % 2 == 0 else w, bois_des, saillie * 0.5, tb, th, deb, r, entree.y if entree.x == k else -1)
	if lot == null:
		return  # la suite n'est que décor
	# --- lucarnes
	if genre in [&"pignon", &"croupe", &"mansarde"] and not barre and not f.petit and not f.clocher and w > 7.0 and l > 8.0 and r.randf() < (0.7 if pente > 0.6 else 0.25):
		var nb := clampi(int(l / 6.5), 1, 6)
		for s: float in [-1.0, 1.0]:
			for i in nb:
				var z := 0.40 if genre == &"mansarde" else 0.27
				var y := y0 + rise * hauteur(genre, z)
				var pl := Vector3(((i + 0.5) / nb - 0.5) * l * 0.86, y + 0.1, s * z * wt)
				if not _occupe(f, v, xf * pl, 1.6):
					_pose(lot, f, style.lucarne, xf * Transform3D(Basis(Vector3.UP, 0.0 if s > 0.0 else PI), pl), t_toit)
	# --- angles
	for c in 4:
		var s: Vector2 = COINS[c]
		if (1 if s.x > 0 else 3) in v.clos or (0 if s.y > 0 else 2) in v.clos:
			continue
		var pc := xf * Vector3(s.x * (l * 0.5 + 0.1), 0.5, s.y * (w * 0.5 + 0.1))
		if _occupe(f, v, pc):
			continue
		pc.y = data.height_at(pc.x, pc.z)
		_pose(lot, f, &"congere_coin", _sur_la_pente(xf.basis * Basis(Vector3.UP, COINS_ANGLE[c]), pc, xf * Vector3(s.x * l * 0.5, 0, s.y * w * 0.5)))
		for e in n:
			var m: Array = mh if e >= bois_des else mb
			var nom: StringName = style.angle if m[0] < 4 else (style.angle_bas if e < bois_des or not barre else &"")
			if nom != &"":
				var d := saillie * 0.5 if e >= bois_des else 0.0
				_pose(lot, f, nom, xf * Transform3D(Basis(Vector3.UP, COINS_ANGLE[c]), Vector3(s.x * (l * 0.5 + d), e * ETAGE, s.y * (w * 0.5 + d))))


## Repère d'une congère : son pied suit la pente du terrain dans les deux sens.
func _sur_la_pente(b: Basis, sol: Vector3, o: Vector3) -> Transform3D:
	var dx := data.height_at(sol.x + b.x.x, sol.z + b.x.z) - sol.y
	var dz := data.height_at(sol.x + b.z.x * 1.8, sol.z + b.z.z * 1.8) - sol.y
	return Transform3D(Basis(b.x + Vector3(0, dx, 0), Vector3.UP, b.z + Vector3(0, dz / 1.8, 0)), Vector3(o.x, sol.y, o.z))


## La travée où le sol affleure le plancher : (face, travée), ou (-1, -1).
func _entree(f: Dictionary, v: Dictionary, rang: int) -> Vector2i:
	var choix := Vector2i(-1, -1)
	if rang > 0 and not v.barre:
		return choix
	var mieux := 1e9
	for k in 4:
		if k in v.clos:
			continue
		var large: float = v.l if k % 2 == 0 else v.w
		var prof: float = v.w if k % 2 == 0 else v.l
		var tour := Basis(Vector3.UP, k * PI / 2)
		var travees := maxi(roundi(large / 3.1), 1)
		for i in travees:
			if f.has("tour") and k == 3 and absf((i + 0.5) / travees - 0.5) * large < f.tour * 0.5 + 1.2:
				continue
			var x := (i + 0.5) * large / travees - large * 0.5
			var m: Vector3 = v.xf * (tour * Vector3(x, 1.0, prof * 0.5 + 1.4))
			var s: float = data.height_at(m.x, m.z) - v.xf.origin.y
			for q: float in [-0.5 * PERRONS[style.porte].x - 0.1, 0.0, 0.5 * PERRONS[style.porte].x + 0.1]:  # la neige contre le mur compte autant que celle du perron
				var a: Vector3 = v.xf * (tour * Vector3(x + q, 0, prof * 0.5 + 0.1))
				s = maxf(s, data.height_at(a.x, a.z) - v.xf.origin.y)
			if s > 0.3:
				continue
			var note := absf(s + 0.15) + (6.0 if s > 0.2 else 0.0) + absf(x) / large * 0.6 + fposmod(f.graine * (k + 3.0), 0.5)
			if not f.petit and not f.clocher and not _tient(style.porte, x, large):
				note += 1.5
			if f.clocher and k % 2 == 1:
				note -= 1.0
			if note < mieux and not _occupe(f, v, m, 0.9) and not _occupe(f, v, v.xf * (tour * Vector3(x, 1.0, prof * 0.5 + 0.1)), 0.9):
				mieux = note
				choix = Vector2i(k, i)
	return choix


## Vrai si cette entrée, posée à `x` du milieu, ne dépasse pas l'angle du mur.
static func _tient(porte: StringName, x: float, large: float) -> bool:
	return absf(x) + PERRONS[porte].x * 0.5 + (0.35 if porte == &"jac_porte" else 0.05) < large * 0.5


## Porte, perron jusqu'au sol et marches quand le terrain est plus bas.
func _porche(lot: Modeles.Lot, f: Dictionary, v: Dictionary, fixe: Transform3D, x: float, large: float, t: float) -> void:
	var nom: StringName = &"hall" if f.grand and (v.barre or int(f.graine) % 2 == 0) else style.porte
	if f.clocher:
		nom = &"egl_porte" if v.n > 1 else &"porte_simple"
	elif f.petit or not _tient(nom, x, large):
		nom = &"porte_simple"
	var p: Vector2 = PERRONS[nom]
	for q: float in [-0.5, 0.0, 0.5]:  # un porche large n'entre pas chez le voisin
		if _occupe(f, v, fixe * Vector3(q * p.x, 0.5, p.y), 0.1) or _occupe(f, v, fixe * Vector3(q * p.x, 0.5, p.y * 0.55), 0.1):
			nom = &"porte_simple"
	p = PERRONS[nom]
	_pose(lot, f, nom, fixe, t)
	var repere := Transform3D(fixe.basis, fixe.origin)
	_dalle(lot, f, repere, Vector3(0, 0, p.y * 0.5 - 0.1), p.x, p.y + 0.2, 0.02, "Un perron", p.y - ENCASTRE)
	match nom:
		&"nis_porte":
			_adosse(f, repere, 0.0, 2.1, 1.5, 0.0, 2.9, "Un sas d'entrée")
		&"jac_porte", &"hall", &"poi_porte":
			var z: float = {&"jac_porte": 1.5, &"hall": 1.5, &"poi_porte": 1.25}[nom]
			_adosse(f, repere, 0.0, 2.8 if nom == &"hall" else 2.6, z + 0.2, 0.0, 2.5, "Un porche")      # plein entre ses poteaux : on y tournait en rond
			_dur(f, repere, Vector3(0, 0, 0.9), p.x, 1.9, 2.4, 3.0, "Un porche")
		&"zer_porte", &"mar_porte":
			_dur(f, repere, Vector3(0, 0, 0.5), p.x, 1.0, 2.4, 3.0, "Un auvent")
	var z := p.y + 0.15
	var haut := -0.17
	for i in 14:
		var m := fixe * Vector3(0, 0, z)
		if haut < data.height_at(m.x, m.z) - fixe.origin.y + 0.06 or _occupe(f, v, m, 0.3):
			break
		_dalle(lot, f, repere, Vector3(0, 0, z), minf(p.x * 0.8, 2.2), 0.32, haut, "Un escalier")
		z += 0.3
		haut -= 0.17


## Annexe posée sur une assise de pierre qui rattrape la pente. Faux si la place manque.
func _annexe(lot: Modeles.Lot, f: Dictionary, v: Dictionary, nom: StringName, fixe: Transform3D) -> bool:
	var t: Vector3 = ANNEXES[nom]
	var c := fixe * Vector3(0, 0, t.y * 0.5 + 0.04)
	var e := data.footprint(c.x, c.z, t.x, t.y, atan2(fixe.basis.x.z, fixe.basis.x.x))
	var haut := e.y + 0.06 - fixe.origin.y
	if e.y - e.x > 1.3 or haut > 1.0:
		return false
	for x: float in [-0.5, 0.0, 0.5]:
		if _occupe(f, v, fixe * Vector3(x * t.x, 0.5, t.y), 0.4):
			return false
	if f.fin or lot == null:
		_dalle(lot, f, fixe, Vector3(0, 0, t.y * 0.5 + 0.02), t.x + 0.1, t.y, haut, "Une assise", maxf(t.y - ENCASTRE, 0.0))
	_pose(lot, f, nom, fixe.translated_local(Vector3(0, haut, 0)))
	_adosse(f, fixe, 0.0, t.x, t.y, haut, haut + t.z, {&"nis_escalier": "Une citerne", &"ratelier": "Un râtelier à skis"}.get(nom, "Un tas de bois"))
	return true


func _facade(lot: Modeles.Lot, f: Dictionary, v: Dictionary, face: Transform3D, k: int, large: float, bois_des: int, saillie: float, tb: float, th: float, deb: float, r: RandomNumberGenerator, entree: int) -> void:
	var n: int = v.n
	var genre: StringName = v.genre
	var barre: bool = v.barre
	var pignon := k % 2 == 1
	var travees := maxi(roundi(large / 3.1), 1)
	var lt := large / travees
	var seul: bool = f.volumes.size() < 2 and f.autour.is_empty()
	var devant := face * Vector3(0, 0, 1.5)
	var dehors := data.height_at(devant.x, devant.z) - face.origin.y
	# la belle façade regarde l'aval ; l'entrée est là où le sol affleure
	var belle: bool = barre and k == 0 or not barre and not f.petit and not f.clocher and (dehors < f.haut - 0.6 or k == int(f.graine) % 2)
	# sol au pied du mur et au bord d'un balcon, par limite de travée
	var pied := PackedFloat32Array()
	var bord := PackedFloat32Array()
	for i in travees + 1:
		var x := i * lt - large * 0.5
		var a := face * Vector3(x, 0, 0.1)
		var b := face * Vector3(x, 0, 1.5)
		pied.append(data.height_at(a.x, a.z) - face.origin.y)
		bord.append(data.height_at(b.x, b.z) - face.origin.y)
	var prof: float = 1.5
	for e in n:
		var haut_ := e >= bois_des
		var t := th if haut_ else tb
		var y := e * ETAGE
		var b0 := 0
		var b1 := travees - 1
		if belle and e > 0 and travees > 3 and not pignon and not barre:
			b0 = r.randi_range(0, 1)
			b1 -= r.randi_range(0, 1)
		if lot == null and e > 0 and not belle:
			continue  # un mur sans balcon n'ajoute aucun volume
		var suite := -1  # première travée du balcon en cours
		for i in travees + 1:
			var x := (i + 0.5) * lt - large * 0.5
			var avance := saillie if haut_ else 0.0
			var fixe := face * Transform3D(Basis(), Vector3(x, y, avance))
			var cache := i == travees or not seul and (_occupe(f, v, fixe * Vector3(0.35 - lt * 0.5, 0.5, 0.1), 0.1) or _occupe(f, v, fixe * Vector3(lt * 0.5 - 0.35, 0.5, 0.1), 0.1) or _occupe(f, v, fixe * Vector3(0, 0.5, 0.1), 0.1))
			var balcon: bool = not cache and belle and e > 0 and i >= b0 and i <= b1 and maxf(maxf(bord[i], bord[i + 1]), maxf(pied[i], pied[i + 1])) < y - 0.35
			if balcon and not seul:
				for q: float in [-0.5, 0.0, 0.5]:
					balcon = balcon and not _occupe(f, v, fixe * Vector3(q * lt, -0.5, 1.6), 0.15, 0.9) and not _occupe(f, v, fixe * Vector3(q * lt, -0.5, 0.8), 0.15)
			if balcon and suite < 0:
				suite = i
			elif not balcon and suite >= 0:  # fin d'une file : ses deux retours et son volume
				var xa := suite * lt - large * 0.5
				var xb := i * lt - large * 0.5
				for q: float in [xa, xb]:
					_pose(lot, f, &"tig_joue" if barre else style.joue, face * Transform3D(Basis(), Vector3(q, y, avance)))
				_adosse(f, face, (xa + xb) * 0.5, xb - xa, prof, y - 0.35, y + 1.15, "Un balcon")
				if not barre:  # jambes de force, sous la moitié du plancher
					_adosse(f, face, (xa + xb) * 0.5, xb - xa, prof * 0.5, y - 0.9, y - 0.35, "Un balcon")
				suite = -1
			if cache or lot == null and e > 0:
				continue
			var pos := fixe * Transform3D(Basis.from_scale(Vector3(lt, 1, 1)), Vector3.ZERO)
			var milieu := face * Vector3(x, 0, 0.1)
			var sol := maxf(maxf(pied[i], pied[i + 1]), data.height_at(milieu.x, milieu.z) - face.origin.y)
			# tiré par travée, pas à la suite : le calcul des volumes saute des étages sans rien décaler
			var hasard := fposmod(sin(f.graine * 12.9898 + k * 78.233 + e * 37.719 + i * 4.581) * 43758.5453, 1.0)
			var tirage := int(hasard * 9973.0)
			if e == 0:
				if i == entree:
					_porche(lot, f, v, fixe, x, large, t)
					continue
				if i == entree + 1 and entree >= 0 and hasard < 0.4:
					if _annexe(lot, f, v, &"ratelier", fixe.translated_local(Vector3(0.3, 0, 0)) if lt > 3.4 else fixe):
						continue
				var modele := tirage % 3
				if lot != null:
					var g := fixe * Vector3(0, 0, 0.1)
					g.y = face.origin.y + (pied[i] + pied[i + 1]) * 0.5
					var c := _sur_la_pente(face.basis, g, fixe.origin)
					c.basis.x = face.basis.x * lt * 1.01 + Vector3(0, pied[i + 1] - pied[i], 0)
					_pose(lot, f, StringName("congere_%d" % modele), c)
			var neige := sol - y + 0.04
			if neige > 1.6:
				continue
			if e == 0:
				var affleure := pied[i] > -0.9 and pied[i + 1] > -0.9
				if f.grand and belle and affleure and sol < 0.35 and hasard < 0.55:
					_pose(lot, f, &"vitrine", fixe, Modeles.teintes(0, tirage % 4))
					continue
				if not f.grand and not belle and not f.clocher and hasard < 0.18:
					if _annexe(lot, f, v, &"nis_escalier" if id == "niseko" else StringName("bois_%d" % (tirage % 2)), fixe):
						continue
				if id == "markstein" and i == 0 and not pignon and not f.grand and not f.clocher and lt > 2.6 and affleure and sol < 0.2:
					_pose(lot, f, &"mar_grange", fixe, t)
					_dalle(lot, f, Transform3D(fixe.basis, fixe.origin), Vector3(0, 0, 0.5), 2.9, 1.2, 0.02, "Une rampe")
					continue
			if f.clocher:
				if e == 0 and not pignon:
					_fenetre(lot, f, [&"egl_fen_a", &"egl_fen_b"] if n > 1 else [&"egl_fen_b"], fixe, t, neige)
				continue
			if barre and k == 0 and e > 0:
				if balcon:
					_pose(lot, f, f.loggia, pos, t)
					_pose(lot, f, f.balcon, pos, t)
				else:
					_fenetre(lot, f, [&"zer_fen_c"] if lt < 2.5 else [f.fen, f.petite], fixe, t, neige)
				continue
			if barre and e == n - 1 and n > 3:
				if neige < 0.0:
					_pose(lot, f, &"tig_couronne", pos, Modeles.teintes(4, f.couverture))
				continue
			if balcon:
				_pose(lot, f, f.balcon, pos, t)
				if ((i + e) % 2 == 0 or f.grand) and lt > 2.75:
					_pose(lot, f, f.baie, fixe, t)
					continue
			if (not belle and hasard < 0.36 and hasard > 0.18) or (f.petit and i != travees / 2):
				continue
			_fenetre(lot, f, [&"zer_fen_c"] if lt < 2.5 else ([f.fen, f.petite] if belle or not pignon and not f.petit else [f.petite]), fixe, t, neige)
	var egout := n * ETAGE - deb * _pente(f, genre) - 0.02
	if not pignon and not barre and genre in [&"pignon", &"croupe", &"quatre_pans"]:
		for i in travees:
			var pg := face * Vector3((i + 0.5) * lt - large * 0.5, egout, deb + saillie)
			if r.randf() < 0.45 and lot != null and not _occupe(f, v, pg, 0.3):
				_pose(lot, f, StringName("glacons_%d" % (i % 2)), face * _bloc(lt, 1, 1, Vector3((i + 0.5) * lt - large * 0.5, egout, deb + saillie)))
	if pignon and genre in [&"pignon", &"croupe", &"mansarde"]:
		var rise := large * 0.5 * _pente(f, genre)
		if rise > 2.5 and not f.petit and not f.clocher and not _occupe(f, v, face * Vector3(0, n * ETAGE + 0.5, 0.1)):
			var pied_y := data.height_at(face.origin.x, face.origin.z) - face.origin.y
			_fenetre(lot, f, [f.petite], face * _bloc(0.95, 0.95, 1, Vector3(0, n * ETAGE - 0.25, saillie)), th, pied_y - n * ETAGE + 0.35)
		if id == "jackson_hole" and genre == &"pignon":
			_pose(lot, f, &"jac_ferme", face * Transform3D(Basis(Vector3(0, 0, 1), Vector3(0, rise, 0), Vector3(-large, 0, 0)), Vector3(0, n * ETAGE, saillie)))
	if entree >= 0 and f.grand and not _occupe(f, v, face * Vector3(large * 0.32, 2.7, 0.6), 0.2):
		_pose(lot, f, &"enseigne", face * Transform3D(Basis(), Vector3(large * 0.32, 2.7, saillie)), Modeles.teintes(0, r.randi_range(0, 3)))


## Raccard ou mazot : grenier de madriers perché sur ses pierres plates.
func _raccard(lot: Modeles.Lot, f: Dictionary, proche: bool) -> void:
	var v: Dictionary = f.volumes[0]
	var l := maxf(v.l * 0.86, 2.8)
	var w := maxf(v.w * 0.86, 2.6)
	var xf: Transform3D = v.xf
	# la porte s'ouvre du côté où le sol est le plus proche
	var libre: Array[float] = [0.0, 0.0]
	for i in 2:
		var m := xf * Vector3((l * 0.5 + 1.1) * (1.0 if i == 0 else -1.0), 0.5, 0)
		libre[i] = data.height_at(m.x, m.z) - xf.origin.y - (100.0 if _occupe(f, v, m, 0.3) else 0.0)
	if libre[1] > libre[0]:
		xf = xf * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	var pied := maxf(libre[0], libre[1])
	var th := Modeles.teintes([0, 1, 3][int(f.graine) % 3], f.volet, 1)
	var h: float = ETAGE * 0.92 * v.n
	var bas: float = f.bas
	var pente: float = f.pente
	_pose(lot, f, &"socle_mur", xf * _bloc(l, 0.1 - bas, w, Vector3(0, bas, 0)))
	if proche:
		_pose(lot, f, &"zer_pilotis", xf * _bloc(l, 1, w, Vector3(0, 0.1, 0)), th)
	_pose(lot, f, &"corps" if proche else &"corps_loin", xf * _bloc(l, h, w, Vector3(0, 1.45, 0)), th)
	var ds := _debords(f, {"xf": xf, "l": l, "w": w}, 0.85)
	var deb := minf(minf(ds[0], ds[1]), minf(ds[2], ds[3]))
	var wt := w + deb * 2.0
	var rise := wt * 0.5 * pente
	_pose(lot, f, &"toit_pignon_lauze" if proche else &"toit_pignon_loin", xf * _bloc(l + deb * 2.0, rise, wt, Vector3(0, 1.65 + h - deb * pente, 0)))
	for s: float in [-1.0, 1.0]:
		_pose(lot, f, &"pointe_pignon", xf * _bloc(1, rise * w / wt, w, Vector3(s * l * 0.5, 1.45 + h, 0)), th)
	_dur(f, xf, Vector3.ZERO, l, w, bas, 0.1, "Un socle")
	for c in COINS:
		_dur(f, xf, Vector3(c.x * l * 0.42, 0, c.y * w * 0.42), 0.6, 0.6, 0.1, 1.45, "Un pilotis")
	_dur(f, xf, Vector3.ZERO, l, w, 1.2, 1.45 + h, "Un mur")
	_dur(f, xf, Vector3.ZERO, l + deb * 2.0, wt, 1.4 + h - deb * pente, 1.65 + h + rise * 0.3, "Un toit")
	_dur(f, xf, Vector3.ZERO, l + deb * 2.0, wt * 0.4, 1.45 + h, 1.65 + h + rise - deb * pente, "Un toit")
	if not proche:
		return
	var seuil := xf * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(l * 0.5, 1.45, 0))
	_pose(lot, f, &"zer_raccard_porte", seuil, th)
	if pied > -3.5 and pied < 1.2:
		var bout := seuil * Vector3(0, 0, 0.8)
		var course := 1.55 - (data.footprint(bout.x, bout.z, 0.8, 0.5, atan2(seuil.basis.x.z, seuil.basis.x.x)).x - xf.origin.y)
		_pose(lot, f, &"zer_echelle", seuil * _bloc(1, course, 1, Vector3.ZERO))
		_dur(f, seuil, Vector3(0, 0, 0.55), 0.7, 0.9, -course, 0.0, "Une échelle")
	var mur := xf * Transform3D(Basis(), Vector3(0, 1.45, w * 0.5))
	if int(f.graine * 7.0) % 2 == 0:
		_fenetre(lot, f, [&"zer_fen_c"], mur, th, data.height_at(mur.origin.x, mur.origin.z) - mur.origin.y + 0.1)
	for c in 4:
		var s: Vector2 = COINS[c]
		for e: int in v.n:
			_pose(lot, f, &"zer_angle", xf * Transform3D(Basis(Vector3.UP, COINS_ANGLE[c]).scaled(Vector3(1, 0.92, 1)), Vector3(s.x * l * 0.5, 1.45 + e * ETAGE * 0.92, s.y * w * 0.5)))
