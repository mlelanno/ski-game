class_name GearStats
extends RefCounted
## Effets du matériel porté sur la glisse. Les chiffres publiés de data/materiel.json deviennent des
## multiplicateurs autour de 1, bornés à 20 % : chaque pièce gagne quelque part ce qu'elle perd ailleurs.
## Un chiffre non publié compte comme moyen.

## Plus grand = mieux, pour les barres du vestiaire.
var portance := 1.0      ## poudreuse
var carre := 1.0         ## passage d'une carre à l'autre, accroche
var virage := 1.0        ## virages serrés
var calme := 1.0         ## stabilité à vitesse, réceptions
var leger := 1.0         ## sauts et rotations
var montee := 1.0        ## peaux de phoque
var poussee := 1.0       ## bâtons, patineur
var tenue := 1.0         ## fixations : choc supporté avant l'ouverture

# ---- lus par Skier : facteurs des constantes de Tuning
var enfonce := 1.0       ## SINK
var rayon := 1.0         ## RADIUS
var accroche := 1.0      ## GRIP
var vibre := 1.0         ## CHATTER
var choc := 1.0          ## HARD_LANDING, FALL_LANDING

const NOMS := {"portance": "Poudreuse", "carre": "Vivacité", "virage": "Virages courts", "calme": "Stabilité",
	"leger": "Sauts", "montee": "Montée", "poussee": "Poussée", "tenue": "Tenue"}


## Ensemble porté : {famille: choix}, comme Wardrobe.look().
static func of(look: Dictionary, board: bool) -> GearStats:
	var g := GearStats.new()
	for f: String in (["snowboard"] if board else ["ski", "fixation", "baton"]):
		var e := effets(f, SkierGear.article(f, str(look.get(f, ""))))
		for k: String in e:
			g.set(k, clampf(float(g.get(k)) * float(e[k][0]), 0.8, 1.2))
	g.enfonce = 1.0 / g.portance
	g.rayon = 1.0 / g.virage
	g.accroche = 1.0 + (g.carre - 1.0) * 0.4
	g.vibre = 1.0 / g.calme
	g.choc = sqrt(g.calme * g.tenue)
	return g


## Effets d'une pièce : {nom: [multiplicateur, vrai chiffre à afficher]}, dans l'ordre des barres.
static func effets(famille: String, a: Dictionary) -> Dictionary:
	if a.is_empty():
		return {}
	var d: Dictionary = a.get("dimensions", {})
	var poids := float(a.get("poids", 0.0))
	var masse := _nombre(poids, "g")
	match famille:
		"ski":
			var large := _part(d, "patin", 86.0, 18.0)
			var lourd := clampf((poids - 1750.0) / 500.0, -1.0, 1.0) if poids > 0.0 else 0.0
			var raide := _part(a, "flexion", 6.5, 3.0)
			return {
				"portance": [1.0 + 0.16 * large, _nombre(d.get("patin", 0), "mm")],
				"carre": [1.0 - 0.13 * large, _nombre(d.get("patin", 0), "mm")],
				"virage": [1.0 - 0.13 * _part(d, "rayon", 16.5, 4.0), Langue.t("rayon %s", _nombre(d.get("rayon", 0), "m"))],
				"calme": [1.0 + 0.10 * lourd + 0.03 * raide + 0.03 * _part(d, "longueur", 175.0, 8.0), masse],
				"leger": [1.0 - 0.10 * lourd, masse],
				"montee": [1.0 - 0.10 * lourd, masse],
			}
		"snowboard":
			var raide := _part(a, "flexion", 6.0, 2.0)
			var flex := Langue.t("rigidité %s/10", _nombre(a.get("flexion", 0), "")) if a.has("flexion") else Langue.t("rigidité non publiée")
			return {
				"portance": [1.0 + 0.08 * _part(d, "longueur", 157.0, 3.0), _nombre(d.get("longueur", 0), "cm")],
				"carre": [1.0 - 0.10 * _part(d, "patin", 253.5, 3.0), _nombre(d.get("patin", 0), "mm")],
				"virage": [1.0 - 0.10 * _part(d, "rayon", 7.8, 1.0), Langue.t("rayon %s", _nombre(d.get("rayon", 0), "m"))],
				"calme": [1.0 + 0.10 * raide, flex],
				"leger": [1.0 - 0.07 * raide, flex],
			}
		"fixation":
			var din: Array = a.get("din", [0, 0])
			var genre: Array = {"alpin": [0.92, "alpine"], "hybride": [1.05, "hybride"], "rando": [1.10, "à inserts"]}.get(a.get("type", ""), [1.0, "non publié"])
			var lourd := clampf((poids - 1000.0) / 400.0, -1.0, 1.0) if poids > 0.0 else 0.0
			return {
				"tenue": [1.0 + 0.15 * clampf((float(din[1]) - 12.5) / 2.5, -1.0, 1.0) if din[1] > 0 else 1.0, Langue.t("DIN %d à %d", din) if din[1] > 0 else Langue.t("non publié")],
				"montee": genre,
				"leger": [1.0 - 0.04 * lourd, masse],
			}
		"baton":
			var type: Array = {"piste": [1.06, "de course"], "randonnee": [1.02, "de randonnée"]}.get(a.get("usage", ""), [0.98, "polyvalent"])
			return {
				"poussee": type,
				"montee": [1.05 if a.get("usage", "") == "randonnee" else 0.98, "carbone" if a.get("matiere", "") == "carbone" else masse],
			}
	return {}


static func _part(d: Dictionary, cle: String, milieu: float, ecart: float) -> float:
	return clampf((float(d[cle]) - milieu) / ecart, -1.0, 1.0) if d.has(cle) else 0.0


static func _nombre(x: Variant, unite: String) -> String:
	if float(x) <= 0.0:
		return Langue.t("non publié")
	return (Langue.decimal(float(x)).trim_suffix(",0").trim_suffix(".0") + "\u00a0" + unite).strip_edges()