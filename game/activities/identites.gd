class_name Identites
## Les gens de la course : 67 concurrents inventés, toujours les mêmes d'une station à l'autre,
## leur caractère, leur bilan contre le joueur, et un nom pour n'importe quel passant.
## Données : data/concurrents.json. Pays : code à deux lettres (gb-sct pour l'Écosse).

## Caractère -> [nom affiché, allure du départ à l'arrivée, amplitude des vagues, nombre de vagues, part de chance].
## L'allure compte en temps par mètre : > 0, il part vite et finit lent ; < 0, l'inverse.
const TRAITS := {
	"regulier": ["Régulier", 0.0, 0.0, 1, 0.3],
	"risque": ["Risque-tout", 0.0, 0.13, 3, 1.6],
	"finisseur": ["Finisseur", -0.13, 0.0, 1, 0.6],
	"canon": ["Départ canon", 0.13, 0.0, 1, 0.6],
	"stratege": ["Stratège", 0.0, -0.09, 1, 0.5],
	"nerveux": ["Nerveux", 0.03, 0.07, 5, 1.1],
}
## Ce que fait chaque spécialité : épreuves où elle avantage.
const TERRAINS := {
	"descente": ["Descente", ["descente", "motoneige"]], "slalom": ["Slalom", ["slalom", "parallele"]],
	"geant": ["Slalom géant", ["geant"]], "freeride": ["Freeride", ["freeride", "vol"]],
	"sauts": ["Sauts", ["sauts"]], "course": ["Course en ligne", ["course", "flambeaux"]],
}
## Couleurs de tenue par pays, proches de celles du drapeau.
const TEINTES := {"fr": "2347a0 d23a3a", "ch": "d4302c f0f0f0", "it": "2f7ec2 2f8f55", "at": "cf3036 ece9e2", "de": "e0b02e 2a2c30",
	"us": "28407c c23540", "ca": "c8322f eeeeee", "jp": "f0efec c42b3c", "no": "b8303a 21386b", "se": "f0c02c 24609c", "fi": "ececf0 2c4f94",
	"es": "e2ac2a c0342c", "ro": "2a4a98 e6bc30", "gb": "27376e c5303c", "gb-sct": "2f68b4 eeeeee", "gb-eng": "f0eeee c5303c",
	"gb-wls": "2f8f4d c5303c", "ge": "ecebe8 c8303a", "ls": "2f8d58 2850a0", "cl": "c43834 2c4ea0", "ar": "7ab4de f0eee4",
	"kr": "f0eeee 2c4b8e", "kz": "2aa6bc e8c23a", "nz": "24272c d8d8d8", "au": "e6b62e 2b7a4c", "si": "3f9a62 2c5ca4", "cz": "2c4f94 c8343a",
	"sk": "2c559c c43a3e", "pl": "c83248 eeeeee"}
const RANGEMENT := "concurrents"      ## où dort leur bilan dans la sauvegarde

static var _doc := {}
static var _gens := {}


static func _lire() -> Dictionary:
	if _doc.is_empty():
		_doc = JSON.parse_string(FileAccess.get_file_as_string("res://data/concurrents.json"))
		for g: Array in _doc.gens:
			var t: PackedStringArray = TEINTES[g[4]].split(" ")
			var h := hash(g[0])
			var a := Color(t[h % 2])
			var b := Color(t[1 - h % 2])
			_gens[g[0]] = {"id": g[0], "prenom": g[1], "famille": g[2], "nom": "%s %s" % [g[1], g[2]], "femme": g[3] == "f", "pays": g[4],
				"age": int(g[5]), "specialite": g[6], "trait": g[7], "force": int(g[8]), "phrase": g[9],
				"veste": a, "pantalon": [Color("23262c"), Color("3a4048"), b.darkened(0.25)][h / 2 % 3], "casque": b, "ski": a}
	return _doc


## Tous les concurrents, par identifiant.
static func tous() -> Dictionary:
	_lire()
	return _gens


## La fiche d'un concurrent ; vide pour le joueur ou un inconnu.
static func fiche(id: String) -> Dictionary:
	return tous().get(id, {})


static func nom_pays(code: String) -> String:
	return _lire().pays.get(code, [""])[0]


## « Suissesse », « Écossais »…
static func nationalite(code: String, femme := false) -> String:
	return _lire().pays.get(code, ["", "", ""])[1 if femme else 2]


## [[code, nom français]…] par ordre alphabétique, accents compris.
static func pays() -> Array:
	var l: Array = (_lire().pays as Dictionary).keys().map(func(c: String) -> Array: return [c, nom_pays(c)])
	l.sort_custom(func(a: Array, b: Array) -> bool: return _plat(a[1]) < _plat(b[1]))
	return l


static func _plat(t: String) -> String:
	return t.to_lower().replace("é", "e").replace("è", "e").replace("ê", "e")


static func joueur() -> Dictionary:
	var d := {"nom": "Toi", "pays": "fr", "dossard": 7, "silhouette": 1, "peau": 1, "cheveux": 1}
	var j: Variant = Save.settings.get("joueur")
	if j is Dictionary:
		d.merge(j, true)
	for k: String in ["dossard", "silhouette", "peau", "cheveux"]:
		d[k] = int(d[k])
	if str(d.nom).strip_edges() == "":
		d.nom = "Toi"
	return d


# ---------------------------------------------------------------- engagés

## Donne une personne à chaque place de `liste` (déjà rangée du meilleur au moins bon) sans toucher aux scores :
## deux ou trois gens du pays, le rival du moment, puis le circuit. Fixe pour une station et une épreuve.
static func engager(liste: Array, e: Dictionary, station: Object) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(station.id) + str(e.id) + "gens")
	var hote := Drapeaux.station(str(station.id), str(station.doc.get("country", "")))
	var tirage: Array = tous().values().map(func(g: Dictionary) -> Array:
		var note := rng.randf() * (1.0 + 0.45 * float(g.force)) + (0.5 if e.genre in TERRAINS[g.specialite][1] else 0.0)
		return [g, note])
	tirage.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	var choix: Array = []
	var prend := func(g: Dictionary) -> void:
		if g and choix.size() < liste.size() and not g in choix:
			choix.append(g)
	var ici := tirage.filter(func(t: Array) -> bool: return t[0].pays in hote)
	for t: Array in ici.slice(0, 3 if liste.size() > 7 else 2):
		prend.call(t[0])
	prend.call(fiche(ennemi()))
	for t: Array in tirage:
		prend.call(t[0])
	# Qui fait quel résultat : la force, la spécialité, et la chance que son caractère lui laisse.
	var valeur := {}
	for g: Dictionary in choix:
		valeur[g.id] = float(g.force) + (1.2 if e.genre in TERRAINS[g.specialite][1] else 0.0) + rng.randfn(0.0, float(TRAITS[g.trait][4]))
	choix.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return valeur[a.id] > valeur[b.id])
	for i in choix.size():
		for k: String in ["id", "nom", "pays", "veste", "pantalon", "casque", "ski"]:
			liste[i][k] = choix[i][k]


## Juste avant le départ : personne ne porte le dossard du joueur, ni celui d'un autre.
static func tirer(e: Dictionary) -> void:
	var pris := {joueur().dossard: true}
	for a: Dictionary in e.get("adversaires", []):
		var n := int(a.dossard)
		while pris.has(n):
			n = n % 99 + 1
		a.dossard = n
		pris[n] = true


# ---------------------------------------------------------------- caractère

## Part du temps total écoulée à la fraction `x` du parcours (0 à 1, égale à 0 puis à 1).
static func cumul(id: String, x: float) -> float:
	var t: Array = TRAITS[fiche(id).get("trait", "regulier")]
	x = clampf(x, 0.0, 1.0)
	return x - float(t[1]) * (x - x * x) + float(t[2]) * (1.0 - cos(TAU * int(t[3]) * x)) / (TAU * int(t[3]))


## Vitesse à cet endroit, en part de sa vitesse moyenne. Le temps final ne change pas.
static func rythme(id: String, x: float) -> float:
	var t: Array = TRAITS[fiche(id).get("trait", "regulier")]
	x = clampf(x, 0.0, 1.0)
	return 1.0 / (1.0 - float(t[1]) * (1.0 - 2.0 * x) + float(t[2]) * sin(TAU * int(t[3]) * x))


# ---------------------------------------------------------------- bilan

static func bilan(id: String) -> Dictionary:
	return Save.items(RANGEMENT, "bilan").get(id, {"courses": 0, "victoires": 0, "podiums": 0, "devant": 0, "derriere": 0})


## Range un classement final : victoires, podiums et duels contre le joueur (`devant` : ils l'ont battu).
static func noter(tableau: Array) -> void:
	var moi := tableau.filter(func(l: Dictionary) -> bool: return l.moi)
	if moi.is_empty():
		return
	for l: Dictionary in tableau:
		var id: String = l.get("id", "")
		if l.moi or id == "":
			continue
		var b := bilan(id)
		b.courses += 1
		b.victoires += int(l.place == 1)
		b.podiums += int(l.place <= 3)
		b["devant" if l.place < moi[0].place else "derriere"] += 1
		Save.items(RANGEMENT, "bilan")[id] = b


## Le rival attitré : celui que le joueur a le plus affronté, à deux courses au moins ; le plus serré en cas d'égalité.
static func ennemi(parmi: Array = []) -> String:
	var mieux := ""
	var note := 1.0
	var tous_: Dictionary = Save.items(RANGEMENT, "bilan")
	for id: String in tous_:
		var b: Dictionary = tous_[id]
		var n := float(b.courses) - absf(float(b.devant) - float(b.derriere)) * 0.3
		if n > note and (parmi.is_empty() or id in parmi):
			note = n
			mieux = id
	return mieux


## Celui à surveiller dans cette épreuve, avec la phrase qui dit pourquoi : [ligne d'adversaire, phrase].
static func rival(e: Dictionary) -> Array:
	var l: Array = e.get("adversaires", [])
	if e.genre == "parallele" and l.size() > 1:
		l = [l[1]]                     # le seul en piste
	if l.is_empty():
		return []
	var id := ennemi(l.map(func(a: Dictionary) -> String: return a.get("id", "")))
	for a: Dictionary in l:
		if id != "" and a.id == id:
			return [a, duel(id)]
	return [l[0], duel(str(l[0].get("id", "")))]


static func duel(id: String) -> String:
	var b := bilan(id)
	if int(b.courses) == 0:
		return "Première rencontre avec toi."
	if b.devant == b.derriere:
		return "Duels : égalité, %d partout." % b.devant
	return "Duels : %s mène %d à %d." % [fiche(id).get("prenom", "") if b.devant > b.derriere else "tu", maxi(b.devant, b.derriere), mini(b.devant, b.derriere)] \
		if b.devant > b.derriere else "Duels : tu mènes %d à %d." % [b.derriere, b.devant]


# ---------------------------------------------------------------- passants

## Un nom, un pays et un âge pour un PNJ ordinaire, toujours les mêmes pour une même graine et une même station.
static func pnj(graine: int, station: String, country: String) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d %s" % [graine, station])
	var tout: Dictionary = _lire().pays
	var hote := Drapeaux.station(station, country)
	var code: String = hote[rng.randi() % hote.size()] if hote and rng.randf() < 0.7 else tout.keys()[rng.randi() % tout.size()]
	var femme := rng.randf() < 0.5
	var prenoms: PackedStringArray = tout[code][3 if femme else 4].split(" ")
	var noms: PackedStringArray = tout[code][5].split(" ")
	var prenom := prenoms[rng.randi() % prenoms.size()]
	return {"nom": "%s %s" % [prenom, noms[rng.randi() % noms.size()]], "prenom": prenom, "pays": code, "femme": femme, "age": rng.randi_range(18, 67)}
