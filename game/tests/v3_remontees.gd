extends Node
## Contrôle de toutes les remontées des six stations, sans affichage :
## godot --headless --path game res://tests/v3_remontees.tscn [-- station,station… [trajets]]
## Mesure la géométrie réellement posée (sommets des modèles), pas les intentions du code.
## Quitte avec le code 1 au moindre défaut.

const AU_SOL := ["fut_", "gare_", "retour_", "cabane", "portillons", "panneau_gare", "matelas", "tapis_bout", "socle", "soubassement", "pile", "fil_", "voie", "tapis"]
const QUAI := 16.0      ## autour des gares, le véhicule frôle la neige pour qu'on s'y assoie
const TOLERANCE := 0.03

var fautes := {}        ## genre -> liste de messages
var _bas := {}          ## modèle -> point le plus bas
var _pieds := {}        ## modèle -> sommets (ancre, écart) de la semelle
var _poses_faites := []  ## [modèle, matrice] relevés pendant la pose
var _grille := {}       ## bâtiments par case de 64 m
var _massifs := {}      ## socles et soubassements par case de 64 m
var comptes := {}       ## ce qui a été contrôlé
var _demi := {}         ## modèle -> demi-largeur et demi-longueur
var _croises := {}      ## tête et véhicule -> cases communes, vues dans l'axe
var _tour := {}         ## modèle -> emprise exacte en plan


func _ready() -> void:
	Save.persistent = false
	Save.progress = {}
	var a := OS.get_cmdline_user_args()
	var ids := StationData.list_ids()
	if a.size() > 0 and a[0] != "":
		ids.assign(Array(a[0].split(",")))
	var total := {}
	for id in ids:
		fautes = {"sol": [], "câble": [], "pied": [], "solide": [], "quai": [], "pylône": [], "choc": [], "bâti": [], "voie": [], "tête": [], "abords": [], "halles": [], "lignes": [], "mobile": [], "butte": []}
		LiftSystem.releve = []
		var debut := Time.get_ticks_msec()
		var w := World.build(id)
		add_child(w)
		var pose := Time.get_ticks_msec() - debut
		_grille.clear()
		_massifs.clear()
		var gares := Lift.quais(w.station.doc)
		for v: Array in w.station.doc.buildings:
			if Lift.couvre(gares, v):
				continue    # la gare réelle : le village ne la dessine pas, notre modèle la remplace
			var r := Vector2(v[2], v[3]).length() * 0.5 + 1.0
			for i in range(floori((v[0] - r) / 64.0), floori((v[0] + r) / 64.0) + 1):
				for j in range(floori((v[1] - r) / 64.0), floori((v[1] + r) / 64.0) + 1):
					_grille.get_or_add(Vector2i(i, j), []).append(v)
		_poses(w)
		_bati(w)
		_lignes(w)
		_abords(w)
		_buttes(w)
		_mobiles(w)
		for l in w.lifts.lifts:
			_ligne(w, l)
			_gabarit(w, l)
			_tetes(w, l)
			_voie(w, l)
			_quais(w, l)
		var bilan := PackedStringArray()
		for g: String in fautes:
			total[g] = int(total.get(g, 0)) + (fautes[g] as Array).size()
			bilan.append("%s %d" % [g, fautes[g].size()])
		print("%s : %d remontées ; %s (monde posé en %.1f s, contrôlé en %.1f s)" % [id, w.lifts.lifts.size(), ", ".join(bilan), pose / 1000.0, (Time.get_ticks_msec() - debut - pose) / 1000.0])
		for g: String in fautes:
			for m: String in (fautes[g] as Array).slice(0, 40):
				print("  %s : %s" % [g, m])
		remove_child(w)
		w.free()
		await get_tree().process_frame
	if a.size() > 1:
		total["trajet"] = 0
		for id in ids:
			total["trajet"] += await _trajets(id)
	var somme := 0
	for g: String in total:
		somme += int(total[g])
	print("Contrôlés : ", comptes)
	print("TOTAL %s : %d infractions" % [total, somme])
	get_tree().quit(1 if somme else 0)


func _faute(genre: String, texte: String) -> void:
	fautes[genre].append(texte)


## Sommets d'un modèle, ancre et écart séparés comme dans matiere.gdshaderinc.
func _mesurer(nom: StringName) -> void:
	if _bas.has(nom):
		return
	var m := Modeles.bloc(StringName(nom.trim_suffix("_bloc"))) if nom.ends_with("_bloc") else Modeles.mesh(nom)
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var u: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var w: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
	var bas := INF
	var demi := Vector2.ZERO
	var tour := Rect2(v[0].x + u[0].x, v[0].z + w[0].x, 0, 0)
	for i in v.size():
		var y := v[i].y + u[i].y
		tour = tour.expand(Vector2(v[i].x + u[i].x, v[i].z + w[i].x))
		bas = minf(bas, y)
		demi = demi.max(Vector2(absf(v[i].x + u[i].x), absf(v[i].z + w[i].x)))
	# Pièce étirable : seule l'ancre du bas touche le sol, les autres montent avec la hauteur.
	var etire := ["fut_", "pile", "socle", "soubassement"].any(func(p: String) -> bool: return String(nom).begins_with(p))
	if etire:
		bas = INF
		for i in v.size():
			if v[i].y < 0.01:
				bas = minf(bas, u[i].y)
	var semelle := {}
	for i in v.size():
		if v[i].y + u[i].y < bas + (0.1 if etire or nom in [&"voie", &"tapis"] else 0.35) and (not etire or v[i].y < 0.01):
			semelle[[v[i], Vector3(u[i].x, u[i].y, w[i].x)]] = true
	_bas[nom] = bas
	_pieds[nom] = semelle.keys()
	_demi[nom] = demi
	_tour[nom] = tour


## Tout ce qui repose au sol y descend, sur toute son emprise.
func _poses(w: World) -> void:
	var pieces := []
	for lot: Modeles.Lot in LiftSystem.releve:
		for nom: StringName in lot.pieces:
			if String(nom).trim_suffix("_bloc").ends_with("_m") or not (nom.begins_with("viaduc") or AU_SOL.any(func(p: String) -> bool: return String(nom).begins_with(p))):
				continue
			_mesurer(nom)
			var b: PackedFloat32Array = lot.pieces[nom]
			for i in range(0, b.size(), 16):
				var xf := Transform3D(Basis(Vector3(b[i], b[i + 4], b[i + 8]), Vector3(b[i + 1], b[i + 5], b[i + 9]), Vector3(b[i + 2], b[i + 6], b[i + 10])), Vector3(b[i + 3], b[i + 7], b[i + 11]))
				if not nom.begins_with("viaduc") and not (nom == &"gare_funi" and pieces.has([nom, xf])):    # posée de près et de loin
					pieces.append([nom, xf])
				if nom in [&"socle", &"soubassement"] or nom.begins_with("viaduc"):
					if nom.begins_with("viaduc"):    # le tablier porte la voie, ses piles sont contrôlées à part
						xf = Transform3D(xf.basis.scaled_local(Vector3(2.4, 0.5, 1.0)), xf * Vector3(0, -0.57, 0))
					var o := xf.origin
					for i2 in [-1, 0, 1]:
						for j2 in [-1, 0, 1]:
							_massifs.get_or_add(Vector2i(floori(o.x / 64.0) + i2, floori(o.z / 64.0) + j2), []).append(xf)
	_poses_faites = pieces
	comptes["pièces au sol"] = int(comptes.get("pièces au sol", 0)) + pieces.size()
	for p: Array in pieces:
		var xf: Transform3D = p[1]
		var pire := 0.0
		var ou := Vector3.ZERO
		for s: Array in _pieds[p[0]]:
			var q := xf * (s[0] as Vector3) + xf.basis.orthonormalized() * (s[1] as Vector3)
			var vide := q.y - w.station.height_at(q.x, q.z)
			if vide > pire and not (p[0] not in [&"socle", &"soubassement"] and (_massifs.get(Vector2i(floori(q.x / 64.0), floori(q.z / 64.0)), []) as Array).any(func(f: Transform3D) -> bool:
				if f.origin.distance_squared_to(q) > 1600.0:
					return false
				var r := f.affine_inverse() * q
				return absf(r.x) < 0.52 and absf(r.z) < 0.52 and (r.y - 1.0) * f.basis.y.length() < 0.15 and r.y > -0.05)):
				pire = vide
				ou = q
		if pire > TOLERANCE:
			_faute("pied", "%s en (%.0f, %.0f) flotte de %.2f m" % [p[0], ou.x, ou.z, pire])
		if String(p[0]).begins_with("fut_") or String(p[0]).begins_with("gare_") or p[0] == &"cabane":
			if w.solids.near(xf.origin.x, xf.origin.z, 12.0 if String(p[0]).begins_with("gare_") else 2.5).is_empty():
				_faute("solide", "%s en (%.0f, %.0f) n'est pas inscrit" % [p[0], xf.origin.x, xf.origin.z])


func _vehicule(l: Lift, w: World) -> StringName:
	if w.lifts._loops.has(l):
		var mm: MultiMesh = (w.lifts._loops[l].pres as MultiMeshInstance3D).multimesh
		for n: StringName in Modeles.noms():
			if Modeles.mesh(n) == mm.mesh:
				return n
	return &"tram_grand" if l.kind == "telepherique" else &""


## Véhicule au-dessus de la neige, câble continu, pylônes hors du gabarit.
func _ligne(w: World, l: Lift) -> void:
	if l.info.get("osm", "") == "rope_tow":
		var n := _bouts_libres(w, l)
		if n > 0:
			_faute("câble", "%s : %d bouts de corde dans le vide" % [l.title(), n])
	if not (l.aerial() or l.kind == "teleski"):
		return
	var nom := _vehicule(l, w)
	_mesurer(nom)
	var st := w.station
	var pire := INF
	var ou := 0.0
	var d := 0.0
	while d <= l.length:
		for cote: float in [-1.0, 1.0]:
			var xf := l.at(d, cote)
			for z: float in [-_demi[nom].y, 0.0, _demi[nom].y]:
				for x: float in [-_demi[nom].x, 0.0, _demi[nom].x]:
					var q := xf * Vector3(x, 0, z)
					var jeu: float = xf.origin.y + _bas[nom] - st.height_at(q.x, q.z) - w.snow.relief_at(q.x, q.z)
					jeu -= 0.10 if minf(d, l.length - d) < QUAI else (0.8 if l.kind != "teleski" else 0.3)
					if jeu < pire:
						pire = jeu
						ou = d
		d += 3.0
	if pire < 0.0:
		_faute("sol", "%s : véhicule %.2f m trop bas à %.0f m sur %.0f" % [l.title(), -pire, ou, l.length])
	# Continuité : chaque brin de câble doit se refermer autour des poulies ou finir dans une gare.
	var trou := 0.0
	for k in l.pts.size() - 1:
		trou = maxf(trou, l.dist[k + 1] - l.dist[k])
	if trou > 60.0:
		_faute("câble", "%s : segment de %.0f m" % [l.title(), trou])
	var libres := _bouts_libres(w, l)
	if libres > 0:
		_faute("câble", "%s : %d bouts de câble dans le vide" % [l.title(), libres])
	# Gabarit : le véhicule passe à côté du fût, balancement compris.
	for k in l.pylons:
		var s := l.supports[k]
		for p: Array in _poses_faites:
			var xf: Transform3D = p[1]
			if not String(p[0]).begins_with("fut_") or Vector2(xf.origin.x - s.x, xf.origin.z - s.z).length() > 0.5:
				continue
			comptes["pylônes"] = int(comptes.get("pylônes", 0)) + 1
			var fut: float = {&"fut_tube": 0.42, &"fut_gros": 0.72, &"fut_teleski": 0.19}.get(p[0], 0.0)
			fut *= 1.0 - 0.3 * clampf((s.y + _bas[nom] * 0.5 - xf.origin.y) / xf.basis.y.length(), 0.0, 1.0)   # il s'affine vers le haut
			if p[0] == &"fut_treillis":
				fut = xf.basis.x.length() * (3.6 - 2.3 * clampf((s.y + _bas[nom] - xf.origin.y) / xf.basis.y.length(), 0.0, 1.0))
			var cote := absf((xf.orthonormalized().affine_inverse() * l.at(l.nearest(s).x, 1.0).origin).x)
			if cote - fut - _demi[nom].x < 0.12:
				_faute("pylône", "%s : pylône %d à %.2f m du véhicule" % [l.title(), k, cote - fut - _demi[nom].x])
			break


## Un brin finit bien s'il en rejoint un autre (boucle autour de la poulie) ou s'il entre dans le mur du fond.
func _bouts_libres(w: World, l: Lift) -> int:
	var rang := 0
	for m in w.lifts.lifts:
		if m == l:
			break
		rang += int(m.aerial() or m.kind == "teleski" or m.info.get("osm", "") == "rope_tow")
	var cables := w.lifts.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D)
	var a := (cables[rang] as MeshInstance3D).mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var bouts: Array[Vector3] = []
	var suivi := {}
	for i in range(0, idx.size(), 6):
		suivi[idx[i] / 2] = suivi.get(idx[i] / 2, 0) + 1
		suivi[idx[i + 5] / 2] = suivi.get(idx[i + 5] / 2, 0) + 1
	for s: int in suivi:
		if suivi[s] == 1:
			bouts.append(v[s * 2])
	comptes["bouts de câble"] = int(comptes.get("bouts de câble", 0)) + bouts.size()
	var libres := 0
	for i in bouts.size():
		var joint := false
		for j in bouts.size():
			joint = joint or (i != j and bouts[i].distance_to(bouts[j]) < 0.1)
		for bout in 2:
			var o := l.pts[0] if bout == 0 else l.pts[-1]
			var q := l.pts[1] if bout == 0 else l.pts[-2]
			var f := Vector3(q.x - o.x, 0, q.z - o.z).normalized()
			var recul := (o - bouts[i]).dot(f)
			joint = joint or (recul > 7.5 and recul < 24.0)
		libres += int(not joint)
	return libres


## Le véhicule fait le tour complet, demi-tours compris, sans toucher un volume dur ni un bâtiment.
func _gabarit(w: World, l: Lift) -> void:
	if not (l.aerial() or l.kind == "teleski"):
		return
	var nom := _vehicule(l, w)
	var poses: Array[Transform3D] = []
	if l._loop_p.is_empty():
		for k in int(l.length / 3.0) + 1:
			poses.append(l.at(k * 3.0, 1.0))
			poses.append(l.at(k * 3.0, -1.0))
	else:
		for k in l._loop_p.size() - 1:
			var n := maxi(1, int(l._loop_p[k].distance_to(l._loop_p[k + 1]) / 3.0))
			for i in n:
				var yaw := lerpf(l._loop_yaw[k], l._loop_yaw[k + 1], float(i) / n)
				poses.append(Transform3D(Basis(Vector3.UP, yaw), l._loop_p[k].lerp(l._loop_p[k + 1], float(i) / n)))
	comptes["poses de véhicule"] = int(comptes.get("poses de véhicule", 0)) + poses.size()
	var touches := {}
	comptes["pas de câble"] = int(comptes.get("pas de câble", 0)) + l.pts.size()
	var d := _demi[nom] as Vector2 - Vector2(0.05, 0.05)
	for xf in poses:
		for x: float in [-1.0, 0.0, 1.0]:
			for z: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
				var q := xf * Vector3(x * d.x, 0, z * d.y)
				for s in w.solids.near(q.x, q.z, 0.1):
					if s.top > q.y + _bas[nom] + 0.05 and s.bottom < q.y - 0.5 and Solids._overlap(s, Vector2(q.x, q.z), 0.05) != null:
						touches["%s (%.0f, %.0f, haut de %.1f m, long de %.1f m)" % [s.label, s.center.x, s.center.y, s.top - q.y - _bas[nom], s.half.length() * 2.0]] = q
				var b := _batiment(w, q, 0.0)
				if not b.is_empty() and w.station.height_at(q.x, q.z) + float(b[5]) > q.y + _bas[nom]:
					touches["un bâtiment"] = q
	for t: String in touches:
		_faute("choc", "%s : le véhicule touche %s en (%.0f, %.0f), à %.0f m sur %.0f" % [l.title(), t, touches[t].x, touches[t].z, l.nearest(touches[t]).x, l.length])


func _batiment(w: World, q: Vector3, marge: float) -> Array:
	for v: Array in _grille.get(Vector2i(floori(q.x / 64.0), floori(q.z / 64.0)), []):
		var e := (Vector2(q.x, q.z) - Vector2(v[0], v[1])).rotated(-float(v[4]))
		if absf(e.x) < float(v[2]) * 0.5 + marge and absf(e.y) < float(v[3]) * 0.5 + marge:
			return v
	return []


## Gares, cabanes, panneaux et pylônes ne se plantent pas dans un bâtiment.
func _bati(w: World) -> void:
	for p: Array in _poses_faites:
		var nom := String(p[0]).trim_suffix("_bloc")
		if not (nom.begins_with("fut_") or nom.begins_with("gare_") or nom.begins_with("retour_") or nom in ["cabane", "panneau_gare", "portillons"]):
			continue
		var xf: Transform3D = p[1]
		var t: Rect2 = Rect2() if nom.begins_with("fut_") else (_tour[p[0]] as Rect2).grow(-0.3)
		for c: Vector2 in [Vector2.ZERO, Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			var q := xf * Vector3(t.get_center().x + c.x * t.size.x * 0.5, 0, t.get_center().y + c.y * t.size.y * 0.5)
			if not _batiment(w, q, 0.6).is_empty():
				_faute("bâti", "%s en (%.0f, %.0f) dans un bâtiment" % [nom, xf.origin.x, xf.origin.z])
				break


## Le sol d'une halle fermée reste sous le quai : ni butte de neige, ni talus.
func _buttes(w: World) -> void:
	for p: Array in _poses_faites:
		var nom := String(p[0]).trim_suffix("_bloc")
		if nom not in ["gare_cabine", "gare_tram"]:
			continue
		comptes["halles fermées"] = int(comptes.get("halles fermées", 0)) + 1
		var xf: Transform3D = p[1]
		var quai := xf.origin.y - float(Lift.EN_GARE.telecabine if nom == "gare_cabine" else Lift.EN_GARE.telepherique)
		var pire := 0.0
		for i in 9:
			for j in 9:
				var q := xf * (Vector3(lerpf(-6.4, 6.4, i / 8.0), 0, lerpf(-9.0, 8.0, j / 8.0)) if nom == "gare_cabine" else Vector3(lerpf(-8.6, 8.6, i / 8.0), 0, lerpf(-5.0, 11.4, j / 8.0)))
				pire = maxf(pire, w.station.height_at(q.x, q.z) - quai)
		if pire > 0.5:
			_faute("butte", "%s en (%.0f, %.0f) : neige à %.1f m au-dessus du quai" % [nom, xf.origin.x, xf.origin.z, pire])


## Cabanes, panneaux et portillons ne se mêlent ni entre eux ni aux gares ni aux pylônes.
func _abords(w: World) -> void:
	var plans := []
	for p: Array in _poses_faites:
		var nom := String(p[0]).trim_suffix("_bloc")
		if not (nom.begins_with("gare_") or nom.begins_with("retour_") or nom.begins_with("fut_") or nom in ["cabane", "panneau_gare", "portillons", "tapis_bout"]):
			continue
		var t := (_tour[p[0]] as Rect2).grow(-0.1)
		if nom.begins_with("fut_"):
			t = Rect2(-0.4, -0.4, 0.8, 0.8)
		var xf: Transform3D = p[1]
		var plan := PackedVector2Array()
		for c: Vector2 in [t.position, Vector2(t.end.x, t.position.y), t.end, Vector2(t.position.x, t.end.y)]:
			var q := xf * Vector3(c.x, 0, c.y)
			plan.append(Vector2(q.x, q.z))
		plans.append([nom, plan, Vector2(xf.origin.x, xf.origin.z), xf])
	for i in plans.size():
		var petit: bool = plans[i][0] in ["cabane", "panneau_gare", "portillons"]
		if petit:
			comptes["abords"] = int(comptes.get("abords", 0)) + 1
			if plans[i][0] != "portillons" and w.station.piste_distance(plans[i][2].x, plans[i][2].y) > 0.0:
				comptes["abords sur une piste"] = int(comptes.get("abords sur une piste", 0)) + 1
			var xf: Transform3D = plans[i][3]
			var t: Rect2 = (_tour[plans[i][0]] as Rect2).grow(-0.15)
			var contre := ""
			for a in 9:
				for b in 9:
					var q := xf * Vector3(t.position.x + t.size.x * a / 8.0, 0, t.position.y + t.size.y * b / 8.0)
					for s in w.solids.near(q.x, q.z, 0.05):
						if s.top > q.y + 0.2 and s.bottom < q.y + 2.2 and not (s.center.distance_to(plans[i][2]) < 7.0 and s.label in ["Une cabane", "Un panneau", "Un portillon", "Un filet"]) \
								and not (plans[i][0] == "cabane" and s.label == "Une gare" and s.center.distance_to(plans[i][2]) < 0.6) \
								and Solids._overlap(s, Vector2(q.x, q.z), 0.05) != null:
							contre = s.label
					if plans[i][0] != "portillons" and not _batiment(w, q, 0.9).is_empty():
						contre = "un toit"
			if contre != "":
				_faute("abords", "%s dans %s en (%.0f, %.0f)" % [plans[i][0], contre, plans[i][2].x, plans[i][2].y])
		for j in i:
			if plans[j][0] in ["gare_siege", "gare_fixe", "gare_ouverte"] or plans[i][0] in ["gare_siege", "gare_fixe", "gare_ouverte"]:
				continue    # leur toit passe au-dessus : les volumes suffisent
			if not petit and plans[j][0] not in ["cabane", "panneau_gare", "portillons"]:
				if (plans[i][2] as Vector2).distance_to(plans[j][2]) < 40.0 and not Geometry2D.intersect_polygons(plans[i][1], plans[j][1]).is_empty():
					_faute("halles", "%s et %s se mêlent en (%.0f, %.0f)" % [plans[i][0], plans[j][0], plans[i][2].x, plans[i][2].y])
				continue
			if (plans[i][2] as Vector2).distance_to(plans[j][2]) < 40.0 and not Geometry2D.intersect_polygons(plans[i][1], plans[j][1]).is_empty():
				_faute("abords", "%s et %s se mêlent en (%.0f, %.0f)" % [plans[i][0], plans[j][0], plans[i][2].x, plans[i][2].y])


## Triangles d'un modèle vus dans l'axe de la ligne, en cases de 10 cm.
func _silhouette(nom: StringName, large: float) -> Dictionary:
	var a := Modeles.mesh(nom).surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var u: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var cases := {}
	for i in range(0, idx.size(), 3):
		var t: Array[Vector2] = []
		for k in 3:
			var n := idx[i + k]
			t.append(Vector2(v[n].x * large + u[n].x, v[n].y + u[n].y))
		var pas := ceili(maxf(t[0].distance_to(t[1]), maxf(t[1].distance_to(t[2]), t[2].distance_to(t[0]))) / 0.07) + 1
		for x in pas + 1:
			for y in pas + 1 - x:
				var q := t[0] + (t[1] - t[0]) * x / pas + (t[2] - t[0]) * y / pas
				cases[Vector2i((q * 10.0).round())] = true
	return cases


## Le véhicule passe sous les têtes de pylône ; seule la pince touche les galets.
func _tetes(w: World, l: Lift) -> void:
	if l.pylons.is_empty() or not (l.aerial() or l.kind == "teleski"):
		return
	var trois := l.kind == "telecabine" and int(l.info.seats) >= 16
	var tete: StringName = &"tete_3s" if trois else {"telesiege": &"tete_siege", "telecabine": &"tete_cabine", "telepherique": &"tete_tram", "teleski": &"tete_teleski"}[l.kind]
	var nom := _vehicule(l, w)
	if l.kind == "telepherique" and int(l.info.seats) in range(1, 91):
		nom = &"tram_petit"
	var cle := "%s %s %.2f" % [tete, nom, l.side]
	if not _croises.has(cle):
		var a := _silhouette(tete, l.side / float(Lift.SIDE[l.kind]))
		var b := _silhouette(nom, 1.0)
		var pire := Vector2.ZERO
		var n := 0
		var temoin := 0    # le même, 1,2 m trop haut : le contrôle doit le voir
		for c: Vector2i in a:
			for cote: float in [-1.0, 1.0]:
				var q := Vector2i(roundi((c.x * 0.1 * cote - l.side) * 10.0), c.y)
				temoin += int(b.has(q - Vector2i(0, 12)))
				if b.has(q) and (absi(q.x) > 4 or absi(q.y) > 4):
					n += 1
					if Vector2(q).length() * 0.1 > pire.length():
						pire = Vector2(q) * 0.1
		_croises[cle] = [n, pire]
		if temoin == 0:
			_faute("tête", cle + " : contrôle aveugle")
	comptes["têtes"] = int(comptes.get("têtes", 0)) + l.pylons.size()
	if _croises[cle][0] > 0:
		_faute("tête", "%s : %s dans %s, %d cases, jusqu'à %s de la pince" % [l.title(), nom, tete, _croises[cle][0], _croises[cle][1]])


## Les véhicules d'une ligne ne traversent ni ceux ni le câble d'une autre.
func _lignes(w: World) -> void:
	var cases := {}
	var vues := {}
	for l in w.lifts.lifts:
		if not l.aerial():
			continue
		var demi := float(Lift.DEMI[l.kind]) * Lift.ampleur(l.info)
		var haut := float(Lift.DESSOUS[l.kind])
		var points := PackedVector3Array()
		if l.shuttle():
			var d := 0.0
			while d < l.length:
				for sens: float in [1.0, -1.0]:
					points.append(l.at(d, sens).origin)
				d += 2.0
		else:
			for k in l._loop_p.size() - 1:
				var n := maxi(1, ceili(l._loop_p[k].distance_to(l._loop_p[k + 1]) / 2.0))
				for j in n:
					points.append(l._loop_p[k].lerp(l._loop_p[k + 1], float(j) / n))
		for p in points:
			var c := Vector2i(floori(p.x / 6.0), floori(p.z / 6.0))
			for i in [-1, 0, 1]:
				for j in [-1, 0, 1]:
					for v: Array in cases.get(c + Vector2i(i, j), []):
						if v[0] == l:
							continue
						comptes["croisements de lignes"] = int(comptes.get("croisements de lignes", 0)) + 1
						var o: Vector3 = v[1]
						if Vector2(o.x - p.x, o.z - p.z).length() < demi + float(v[2]) - 0.15 and p.y - haut < o.y and o.y - float(v[3]) < p.y:
							var cle := "%d %d" % [mini(l.index, v[0].index), maxi(l.index, v[0].index)]
							if not vues.has(cle):
								vues[cle] = true
								_faute("lignes", "%s et %s se traversent en (%.0f, %.0f), à %.1f m d'écart de câble" % [l.title(), (v[0] as Lift).title(), p.x, p.z, p.y - o.y])
			cases.get_or_add(c, []).append([l, p, demi, haut])


## Voie et tapis : posés sur la neige ou sur un viaduc, sans ressaut, et jamais enfouis hors tunnel.
func _voie(w: World, l: Lift) -> void:
	if l.kind not in ["tapis", "funiculaire"] or l.info.get("osm", "") == "rope_tow":
		return
	var avant := NAN
	var d := 0.0
	while d < l.length - 2.5:
		var a := w.lifts._sur_rail(l, d)
		var b := w.lifts._sur_rail(l, d + 2.5)
		d += 2.5
		comptes["points de voie"] = int(comptes.get("points de voie", 0)) + 1
		if w.lifts._sous_terre(l, d) or w.lifts._sous_terre(l, d - 2.5):
			avant = NAN
			continue
		var pente := atan2(b.y - a.y, Vector2(b.x - a.x, b.z - a.z).length())
		if not is_nan(avant) and absf(pente - avant) > deg_to_rad(14.0):
			_faute("voie", "%s : ressaut de %.0f° à %.0f m" % [l.title(), rad_to_deg(absf(pente - avant)), d])
		avant = pente
		var m := (a + b) * 0.5
		var enfoui := w.station.height_at(m.x, m.z) - m.y
		if enfoui > 0.12:
			_faute("voie", "%s : enfoui de %.2f m à %.0f m" % [l.title(), enfoui, d])


## On monte et on descend sans obstacle : de la place debout au point de prise et à l'arrivée.
func _quais(w: World, l: Lift) -> void:
	for bout in (2 if l.kind in ["telecabine", "telepherique", "funiculaire"] else 1):
		var o := l.bottom if bout == 0 else l.top
		var q := l.pts[1] if bout == 0 else l.pts[-2]
		var f := Vector3(q.x - o.x, 0, q.z - o.z).normalized()
		var libre := false
		for r: float in [4.0, 7.0, 10.0, 13.0, 16.0]:
			for a: float in [0.0, 0.4, -0.4, 0.8, -0.8]:
				var m := o + f.rotated(Vector3.UP, a) * r
				m.y = w.station.height_at(m.x, m.z)
				var choix := w.lifts.nearest_station(m, f)
				libre = libre or (not choix.is_empty() and choix.lift == l and w.solids.touch(m) == null)
		if not libre:
			_faute("quai", "%s, gare %d : aucune place libre pour embarquer" % [l.title(), bout])


## Un véhicule à quai arrête le skieur, et ne laisse rien derrière lui quand on s'éloigne.
func _mobiles(w: World) -> void:
	var s := w.lifts
	var avant := s.solids.count
	for l: Lift in s.lifts:
		if l.kind in ["teleski", "tapis"]:
			continue
		var o: Vector3
		if s._loops.has(l):
			var phase := l.phase
			l.phase = l.phase_of(2.0, 1.0)
			o = l.boucle(l.phase).origin
			s._loops[l].e = l.nearest(o)
			if o.distance_to(l.at(2.0).origin) > 0.3:
				_faute("mobile", "%s : place calculée à %.1f m de la vraie" % [l.title(), o.distance_to(l.at(2.0).origin)])
			o.y -= Lift.DESSOUS[l.kind] + 0.4
			s.solids.touch(o)   # fabrique le sous-bois de l'endroit : il ne vient pas du véhicule
			avant = s.solids.count
			s._durcir(o)
			l.phase = phase
			s._loops[l].e = Vector2(0.0, 1e9)
		else:
			var n: Node3D = s._shuttles[l][0]
			if not n.visible:
				continue
			o = n.position - Vector3(0, Lift.DESSOUS.telepherique + 0.4 if l.kind == "telepherique" else 0.0, 0)
			s.solids.touch(o)   # fabrique le sous-bois de l'endroit : il ne vient pas du véhicule
			avant = s.solids.count
			s._durcir(o)
		comptes["véhicules durs"] = int(comptes.get("véhicules durs", 0)) + 1
		if not s._mobiles.any(func(v: Solids.Solid) -> bool: return Vector2(o.x, o.z).distance_to(v.center) < 0.5) or s.solids.touch(o) == null:
			_faute("mobile", l.title() + " : on traverse le véhicule")
		s._durcir(Vector3.INF)
		if s.solids.count != avant:
			_faute("mobile", l.title() + " : volume oublié")
			avant = s.solids.count


## Chaque remontée, dans les deux sens permis : on embarque, une touche, on est arrivé.
func _trajets(id: String) -> int:
	Save.progress = {"derniere": id}
	var main: Main = load("res://main.tscn").instantiate()
	main.scripted = true
	add_child(main)
	while not main.loaded():
		await get_tree().process_frame
	main.start()
	main.set_process(false)
	main.set_physics_process(false)
	var rates := PackedStringArray()
	var faits := {}
	for l in main.world.lifts.lifts:
		for bout in (2 if l.kind in ["telecabine", "telepherique", "funiculaire"] else 1):
			main.board_lift(l, bout)
			if main.riding != null:
				main._interact()          # dès l'embarquement, sans une image de trajet
			var but := l.top if bout == 0 else l.bottom
			var p := main.skier.pos
			var ecart := Vector2(p.x - but.x, p.z - but.z).length()
			var dur := main.world.solids.touch(p)
			var genre := Lift.type_label(l.info)
			faits[genre] = int(faits.get(genre, 0)) + 1
			if main.riding != null or main.state != Main.State.GLISSE or ecart > 45.0 or dur != null:
				rates.append("%s, bout %d : écart %.0f m, %s" % [l.title(), bout, ecart, "contre " + dur.solid.label if dur else "libre"])
	print("%s : trajets passés d'une touche %s, ratés %d" % [id, faits, rates.size()])
	for r in rates.slice(0, 8):
		print("  ", r)
	main.queue_free()
	await get_tree().process_frame
	return rates.size()
