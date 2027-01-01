class_name Objectifs
extends Node
## Petits objectifs, par station et sur toute la partie. Chaque objectif lit une mesure et se termine à `but`.
## Tout compte tout le temps ; trois seulement sont suivis à l'écran.

const FICHIER := "res://data/objectifs.json"
const PARTOUT := "partout"
const SUIVIS := 3

signal fini(o: Dictionary)

static var _donnees := {}

var act: Activities
var station := ""
var _pos := Vector3.INF
var _serie := 0                ## pistes finies depuis la dernière chute
var _garde := 20.0             ## secondes avant la prochaine écriture des compteurs


static func donnees() -> Dictionary:
	if _donnees.is_empty():
		_donnees = JSON.parse_string(FileAccess.get_file_as_string(FICHIER))
		for lot: String in _donnees:
			for o: Dictionary in _donnees[lot]:
				o["portee"] = PARTOUT if lot == PARTOUT else "station"
	return _donnees


func setup(a: Activities) -> void:
	act = a
	station = a.station.id
	donnees()
	Save.complete(PARTOUT, "stations", station)
	for o in liste():             # ancienne sauvegarde : ce qui est déjà fait est reconnu, sans bruit
		if not est_fini(o) and valeur(o) >= float(o.but):
			Save.items(_ou(o), "objectifs")[o.id] = true


## Les objectifs de la station, ceux du lieu d'abord, puis ceux de toute la partie.
func liste() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for lot: String in [station, "station", PARTOUT]:
		out.append_array(_donnees.get(lot, []))
	return out


func _ou(o: Dictionary) -> String:
	return PARTOUT if o.portee == PARTOUT else station


func est_fini(o: Dictionary) -> bool:
	return Save.done(_ou(o), "objectifs", o.id)


func valeur(o: Dictionary) -> float:
	var ou := _ou(o)
	match str(o.mesure):
		"piste": return float(Save.done(station, "pistes", o.cle))
		"lieu": return float(Save.done(station, "lieux", o.cle))
		"stations": return float(Save.items(PARTOUT, "stations").size())
		"legendes": return float(Save.items(PARTOUT, "legendes").size())
		"objets":
			return float(Save.items(PARTOUT, "objets").size()) if ou == PARTOUT else float(Objets.trouves(station))
		"saut": return float(Save.items(station, "records").get("saut", 0.0))
		"pistes", "remontees", "lieux", "bonshommes", "slaloms", "photos": return float(act.count(o.mesure))
	return float(Save.items(ou, "compteurs").get(o.mesure, 0.0))


## « 2 sur 3 », « 1 240 sur 3 000 m », ou rien pour un objectif en une fois.
func avancee(o: Dictionary) -> String:
	if float(o.but) <= 1.0:
		return ""
	var v := minf(valeur(o), float(o.but))
	if o.get("unite", "") == "s":
		return Langue.t("%.1f sur %d s", [v, int(o.but)])
	return Langue.t("%s sur %s", [UiKit.number(floorf(v)), UiKit.metres(o.but) if o.get("unite", "") == "m" else UiKit.number(o.but)])


## Les trois objectifs affichés : ceux que le joueur a choisis, complétés par les premiers à faire.
func suivis() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var tous := liste().filter(func(o: Dictionary) -> bool: return not est_fini(o))
	for o: Dictionary in tous:
		if choisi(o) and out.size() < SUIVIS:
			out.append(o)
	for lot: Array in [_donnees.get(station, []), _donnees.station, _donnees[PARTOUT]]:   # un de chaque sorte
		for o: Dictionary in lot:
			if out.size() < SUIVIS and not o in out and not est_fini(o):
				out.append(o)
				break
	for o: Dictionary in tous:
		if out.size() < SUIVIS and not o in out:
			out.append(o)
	return out


func choisi(o: Dictionary) -> bool:
	return Save.done(station, "suivis", o.id)


func choisir(o: Dictionary) -> void:
	var d := Save.items(station, "suivis")
	if d.has(o.id):
		d.erase(o.id)
	else:
		for id: String in d.keys():       # un objectif fini libère sa place ; au quatrième, le plus ancien la cède
			if liste().any(func(x: Dictionary) -> bool: return x.id == id and est_fini(x)):
				d.erase(id)
		while d.size() >= SUIVIS:
			d.erase(d.keys()[0])
		d[o.id] = true
	Save.store()


func ajoute(mesure: String, combien: float) -> void:
	for ou: String in [station, PARTOUT]:
		var d := Save.items(ou, "compteurs")
		d[mesure] = snappedf(float(d.get(mesure, 0.0)) + combien, 0.01)


## Garde le meilleur résultat, pas la somme.
func record(mesure: String, combien: float) -> void:
	for ou: String in [station, PARTOUT]:
		var d := Save.items(ou, "compteurs")
		d[mesure] = maxf(float(d.get(mesure, 0.0)), combien)


func piste_finie() -> void:
	_serie += 1
	record("enchaine", _serie)


## Appelé toutes les 0,15 s : distances et dénivelés depuis le dernier passage.
func suivre(s: Skier, monte: bool, nuit: bool) -> void:
	if s.death_time >= 0.0:
		_serie = 0
		_pos = Vector3.INF
		return
	var d := s.pos - _pos
	var fini_ := _pos.is_finite()
	_pos = s.pos
	if not fini_ or d.length() > 40.0 or monte:       # voyage, reprise ou remontée : rien à compter
		verifie()
		return
	var plat := Vector2(d.x, d.z).length()
	var haut := d.y / maxf(0.1, act.station.doc.get("exaggeration", 1.0))
	if s.engin:
		if s.engin.nom.to_lower().contains("para"):
			if s.airborne:
				ajoute("vol", plat)
		elif plat > 0.02 and s.engin is Motoneige:
			ajoute("moto", plat)
	elif s.mode == Skier.Mode.GLISSE:
		if haut < 0.0:
			ajoute("denivele", -haut)
			if nuit:
				ajoute("nuit", -haut)
			if not s.on_piste:
				ajoute("poudre", -haut)
	elif plat > 0.02:
		if s.mode == Skier.Mode.PEAUX:
			ajoute("peaux", maxf(haut, 0.0))
		else:
			ajoute("pied", plat)
	verifie()


func verifie() -> void:
	for o in liste():
		if not est_fini(o) and valeur(o) >= float(o.but):
			Save.complete(_ou(o), "objectifs", o.id)
			fini.emit(o)
	_garde -= 0.15
	if _garde <= 0.0:
		_garde = 20.0
		Save.store()
