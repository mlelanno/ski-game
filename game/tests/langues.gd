extends Node
## Langues : changement à chaud, replis, pluriels, nombres, polices. godot --headless res://tests/langues.tscn

const INCONNU := "Texte que personne n'a traduit"

var _fautes := 0


func _ready() -> void:
	var avant := Langue.actuelle
	var bouton := Button.new()
	bouton.text = "Retour"
	add_child(bouton)
	var suivi := Label.new()
	add_child(suivi)
	Langue.suivre(suivi, func() -> void: suivi.text = Langue.n("%d balise", "%d balises", 5))

	Langue.poser("fr")
	_egal("français, texte source", Langue.t("Retour"), "Retour")
	_egal("français, zéro au singulier", Langue.n("%d balise", "%d balises", 0), "0 balise")
	_egal("français, virgule", Langue.decimal(3.5), "3,5")

	var vus := {}
	for code: String in Langue.NOMS:
		Langue.poser(code)
		_egal(code + ", texte inconnu rendu tel quel", Langue.t(INCONNU), INCONNU)
		_egal(code + ", bouton traduit seul", bouton.atr(bouton.text), Langue.t("Retour"))
		_egal(code + ", texte suivi refait", suivi.text, Langue.n("%d balise", "%d balises", 5))
		_egal(code + ", nombre à virgule", Langue.decimal(3.5), "3.5" if code in Langue.POINT else "3,5")
		vus[bouton.atr(bouton.text)] = true
		_couverture(code)
	_vrai("sept langues, sept boutons différents", vus.size() == Langue.NOMS.size())

	Langue.poser("ru")
	var formes := {}
	for i: int in [1, 2, 5, 21]:
		formes[i] = Langue.n("%d balise", "%d balises", i).trim_prefix("%d " % i)
	_vrai("russe, trois formes %s" % formes, formes[1] != formes[2] and formes[2] != formes[5] and formes[1] == formes[21])
	(TranslationServer.get_translation_object("ru") as Translation).erase_message("Retour")
	_egal("russe incomplet, repli anglais", Langue.t("Retour"), "Back")
	Langue.poser("en")
	_vrai("contexte : une touche n'est pas un mot ordinaire", Langue.t("Faible", null, "risque") == "Low")
	_egal("repère nommé", Langue.t("{a} puis {b}", {a = 1, b = 2}), "1 puis 2")
	_egal("pourcentage gardé", Langue.t("%d %%", 40), "40 %")

	Langue.poser("xx")
	_egal("code inconnu, langue du système", Langue.actuelle, Langue.du_systeme())
	_vrai("réglage enregistré", Save.settings.has("langue"))
	Langue.poser(avant)
	print("LANGUES : %s" % ("tout est bon" if _fautes == 0 else "%d fautes" % _fautes))
	get_tree().quit(mini(_fautes, 1))


## Chaque caractère des traductions doit être dans nos polices, sans compter sur Windows.
func _couverture(code: String) -> void:
	if code == "fr":
		return
	var manque := {}
	var textes := (load("res://langues/%s.po" % code) as Translation).get_translated_message_list()
	for f: String in Langue.POLICES:
		var polices: Array[Font] = [load("res://fonts/%s.ttf" % f)]
		polices.append_array(polices[0].fallbacks)
		for s in textes:
			for c in s:
				if c.unicode_at(0) >= 32 and not polices.any(func(p: Font) -> bool: return p.has_char(c.unicode_at(0))):
					manque[c] = true
	_vrai("%s, %d textes couverts par les polices %s" % [code, textes.size(), " ".join(manque.keys())], manque.is_empty() and textes.size() > 1000)


func _egal(nom: String, a: String, b: String) -> void:
	_vrai("%s : « %s », attendu « %s »" % [nom, a, b], a == b)


func _vrai(nom: String, ok: bool) -> void:
	print(("  bon    " if ok else "  FAUTE  ") + nom)
	_fautes += int(not ok)
