class_name Langue
extends RefCounted
## Langue du jeu. Le texte français du code sert de clé ; langues/<code>.po donne les six autres.
## Un texte sans traduction s'affiche en anglais, sinon en français : jamais une clé brute.
## Les Label, Button et Label3D traduisent seuls un texte entier. Le reste passe par `t` ou `n`.

const NOMS := {
	"fr": "Français", "en": "English", "es": "Español", "de": "Deutsch", "it": "Italiano",
	"ru": "Русский", "zh": "简体中文",
}
const SECOURS := "en"
const POINT := ["en", "zh"]          ## langues qui écrivent 3.5 et non 3,5
const POLICES := {"SofiaSans": "NotoSansSC-500", "SofiaSans-Italic": "NotoSansSC-500", "SofiaSansExtraCondensed": "NotoSansSC-800"}

static var actuelle := "fr"
static var _chargees: Array[Translation] = []
static var _tenues: Array[FontFile] = []      ## gardées en mémoire : rechargée, une police perdrait son secours


## Change la langue tout de suite, partout. Vide : celle de Windows.
static func poser(code := "") -> void:
	if not NOMS.has(code):
		code = du_systeme()
	_polices()
	for t in _chargees:
		TranslationServer.remove_translation(t)
	_chargees.clear()
	if code != "fr":
		for c: String in ([code] if code == SECOURS else [code, SECOURS]):
			var t: Translation = load("res://langues/%s.po" % c)
			_chargees.append(t)
			TranslationServer.add_translation(t)
	actuelle = code
	TranslationServer.set_locale(code)
	var arbre := Engine.get_main_loop() as SceneTree
	if arbre and arbre.root:
		for n in arbre.get_nodes_in_group("langue"):
			(n.get_meta("langue") as Callable).call()
		arbre.root.propagate_call("queue_redraw")


## Texte composé qui reste à l'écran : `ecrire` est appelé tout de suite, puis à chaque changement de langue.
static func suivre(n: Node, ecrire: Callable) -> void:
	ecrire.call()
	n.set_meta("langue", ecrire)
	n.add_to_group("langue")


## Langue de Windows, anglais si le jeu ne la parle pas. Hors du jeu exporté (tests) : français.
static func du_systeme() -> String:
	if not OS.has_feature("template"):
		return "fr"
	var code := OS.get_locale_language()
	return code if NOMS.has(code) else SECOURS


## Texte traduit, puis rempli : t("Porte %d sur %d", [3, 12]). Les %.1f prennent la virgule du pays.
## Si l'ordre des mots peut changer : t("{genre} {nom}", {genre = "Téléski", nom = "Nord"}).
static func t(texte: String, valeurs: Variant = null, contexte := "") -> String:
	return _remplir(String(TranslationServer.translate(texte, contexte)), valeurs)


## Pluriel selon la langue : n("%d porte", "%d portes", 3). Sans `valeurs`, le nombre remplit le texte.
static func n(un: String, plusieurs: String, nombre: int, valeurs: Variant = null) -> String:
	var texte := (un if absi(nombre) < 2 else plusieurs) if actuelle == "fr" \
		else String(TranslationServer.translate_plural(un, plusieurs, absi(nombre)))
	return _remplir(texte, nombre if valeurs == null else valeurs)


## Nombre à virgule : 3,5 ou 3.5.
static func decimal(x: float, chiffres := 1) -> String:
	var s := String.num(x, chiffres).pad_decimals(chiffres)
	return s if actuelle in POINT else s.replace(".", ",")


## Mot traduit pour le milieu d'une phrase : minuscule au début, sauf en allemand où les noms la gardent.
static func bas(texte: String, contexte := "") -> String:
	var s := t(texte, null, contexte)
	return s if actuelle == "de" else s.left(1).to_lower() + s.substr(1)


## Lieu d'une épreuve. Une pente sans nom, « Sous le sommet voisin », est gardée en français dans la partie.
static func lieu(nom: String) -> String:
	return t("Sous %s", [nom.trim_prefix("Sous ")]) if nom.begins_with("Sous ") else nom


## Fiche technique, « Slalom, 172 cm, 68 mm au patin » : chaque morceau est traduit, nombres mis à part.
static func fiche(texte: String) -> String:
	var morceaux := PackedStringArray()
	for m: String in texte.split(", "):
		var nombres := []
		var cle := ""
		for mot: String in m.split(" "):
			if mot.replace(",", "").is_valid_int():
				nombres.append(mot if not actuelle in POINT else mot.replace(",", "."))
				mot = "%s"
			cle += (" " if cle else "") + mot
		morceaux.append(t(cle, nombres) if nombres else t(cle))
	return ("，" if actuelle == "zh" else ", ").join(morceaux)


static func _remplir(texte: String, valeurs: Variant) -> String:
	if valeurs == null:
		return texte
	if valeurs is Dictionary:
		return texte.format(valeurs)
	var v: Array = (valeurs as Array).duplicate() if valeurs is Array else [valeurs]
	var i := 0
	var p := texte.find("%")
	while p >= 0:
		if texte[p + 1] == "%":
			p = texte.find("%", p + 2)
			continue
		if texte.substr(p + 1, 1) == "." and texte.substr(p + 3, 1) == "f":
			v[i] = decimal(float(v[i]), texte[p + 2].to_int())
			texte = texte.left(p) + "%s" + texte.substr(p + 4)
		i += 1
		p = texte.find("%", p + 1)
	return texte % v


## Chinois : une police de secours sous les nôtres. Le reste (noms tapés) vient des polices de Windows.
static func _polices() -> void:
	if _tenues:
		return
	for f: String in POLICES:
		var p: FontFile = load("res://fonts/%s.ttf" % f)
		p.fallbacks = [load("res://fonts/%s.ttf" % POLICES[f])]
		_tenues.append(p)
