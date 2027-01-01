class_name UpdateBox
extends VBoxContainer
## Version du jeu et mise à jour. Au menu, tout reste muet tant qu'il n'y a rien de neuf ;
## dans les Réglages, le bouton « Chercher maintenant » répond toujours.

var loud := false
var _main: Main
var _get: MiseAJour
var _text := UiKit.wrapped("")
var _notes := UiKit.wrapped("")
var _go: Button
var _stop: Button
var _bar := ProgressBar.new()
var _step := ""                      ## "", cherche, trouvee, charge, prete


func _init(main: Main, talks: bool) -> void:
	_main = main
	loud = talks
	_get = MiseAJour.new()
	add_child(_get)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", UiKit.S1)
	var m := UiKit.margins(18, 2, 18, 0)
	var words := UiKit.vbox(UiKit.S1)
	m.add_child(words)
	add_child(m)
	words.add_child(_text)
	words.add_child(_notes)
	_bar.show_percentage = false
	_bar.custom_minimum_size.y = 6
	_bar.max_value = 1.0
	_bar.add_theme_stylebox_override("background", UiKit.flat(UiKit.WELL, 3))
	_bar.add_theme_stylebox_override("fill", UiKit.flat(UiKit.HERE, 3))
	words.add_child(_bar)
	_go = UiKit.button("", _press)
	add_child(_go)
	_stop = UiKit.button("Annuler", _cancel)
	add_child(_stop)
	_get.trouvee.connect(_on_found)
	_get.a_jour.connect(func() -> void: _put("", Langue.t("Tu as la dernière version, la %s.", MiseAJour.actuelle())))
	_get.prete.connect(func() -> void: _put("prete", Langue.t("La version %s est prête. Ta partie est enregistrée avant l'installation.", _get.version)))
	_get.echec.connect(func(why: String) -> void:
		_put("" if _step == "cherche" else "trouvee", why if loud or _step != "cherche" else ""))
	_put("", "")


func _ready() -> void:
	if not loud and not _main.scripted and MiseAJour.possible() and bool(Save.settings.updates) and not bool(Save.settings.hors_connexion):
		_step = "cherche"
		_get.chercher()


func _on_found(version: String, notes: String, size_: int) -> void:
	_put("trouvee", Langue.t("Version %s disponible (%d\u00a0Mo).", [version, ceili(size_ / 1e6)]))
	var lines := PackedStringArray()
	for l in notes.split("\n"):
		l = l.strip_edges().lstrip("#-* ").replace("**", "")
		if l != "" and lines.size() < 3:
			lines.append(l if l.length() < 90 else l.left(87) + "…")
	_notes.text = "\n".join(lines)
	_notes.visible = _notes.text != ""


func _put(step: String, words: String) -> void:
	_step = step
	_text.text = words if words != "" else Langue.t("Version %s", MiseAJour.actuelle())
	_go.text = {"trouvee": "Mettre à jour", "prete": "Installer et relancer"}.get(step, "Chercher maintenant")
	_go.disabled = step == "" and not MiseAJour.possible()
	_go.focus_mode = Control.FOCUS_NONE if _go.disabled else Control.FOCUS_ALL
	var had := _go.has_focus() or _stop.has_focus()
	_go.visible = step in ["trouvee", "prete"] or (loud and step == "")
	_stop.visible = step == "charge"
	_bar.visible = step == "charge"
	_notes.visible = _notes.text != "" and step == "trouvee"
	if had:
		(_go if _go.visible else _stop).grab_focus.call_deferred()


func _press() -> void:
	match _step:
		"trouvee":
			_put("charge", Langue.t("Téléchargement de la version %s…", _get.version))
			_get.telecharger()
		"prete":
			_main.save_now()
			_get.installer()
		_:
			_put("cherche", "Recherche d'une version plus récente…")
			_get.chercher()


func _cancel() -> void:
	_get.annuler()
	_put("trouvee", Langue.t("Version %s disponible.", _get.version))


func _process(_d: float) -> void:
	if _step == "charge":
		_bar.value = _get.avancement()