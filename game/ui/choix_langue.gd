class_name ChoixLangue
extends Control
## Premier lancement : chaque langue écrite dans sa langue. Tout l'écran change dès qu'on en vise une.

signal fini
var _choisi := false


func _ready() -> void:
	theme = UiKit.theme()
	UiKit.full(self)
	var fond := ColorRect.new()
	fond.color = UiKit.INK
	add_child(UiKit.full(fond))
	var centre := CenterContainer.new()
	add_child(UiKit.full(centre))
	var v := UiKit.vbox(UiKit.S2)
	v.custom_minimum_size.x = 620
	centre.add_child(v)
	var titre := UiKit.title("Choisis ta langue", UiKit.T_SCREEN)
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(titre)
	for code: String in Langue.NOMS:
		var b := UiKit.button(Langue.NOMS[code], _choisir.bind(code))
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.language = code     # lettres russes dessinées à la russe, pas à la bulgare
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_font_size_override("font_size", UiKit.T_STRONG)
		b.focus_entered.connect(func() -> void:
			if _choisi:
				return
			Langue.poser(code)
			get_tree().root.propagate_call("queue_redraw"))
		v.add_child(b)
		if code == Langue.actuelle:
			b.grab_focus.call_deferred()
	var note := UiKit.wrapped("Tu pourras la changer dans les réglages.")
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(note)


func _choisir(code: String) -> void:
	Langue.poser(code)
	_choisi = true
	fini.emit()


## Échap garde la langue visée : la question ne revient pas au lancement suivant.
func _exit_tree() -> void:
	Save.settings["langue"] = Langue.actuelle
	Save.store()
