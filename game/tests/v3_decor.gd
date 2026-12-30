extends Node
## Contrôle chaque exemplaire du mobilier posé dans les six stations, tel qu'il est affiché.
## godot --headless --path game res://tests/v3_decor.tscn [-- stations séparées par des virgules]

const AVANT_TOIT := 1.35   ## débord de toit le plus large (Architecture.STYLES)
const FAMILLES := ["flotte", "enterre", "mur", "remontee", "croise", "piste", "souple_arbre", "non_inscrit"]

var _echecs := 0


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var total := {}
	var poses := 0
	for id: String in (a[0].split(",") if a.size() > 0 else StationData.list_ids()):
		var w := World.build(id)
		if w == null:
			_echecs += 1
			continue
		add_child(w)
		poses += _controle(w, total)
		w.free()
	print("TOTAL : %d exemplaires contrôlés, %s" % [poses, total])
	for f: String in total:
		_echecs += total[f]
	print("v3_decor : %s" % ("tout est vert" if _echecs == 0 else "%d infractions" % _echecs))
	get_tree().quit(0 if _echecs == 0 else 1)


## Tous les exemplaires posés par le mobilier : [nom, repère].
func _exemplaires(p: Props) -> Array:
	var r := p.poses.duplicate()
	for i in p.snowmen.size():
		r.append([StringName("bonhomme_" + "abc"[i % 3]), p.snowmen[i].transform])
	for portes: Array in p.gates:
		for n: Node3D in portes:
			r.append([&"porte", n.transform])
	for a: Dictionary in p.animals:
		if not Faune.GARROT.has(a.mesh):
			continue   # un rapace vole
		r.append([StringName("ani_" + String(a.mesh)), (a.node as Node3D).transform])
	return r


func _controle(w: World, total: Dictionary) -> int:
	var s := w.station
	var fautes := {}
	for f: String in FAMILLES:
		fautes[f] = []
	var tout := _exemplaires(w.props)
	var decks: Array[Dictionary] = []
	for e: Array in tout:
		if e[0] == &"deck":
			decks.append(Volumes.monde(e[0], e[1])[0])
	var grille := {}   # case de 16 m -> [rang, volume]
	for i in tout.size():
		for v in Volumes.monde(tout[i][0], tout[i][1]):
			var c := Vector2i(floori(v.x / 16.0), floori(v.z / 16.0))
			if not grille.has(c):
				grille[c] = []
			grille[c].append([i, v])
	for i in tout.size():
		var nom: StringName = tout[i][0]
		var xf: Transform3D = tout[i][1]
		var ou := "%s (%.0f, %.0f)" % [nom, xf.origin.x, xf.origin.z]
		if nom.begins_with("signe_") or nom == &"tas_pied":
			continue
		if nom.begins_with("ani_"):
			if xf.origin.y - s.height_at(xf.origin.x, xf.origin.z) > 0.04:
				fautes.flotte.append(ou)
			if _mur(s, [{"rond": true, "x": xf.origin.x, "z": xf.origin.z, "long": 1.0, "large": 1.0, "angle": 0.0, "bas": xf.origin.y, "haut": xf.origin.y + 1.0}]):
				fautes.mur.append(ou)
			continue
		if nom not in [&"deck_rambarde", &"deck_garde", &"pont_travee"] and not _sur(decks, xf):
			var pose := _pose(s, nom, xf)
			if pose.x > 0.04:
				fautes.flotte.append("%s de %.2f m" % [ou, pose.x])
			if nom != &"pont_culee" and pose.y > (1.3 if nom == &"deck" or nom == &"deck_marche" else 0.45):
				fautes.enterre.append("%s de %.2f m" % [ou, pose.y])
		if String(nom) in Volumes.SOUPLES:
			if s.trees_near(xf.origin.x, xf.origin.z).any(func(t: Vector3) -> bool: return Vector2(t.x - xf.origin.x, t.y - xf.origin.z).length() < 0.6):
				fautes.souple_arbre.append(ou)
			continue
		var vols := Volumes.monde(nom, xf)
		if vols.is_empty():
			if nom != &"fanions" and nom != &"porte" and nom != &"pont_culee":
				fautes.non_inscrit.append(ou + " absent de la table")
			continue
		var dur := true
		for v in vols:
			dur = dur and w.solids.near(v.x, v.z, 0.5).any(func(t: Solids.Solid) -> bool:
				return t.label == v.nom and t.center.distance_to(Vector2(v.x, v.z)) < 0.05 and absf(t.top - v.haut) < 0.05)
		if not dur:
			fautes.non_inscrit.append(ou)
		if _mur(s, vols):
			fautes.mur.append(ou)
		if _remontee(s, vols):
			fautes.remontee.append(ou)
		if nom != &"depart" and nom != &"pont_travee" and _barre(w.props, vols):
			fautes.piste.append(ou)
		if _voisin(w, grille, i, vols, nom):
			fautes.croise.append(ou)
	for p in w.props._ponts:
		var pire := Vector2.ZERO   # terrain au-dessus du tablier, vide sous ses deux bouts
		for i in 25:
			for c in [-1.0, -0.5, 0.0, 0.5, 1.0]:
				var q: Vector2 = p.a + p.d * p.long * (i / 24.0) + Vector2(-p.d.y, p.d.x) * p.demi * c
				var ecart := w.props._tablier(p, p.long * i / 24.0, p.demi * c) - s.height_at(q.x, q.y)
				pire = Vector2(maxf(pire.x, -ecart), maxf(pire.y, ecart if i % 24 == 0 else 0.0))
		print("  pont (%.0f, %.0f) : enfoui %.2f m, vide au bout %.2f m, dévers %.0f et %.0f degrés" % [p.a.x, p.a.y, pire.x, pire.y,
			rad_to_deg(atan(p.devers[0])), rad_to_deg(atan(p.devers[-1]))])
		if pire.x > 0.15 or pire.y > 0.6:
			(fautes.enterre if pire.x > 0.15 else fautes.flotte).append("pont (%.0f, %.0f)" % [p.a.x, p.a.y])
	print("%s : %d exemplaires" % [s.id, tout.size()])
	for f: String in fautes:
		total[f] = int(total.get(f, 0)) + (fautes[f] as Array).size()
		if not (fautes[f] as Array).is_empty():
			print("  %s : %d, dont %s" % [f, fautes[f].size(), "; ".join(PackedStringArray(fautes[f].slice(0, 6)))])
	return tout.size()


func _sur(decks: Array[Dictionary], xf: Transform3D) -> bool:
	for d in decks:
		var q := Vector2(xf.origin.x - float(d.x), xf.origin.z - float(d.z)).rotated(-float(d.angle)).abs()
		if q.x < float(d.long) * 0.5 and q.y < float(d.large) * 0.5 and absf(xf.origin.y - float(d.haut)) < 0.02:
			return true
	return false


## Vide sous les pieds et profondeur enterrée au centre, en mètres.
func _pose(s: StationData, nom: StringName, xf: Transform3D) -> Vector2:
	var p := Volumes.pieds(nom)
	var r: Rect2 = p[0]
	var vide := -INF
	var enterre := -INF
	for k: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(0.5, 0.5)]:
		var c := r.position + r.size * k
		var bas := xf * Vector3(c.x, p[1], c.y)
		var sol := s.height_at(bas.x, bas.z)
		vide = maxf(vide, bas.y - sol)
		enterre = maxf(enterre, sol - (xf * Vector3(c.x, 0, c.y)).y)
	return Vector2(vide, enterre)


## Vrai si un volume entre dans un mur, ou dans un débord de toit s'il monte jusque-là.
func _mur(s: StationData, vols: Array[Dictionary]) -> bool:
	for b: Array in s.doc.buildings:
		var portee := Vector2(b[2], b[3]).length() * 0.5 + 9.0
		if absf(float(b[0]) - float(vols[0].x)) > portee or absf(float(b[1]) - float(vols[0].z)) > portee:
			continue
		var sol := s.footprint(b[0], b[1], b[2], b[3], b[4])
		var mur := {"rond": false, "x": b[0], "z": b[1], "long": b[2], "large": b[3], "angle": b[4], "bas": sol.x - 5.0, "haut": sol.y + float(b[5])}
		var toit := mur.duplicate()
		toit.long += AVANT_TOIT * 2.0
		toit.large += AVANT_TOIT * 2.0
		toit.bas = sol.x + float(b[5]) - 0.6
		toit.haut = sol.y + float(b[5]) + 4.0
		for v in vols:
			if Volumes.croise(v, mur) or Volumes.croise(v, toit):
				return true
	return false


## Vrai si l'objet est sur la trace d'un téléski ou d'un tapis, ou s'il touche les véhicules d'une ligne basse.
func _remontee(s: StationData, vols: Array[Dictionary]) -> bool:
	for l: Dictionary in s.doc.lifts:
		var bas: bool = l.kind in ["teleski", "tapis"]
		for i in (l.points as Array).size() - 1:
			var a := Vector2(l.points[i][0], l.points[i][2])
			var b := Vector2(l.points[i + 1][0], l.points[i + 1][2])
			if Rect2(a, Vector2.ZERO).expand(b).grow(10.0).has_point(Vector2(vols[0].x, vols[0].z)):
				for v in vols:
					var c := Vector2(v.x, v.z)
					var d := Geometry2D.get_closest_point_to_segment(c, a, b).distance_to(c)
					if d < 1.5 and (bas or float(v.haut) - s.height_at(v.x, v.z) > 3.0):
						return true
	return false


func _barre(p: Props, vols: Array[Dictionary]) -> bool:
	for v in vols:
		if float(v.bas) - p.station.height_at(v.x, v.z) > 2.2:
			continue
		for q in Volumes.contour(v):
			if p._bord(q.x, q.y) > 0.6:
				return true
	return false


func _voisin(w: World, grille: Dictionary, i: int, vols: Array[Dictionary], nom: StringName) -> bool:
	for v in vols:
		var c := Vector2i(floori(v.x / 16.0), floori(v.z / 16.0))
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for e: Array in grille.get(c + Vector2i(dx, dz), []):
					if e[0] != i and not _ensemble(v, e[1]) and Volumes.croise(v, e[1]):
						return true
		for t in w.solids.near(v.x, v.z, 0.1):  # ce que les autres ont inscrit
			var o := Volumes.solide(t)
			if not _nomme(t.label) and Volumes.croise(v, o):
				return true
	return nom == &""


## Les pièces d'un même ouvrage se touchent : travées d'un pont, filets bout à bout, terrasse et rambarde.
func _ensemble(a: Dictionary, b: Dictionary) -> bool:
	var t := ["Une terrasse", "Une rambarde"]
	return (a.nom == b.nom and a.nom in ["La rambarde du pont", "Un filet"]) or (a.nom in t and b.nom in t)


func _nomme(label: String) -> bool:
	if label == "Le tablier du pont":
		return true
	for n: String in Volumes.DURS:
		if Volumes.DURS[n][0] == label:
			return true
	return false
