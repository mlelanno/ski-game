class_name Texte3D
## Règle un Label3D ou un Sprite3D sans danger depuis le fil de chargement. Chacun de leurs réglages
## demande au fil principal de redessiner : fait pendant la construction, les deux fils écrivent
## dans le même objet et la mémoire se corrompt. Hors du fil principal, on attend l'entrée en scène.

static func regler(l: GeometryInstance3D, champs: Dictionary) -> void:
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		_poser(l, champs)
	else:
		if l.has_meta("champs"):
			(l.get_meta("champs") as Dictionary).merge(champs, true)
			return
		l.set_meta("champs", champs)
		l.tree_entered.connect(_poser.bind(l, champs), CONNECT_ONE_SHOT)


static func _poser(l: GeometryInstance3D, champs: Dictionary) -> void:
	for c: StringName in champs:
		l.set(c, champs[c])


## Texte de `haut` mètres, tenu dans la largeur de sa plaque et refait quand la langue change.
## `texte` : un nom propre, jamais traduit, ou une fonction qui donne le texte du moment.
static func ajuster(l: Label3D, texte: Variant, gras: int, corps: int, haut: float, large: float) -> void:
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	Langue.suivre(l, func() -> void:
		var s := str((texte as Callable).call() if texte is Callable else texte)
		var h := haut * (0.8 if _chinois(s) else 1.0)
		var x := UiKit.font(gras).get_string_size(s, HORIZONTAL_ALIGNMENT_CENTER, -1, corps).x
		regler(l, {text = s, pixel_size = minf(h / corps, large / maxf(x, 1.0))}))


## Un caractère chinois remplit toute sa hauteur, une capitale latine les trois quarts.
static func _chinois(s: String) -> bool:
	for i in s.length():
		if s.unicode_at(i) >= 0x2e80:
			return true
	return false
