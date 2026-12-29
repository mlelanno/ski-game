extends Node
## Contrôle de toutes les remontées des six stations, sans affichage :
## godot --headless --path game res://tests/v3_remontees.tscn [-- station,station… [trajets]]
## Mesure la géométrie réellement posée (sommets des modèles), pas les intentions du code.
## Quitte avec le code 1 au moindre défaut.

const AU_SOL := ["fut_", "gare_", "retour_", "cabane", "portillons", "panneau_gare", "matelas", "tapis_bout", "socle", "soubassement", "pile", "fil_"]
const QUAI := 16.0      ## autour des gares, le véhicule frôle la neige pour qu'on s'y assoie
const TOLERANCE := 0.03

var fautes := {}        ## genre -> liste de messages
var _bas := {}          ## modèle -> point le plus bas
var _pieds := {}        ## modèle -> sommets (ancre, écart) de la semelle
var _poses_faites := []  ## [modèle, matrice] relevés pendant la pose
var comptes := {}       ## ce qui a été contrôlé
var _demi := {}         ## modèle -> demi-largeur et demi-longueur


func _ready() -> void:
	Save.persistent = false
	Save.progress = {}
	var a := OS.get_cmdline_user_args()
	var ids := StationData.list_ids()
	if a.size() > 0 and a[0] != "":
		ids.assign(Array(a[0].split(",")))
	var total := {}
	for id in ids:
		fautes = {"sol": [], "câble": [], "pied": [], "solide": [], "quai": [], "pylône": []}
		LiftSystem.releve = []
		var w := World.build(id)
		add_child(w)
		_poses(w)
		for l in w.lifts.lifts:
			_ligne(w, l)
			_quais(w, l)
		var bilan := PackedStringArray()
		for g: String in fautes:
			total[g] = int(total.get(g, 0)) + (fautes[g] as Array).size()
			bilan.append("%s %d" % [g, fautes[g].size()])
		print("%s : %d remontées ; %s" % [id, w.lifts.lifts.size(), ", ".join(bilan)])
		for g: String in fautes:
			for m: String in (fautes[g] as Array).slice(0, 6):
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
	var m := Modeles.mesh(nom)
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var u: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var w: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
	var bas := INF
	var demi := Vector2.ZERO
	for i in v.size():
		var y := v[i].y + u[i].y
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
		if v[i].y + u[i].y < bas + 0.35 and (not etire or v[i].y < 0.01):
			semelle[[v[i], Vector3(u[i].x, u[i].y, w[i].x)]] = true
	_bas[nom] = bas
	_pieds[nom] = semelle.keys()
	_demi[nom] = demi


## Tout ce qui repose au sol y descend, sur toute son emprise.
func _poses(w: World) -> void:
	var semelles := []   # pièces de fondation : couvrent les pieds qu'elles entourent
	var pieces := []
	for lot: Modeles.Lot in LiftSystem.releve:
		for nom: StringName in lot.pieces:
			if String(nom).ends_with("_m") or not AU_SOL.any(func(p: String) -> bool: return String(nom).begins_with(p)):
				continue
			_mesurer(nom)
			var b: PackedFloat32Array = lot.pieces[nom]
			for i in range(0, b.size(), 16):
				var xf := Transform3D(Basis(Vector3(b[i], b[i + 4], b[i + 8]), Vector3(b[i + 1], b[i + 5], b[i + 9]), Vector3(b[i + 2], b[i + 6], b[i + 10])), Vector3(b[i + 3], b[i + 7], b[i + 11]))
				pieces.append([nom, xf])
				if nom in [&"socle", &"soubassement"]:
					semelles.append(xf)
	_poses_faites = pieces
	comptes["pièces au sol"] = int(comptes.get("pièces au sol", 0)) + pieces.size()
	for p: Array in pieces:
		var xf: Transform3D = p[1]
		var pire := 0.0
		var ou := Vector3.ZERO
		for s: Array in _pieds[p[0]]:
			var q := xf * (s[0] as Vector3) + xf.basis.orthonormalized() * (s[1] as Vector3)
			var vide := q.y - w.station.height_at(q.x, q.z)
			if vide > pire and not (p[0] not in [&"socle", &"soubassement"] and semelles.any(func(f: Transform3D) -> bool:
				if f.origin.distance_squared_to(q) > 1600.0:
					return false
				var r := f.affine_inverse() * q
				return absf(r.x) < 0.52 and absf(r.z) < 0.52 and r.y < 1.05 and r.y > -0.05)):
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
			if p[0] == &"fut_treillis":
				fut = 3.6 - 2.3 * clampf((s.y + _bas[nom] - xf.origin.y) / xf.basis.y.length(), 0.0, 1.0)
			var cote := absf((xf.affine_inverse() * l.at(l.nearest(s).x, 1.0).origin).x)
			if cote - fut - _demi[nom].x < 0.12:
				_faute("pylône", "%s : pylône %d à %.2f m du véhicule" % [l.title(), k, cote - fut - _demi[nom].x])
			break


## Un brin finit bien s'il en rejoint un autre (boucle autour de la poulie) ou s'il entre dans le mur du fond.
func _bouts_libres(w: World, l: Lift) -> int:
	var rang := 0
	for m in w.lifts.lifts:
		if m == l:
			break
		rang += int(m.aerial() or m.kind == "teleski")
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
