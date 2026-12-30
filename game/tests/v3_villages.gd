extends Node
## Contrôle de tous les bâtiments posés, sans affichage :
## godot --headless --path game res://tests/v3_villages.tscn -- [station,station] [bilan]
## Mesure les sommets réels de chaque pièce, là où le shader les place. « bilan » : compte sans échouer.

const STATIONS := ["tignes_val_disere", "zermatt", "jackson_hole", "poiana_brasov", "niseko", "markstein"]
const MURALES := ["_fen_", "_baie", "_loggia", "_couronne", "vitrine", "_porte", "hall", "mar_grange", "_balcon"]
const AU_SOL := ["clocher", "nis_escalier", "bois_", "ratelier", "_porte", "hall", "mar_grange", "echelle"]
const APPUIS := ["socle", "dalle"]
const SAILLIES := ["_balcon", "nis_escalier", "bois_", "ratelier", "_porte", "hall"]
const JEU := 0.12           ## tolérance de pose (m)

var _formes := {}           ## nom -> [ancres, écarts]
var _data: StationData
var _fautes := {}
var _exemples := {}


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var liste: Array = a[0].split(",") if a.size() > 0 and a[0] != "bilan" else STATIONS
	var total := 0
	for id: String in liste:
		total += _station(id)
	print("TOTAL %d infractions" % total)
	get_tree().quit(1 if total > 0 and not a.has("bilan") else 0)


func _faute(genre: String, ou: Vector3, nom: String) -> void:
	_fautes[genre] = int(_fautes.get(genre, 0)) + 1
	if not _exemples.has(genre):
		_exemples[genre] = []
	if _exemples[genre].size() < 4:
		_exemples[genre].append("%s (%.0f, %.0f)" % [nom, ou.x, ou.z])


func _station(id: String) -> int:
	_data = StationData.load_station(id)
	var durs := Solids.new()
	var village := Village.new()
	if "solids" in village:
		village.set("solids", durs)
	var t0 := Time.get_ticks_msec()
	village.setup(_data)
	var pose := Time.get_ticks_msec() - t0
	_fautes = {}
	_exemples = {}
	var archi: Architecture = village._archi
	var batis := 0
	var pieces := 0
	for c: Vector2i in village._quartiers:
		for b: Array in village._quartiers[c]:
			batis += 1
			for detail in [2, 1]:
				var lot := Modeles.Lot.new()
				archi.construire(lot, b, detail)
				pieces += _batiment(lot, archi.fiche(b), b, durs, detail, village)
	village.free()
	var n := 0
	print("== %s : %d bâtiments, %d pièces, %d volumes durs, village posé en %d ms" % [id, batis, pieces, durs.count, pose])
	for g: String in _fautes:
		n += _fautes[g]
		print("   %6d  %s : %s" % [_fautes[g], g, ", ".join(_exemples[g])])
	return n


static func _est(nom: String, liste: Array) -> bool:
	return liste.any(func(p: String) -> bool: return nom.contains(p))


## Sommets de la pièce, dans son repère tourné (mètres), à l'échelle de l'exemplaire.
func _sommets(nom: StringName, e: Vector3) -> PackedVector3Array:
	if not _formes.has(nom):
		var s := Modeles.mesh(nom).surface_get_arrays(0)
		var ecarts := PackedVector3Array()
		for i in s[Mesh.ARRAY_VERTEX].size():
			ecarts.append(Vector3(s[Mesh.ARRAY_TEX_UV][i].x, s[Mesh.ARRAY_TEX_UV][i].y, s[Mesh.ARRAY_TEX_UV2][i].x))
		_formes[nom] = [s[Mesh.ARRAY_VERTEX], ecarts, {}]
	var f: Array = _formes[nom]
	var cle := e.snapped(Vector3(0.01, 0.01, 0.01))
	if not f[2].has(cle):
		var vus := {}
		for i in f[0].size():
			vus[(f[0][i] * e + f[1][i]).snapped(Vector3(0.02, 0.02, 0.02))] = 1
		f[2][cle] = PackedVector3Array(vus.keys())
	return f[2][cle]


func _batiment(lot: Modeles.Lot, f: Dictionary, b: Array, durs: Solids, detail: int, village: Village) -> int:
	var pieces := []   # [nom, transform tourné sans échelle, sommets, boîte, échelle]
	var appuis := []
	var n := 0
	for nom: StringName in lot.pieces:
		var d: PackedFloat32Array = lot.pieces[nom]
		for i in range(0, d.size(), 16):
			n += 1
			var base := Basis(Vector3(d[i], d[i + 4], d[i + 8]), Vector3(d[i + 1], d[i + 5], d[i + 9]), Vector3(d[i + 2], d[i + 6], d[i + 10]))
			var e := Vector3(base.x.length(), base.y.length(), base.z.length())
			var xf := Transform3D(Basis(base.x / e.x, base.y / e.y, base.z / e.z), Vector3(d[i + 3], d[i + 7], d[i + 11]))
			if not _est(nom, MURALES + AU_SOL + APPUIS + ["congere"]):
				continue
			var s := _sommets(nom, e)
			var boite := AABB(s[0], Vector3.ZERO)
			for p in s:
				boite = boite.expand(p)
			var piece := [String(nom), xf, s, boite, e]
			pieces.append(piece)
			if _est(nom, APPUIS) or nom == &"clocher":
				appuis.append(piece)
	for p: Array in pieces:
		var nom: String = p[0]
		if _est(nom, APPUIS) or _est(nom, AU_SOL) and not nom.contains("raccard"):
			_au_sol(p, appuis)
		if nom.contains("congere"):
			_jupe(p)
		if _est(nom, MURALES) and not nom.contains("raccard"):
			_facade(p, f)
		if _est(nom, SAILLIES) and not nom.contains("raccard"):
			_croise(p, f, b, village)
			if detail == 2:
				_dur(p, durs)
	if detail == 2:
		for v: Dictionary in f.volumes:
			var o: Vector3 = f.xf * v.o
			for c: Vector2 in [Vector2.ZERO, Vector2(0.4, 0.4), Vector2(-0.4, 0.4), Vector2(0.4, -0.4), Vector2(-0.4, -0.4)]:
				var q: Vector3 = o + (f.xf.basis * Basis(Vector3.UP, v.angle)) * Vector3(c.x * v.l, 1.6, c.y * v.w)
				if durs.touch(q, 0.1) == null:
					_faute("mur sans volume dur", q, "corps")
					break
	return n


## Chaque pied de la pièce touche le sol, ou repose sur un appui qui y descend.
func _au_sol(p: Array, appuis: Array) -> void:
	var boite: AABB = p[3]
	for q: Vector3 in p[2]:
		if q.y > boite.position.y + 0.06:
			continue
		var m: Vector3 = p[1] * q
		var y := m.y
		for a: Array in appuis:
			var l: Vector3 = (a[1] as Transform3D).affine_inverse() * m
			var ab: AABB = a[3]
			if l.x > ab.position.x - 0.05 and l.x < ab.end.x + 0.05 and l.z > ab.position.z - 0.05 and l.z < ab.end.z + 0.05 and l.y < ab.end.y + JEU:
				y = minf(y, a[1].origin.y + ab.position.y)
		if y > _data.height_at(m.x, m.z) + 0.03:
			_faute("pied au-dessus du sol", m, "%s de %.2f, local %s," % [p[0], y - _data.height_at(m.x, m.z), q])
			return


## Le bord libre d'une congère s'enfonce dans la neige.
func _jupe(p: Array) -> void:
	for q: Vector3 in p[2]:
		if q.z > (p[3] as AABB).end.z - 0.3:
			var m: Vector3 = p[1] * q
			if m.y > _data.height_at(m.x, m.z) + 0.03:
				_faute("jupe de neige en l'air", m, p[0])
				return


## La pièce tient dans sa travée quand elle est étirée, et un mur se trouve derrière ses deux bords.
func _facade(p: Array, f: Dictionary) -> void:
	var boite: AABB = p[3]
	var large: float = p[4].x
	if large > 1.5 and maxf(-boite.position.x, boite.end.x) > large * 0.5 + 0.25:
		_faute("pièce hors de sa travée", p[1].origin, p[0])
		return
	var bas := maxf(boite.position.y, 0.3)
	for x: float in [boite.position.x + 0.3, boite.end.x - 0.3]:
		var m: Vector3 = p[1] * Vector3(x, minf(bas, boite.end.y), -0.4)
		if not _dans(f, m, 0.0):
			_faute("pièce sans mur derrière", p[1].origin, p[0])
			return


func _dans(f: Dictionary, m: Vector3, retrait: float) -> bool:
	return f.volumes.any(func(v: Dictionary) -> bool: return _dedans(f, v, m, retrait))


func _dedans(f: Dictionary, v: Dictionary, m: Vector3, retrait: float) -> bool:
	var l: Vector3 = (f.xf * Transform3D(Basis(Vector3.UP, v.angle), v.o)).affine_inverse() * m
	var comble: float = maxf(v.w * 0.5 - absf(l.z), 0.0) * f.pente if v.genre != &"plat" else 0.0
	return absf(l.x) < v.l * 0.5 - retrait and absf(l.z) < v.w * 0.5 - retrait and l.y < v.n * Architecture.ETAGE + comble


## Ce qui dépasse de la façade n'entre ni dans une autre aile ni chez un voisin.
func _croise(p: Array, f: Dictionary, b: Array, village: Village) -> void:
	var boite: AABB = p[3]
	for x: float in [boite.position.x + 0.2, boite.get_center().x, boite.end.x - 0.2]:
		var m: Vector3 = p[1] * Vector3(x, boite.position.y + 0.4, boite.end.z - 0.15)
		if _dans(f, m, 0.1):
			_faute("pièce dans une autre aile", m, p[0])
			return
		for i in range(-2, 3):
			for j in range(-2, 3):
				for a: Array in village._quartiers.get(Vector2i(floori(m.x / 64.0) + i, floori(m.z / 64.0) + j), []):
					if a == b:
						continue
					var l := Vector2(m.x - a[0], m.z - a[1]).rotated(-a[4])
					if absf(l.x) < a[2] * 0.5 - 0.1 and absf(l.y) < a[3] * 0.5 - 0.1:
						_faute("pièce chez un voisin", m, p[0])
						return


func _dur(p: Array, durs: Solids) -> void:
	var boite: AABB = p[3]
	var c := boite.get_center()
	var haut := minf(boite.end.y, 1.0)
	if _est(p[0], ["_porte", "hall", "porte_simple"]):  # on marche sous un porche : c'est son perron qui doit porter
		haut = -0.05
	var m: Vector3 = p[1] * Vector3(c.x, haut, boite.end.z - 0.35)
	if m.y > _data.height_at(m.x, m.z) and not durs.blocks(m - Vector3(0, 0.25, 0), 0.3):
		_faute("saillie sans volume dur", m, p[0])
