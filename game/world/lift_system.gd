class_name LiftSystem
extends Node3D
## Pose les remontées (gares, pylônes, câbles, voies) et anime leurs véhicules.
## Sièges et cabines suivent une texture de trajet, sans calcul par véhicule ici.

const PAINTS := [Palette.VERMILION, Palette.SNOW_DEEP, Palette.SPRUCE_LIT, Palette.YELLOW, Palette.STEEL, Palette.WOOD_OLD]
const PRES := 115.0          ## en deçà, modèles détaillés
const LOIN := 2600.0
const PAS := 2048            ## échantillons d'un tour de ligne
const FENETRE := 18          ## véhicules détaillés de chaque côté

const FIL_BAS := 0.85        ## hauteur de la corde du fil neige
const FIL_RAYON := 0.5
const PORTILLON := 1.35      ## entraxe : un skieur passe entre deux bornes
const AUTOUR := 25.0         ## en mètres : au-delà, un véhicule n'a pas besoin d'être dur
const REGARD := 6.0       ## en mètres : poids du regard quand plusieurs remontées sont à portée

static var releve: Variant    ## un tableau ici, et les tests y trouvent tout ce qui a été posé

var lifts: Array[Lift] = []
var station: StationData
var solids: Solids         ## registre commun des volumes durs, donné par World
var _solids: Array[Dictionary] = []   ## volumes des gares, pour que la caméra n'y entre pas
var _cases := {}      ## les mêmes au sol, pour le skieur : case de 64 m -> volumes au format de Village
var traversees := 0   ## gares laissées ouvertes parce qu'une vraie piste passe dedans
var _loops := {}      ## Lift -> {pres, loin, noeud, nombre}
var _shuttles := {}   ## Lift -> Array[Node3D]
var _mats: Array[ShaderMaterial] = []
var _murs: Array
var _livrees: Array
var _pris: Lift
var perche: Array[Vector3] = []          ## téléski du joueur : bas et haut de la tige (monde), à tenir ; vide ailleurs
var _tires := {}                         ## Lift -> {véhicule: [appui, haut, image, appui sous le câble, retour]} : perches tenues, ou qu'on vient de lâcher
var _a_envoyer := {}
## Archet, puis rondelle : appui et bas de tige dans le modèle, coupe et longueurs raides (vehicules.gdshader),
## et place de l'appui sur le corps du skieur.
const PERCHES := {
	"perche_t": [Vector3(0, -3.44, 0), Vector3(0, -3.44, 0), Vector3(-3.36, 0.6, 2.6), Vector3(0.26, 0.76, 0.17)],
	"perche_ronde": [Vector3(0, -3.34, 0.14), Vector3(0, -3.30, -0.22), Vector3(-3.20, 1.4, 3.05), Vector3(0, 0.74, 0.23)],
}
const TRAINE := 0.47                     ## le skieur suit le câble : recul par mètre de hauteur de câble
var _mobiles: Array[Solids.Solid] = []   ## véhicules à portée du skieur, reposés à chaque pas
var _ici := Vector3.INF   ## caméra à l'image précédente
var _profils := {}    ## Lift -> [hauteurs du rail, passages en tunnel], un point tous les 2,5 m
var _voies := {}      ## case de 4 m -> tronçons de voie déjà posés
var _abords: Array[Callable] = []   ## panneaux et cabanes, placés quand toutes les gares sont inscrites
var _nues := {}       ## 2 x remontée + bout : gares sans halle, parce que celle d'une voisine est déjà là
var _maisons := {}    ## bâtiments par case de 64 m
var _reserves := {}   ## places gardées par les abords des gares, au format de Volumes, par case de 64 m


func setup(data: StationData) -> void:
	station = data
	var acier := Palette.STEEL.lerp(Palette.PAPER, 0.42)
	_murs = [Palette.PAPER, Palette.WOOD_NEW.lerp(Palette.WOOD_OLD, 0.45), acier, Palette.WOOD_OLD, Palette.STONE]
	var sombre := Palette.STEEL.lerp(Palette.INK, 0.55)
	_livrees = {
		"zermatt": [Palette.VERMILION, sombre, Palette.VERMILION, Palette.SNOW_DEEP],
		"tignes_val_disere": [Palette.SNOW_DEEP, Palette.VERMILION, sombre, Palette.YELLOW],
		"jackson_hole": [Palette.VERMILION, Palette.SPRUCE, sombre, Palette.WOOD_OLD],
		"poiana_brasov": [Palette.YELLOW, Palette.VERMILION, Palette.SPRUCE_LIT, Palette.SNOW_DEEP],
		"niseko": [Palette.SNOW_DEEP, Palette.STEEL, Palette.VERMILION, Palette.SPRUCE_LIT],
		"markstein": [Palette.SPRUCE_LIT, Palette.YELLOW, Palette.VERMILION, Palette.SNOW_DEEP],
	}.get(Palette.modele(data.id), PAINTS)
	var fiches: Array = data.doc.lifts
	lifts.resize(fiches.size())
	for voie: bool in [true, false]:    # les voies d'abord : les câbles passent au-dessus de leur hauteur réelle
		for i in fiches.size():
			if (fiches[i].kind == "funiculaire") == voie:
				lifts[i] = Lift.create(fiches[i], i, data, _batis)
				if voie:
					_ouvrage_voie(lifts[i])
	var pres := {}   # case de 160 m -> Lot détaillé
	var loin := {}   # case de 640 m -> Lot léger
	_survoler()
	_partager_halles()
	for l in lifts:
		if l.aerial() or l.kind == "teleski":
			for k in l.pylons:
				_pylon(_case(pres, l.supports[k], 160.0), _case(loin, l.supports[k], 640.0), l, k)
			_cable(l)
		elif l.kind == "tapis":
			_tapis(l, pres)
		else:
			_voie(l, pres, loin)
		_gares(l, pres, loin)
		if l.shuttle():
			_navettes(l)
		elif l.aerial() or l.kind == "teleski":
			_vehicules(l)
	for f in _abords:
		f.call()
	_abords.clear()
	_noeuds(pres, Vector2(-1.0, PRES), 160.0, true)
	_noeuds(loin, Vector2(PRES, 1e9), 640.0, false)


func _case(cases: Dictionary, p: Vector3, taille: float) -> Modeles.Lot:
	var c := Vector2i(floori(p.x / taille), floori(p.z / taille))
	if not cases.has(c):
		cases[c] = Modeles.Lot.new()
	return cases[c]


func _noeuds(cases: Dictionary, portee: Vector2, taille: float, ombre: bool) -> void:
	var mat := _matiere(portee)
	if releve is Array:
		(releve as Array).append_array(cases.values())
	for c: Vector2i in cases:
		var racine := Node3D.new()
		(cases[c] as Modeles.Lot).noeuds(racine, mat, 40.0,
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON if ombre else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		for n: GeometryInstance3D in racine.get_children():
			n.visibility_range_end = PRES + taille if ombre else 5200.0
		add_child(racine)


func _matiere(portee: Vector2, shader := "remontees") -> ShaderMaterial:
	var m := Modeles.matiere(_murs, _livrees, portee, shader)
	if shader == "remontees" and portee != Vector2(-1.0, 1e9):  # les autres n'ont pas besoin de la caméra
		_mats.append(m)
	return m


func _teinte(l: Lift, mur := 0, motif := 0) -> float:
	return Modeles.teintes(mur, l.index % 4, motif)


## Pose un modèle détaillé et, s'il existe, sa version lointaine.
func _pose(pres: Modeles.Lot, loin: Modeles.Lot, nom: String, xf: Transform3D, graine: float, t: float, leger := true) -> void:
	var c := Vector2(xf.origin.x, xf.origin.z)
	# une gare agrandie grandit en bloc : ses pièces ne s'écartent pas les unes des autres
	var bloc := "_bloc" if nom.begins_with("gare_") and not xf.basis.get_scale().is_equal_approx(Vector3.ONE) else ""
	pres.pose(nom + bloc, xf, c, graine, t)
	if leger:
		loin.pose(nom + "_m" + bloc, xf, c, graine, t)


# ---------------------------------------------------------------- ligne

func _pylon(pres: Modeles.Lot, loin: Modeles.Lot, l: Lift, k: int) -> void:
	var haut := l.supports[k]
	var sol := station.height_at(haut.x, haut.z)
	var dir := l.supports[k + 1] - l.supports[k - 1]
	var b := Basis.looking_at(Vector3(dir.x, 0, dir.z).normalized())
	var graine := l.index * 13.7 + k * 3.1
	var trois := l.kind == "telecabine" and int(l.info.seats) >= 16
	var tete: String = {"telesiege": "tete_siege", "telecabine": "tete_cabine", "telepherique": "tete_tram", "teleski": "tete_teleski"}[l.kind]
	var fut: String = {"telesiege": "fut_tube", "telecabine": "fut_gros", "telepherique": "fut_treillis", "teleski": "fut_teleski"}[l.kind]
	if trois:
		tete = "tete_3s"
	var h := haut.y - sol
	if trois or (l.kind == "telecabine" and h > 30.0):
		fut = "fut_treillis"
	elif l.kind == "telesiege" and h > 16.0:
		fut = "fut_gros"
	var dessus: float = {"tete_siege": 1.0, "tete_cabine": 1.0, "tete_tram": -1.2, "tete_3s": -1.2, "tete_teleski": 0.42}[tete]
	var pente := clampf(dir.y / Vector2(dir.x, dir.z).length(), -0.7, 0.7)
	var sommet := haut.y + dessus
	var base := sol
	var pieds: Array[Vector3] = []
	var serre := 1.0
	if fut == "fut_treillis":
		serre = clampf((sommet - sol) / 20.0, 0.5, 1.0)    # un pylône bas s'écarte moins : la cabine passe entre les pieds
		var part := clampf((haut.y - float(Lift.DESSOUS[l.kind]) - sol) / (sommet - sol), 0.0, 1.0)
		serre = minf(serre, (l.side - float(Lift.DEMI[l.kind]) * Lift.ampleur(l.info) - 0.3) / (3.6 - 2.3 * part))    # il s'affine vers le haut : jugé au bas de la cabine
		for sx: float in [-3.6, 3.6]:
			for sz: float in [-3.0, 3.0]:
				pieds.append(Vector3(sx, 0, sz) * serre)
		for p: Vector3 in pieds:
			var q := haut + b * p
			base = maxf(base, station.height_at(q.x, q.z))
	else:
		pieds = [Vector3.ZERO]
	base += 0.25 if fut != "fut_teleski" else 0.12
	var cote: float = {"fut_tube": 1.7, "fut_gros": 2.6, "fut_treillis": 1.6, "fut_teleski": 0.7}[fut]
	for p: Vector3 in pieds:
		var q := haut + b * p
		_fondation(pres, "socle", b, Vector3(q.x, base + 0.05, q.z), Vector2(cote, cote), graine, _teinte(l), "Un socle de pylône")
	_pose(pres, loin, fut, Transform3D(b.scaled_local(Vector3(serre, sommet - base, serre)), Vector3(haut.x, base, haut.z)), graine, _teinte(l, 2))
	_pose(pres, loin, tete, Transform3D(b * Basis(Vector3.RIGHT, atan(pente)).scaled_local(Vector3(l.side / float(Lift.SIDE[l.kind]), 1, 1)), haut), graine, _teinte(l, 2))
	if fut == "fut_treillis":
		for p: Vector3 in pieds:
			for e in 2:    # les membrures se resserrent : deux tronçons par pied
				var c := Vector3(p.x, 0, p.z) * lerpf(1.0, 0.36, (e * 3.0 + 1.5) / (sommet - base))
				var q := haut + b * c
				solids.add_round(q.x, q.z, 0.3, base + e * 3.0, base + e * 3.0 + 3.0, "Un pylône")
		for s: float in [-1.0, 1.0]:   # croisillons du bas : on contourne le pylône, on ne le traverse pas
			_dur(Transform3D(b, haut), Vector3(s * 3.4 * serre, 0, 0), Vector2(0.2, 5.6 * serre), base, base + 2.6, "Un pylône")
			_dur(Transform3D(b, haut), Vector3(0, 0, s * 2.8 * serre), Vector2(6.8 * serre, 0.2), base, base + 2.6, "Un pylône")
		_dur(Transform3D(b, haut), Vector3.ZERO, Vector2(3.0, 2.6) * serre, base + 9.0, sommet, "Un pylône")
	else:
		solids.add_round(haut.x, haut.z, {"fut_tube": 0.46, "fut_gros": 0.76, "fut_teleski": 0.2}[fut], sol - 1.0, sommet, "Un pylône")
	if fut in ["fut_tube", "fut_gros"] and station.piste_distance(haut.x, haut.z) > -3.0:
		var e := 1.0 if fut == "fut_tube" else 1.5
		_pose(pres, loin, "matelas", Transform3D(b.scaled_local(Vector3(e, 1, e)), Vector3(haut.x, base, haut.z)), graine, _teinte(l), false)
		solids.add_round(haut.x, haut.z, 0.74 * e, sol - 1.0, base + 2.1, "Un pylône")


## Massif de béton : du dessus voulu jusque sous le point le plus bas de son emprise.
func _fondation(lot: Modeles.Lot, nom: String, b: Basis, dessus: Vector3, taille: Vector2, graine: float, t: float, label: String) -> void:
	var angle := atan2(b.x.z, b.x.x)
	var bas := station.footprint(dessus.x, dessus.z, taille.x + 0.4, taille.y + 0.4, angle).x - 0.5
	bas = minf(bas, dessus.y - 0.6)
	lot.pose(nom, Transform3D(b.scaled_local(Vector3(taille.x, dessus.y - bas, taille.y)), Vector3(dessus.x, bas, dessus.z)), Vector2(dessus.x, dessus.z), graine, t)
	solids.add_box(dessus.x, dessus.z, taille.x, taille.y, angle, bas, dessus.y, label)


## Volume dur décrit dans le repère d'une pièce : `c` centre local, `taille` en x et z, bas et haut en y du monde.
func _dur(xf: Transform3D, c: Vector3, taille: Vector2, bas: float, haut: float, label: String) -> void:
	var o := xf * c
	var e := Vector2(xf.basis.x.length(), xf.basis.z.length())
	solids.add_box(o.x, o.z, taille.x * e.x, taille.y * e.y, atan2(xf.basis.x.z, xf.basis.x.x), bas, haut, label)


## Massif qui suit la pente d'un tronçon (xf : z = sa longueur) : des marches de 25 cm au plus.
func _dur_long(xf: Transform3D, large: float, bas: float, haut: float, label: String) -> void:
	var n := clampi(ceili(absf(xf.basis.z.y) / 0.25), 1, 12)
	for i in n:
		var o := xf * Vector3(0, 0, (i + 0.5) / n - 0.5)
		_dur(xf, Vector3(0, 0, (i + 0.5) / n - 0.5), Vector2(large, 1.0 / n), o.y - bas, o.y - haut, label)


## Brins d'une ligne. Le câble tracteur fait le tour des poulies ; les porteurs entrent dans le mur du fond.
func _cable(l: Lift) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 0
	var trois := l.kind == "telecabine" and int(l.info.seats) >= 16
	var ecarts: Array[float] = []
	if l.kind == "telepherique":
		ecarts = [-0.4, 0.4]
	elif trois:
		ecarts = [-0.3, 0.3]
	var a := l.at(0.0)
	var z := l.at(l.length)
	var recul := 11.8 if l.kind == "telepherique" else 8.4 * Lift.ampleur(l.info)
	for s: float in [-1.0, 1.0]:
		for e: float in ecarts:
			var porteur := PackedVector3Array()
			porteur.append(_ecarte(l, 0, s * l.side + e, 0.0) + a.basis.z * recul)
			for k in l.pts.size():
				porteur.append(_ecarte(l, k, s * l.side + e, 0.0))
			porteur.append(_ecarte(l, l.pts.size() - 1, s * l.side + e, 0.0) - z.basis.z * recul)
			n = _brin(st, porteur, 0.06, n)
	var y := -0.45 if l.kind == "telepherique" else (-0.15 if trois else 0.0)
	var boucle := PackedVector3Array()
	for k in l.pts.size():
		boucle.append(_ecarte(l, k, l.side, y))
	for k in range(1, 16):
		boucle.append(l.pts[-1] + Vector3(0, y, 0) + z.basis.x.rotated(Vector3.UP, PI * k / 16.0) * l.side)
	for k in range(l.pts.size() - 1, -1, -1):
		boucle.append(_ecarte(l, k, -l.side, y))
	for k in range(1, 16):
		boucle.append(l.pts[0] + Vector3(0, y, 0) + (-a.basis.x).rotated(Vector3.UP, PI * k / 16.0) * l.side)
	boucle.append(boucle[0])
	_brin(st, boucle, 0.03 if l.kind == "teleski" else (0.035 if l.kind == "telepherique" else 0.05), n)
	_noeud_cable(st, l)


func _ecarte(l: Lift, k: int, cote: float, y: float) -> Vector3:
	var dir := l.pts[mini(k + 1, l.pts.size() - 1)] - l.pts[maxi(k - 1, 0)]
	return l.pts[k] + Vector3(dir.x, 0, dir.z).normalized().cross(Vector3.UP) * cote + Vector3(0, y, 0)


func _brin(st: SurfaceTool, ligne: PackedVector3Array, diametre: float, n: int) -> int:
	for k in ligne.size():
		var dir := ligne[mini(k + 1, ligne.size() - 1)] - ligne[maxi(k - 1, 0)]
		for u: float in [-1.0, 1.0]:
			st.set_normal(dir.normalized())
			st.set_uv(Vector2(u, diametre))
			st.add_vertex(ligne[k])
		if k > 0:
			for j: int in [0, 1, 2, 2, 1, 3]:
				st.add_index(n - 2 + j)
		n += 2
	return n


func _noeud_cable(st: SurfaceTool, l: Lift) -> void:
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	if not Modeles._materials.has("cable"):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/cable.gdshader")
		Modeles._materials["cable"] = m
	node.material_override = Modeles._materials["cable"]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = 4.0
	node.visibility_range_end = LOIN + l.length * 0.5
	add_child(node)


func _tapis(l: Lift, pres: Dictionary) -> void:
	if l.info.get("osm", "") == "rope_tow":
		_fil_neige(l, pres)
		return
	var n := maxi(1, roundi(l.length / 2.5))
	for k in n:
		var a := _sur_rail(l, l.length * k / n)
		var b := _sur_rail(l, l.length * (k + 1) / n)
		var xf := Transform3D(Basis.looking_at(b - a).scaled_local(Vector3(1, 1, a.distance_to(b) + 0.04)), (a + b) * 0.5)
		_poser(pres, "tapis", xf, k, _teinte(l))
		_remblai(l, pres, xf, 1.5, 0.45, k)


## Lit maçonné sous un tronçon que la neige ne porte pas : `dessous` = du repère au bas du modèle.
func _remblai(l: Lift, cases: Dictionary, xf: Transform3D, large: float, dessous: float, g: float) -> void:
	var vide := 0.0
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.0, 0.5]:
			var q := xf * Vector3(x * large, -dessous, z)
			vide = maxf(vide, q.y - station.height_at(q.x, q.z))
	if vide <= 0.01:
		return
	var h := vide + 0.4
	_poser(cases, "soubassement", Transform3D(xf.basis.scaled_local(Vector3(large, h, 1.0)), xf * Vector3(0, -dessous + 0.03 - h, 0)), g, _teinte(l))
	if vide > 0.12:
		_dur_long(xf, large, h, dessous, "Un remblai")


## Fil neige : corde sans fin entre deux poulies debout ; le brin bas porte les poignées, le brin haut revient.
func _fil_neige(l: Lift, pres: Dictionary) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bas := PackedVector3Array()
	var loin := 0.0
	for k in l.pts.size():
		bas.append(station.ground(l.pts[k].x, l.pts[k].z) + Vector3(0, FIL_BAS, 0))
	for tour in 40:    # la corde est tendue : elle ne suit pas les creux, elle passe les bosses
		for k in range(1, bas.size() - 1):
			var sol := station.height_at(bas[k].x, bas[k].z) + FIL_BAS
			bas[k].y = clampf((bas[k - 1].y + bas[k + 1].y) * 0.5, sol, sol + 0.35)   # des galets la rabattent dans les creux
	var r := FIL_RAYON
	var boucle := PackedVector3Array()
	var f0 := Vector3(bas[1].x - bas[0].x, 0, bas[1].z - bas[0].z).normalized()
	var f1 := Vector3(bas[-1].x - bas[-2].x, 0, bas[-1].z - bas[-2].z).normalized()
	boucle.append_array(bas)
	for k in range(1, 12):
		boucle.append(bas[-1] + Vector3(0, r - cos(PI * k / 12.0) * r, 0) + f1 * sin(PI * k / 12.0) * r)
	for k in range(bas.size() - 1, -1, -1):
		boucle.append(bas[k] + Vector3(0, r * 2.0, 0))
	for k in range(1, 12):
		boucle.append(bas[0] + Vector3(0, r + cos(PI * k / 12.0) * r, 0) - f0 * sin(PI * k / 12.0) * r)
	boucle.append(bas[0])
	_brin(st, boucle, 0.028, 0)
	_noeud_cable(st, l)
	for k in bas.size() - 1:
		var a := bas[k]
		var d := bas[k + 1] - a
		var n := maxi(1, int(d.length() / 6.0))
		for i in n:
			_poser(pres, "poignee", Transform3D(Basis.looking_at(d.normalized()), a + d * (i + 0.5) / n), k + i, _teinte(l))
		loin += d.length()
		if loin > 24.0 and k > 0 and k < bas.size() - 2:
			loin = 0.0
			var b := Basis.looking_at(Vector3(d.x, 0, d.z).normalized())
			_poser(pres, "fil_appui", Transform3D(b, a), k, _teinte(l))
			var q := a + b.x * 0.55
			solids.add_round(q.x, q.z, 0.12, a.y - 1.5, a.y + 1.3, "Un poteau de fil neige")
	for bout in 2:
		var o := bas[0] if bout == 0 else bas[-1]
		var b := Basis.looking_at(f0 if bout == 0 else -f1)
		_poser(pres, "fil_bout", Transform3D(b, o), bout, _teinte(l))
		_dur(Transform3D(b, o), Vector3(0, 0, 0.55), Vector2(0.9, 1.0), o.y - 1.5, o.y + 1.5, "La poulie du fil neige")


func _poser(cases: Dictionary, nom: String, xf: Transform3D, graine: float, t: float) -> void:
	_case(cases, xf.origin, 160.0).pose(nom, xf, Vector2(xf.origin.x, xf.origin.z), graine, t)


## Profil de la voie ou du tapis : au ras de la neige, adouci, sauf sur un pont ou dans un vrai tunnel.
func _profil(l: Lift) -> Array:
	if _profils.has(l):
		return _profils[l]
	var n := maxi(2, ceili(l.length / 2.5))
	var sols := PackedFloat32Array()
	var y := PackedFloat32Array()
	var sous := PackedByteArray()
	for k in n + 1:
		var xf := l.at(l.length * k / n)
		var p := xf.origin
		var sol := -INF
		for t: float in [-1.0, 0.0, 1.0]:
			var q := p + xf.basis.x * t
			sol = maxf(sol, station.height_at(q.x, q.z))
		sols.append(sol + 0.05)
		sous.append(int(l.kind == "funiculaire" and p.y < sol - 2.2))
		y.append(p.y if sous[k] else (maxf(p.y, sol + 0.05) if l.kind == "funiculaire" else sol + 0.05))
	var debut := 0
	for k in range(1, n + 2):    # un creux de moins de 40 m vient du relief, pas d'un tunnel
		if k <= n and sous[k] == sous[debut]:
			continue
		if sous[debut] and k - debut < 16 and debut > 0 and k <= n:
			for j in range(debut, k):
				sous[j] = 0
				y[j] = sols[j]
		debut = k
	# La voie remonte au jour sur les 40 derniers mètres du tunnel, pas d'un coup à la bouche.
	for k in n:
		if sous[k] == sous[k + 1]:
			continue
		var sens := -1 if sous[k] else 1
		var bord := k if sous[k] else k + 1
		var saut := y[bord - sens] - y[bord]
		for j in 16:
			var i := bord + j * sens
			if i < 0 or i > n or not sous[i]:
				break
			y[i] += saut * (1.0 - j / 16.0)
	# On adoucit, puis on relève doucement là où le sol dépasserait : jamais enfoui, jamais de ressaut.
	var rayons := PackedByteArray()
	for k in n + 1:
		rayons.append(mini(6, mini(k, n - k)))
	for passe in 3:
		y = _moyenne(y, rayons)
	var manque := PackedFloat32Array()
	for k in n + 1:
		manque.append(0.0 if sous[k] else maxf(sols[k] - y[k], 0.0))
	var large := manque.duplicate()
	for k in n + 1:
		for j in range(maxi(k - 12, 0), mini(k + 12, n) + 1):
			large[k] = maxf(large[k], manque[j])
	large = _moyenne(_moyenne(large, rayons), rayons)
	for k in n + 1:
		y[k] += maxf(large[k], manque[k])
	# Un dos trop vif relève ses voisins, un creux trop vif se comble : la rampe ne casse pas.
	for passe in 40:
		for k in range(1, n):
			var e := y[k] - (y[k - 1] + y[k + 1]) * 0.5
			if (sous[k - 1] and sous[k] and sous[k + 1]) or absf(e) < 0.24:
				continue
			if e > 0.0:
				y[k - 1] += e - 0.24
				y[k + 1] += e - 0.24
			else:
				y[k] -= e + 0.24
	_profils[l] = [y, sous]
	return _profils[l]


func _moyenne(v: PackedFloat32Array, rayons: PackedByteArray) -> PackedFloat32Array:
	var r := v.duplicate()
	for k in v.size():
		var s := 0.0
		for j in range(k - rayons[k], k + rayons[k] + 1):
			s += v[j]
		r[k] = s / (rayons[k] * 2 + 1)
	return r


func _sous_terre(l: Lift, d: float) -> bool:
	var sous: PackedByteArray = _profil(l)[1]
	return sous[clampi(roundi(d / l.length * (sous.size() - 1)), 0, sous.size() - 1)] != 0


## Deux tracés relevés pour la même voie : un seul est posé.
func _deja_pose(l: Lift, m: Vector3) -> bool:
	var c := Vector2i(floori(m.x / 4.0), floori(m.z / 4.0))
	for i in [-1, 0, 1]:
		for j in [-1, 0, 1]:
			for v: Vector3 in _voies.get(c + Vector2i(i, j), []):
				if int(v.z) != l.index and Vector2(v.x - m.x, v.y - m.z).length() < 2.6:
					return true
	_voies.get_or_add(c, []).append(Vector3(m.x, m.z, l.index))
	return false


func _voie(l: Lift, pres: Dictionary, loin: Dictionary) -> void:
	var n := maxi(1, int(l.length / 5.0))
	var a := _sur_rail(l, 0.0)
	var dedans := _sous_terre(l, 0.0)
	for k in n:
		var b := _sur_rail(l, l.length * (k + 1) / n)
		var m := (a + b) * 0.5
		var sol := station.height_at(m.x, m.z)
		var tunnel := _sous_terre(l, l.length * k / n) or _sous_terre(l, l.length * (k + 1) / n)
		var double := _deja_pose(l, m)
		var g := float(k)
		if not tunnel and not double and a.distance_to(b) > 0.3:
			var xf := Transform3D(Basis.looking_at(b - a).scaled_local(Vector3(1, 1, a.distance_to(b) + 0.05)), m)
			_pose(_case(pres, m, 160.0), _case(loin, m, 640.0), "voie", xf, g, _teinte(l))
			if m.y > sol + 1.3:
				_poser(pres, "viaduc", xf, g, _teinte(l))
				_dur_long(xf, 2.4, 0.57, 0.05, "Un viaduc")
				_case(loin, m, 640.0).pose("viaduc", xf, Vector2(m.x, m.z), g, _teinte(l))
				if k % 3 == 0:
					var pied := station.footprint(m.x, m.z, 3.0, 3.0).x - 0.4
					var q := Transform3D(Basis.looking_at(Vector3(b.x - a.x, 0, b.z - a.z)).scaled_local(Vector3(1, m.y - pied, 1)), Vector3(m.x, pied, m.z))
					_poser(pres, "pile", q, g, _teinte(l))
					_dur(q, Vector3.ZERO, Vector2(2.2, 1.4), sol - 2.0, m.y - 0.3, "Une pile de viaduc")
					_case(loin, m, 640.0).pose("pile", q, Vector2(m.x, m.z), g, _teinte(l))
			else:
				_remblai(l, pres, xf, 2.1, 0.02, g)
		if tunnel != dedans and k > 0 and not double:
			var bouche := Transform3D(Basis.looking_at(Vector3(b.x - a.x, 0, b.z - a.z) * (1.0 if tunnel else -1.0)), station.ground(a.x, a.z))
			if a.y > bouche.origin.y + 0.3:    # dans une falaise : la bouche s'ouvre à hauteur de voie, sur un mur
				bouche.origin.y = a.y - 0.1
			var socle := bouche * Vector3(0, 0, -1.0)
			socle.y = a.y - 0.03
			if a.y > station.footprint(socle.x, socle.z, 9.2, 5.0, atan2(bouche.basis.x.z, bouche.basis.x.x)).x + 0.1:
				_fondation(_case(pres, m, 160.0), "soubassement", bouche.basis, socle, Vector2(9.2, 5.0), g, _teinte(l), "Un tunnel")
			_poser(pres, "portail", bouche, g, _teinte(l))
			var dans := (b - a if tunnel else a - _sur_rail(l, l.length * (k - 1) / n)).normalized() * (1.0 if tunnel else -1.0)
			var seuil := Transform3D(Basis.looking_at(dans).scaled_local(Vector3(1, 1, 0.8)), a + dans * 0.4)
			_poser(pres, "voie", seuil, g, _teinte(l))
			_remblai(l, pres, seuil.scaled_local(Vector3(1, 1, 1.8)), 2.1, 0.02, g)    # les traverses débordent du bout
			_case(loin, m, 640.0).pose("portail", bouche, Vector2(m.x, m.z), g, _teinte(l))
			for x: float in [-3.45, 3.45]:
				_dur(bouche, Vector3(x, 0, -1.5), Vector2(2.3, 3.0), bouche.origin.y - 5.0, bouche.origin.y + 5.0, "Un tunnel")
			_dur(bouche, Vector3(0, 0, -5.0), Vector2(8.6, 4.0), bouche.origin.y - 5.0, bouche.origin.y + 3.4, "Un tunnel")
		dedans = tunnel
		a = b


func _sur_rail(l: Lift, d: float) -> Vector3:
	var p := l.at(d).origin
	var y: PackedFloat32Array = _profil(l)[0]
	var u := clampf(d / l.length, 0.0, 1.0) * (y.size() - 1)
	var i := mini(int(u), y.size() - 2)
	p.y = lerpf(y[i], y[i + 1], u - i)
	return p


# ---------------------------------------------------------------- gares

func _gares(l: Lift, pres: Dictionary, loin: Dictionary) -> void:
	var ampleur := Lift.ampleur(l.info)
	for bout in 2:
		var p := l.pts[0] if bout == 0 else l.pts[-1]
		var q := l.pts[1] if bout == 0 else l.pts[-2]
		var f := Vector3(q.x - p.x, 0, q.z - p.z).normalized()
		if f == Vector3.ZERO:
			continue
		var b := Basis.looking_at(f)
		var sol := station.ground(p.x, p.z)
		var lp := _case(pres, p, 160.0)
		var ll := _case(loin, p, 640.0)
		var g := l.index * 7.3 + bout
		var nue := _nues.has(l.index * 2 + bout)
		var grand := b.scaled_local(Vector3(ampleur, 1, ampleur))   # poulie et halle à la largeur de la voie
		var xg := Transform3D(grand, p)
		var enseigne := Vector3(5.6, 0, -8.5)
		var cabane := Vector3.INF
		match l.kind:
			"telesiege":
				var nom := "gare_siege" if l.detachable else "gare_fixe"
				_pose(lp, ll, nom, xg, g, _teinte(l, 0 if l.detachable else 1, 0 if l.detachable else 2))
				_volumes(nom, xg, sol.y)
				if bout == 0:
					_abords.append(_portillons.bind(lp, l, b, sol, Vector3(6.4 * ampleur, 0, -4.0), g))
				for z: float in ([-5.3, 0.0] if l.detachable else [0.0]):
					_soubassement(lp, xg, Vector3(0, -8.7, z), Vector2(1.9, 1.9), g, l)
				if not l.detachable:
					_soubassement(lp, xg, JAMBES, Vector2(2.4, 1.0), g, l)
				cabane = Vector3(-7.4 * ampleur, 0, -3.0)
				enseigne = Vector3(8.0 * ampleur, 0, -11.5)
			"telecabine":
				var double := lifts.any(func(m: Lift) -> bool: return m != l and m.kind == "telecabine" and minf(m.bottom.distance_to(sol), m.top.distance_to(sol)) < Lift.JUMELLES)
				if nue:
					var fixe := b.scaled_local(Vector3(l.side / 2.7, 1, l.side / 2.7))
					_pose(lp, ll, "gare_fixe", Transform3D(fixe, p), g, _teinte(l, 1, 2))
					_volumes("gare_fixe", Transform3D(fixe, p), sol.y)
					_soubassement(lp, Transform3D(fixe, p), Vector3(0, -8.7, 0), Vector2(1.9, 1.9), g, l)
					_soubassement(lp, Transform3D(fixe, p), JAMBES, Vector2(2.4, 1.0), g, l)
					enseigne = Vector3(9.4 * ampleur, 0, -9.0)
					_abords.append(_poser_abords.bind(l, bout, b, sol, enseigne, cabane, g, lp))
					continue
				var ouverte := double or _traverse(Transform3D(b, sol + b.z * -0.5).affine_inverse(), Vector2(7.2, 9.4) * ampleur)
				if ouverte:  # deux tronçons se suivent, ou une vraie piste passe dedans : gare ouverte des deux côtés
					traversees += int(not double)
					_pose(lp, ll, "gare_ouverte", xg, g, _teinte(l))
					_volumes("gare_ouverte", xg, sol.y)
					for z: float in [-5.46, 0.0]:
						_soubassement(lp, xg, Vector3(0, -8.7, z), Vector2(1.9, 1.9), g, l)
				else:
					_pose(lp, ll, "gare_cabine", xg, g, _teinte(l, 1 if l.index % 2 == 0 else 3, 2))
					_volumes("gare_cabine", xg, sol.y)
					_soubassement(lp, xg, Vector3(0, -6.75, 0.58), Vector2(13.1, 16.06), g, l)    # au ras du plancher : rien ne dépasse devant l'entrée
					for x: float in [-6.8, 6.8]:
						_soubassement(lp, xg, Vector3(x, -8.5, -0.5), Vector2(0.6, 18.0), g, l)
					_nom(l, Transform3D(b, xg * Vector3(0, 2.75, -9.78)), 9.0, 0.9)
				enseigne = Vector3(9.4 * ampleur, 0, -9.0)
			"telepherique" when nue:
				var fixe := b.scaled_local(Vector3(l.side / 2.7, 1, l.side / 2.7))
				_pose(lp, ll, "gare_fixe", Transform3D(fixe, p), g, _teinte(l, 1, 2))
				_volumes("gare_fixe", Transform3D(fixe, p), sol.y)
				_soubassement(lp, Transform3D(fixe, p), Vector3(0, -8.7, 0), Vector2(1.9, 1.9), g, l)
				_soubassement(lp, Transform3D(fixe, p), JAMBES, Vector2(2.4, 1.0), g, l)
				enseigne = Vector3(12.0, 0, -4.0)
			"telepherique":
				_pose(lp, ll, "gare_tram", xg, g, _teinte(l, 1 if bout == 0 else 3, 2))
				_volumes("gare_tram", xg, sol.y)
				_soubassement(lp, xg, Vector3(0, -11.8, 3.2), Vector2(19.0, 17.2), g, l)
				_nom(l, Transform3D(b, p + b * Vector3(0, 3.9, -5.95)), 15.0, 1.5)
				enseigne = Vector3(12.0, 0, -4.0)
			"teleski":
				lp.pose("gare_teleski" if bout == 0 else "retour_teleski", xg, Vector2(p.x, p.z), g, _teinte(l, 1, 2))
				_volumes("gare_teleski" if bout == 0 else "retour_teleski", xg, sol.y)
				_soubassement(lp, xg, Vector3(0, -5.8, 0), Vector2(1.5, 1.5), g, l)
				_soubassement(lp, xg, Vector3(0, -5.9, -2.6 if bout == 0 else -2.3), Vector2(0.9, 1.1), g, l)
				cabane = Vector3(-5.4, 0, -1.0)
				enseigne = Vector3(5.6, 0, -2.0)
			"tapis":
				if l.info.get("osm", "") != "rope_tow" and not nue:
					var x := _au_sol(lp, "tapis_bout", b, sol, Vector3(0, 0, 0.6), 0.0, g, _teinte(l))
					_dur(x, Vector3(0.95, 0, 0.2), Vector2(0.35, 0.35), x.origin.y - 1.0, x.origin.y + 1.35, "Un tapis roulant")
				if bout == 0:
					cabane = Vector3(-3.9, 0, 1.0)
				enseigne = Vector3(3.9, 0, 1.0)
			"funiculaire":
				if nue:    # la voie finit dans la gare voisine, qui a déjà son panneau
					continue
				var r := _sur_rail(l, 0.0 if bout == 0 else l.length)
				var recul := 0.0 if r.y > sol.y - 2.0 else sol.y - r.y  # gare souterraine : seul le pavillon dépasse
				var xf := Transform3D(b, Vector3(r.x, r.y + recul, r.z) + b.z * 2.0)
				lp.pose("gare_funi", xf, Vector2(p.x, p.z), g, _teinte(l, 1, 2))
				ll.pose("gare_funi", xf, Vector2(p.x, p.z), g, _teinte(l, 1, 2))
				_volumes("gare_funi", xf, sol.y)
				_soubassement(lp, xf, Vector3(0, -1.9, 1.0), Vector2(8.0, 12.8), g, l)
				_soubassement(lp, xf, Vector3(0, -2.2, 8.0), Vector2(4.8, 1.6), g, l)
				_nom(l, Transform3D(b, xf * Vector3(0, 5.4, -5.38)), 7.6, 0.8)
				enseigne = Vector3(6.6, 0, -4.0)
		_abords.append(_poser_abords.bind(l, bout, b, sol, enseigne, cabane, g, lp))


## Panneau de départ et cabane du conducteur, à la première place libre près de la gare.
func _poser_abords(l: Lift, bout: int, b: Basis, sol: Vector3, enseigne: Vector3, cabane: Vector3, g: float, lp: Modeles.Lot) -> void:
	if bout == 0 or l.kind in ["telecabine", "telepherique", "funiculaire"]:
		enseigne = _place_libre(b, sol, enseigne, Vector2(5.4, 0.8))
		_reserver(b, sol + b * enseigne, Vector2(5.4, 0.8))
		var pied := _au_sol(lp, "panneau_gare", b, sol, enseigne, PI, g, _teinte(l))
		_nom(l, pied.translated_local(Vector3(0, 3.0, -0.07)), 4.2, 0.62)
		_nom(l, pied.translated_local(Vector3(0, 3.0, 0.07)).rotated_local(Vector3.UP, PI), 4.2, 0.62)
		for x: float in [-2.32, 2.32]:
			var m := pied * Vector3(x, 0, 0)
			solids.add_round(m.x, m.z, 0.14, pied.origin.y - 1.5, pied.origin.y + 3.7, "Un panneau")
		_dur(pied, Vector3.ZERO, Vector2(5.2, 0.3), pied.origin.y + 2.2, pied.origin.y + 3.9, "Un panneau")
	if cabane != Vector3.INF:
		cabane = _place_libre(b, sol, cabane, Vector2(3.7, 3.7))
		_reserver(b, sol + b * cabane, Vector2(3.7, 3.7))
		var x := _au_sol(lp, "cabane", b, sol, cabane, -PI / 2, g, _teinte(l, 1 + bout * 2, 2))
		_dur(x, Vector3.ZERO, Vector2(2.9, 2.9), x.origin.y - 1.0, x.origin.y + 3.5, "Une cabane")
		_ancien(x, Vector2(2.9, 2.9), 3.6)
		_solids.append({"at": x.affine_inverse(), "half": Vector2(1.6, 1.6), "low": -1.0, "top": 3.6})
		_soubassement(lp, x, Vector3(0, -0.5, 0), Vector2(2.8, 2.8), g, l)


## Boîtes pleines de chaque gare, dans son repère (x, z, largeur, longueur, bas, haut depuis le câble).
## L'entrée et le couloir des véhicules restent libres : on y entre à ski.
const JAMBES := Vector3(0, -8.3, -4.1)    ## pieds obliques de gare_fixe
const VOLUMES := {
	"gare_siege": [[0, -5.2, 1.0, 1.3, -9.0, 0.6], [0, 0, 1.0, 1.3, -9.0, 0.6], [0, -1.9, 8.0, 15.8, 0.55, 3.4]],
	"gare_ouverte": [[0, -5.46, 1.0, 1.3, -9.0, 0.6], [0, 0, 1.0, 1.3, -9.0, 0.6], [0, -1.95, 8.6, 16.6, 0.55, 3.7]],
	"gare_fixe": [[0, 0, 1.0, 1.0, -9.0, 0.5], [0, 0, 1.9, 1.9, -5.7, -3.5], [0, 0.6, 2.6, 4.4, 0.55, 2.4]],
	"gare_cabine": [[-6.8, -0.5, 0.5, 18.0, -8.3, 3.2], [6.8, -0.5, 0.5, 18.0, -8.3, 3.2], [0, 8.5, 13.8, 0.5, -8.3, 3.2],
		[0, -7.0, 0.7, 0.8, -5.0, 0.6], [0, 0, 0.7, 0.8, -5.0, 0.6], [0, 5.0, 0.7, 0.8, -5.0, 0.6], [0, -0.5, 14.6, 20.0, 3.0, 5.2]],
	"gare_tram": [[-9.2, 3.25, 0.9, 17.5, -12.0, 5.0], [9.2, 3.25, 0.9, 17.5, -12.0, 5.0], [0, 12.0, 19.3, 0.9, -12.0, 5.0],
		[0, -3.0, 1.5, 5.0, -13.0, 5.0], [-7.4, -3.2, 0.12, 3.4, -7.0, -5.8], [7.4, -3.2, 0.12, 3.4, -7.0, -5.8],
		[-8.1, -0.5, 1.5, 9.0, -8.0, -6.95], [8.1, -0.5, 1.5, 9.0, -8.0, -6.95], [0, 3.2, 20.0, 19.0, 5.0, 7.4]],
	"gare_teleski": [[0, 0, 0.5, 0.5, -6.0, 0.9], [0, 0, 1.5, 1.5, -6.0, -4.35], [0, -2.6, 0.9, 1.1, -6.2, -4.45]],
	"retour_teleski": [[0, 0, 0.45, 0.45, -6.0, 0.4], [0, 0, 1.4, 1.4, -6.0, -4.4], [0, -2.3, 0.9, 1.1, -6.2, -4.45]],
	"gare_funi": [[-3.4, 1.0, 0.9, 12.0, -2.0, 6.0], [3.4, 1.0, 0.9, 12.0, -2.0, 6.0], [0, 7.0, 7.4, 0.6, -2.0, 6.0], [0, 8.0, 4.8, 1.6, -2.4, -0.05],
		[2.2, 1.0, 1.8, 11.5, -0.9, 0.5], [0, 1.0, 9.0, 14.6, 5.9, 8.2]],
}


func _volumes(nom: String, xf: Transform3D, sol: float) -> void:
	if nom == "gare_fixe":   # les deux contrefiches, par tronçons qui suivent leur pente
		for s: float in [-1.0, 1.0]:
			for i in 6:
				var t := (1.7 + i) / 8.8
				_dur(xf, Vector3(s * (0.3 + 0.55 * t), 0, -0.4 - 3.8 * t), Vector2(0.34, 0.6),
						xf.origin.y + 0.3 - 8.8 * t - 0.5, xf.origin.y + 0.3 - 8.8 * t + 0.5, "Une gare")
	for v: Array in VOLUMES[nom]:
		_dur(xf, Vector3(v[0], 0, v[1]), Vector2(v[2], v[3]), xf.origin.y + v[4], xf.origin.y + v[5], "Une gare")
		# la caméra lit encore l'ancien registre tant que l'intégrateur ne l'a pas basculée
		var o := xf * Vector3(v[0], 0, v[1])
		var b := xf.basis.orthonormalized()
		_solids.append({"at": Transform3D(b, Vector3(o.x, sol, o.z)).affine_inverse(),
			"half": Vector2(v[2] * xf.basis.x.length(), v[3] * xf.basis.z.length()) * 0.5, "low": xf.origin.y + v[4] - sol, "top": xf.origin.y + v[5] - sol})
		if xf.origin.y + v[4] < sol + 0.5 and xf.origin.y + v[5] > sol + 0.4:
			_ancien(Transform3D(b, o), Vector2(v[2] * xf.basis.x.length(), v[3] * xf.basis.z.length()), xf.origin.y + v[5] - sol)


func _ancien(xf: Transform3D, taille: Vector2, haut: float) -> void:
	var c := Vector2i(floori(xf.origin.x / 64.0), floori(xf.origin.z / 64.0))
	_cases.get_or_add(c, []).append([xf.origin.x, xf.origin.z, taille.x, taille.y, atan2(xf.basis.x.z, xf.basis.x.x), haut])


## Prolonge les murs d'une gare jusqu'au bas de la pente, seulement s'ils n'y arrivent pas.
func _soubassement(lot: Modeles.Lot, xf: Transform3D, c: Vector3, taille: Vector2, g: float, l: Lift) -> void:
	var o := xf * c
	var b := xf.basis.orthonormalized()
	var t := Vector2(taille.x * xf.basis.x.length(), taille.y * xf.basis.z.length())
	if station.footprint(o.x, o.z, t.x + 0.4, t.y + 0.4, atan2(b.x.z, b.x.x)).x < o.y + 0.15:
		_fondation(lot, "soubassement", b, o + Vector3(0, 0.3, 0), t, g, _teinte(l), "Une gare")


func _portillons(lot: Modeles.Lot, l: Lift, b: Basis, sol: Vector3, ecart: Vector3, g: float) -> void:
	ecart = _place_libre(b, sol, ecart + Vector3(2.9, 0, 0), Vector2(6.4, 5.7), false)
	if ecart == Vector3.INF:    # ni place ni file d'attente : le quai reste nu
		return
	# Les bornes côté quai, la file entre ses filets vers l'extérieur.
	_reserver(b, sol + b * ecart, Vector2(6.4, 5.7))
	var s0 := signf(ecart.x)
	var x := _au_sol(lot, "portillons", b, sol, ecart - Vector3(2.9 * s0, 0, 0), PI / 2 * s0, g, _teinte(l))
	var y := x.origin.y
	for i in 5:
		_dur(x, Vector3((i - 2) * PORTILLON, 0, 0), Vector2(0.16, 0.55), y - 1.0, y + 1.25, "Un portillon")
	for s: float in [-1.0, 1.0]:
		_dur(x, Vector3(s * PORTILLON * 2.0, 0, 3.4), Vector2(0.08, 5.1), y - 1.0, y + 1.05, "Un filet")


## Décale un objet d'accompagnement qui toucherait un bâtiment, un câble ou un volume déjà inscrit.
func _place_libre(b: Basis, sol: Vector3, ecart: Vector3, taille: Vector2, oblige := true) -> Vector3:
	var meilleur := ecart
	var moins := INF
	for cote: float in [1.0, -1.0]:
		for dx: float in [0.0, 2.0, 4.0, 7.0, 10.0, 14.0, 19.0, 25.0]:
			for dz: float in [0.0, 3.0, -3.0, 6.0, -6.0, 9.0, -9.0, 13.0, -13.0]:
				var e := Vector3((ecart.x + signf(ecart.x) * dx) * cote, 0, ecart.z + dz)
				var o := sol + b * e
				var gene := dx + absf(dz) * 0.8 + (3.0 if cote < 0.0 else 0.0) + clampf(station.piste_distance(o.x, o.z) + taille.x * 0.5, 0.0, 10.0) * (3.0 if oblige else 1.0)
				if gene >= moins:
					continue
				var h := station.footprint(o.x, o.z, taille.x, taille.y, atan2(b.x.z, b.x.x))
				gene += maxf(h.y - h.x - 0.6, 0.0) * 6.0
				if h.y - h.x > 0.75 and not oblige:
					gene += 1000.0
				if gene < moins and not _place_nette(b, o, taille):
					gene += 1000.0
				if gene < moins:
					moins = gene
					meilleur = e
	return meilleur if oblige or moins < 1000.0 else Vector3.INF


## Garde ce rectangle pour ce qui vient d'y être posé : même entre deux filets, rien d'autre n'y entre.
func _reserver(b: Basis, o: Vector3, taille: Vector2) -> void:
	var v := [o.x, o.z, taille.x, taille.y, atan2(b.x.z, b.x.x), 0.0, -1]
	var c := Vector2i(floori(o.x / 64.0), floori(o.z / 64.0))
	for i: int in [-1, 0, 1]:
		for j: int in [-1, 0, 1]:
			_maisons.get_or_add(c + Vector2i(i, j), []).append(v)
			_reserves.get_or_add(c + Vector2i(i, j), []).append({"rond": false, "x": o.x, "z": o.z, "long": taille.x, "large": taille.y, "angle": v[4],
				"bas": o.y - 5.0, "haut": o.y + 5.0})


## Vrai si ce volume (format de Volumes) entre dans une place gardée : file d'attente, panneau ou cabane d'une gare.
func reservee(v: Dictionary) -> bool:
	return _reserves.get(Vector2i(floori(float(v.x) / 64.0), floori(float(v.z) / 64.0)), []).any(func(r: Dictionary) -> bool: return Volumes.croise(v, r))


## Vrai si ce volume gêne une remontée : place gardée, ou passage des véhicules d'une ligne aérienne.
func gene(v: Dictionary) -> bool:
	if reservee(v):
		return true
	for l in lifts:
		if not l.aerial() or not l.boite.grow(20.0).intersects(AABB(Vector3(v.x, l.boite.position.y, v.z), Vector3.ONE)):
			continue
		for q in Volumes.contour(v):
			var n := l.nearest(Vector3(q.x, 0, q.y))
			if n.y < l.side + (float(Lift.DEMI[l.kind]) + 0.8) * Lift.ampleur(l.info) and v.haut > l.at(n.x).origin.y - float(Lift.DESSOUS[l.kind]) - 0.3:
				return true
	return false


## Le rectangle est vide : on le couvre de disques, pour ne pas exiger tout le cercle autour.
func _place_nette(b: Basis, o: Vector3, taille: Vector2) -> bool:
	var pas := minf(minf(taille.x, taille.y), 3.0)
	var nx := ceili(taille.x / pas)
	var nz := ceili(taille.y / pas)
	var r := Vector2(taille.x / nx, taille.y / nz).length() * 0.5
	for i in nx:
		for j in nz:
			if not _degage(o + b * Vector3((float(i) + 0.5) / nx * taille.x - taille.x * 0.5, 0, (float(j) + 0.5) / nz * taille.y - taille.y * 0.5), r):
				return false
	return true


func _degage(o: Vector3, rayon: float) -> bool:
	o.y = station.height_at(o.x, o.z)
	if station.is_water(o.x, o.z):
		return false
	for s in solids.near(o.x, o.z, rayon):
		if Solids._overlap(s, Vector2(o.x, o.z), rayon) != null and s.top > o.y and s.bottom < o.y + 4.0:
			return false
	for v: Array in _batis(o):
		if _dans(v, o, (1.2 if v[-1] is not int else 0.3) + rayon):
			return false
	for l in lifts:    # hors du couloir des véhicules et de l'aire d'embarquement
		if (l.boite as AABB).grow(20.0).has_point(o) and l.nearest(o).y < l.side + 1.6 + rayon * 0.7:
			return false
	return true


func _dans(v: Array, o: Vector3, marge: float) -> bool:
	var d := (Vector2(o.x, o.z) - Vector2(v[0], v[1])).rotated(-float(v[4]))
	return absf(d.x) < float(v[2]) * 0.5 + marge and absf(d.y) < float(v[3]) * 0.5 + marge


## Deux lignes qui se croisent : la plus haute passe franchement au-dessus du câble de l'autre.
func _survoler() -> void:
	var survols := {}    # remontée -> obstacles au format des bâtiments
	for tour in 2:
		for i in lifts.size():
			for j in i:
				var a := lifts[i]
				var b := lifts[j]
				if not a.aerial() or not b.aerial() or not a.boite.grow(12.0).intersects(b.boite.grow(12.0)):
					continue
				for k in a.supports.size() - 1:
					for m in b.supports.size() - 1:
						var x: Variant = Geometry2D.segment_intersects_segment(_plat(a.supports[k]), _plat(a.supports[k + 1]), _plat(b.supports[m]), _plat(b.supports[m + 1]))
						if x != null:
							_survol(a, b, Vector3(x.x, station.height_at(x.x, x.y), x.y), survols)
		for i: int in survols:
			var plus: Array = survols[i]
			lifts[i] = Lift.create(station.doc.lifts[i], i, station, func(o: Vector3) -> Array: return _batis(o) + plus)


static func _plat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


func _survol(a: Lift, b: Lift, p: Vector3, survols: Dictionary) -> void:
	var da := a.nearest(p).x
	var db := b.nearest(p).x
	var ya := a.at(da).origin.y
	var yb := b.at(db).origin.y
	var dessus := a if ya >= yb else b
	var libre_a := minf(da, a.length - da) > 32.0
	if libre_a != (minf(db, b.length - db) > 32.0):    # près de sa gare, une ligne ne peut pas monter
		dessus = a if libre_a else b
	var dessous := b if dessus == a else a
	var large := (float(Lift.SIDE[dessous.kind]) + float(Lift.DEMI[dessous.kind])) * Lift.ampleur(dessous.info) + (float(Lift.SIDE[dessus.kind]) + float(Lift.DEMI[dessus.kind])) * Lift.ampleur(dessus.info) + 1.0
	var d := da if dessus == a else db
	var biais := absf(dessus.at(d).basis.x.dot(dessous.at(db if dessus == a else da).basis.z))
	var demi := minf(large / maxf(biais, 0.05), 80.0)    # presque parallèles, elles se gênent longtemps
	var plots := []
	var gene := false
	for x in range(-ceili(demi / 5.0), ceili(demi / 5.0) + 1):
		var q := dessus.at(d + x * 5.0).origin - dessus.at(d + x * 5.0).basis.x * dessus.side
		var bas := dessous.at(dessous.nearest(q).x).origin.y
		gene = gene or q.y - bas < float(Lift.DESSOUS[dessus.kind]) + 0.6
		plots.append([q.x, q.z, 5.0, 5.0, 0.0, bas - station.height_at(q.x, q.z) + 0.3, 0.0])
	if gene:
		(survols.get_or_add(dessus.index, []) as Array).append_array(plots)


## Bâtiments dessinés, et gares sous la forme [x, z, longueur, largeur, angle, hauteur, remontée].
func _batis(o: Vector3) -> Array:
	if _maisons.is_empty():
		_maisons[Vector2i.MAX] = []
		var gares := Lift.quais(station.doc)
		var liste := (station.doc.buildings as Array).filter(func(v: Array) -> bool: return not Lift.couvre(gares, v))
		for i in (station.doc.lifts as Array).size():
			var d: Dictionary = station.doc.lifts[i]
			for bout in (2 if Lift.EMPRISE.has(d.kind) else 0):
				var a: Array = d.points[0] if bout == 0 else d.points[-1]
				var f := (Lift.depart(d, bout) - Vector2(a[0], a[2])).normalized()
				var e: Vector3 = Lift.EMPRISE[d.kind] * Lift.ampleur(d)
				var c := Vector2(a[0], a[2]) + f * (e.y - e.z) * 0.5
				liste.append([c.x, c.y, e.y + e.z, e.x * 2.0, f.angle(), 12.5 if d.kind == "telepherique" else 9.0, i])
		for v: Array in liste:
			_batir(v)
		for p in Props.ponts(station):
			var n := ceili(p.a.distance_to(p.b) / 4.0)
			for i in n:
				var t := (i + 0.5) / n
				var m: Vector2 = p.a.lerp(p.b, t)
				_ouvrage(m, Vector2(4.0, p.large), (p.b - p.a).angle(), lerpf(p.ya, p.yb, t) + 1.5)
	return _maisons.get(Vector2i(floori(o.x / 64.0), floori(o.z / 64.0)), [])


func _batir(v: Array) -> void:
	var r := Vector2(v[2], v[3]).length() * 0.5 + 6.0
	for i in range(floori((v[0] - r) / 64.0), floori((v[0] + r) / 64.0) + 1):
		for j in range(floori((v[1] - r) / 64.0), floori((v[1] + r) / 64.0) + 1):
			_maisons.get_or_add(Vector2i(i, j), []).append(v)


## Tronçon de voie ou de pont, au format des bâtiments suivi de l'altitude de son dessus et de `true`.
func _ouvrage(m: Vector2, taille: Vector2, angle: float, dessus: float) -> void:
	_batir([m.x, m.y, taille.x, taille.y, angle, dessus - station.height_at(m.x, m.y), dessus, true])


func _ouvrage_voie(l: Lift) -> void:
	var n := maxi(1, int(l.length / 5.0))
	_batis(l.bottom)    # le registre d'abord
	for k in n:
		var d := l.length * (k + 0.5) / n
		if not _sous_terre(l, d):
			var a := _sur_rail(l, l.length * k / n)
			var b := _sur_rail(l, l.length * (k + 1) / n)
			_ouvrage(_plat((a + b) * 0.5), Vector2(5.0, 2.4), (_plat(b) - _plat(a)).angle(), maxf(a.y, b.y) + 0.3)


func _au_sol(lot: Modeles.Lot, nom: String, b: Basis, sol: Vector3, ecart: Vector3, tour: float, graine: float, t: float) -> Transform3D:
	var o := sol + b * ecart
	var xf := Transform3D(b * Basis(Vector3.UP, tour), station.ground(o.x, o.z))
	lot.pose(nom, xf, Vector2(o.x, o.z), graine, t)
	return xf


## Une seule halle par endroit : téléphérique, puis train, puis télécabine ; la voisine garde sa poulie nue.
func _partager_halles() -> void:
	var bouts := []
	for l in lifts:
		var nom: String = {"telepherique": "gare_tram", "funiculaire": "gare_funi", "telecabine": "gare_cabine"}.get(l.kind, "")
		if nom == "" and (l.kind != "tapis" or l.info.get("osm", "") == "rope_tow"):
			continue
		var v: Array = [0, 0.6, 1.4, 2.4] if nom == "" else VOLUMES[nom][-1]
		for bout in 2:
			var p := l.pts[0] if bout == 0 else l.pts[-1]
			var q := l.pts[1] if bout == 0 else l.pts[-2]
			var f := Vector2(q.x - p.x, q.z - p.z).normalized()
			var t := Vector2(v[2] * 0.5 + 0.5, v[3] * 0.5 + 0.5) * Lift.ampleur(l.info)
			var c := Vector2(p.x, p.z) - f * (float(v[1]) * Lift.ampleur(l.info) + (2.0 if l.kind == "funiculaire" else 0.0))
			var plan := PackedVector2Array()
			for e: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				plan.append(c + f.orthogonal() * e.x * t.x + f * e.y * t.y)
			bouts.append([["telepherique", "funiculaire", "telecabine", "tapis"].find(l.kind), -l.length, l, bout, p, plan])
	bouts.sort_custom(func(a: Array, b: Array) -> bool: return [a[0], a[1], a[3]] < [b[0], b[1], b[3]])
	var posees := []
	for e: Array in bouts:
		var l: Lift = e[2]
		var prise: bool = l.kind in ["telecabine", "funiculaire"] and _coupee(l, e[4])
		for a: Array in posees:
			if prise or (a[2] == l and l.kind != "tapis") or (l.kind == "telecabine" and (a[2] as Lift).kind == "telecabine"):
				continue
			prise = (a[4] as Vector3).distance_squared_to(e[4]) < 3600.0 and not Geometry2D.intersect_polygons(a[5], e[5]).is_empty()
		if prise:
			_nues[l.index * 2 + int(e[3])] = true
		else:
			posees.append(e)


## Vrai si les véhicules d'une ligne qui n'est pas de la même gare passent dans la halle.
func _coupee(l: Lift, sol: Vector3) -> bool:
	for m in lifts:
		if m == l or not m.aerial() or (m.kind == "telecabine" and minf(m.bottom.distance_to(sol), m.top.distance_to(sol)) < Lift.JUMELLES):
			continue
		var e := m.nearest(sol)
		if e.y < m.side + float(Lift.DEMI[m.kind]) * Lift.ampleur(m.info) + 7.4 * Lift.ampleur(l.info) and m.at(e.x).origin.y < sol.y + 18.0:
			return true
	return false


## Vrai si l'axe d'une piste entre dans le volume et en ressort. Une piste qui y naît ou y finit ne compte pas.
func _traverse(vers: Transform3D, demi: Vector2) -> bool:
	var o := vers.affine_inverse().origin
	for p: Dictionary in station.doc.pistes:
		for l: Array in p.lines:
			var dehors := false
			var dedans := false
			for i in l.size() - 1:
				var a := Vector2(l[i][0], l[i][1])
				var z := Vector2(l[i + 1][0], l[i + 1][1])
				if Geometry2D.get_closest_point_to_segment(Vector2(o.x, o.z), a, z).distance_to(Vector2(o.x, o.z)) > demi.length() + 2.0:
					dehors = true
					if dedans:
						return true
					continue
				var pas := ceili(a.distance_to(z))
				for k in pas + 1:
					var m := a.lerp(z, float(k) / maxi(pas, 1))
					var q := vers * Vector3(m.x, o.y, m.y)
					if absf(q.x) < demi.x + 1.0 and absf(q.z) < demi.y + 1.0:
						dedans = dehors
					elif dedans:
						return true
					else:
						dehors = true
	return false


## Pousse un point hors des gares fermées et des cabanes. Vector3.ZERO si aucun contact.
func push_out(p: Vector3, radius := 0.6) -> Vector3:
	return Village.repousse(_cases, p, radius)


## Nom peint, lisible depuis -z ; la taille s'adapte à la largeur de la plaque.
func _nom(l: Lift, xf: Transform3D, large: float, haut: float) -> void:
	var t := Label3D.new()
	var police := UiKit.font(900)
	var place := police.get_string_size(l.title(), HORIZONTAL_ALIGNMENT_CENTER, -1, 72)
	Texte3D.regler(t, {
		text = l.title(), font = police, font_size = 72, outline_size = 0,
		modulate = Palette.PAPER if (_livrees[l.index % 4] as Color).get_luminance() < 0.55 else Palette.INK,
		pixel_size = minf(haut / place.y, large / place.x), double_sided = false, shaded = true,
		texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC,
	})
	t.transform = xf.rotated_local(Vector3.UP, PI)
	t.visibility_range_end = 60.0 + haut * 130.0
	add_child(t)


## Vrai si le point est dans une gare de remontée.
func blocks(p: Vector3, radius: float) -> bool:
	for s in _solids:
		var q: Vector3 = (s.at as Transform3D) * p
		if absf(q.x) < s.half.x + radius and absf(q.z) < s.half.y + radius and q.y < s.top + radius and q.y > s.low - radius:
			return true
	return false


# ---------------------------------------------------------------- véhicules

func _vehicules(l: Lift) -> void:
	var places := int(l.info.seats)
	var nom := "cabine_8"
	match l.kind:
		"telesiege":
			places = 1 if places == 1 else (2 if places == 2 else (3 if places == 3 else (8 if places >= 7 else (6 if places >= 5 else 4))))
			var bulle: bool = (l.info.get("bubble") == true or l.name.to_lower().contains("hooded")) and places != 3 and places != 1
			nom = "siege_%d%s" % [places, "b" if bulle else ("d" if l.detachable and places > 2 or places >= 6 else "")]
		"telecabine":
			nom = "cabine_28" if places >= 16 else ("cabine_oeuf" if places in range(1, 7) else "cabine_8")
		"teleski":
			nom = "perche_t" if places == 2 or l.info.get("osm", "") == "t-bar" else "perche_ronde"
	var ecart := float(Lift.GAP[l.kind]) / l.speed   # en secondes
	if l.info.has("capacity_h") and places > 0:
		ecart = clampf(places * 3600.0 / float(l.info.capacity_h), 4.0, 70.0)
	elif l.kind == "telecabine":
		ecart = 11.0
	var nombre := maxi(4, int(l.period / ecart))
	var image := l.path_image(PAS)
	var trajet := ImageTexture.create_from_image(image)
	var boite := AABB(l.pts[0], Vector3.ZERO)
	for p in l.pts:
		boite = boite.expand(p)
	var suivi := {"nom": nom, "nombre": nombre, "boite": boite, "e": Vector2(0.0, 1e9)}
	for proche: bool in [true, false]:
		var leger := Modeles.mesh(nom + "_m")
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Modeles.mesh(nom) if proche or leger == null else leger
		mm.instance_count = mini(nombre, FENETRE * 2) if proche else nombre
		mm.custom_aabb = boite.grow(12.0)
		var m := _matiere(Vector2(-1.0, PRES) if proche else Vector2(PRES, LOIN), "vehicules")
		m.set_shader_parameter("trajet", trajet)
		m.set_shader_parameter("pas", PAS)
		m.set_shader_parameter("nombre", nombre)
		m.set_shader_parameter("teintes", Vector2(0, l.index % 4))
		m.set_shader_parameter("vent", 0.35 if nom == "cabine_28" else 1.0)
		if PERCHES.has(nom):
			m.set_shader_parameter("appui", PERCHES[nom][0])
			m.set_shader_parameter("coude", PERCHES[nom][1])
			m.set_shader_parameter("raide", PERCHES[nom][2])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = m
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if proche else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		add_child(node)
		suivi["pres" if proche else "loin"] = node
	l.phase = fmod(l.index * 0.37, 1.0)
	_loops[l] = suivi


func _navettes(l: Lift) -> void:
	var nom := "wagon"
	var nombre := 2
	if l.kind == "telepherique":
		nom = "tram_petit" if int(l.info.seats) in range(1, 91) else "tram_grand"
	elif l.info.get("osm", "") != "railway":
		nombre = 1
	var liste: Array[Node3D] = []
	for i in nombre:
		var voiture := Node3D.new()
		for leger: bool in ([false, true] if l.kind == "telepherique" else [false]):
			var lot := Modeles.Lot.new()
			lot.pose(nom + ("_m" if leger else ""), Transform3D.IDENTITY, Vector2.ZERO, i + l.index * 3.0, _teinte(l))
			lot.noeuds(voiture, _matiere(Vector2(-1.0, 1e9)), 9.0)
			var n: GeometryInstance3D = voiture.get_child(-1)
			n.visibility_range_begin = 220.0 if leger else 0.0
			n.visibility_range_end = 5000.0 if leger else (220.0 if l.kind == "telepherique" else 1600.0)
		add_child(voiture)
		liste.append(voiture)
	_shuttles[l] = liste
	l.period = 2.0 * l.length / l.speed / (1.0 - 2.0 * Lift.ATTENTE)
	l.phase = fmod(l.index * 0.37, 1.0)
	_placer(l)


func _placer(l: Lift) -> void:
	var d := l.shuttle_d()
	var liste: Array[Node3D] = _shuttles[l]
	if l.kind == "telepherique":
		var souffle := sin(Time.get_ticks_msec() * 0.0009 + l.index) * (0.012 if l != _pris else 0.0)
		liste[0].transform = l.at(d, 1.0).rotated_local(Vector3.BACK, souffle)
		liste[1].transform = l.at(l.length - d, -1.0).rotated_local(Vector3.BACK, -souffle)
		return
	for i in liste.size():
		var milieu := clampf(d + (i - (liste.size() - 1) * 0.5) * 12.8, 6.5, l.length - 6.5)
		var a := _sur_rail(l, milieu - 4.5)
		var b := _sur_rail(l, milieu + 4.5)
		var p := (a + b) * 0.5
		liste[i].visible = not _sous_terre(l, milieu - 4.5) and not _sous_terre(l, milieu + 4.5) and a.distance_to(b) > 1.0
		if liste[i].visible:
			liste[i].transform = Transform3D(Basis.looking_at(b - a), p + Vector3(0, 0.22, 0))


## Phase, fenêtre et caméra passent par instance : réécrire une matière par remontée et par image coûtait 1 ms.
func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := cam.global_position
	for m in _mats:
		m.set_shader_parameter("cam_pos", p)
	var saut := p.distance_to(_ici) > 60.0
	_ici = p
	for l: Lift in _loops:
		var s: Dictionary = _loops[l]
		if saut or Engine.get_process_frames() % 6 == l.index % 6:
			s.e = l.nearest(p) if (s.boite as AABB).grow(LOIN).has_point(p) else Vector2(0.0, 1e9)
		var e: Vector2 = s.e
		var pres: GeometryInstance3D = s.pres
		var loin: GeometryInstance3D = s.loin
		pres.visible = e.y < PRES + 10.0
		loin.visible = e.y < LOIN
		if not loin.visible:
			continue
		for n: GeometryInstance3D in ([pres, loin] if pres.visible else [loin]):
			n.set_instance_shader_parameter("phase", l.phase)
			n.set_instance_shader_parameter("cam_pos", p)
		if pres.visible and int(s.nombre) > FENETRE * 2:
			var debut := [0, 0]
			for c in 2:
				debut[c] = roundi((l.phase_of(e.x, 1.0 - 2.0 * c) - l.phase) * s.nombre) - FENETRE / 2
			pres.set_instance_shader_parameter("fenetre", Vector3i(debut[0], debut[1], FENETRE))


## `ridden` : la remontée empruntée avance avec le joueur, voir ride().
func advance(delta: float, cam: Vector3, ridden: Lift = null) -> void:
	if _pris != ridden:
		for l: Lift in [_pris, ridden]:
			if l and _loops.has(l):
				for n: GeometryInstance3D in [_loops[l].pres, _loops[l].loin]:
					var m: ShaderMaterial = n.material_override
					m.set_shader_parameter("pris", l == ridden)
		_pris = ridden
	if ridden == null:
		perche.clear()
	for l in lifts:
		if l == ridden:
			continue
		l.phase = fposmod(l.phase + delta / l.period, 1.0)
		if _shuttles.has(l):
			var m := l.pts[l.pts.size() / 2]
			if Vector2(cam.x - m.x, cam.z - m.z).length() < 4000.0 + l.length * 0.5:
				_placer(l)
	_lacher(delta)
	_durcir(cam if ridden == null else Vector3.INF)


## Sièges, cabines et wagons proches du skieur, inscrits là où ils sont maintenant. Une perche s'écarte : elle reste libre.
func _durcir(p: Vector3) -> void:
	for s in _mobiles:
		solids.retire(s)
	_mobiles.clear()
	if solids == null or p == Vector3.INF:
		return
	for l: Lift in _loops:
		var s: Dictionary = _loops[l]
		if l.kind == "teleski" or (s.e as Vector2).y > AUTOUR:
			continue
		var large := maxf(Lift.DEMI[l.kind], int(l.info.seats) * 0.27 if l.kind == "telesiege" else 0.0)
		var vus := {}
		for sens: float in [1.0, -1.0]:
			var i := roundi((l.phase_of(s.e.x, sens) - l.phase) * s.nombre)
			for k in range(i - 3, i + 4):
				var v := posmod(k, int(s.nombre))
				if not vus.has(v):
					vus[v] = true
					_mobile(p, l.boucle(l.phase + float(v) / s.nombre), Vector2(large, Lift.LONG[l.kind]), -Lift.DESSOUS[l.kind], 0.0, "Un siège" if l.kind == "telesiege" else "Une cabine")
	for l: Lift in _shuttles:
		var cabine := l.kind == "telepherique"
		for n: Node3D in _shuttles[l]:
			if n.visible:
				_mobile(p, n.transform, Vector2(Lift.DEMI.telepherique, Lift.LONG.telepherique) if cabine else Vector2(1.3, 6.2), -Lift.DESSOUS.telepherique if cabine else 0.0, 0.0 if cabine else 3.4, "Une cabine" if cabine else "Un train")


func _mobile(p: Vector3, xf: Transform3D, demi: Vector2, bas: float, haut: float, label: String) -> void:
	var o := xf.origin
	if Vector2(o.x - p.x, o.z - p.z).length() < AUTOUR and o.y + bas < p.y + 6.0 and o.y + haut > p.y - 6.0:
		_mobiles.append(solids.add_box(o.x, o.z, demi.x * 2.0, demi.y * 2.0, atan2(xf.basis.x.z, xf.basis.x.x), o.y + bas, o.y + haut, label))


## Une perche que plus personne ne tient revient pendre sous son câble, sans saut.
func _lacher(delta: float) -> void:
	for l: Lift in _tires:
		var vus: Dictionary = _tires[l]
		for v: int in vus.keys():
			var t: Array = vus[v]
			if t[2] >= Engine.get_process_frames() - 2:
				continue
			t[4] += delta / 0.9
			var k := smoothstep(0.0, 1.0, t[4])
			var cable := l.boucle(l.phase + float(v) / int(_loops[l].nombre))
			t[0] = cable.origin + (t[3] as Vector3).lerp(cable.basis.orthonormalized() * (PERCHES[_loops[l].nom][0] as Vector3), k)
			t[1] = (t[1] as Vector3).lerp(Vector3.UP, k).normalized()
			if t[4] >= 1.0:
				vus.erase(v)
			_prevenir(l)


## Où glisse le skieur tiré par la perche accrochée en `cable` : derrière elle, sur la neige, face à la ligne.
func tracte(cable: Transform3D) -> Transform3D:
	var f := Vector3(-cable.basis.z.x, 0, -cable.basis.z.z).normalized()
	var o := cable.origin
	var p := station.ground(o.x, o.z)
	for i in 3:
		var recul := clampf((o.y - p.y - 0.8) * TRAINE, 0.3, 5.0)
		p = station.ground(o.x - f.x * recul, o.z - f.z * recul)
	var up := station.normal_at(p.x, p.z)
	f = (f - up * f.dot(up)).normalized()
	return Transform3D(Basis(f.cross(up), up, -f), p)


## Tend la perche du véhicule `v` vers le skieur `qui` ; `prise` : 0 = pendue au câble, 1 = calée contre lui.
## Rend le bas et le haut de la tige.
func tirer(l: Lift, v: int, cable: Transform3D, qui: Transform3D, prise := 1.0) -> Array:
	var c: Array = PERCHES[_loops[l].nom]
	var but := cable.basis.orthonormalized()
	var appui := (cable.origin + but * (c[0] as Vector3)).lerp(qui * (c[3] as Vector3), prise)
	var haut := Vector3.UP.lerp(qui.basis.y.normalized(), prise).normalized()
	_tires.get_or_add(l, {})[v] = [appui, haut, Engine.get_process_frames(), appui - cable.origin, 0.0]
	_prevenir(l)
	return [appui + qui.basis.orthonormalized() * ((c[1] as Vector3) - (c[0] as Vector3)), cable.origin + Vector3(0, -0.1, 0)]


func _envoyer() -> void:
	for l: Lift in _a_envoyer:
		var a := PackedVector4Array()
		var b := PackedVector4Array()
		a.resize(512)
		b.resize(512)
		for v: int in _tires[l]:
			var t: Array = _tires[l][v]
			if v < 512:
				a[v] = Vector4(t[0].x, t[0].y, t[0].z, 0.0)
				b[v] = Vector4(t[1].x, t[1].y, t[1].z, 1.0)
		for n: GeometryInstance3D in [_loops[l].pres, _loops[l].loin]:
			(n.material_override as ShaderMaterial).set_shader_parameter("tires", a)
			(n.material_override as ShaderMaterial).set_shader_parameter("hauts", b)
	_a_envoyer.clear()


## Une seule fois par image et par ligne, quand tous les skieurs sont placés.
func _prevenir(l: Lift) -> void:
	if _a_envoyer.is_empty():
		_envoyer.call_deferred()
	_a_envoyer[l] = true


## Cale un siège ou une cabine sur le joueur et renvoie sa position.
func ride(l: Lift, d: float, side: float) -> Transform3D:
	if _loops.has(l):
		l.phase = l.phase_of(d, side)  # véhicule 0 = joueur
		if l.kind == "teleski":
			var cable := l.at(d, side)
			var qui := tracte(cable)
			perche.assign(tirer(l, 0, cable, qui))
			return qui
	elif _shuttles.has(l):
		l.phase = l.phase_of(d if side > 0.0 else l.length - d, 1.0)
		_placer(l)
	return l.at(d, side)


## Place libre où poser le skieur à l'arrivée : devant la gare, sinon un peu à côté. Origine et cap (-z).
func arrivee(l: Lift, sens: float) -> Transform3D:
	var f := -l.at(l.length if sens > 0.0 else 0.0, sens).basis.z
	var o := l.top if sens > 0.0 else l.bottom
	var r := (24.0 if l.kind == "telepherique" else 18.0) if l.aerial() else 6.0
	for loin: float in [0.0, 5.0, 10.0, -4.0, 16.0]:
		for tour: float in [0.0, 0.35, -0.35, 0.7, -0.7, 1.1, -1.1, 1.5, -1.5, 2.2, -2.2, PI]:
			var g := f.rotated(Vector3.UP, tour)
			var p := o + g * maxf(r + loin, 5.0)
			p = station.ground(p.x, p.z)
			if solids.touch(p, 1.0) == null and not station.is_water(p.x, p.z) and station.normal_at(p.x, p.z).y > 0.8 \
					and not _batis(p).any(func(v: Array) -> bool: return _dans(v, p, 1.0)):
				return Transform3D(Basis.looking_at(g), p)
	return Transform3D(Basis.looking_at(f), station.ground(o.x + f.x * r, o.z + f.z * r))


## Dessus du tapis roulant, où se tient le skieur ; un fil neige laisse les skis sur la neige.
func dessus(l: Lift, d: float) -> Vector3:
	var p := l.at(d).origin
	return station.ground(p.x, p.z) if l.info.get("osm", "") == "rope_tow" else _sur_rail(l, d) + Vector3(0, 0.19, 0)


## Gare la plus proche : {lift, end} ou vide. Quand deux tronçons partagent une gare,
## `regard` départage : on prend celui vers lequel le skieur est tourné.
func nearest_station(p: Vector3, regard := Vector3.ZERO, radius := 17.0) -> Dictionary:
	var best := {}
	var best_d := INF
	var r := Vector2(regard.x, regard.z).normalized()
	for l in lifts:
		for end in (2 if l.kind in ["telecabine", "telepherique", "funiculaire"] else 1):
			var s := l.bottom if end == 0 else l.top
			var d := Vector2(p.x - s.x, p.z - s.z).length()
			if d >= radius:
				continue
			var q := l.pts[1] if end == 0 else l.pts[-2]
			d -= REGARD * Vector2(q.x - s.x, q.z - s.z).normalized().dot(r)
			if d < best_d:
				best_d = d
				best = {"lift": l, "end": end}
	return best
