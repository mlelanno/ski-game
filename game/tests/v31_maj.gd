extends Node
## Mise à jour : comparaison des versions, réponse, empreinte. Un petit serveur local joue le dépôt public.
## godot --headless --path game res://tests/v31_maj.tscn -- http://127.0.0.1:8765

var fautes := 0

func _ready() -> void:
	for c: Array in [["3.1.1", "3.1.0", true], ["v3.10", "3.9.4", true], ["3.1", "3.1.0", false], ["3.0.9", "3.1.0", false], ["", "3.1.0", false]]:
		_ok(MiseAJour.plus_recente(c[0], c[1]) == c[2], "%s > %s : %s" % c)
	var base := OS.get_cmdline_user_args()[0]
	for c: Array in [["neuve", "prete"], ["abimee", "echec"], ["meme", "a_jour"], ["illisible", "echec"], ["absente", "echec"]]:
		MiseAJour.adresse = base + "/%s.json" % c[0]
		var m := MiseAJour.new()
		add_child(m)
		var fin := [""]
		m.trouvee.connect(func(_v: String, _n: String, _t: int) -> void: m.telecharger())
		m.a_jour.connect(func() -> void: fin[0] = "a_jour")
		m.prete.connect(func() -> void: fin[0] = "prete")
		m.echec.connect(func(_x: String) -> void: fin[0] = "echec")
		m.chercher()
		var t := Time.get_ticks_msec()
		while fin[0] == "" and Time.get_ticks_msec() - t < 15000:
			await get_tree().process_frame
		_ok(fin[0] == c[1], "%s : %s" % [c[0], fin[0]])
		m.annuler()
		m.queue_free()
	# Hors connexion : le serveur a une version neuve, mais rien ne doit partir.
	Save.settings.hors_connexion = true
	MiseAJour.adresse = base + "/neuve.json"
	var muet := MiseAJour.new()
	add_child(muet)
	var vu := [""]
	muet.echec.connect(func(x: String) -> void: vu[0] = x)
	muet.trouvee.connect(func(_v: String, _n: String, _t: int) -> void: vu[0] = "trouvee")
	muet.chercher()
	_ok(vu[0].begins_with("Mode hors") and muet._http == null, "hors connexion : aucune demande")
	Save.settings.hors_connexion = false
	print("v31_maj : %d faute(s)" % fautes)
	get_tree().quit(fautes)

func _ok(b: bool, quoi: String) -> void:
	print("ok    " if b else "FAUTE ", quoi)
	fautes += int(not b)