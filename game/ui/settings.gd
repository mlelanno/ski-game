class_name SettingsScreen
extends RefCounted
## Réglages : image, son, commandes, confort. Chaque ligne dit ce qu'elle change et ce qu'elle coûte,
## et agit tout de suite sur la montagne visible à droite du volet.

const TABS := ["Image", "Son", "Commandes", "Confort", "Jeu"]
const WIDTH := 920.0
const NIVEAUX := ["Facile", "Normal", "Difficile"]

## Lignes de la page Image : clé, nom, choix ou plage, valeurs, explication.
## Clé de Graphics, ou de Save.settings pour les oui / non propres à l'interface.
const IMAGE := [
	["Fluidité et fenêtre", [
		["fullscreen", "Plein écran", [], [], "Le jeu occupe tout l'écran. En fenêtre, tu passes plus vite à une autre application."],
		["fps_limit", "Images par seconde, au plus", ["30", "60", "90", "120", "144", "Sans limite"], [30, 60, 90, 120, 144, 0],
			"Plafonne la fluidité. Une limite que ton PC tient toujours donne un jeu régulier et des ventilateurs plus calmes."],
		["vsync", "Synchronisation avec l'écran", ["Non", "Oui"], [0, 1],
			"« Oui » évite que l'image se coupe en deux quand elle bouge ; la fluidité s'arrête alors à la fréquence de ton écran. « Non » laisse la carte graphique aller aussi vite qu'elle peut."],
		["show_fps", "Compteur d'images en jeu", [], [], "Affiche les images par seconde dans le coin en haut à droite pendant que tu skies."],
	]],
	["Netteté", [
		["render_scale", "Finesse de l'image", Vector3(0.5, 1.5, 0.05), [],
			"Taille à laquelle la montagne est calculée. Sous 100\u00a0%, elle est plus floue mais bien plus fluide ; les textes restent nets. C'est le réglage le plus efficace si le jeu rame."],
		["antialiasing", "Lissage des bords", ["Aucun", "Léger", "Fort", "Très doux"], [0, 1, 3, 4],
			"Efface les marches d'escalier sur les câbles, les toits et les arbres. « Très doux » lisse tout, avec un léger flou en mouvement. Fluidité : effet moyen."],
		["brightness", "Luminosité", Vector3(0.7, 1.3, 0.05), [], "Éclaircit ou assombrit la montagne. Aucun effet sur la fluidité."],
	]],
	["Lumière", [
		["shadows", "Qualité des ombres", ["Simples", "Moyennes", "Fines", "Très fines"], [0, 1, 2, 3],
			"Bord plus net et plus stable pour les ombres des arbres et du relief. Fluidité : gros effet."],
		["shadow_distance", "Distance des ombres", ["180\u00a0m", "320\u00a0m", "480\u00a0m", "700\u00a0m"], [180.0, 320.0, 480.0, 700.0],
			"Jusqu'où les objets portent une ombre devant toi. Fluidité : effet moyen."],
		["ambient_occlusion", "Ombres dans les creux", ["Non", "Simples", "Fines", "Très fines"], [0, 1, 2, 3],
			"Assombrit le pied des arbres, les coins et le dessous des toits, pour que rien n'ait l'air posé dans le vide. Fluidité : effet moyen."],
		["volumetric", "Rayons et brume au soleil", ["Non", "Légers", "Complets"], [0, 1, 2],
			"Rayons entre les arbres et brume qui s'éclaire. Fluidité : gros effet."],
		["reflections", "Reflets", ["Ciel", "Ciel et décor", "Avec les lacs"], [0, 1, 2],
			"Ce que la glace et l'eau reflètent : le ciel seul, le décor visible à l'écran, ou toute la montagne sur les lacs. Fluidité : effet moyen, près de l'eau surtout."],
		["bloom", "Éclat des lumières", ["Non", "Oui"], [false, true], "Un halo doux autour du soleil, de la neige éblouissante et des lampes. Fluidité : petit effet."],
	]],
	["Montagne", [
		["snow_detail", "Détail de la neige", ["Simple", "Moyen", "Fin", "Très fin"], [0, 1, 2, 3],
			"Finesse du relief et des traces laissées par tes skis. Fluidité : effet moyen."],
		["vegetation", "Végétation au sol", ["Rare", "Moyenne", "Dense", "Très dense"], [0, 1, 2, 3],
			"Quantité de buissons, d'herbes et de branches. Fluidité : effet moyen, en forêt surtout."],
		["view_distance", "Détail au loin", ["Court", "Moyen", "Long", "Très long"], [0, 1, 2, 3],
			"Distance jusqu'où les arbres et les rochers gardent tous leurs détails. Fluidité : gros effet en forêt."],
		["particles", "Flocons et neige projetée", ["Peu", "Moyen", "Beaucoup"], [0, 1, 2],
			"Nombre de flocons et de grains de neige levés par les skis. Fluidité : petit effet, plus marqué quand il neige."],
	]],
	["Vie de la station", [
		["frequentation", "Fréquentation", ["Aucune", "Faible", "Normale", "Forte"], [0, 1, 2, 3],
			"Skieurs, piétons et voitures autour de toi. L'heure, la météo et la difficulté de la piste jouent aussi. Fluidité : petit effet."],
	]],
	["Flou", [
		["motion_blur", "Flou de vitesse", Vector3(0.0, 1.0, 0.05), [],
			"Étire légèrement le paysage quand tu vas vite. À 0\u00a0%, l'image reste nette. Fluidité : petit effet."],
		["depth_of_field", "Flou des lointains", [], [], "Rend les montagnes du fond un peu floues, comme sur une photo. Fluidité : petit effet."],
	]],
]


static func build(main: Main) -> Control:
	var m := Screens.sheet("Réglages", WIDTH)
	var v: VBoxContainer = m[1]
	var foot: HBoxContainer = m[2]
	var tabs := Screens.Tabs.new(TABS)
	var all := v.get_parent().get_parent().get_parent()
	all.add_child(tabs)
	all.move_child(tabs, 1)
	foot.add_child(UiKit.button("Retour", main.back, true))
	var note := UiKit.wrapped("")     # réponse aux changements de touches, toujours visible
	note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(note)
	var show_page := func(i: int) -> void:
		for c in v.get_children():
			v.remove_child(c)
			c.queue_free()
		note.text = ""
		(all.get_child(2) as ScrollContainer).scroll_vertical = 0
		v.add_child([ImagePage, SoundPage, KeysPage, ComfortPage, GamePage][i].new(main, note))
	tabs.picked.connect(show_page)
	show_page.call(0)
	return m[0]


static func _times(x: float) -> String:
	return Langue.t("×\u00a0%.1f", [x])


## Page : une colonne de réglettes expliquées.
class Page extends VBoxContainer:
	var main: Main
	var note: Label

	func _init(m: Main, n: Label) -> void:
		main = m
		note = n
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_theme_constant_override("separation", UiKit.S2)
		fill()

	func fill() -> void:
		pass

	func dial(title: String, help: String, key: String, range_: Vector3, writer := Callable()) -> UiKit.Dial:
		var d := UiKit.Dial.new(title, Save.settings[key], [], range_, writer)
		d.explain(help)
		d.changed.connect(func(x: float) -> void:
			Save.settings[key] = x
			main.apply_settings())
		add_child(d)
		return d

	func choice(title: String, help: String, key: String, names: Array) -> UiKit.Dial:
		var yes: bool = Save.settings[key] is bool
		var d := UiKit.Dial.new(title, float(Save.settings[key]), names)
		d.explain(help)
		d.changed.connect(func(x: float) -> void:
			Save.settings[key] = x > 0.5 if yes else int(x)
			main.apply_settings())
		add_child(d)
		return d

	func yes_no(title: String, help: String, key: String) -> UiKit.Dial:
		return choice(title, help, key, ["Non", "Oui"])


# ---------------------------------------------------------------- image

class ImagePage extends Page:
	var _quality: UiKit.Dial
	var _rows := {}                  ## clé de Graphics -> réglette
	var _values := {}                ## clé de Graphics -> valeurs des choix nommés
	var _clear: Button

	func fill() -> void:
		add_child(Meter.new(main))
		_quality = UiKit.Dial.new("Qualité générale", int(Save.settings.quality), ["Légère", "Moyenne", "Haute", "Ultra"])
		_quality.explain("Règle d'un coup les lignes de netteté, de lumière et de montagne. Commence par là, puis ajuste une ligne si tu veux.")
		_quality.changed.connect(func(x: float) -> void:
			main.set_quality(int(x))
			_reread())
		add_child(_quality)
		_clear = UiKit.button("Annuler mes ajustements", func() -> void:
			_quality.grab_focus()
			main.set_quality(int(Save.settings.quality))
			_reread())
		add_child(_clear)
		for group: Array in IMAGE:
			Screens._group(self, group[0])
			for row: Array in group[1]:
				_add(row)
		_reread()

	func _add(row: Array) -> void:
		var key: String = row[0]
		if Save.DEFAULTS.has(key):
			yes_no(row[1], row[4], key)
			return
		var d: UiKit.Dial
		if row[2] is Vector3:
			d = UiKit.Dial.new(row[1], Graphics.values()[key], [], row[2])
		else:
			d = UiKit.Dial.new(row[1], 0, row[2])
			_values[key] = row[3]
		d.explain(row[4])
		d.changed.connect(func(x: float) -> void:
			main.set_graphic(key, _values[key][int(x)] if _values.has(key) else x)
			_reread())
		_rows[key] = d
		add_child(d)

	## La qualité générale change plusieurs lignes : toutes relisent leur valeur.
	func _reread() -> void:
		var g := Graphics.values()
		for key: String in _rows:
			var d: UiKit.Dial = _rows[key]
			d.value = float((_values[key] as Array).find(g[key])) if _values.has(key) else float(g[key])
			if d.value < 0.0:
				d.value = 0.0
			d.queue_redraw()
		var own := Graphics.customized()
		_quality.suffix = "%s (ajustée)" if own else ""
		_quality.queue_redraw()
		_clear.visible = own


## Images par seconde en direct, avec la taille réellement calculée.
class Meter extends HBoxContainer:
	var _main: Main
	var _value := UiKit.title("", UiKit.T_SCREEN)
	var _text := UiKit.wrapped("")
	var _time := 0.0
	var _worst := 0.0
	var _count := 0

	func _init(main: Main) -> void:
		_main = main
		add_theme_constant_override("separation", UiKit.S4)
		_value.custom_minimum_size.x = 96
		_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		add_child(_value)
		add_child(_text)

	func _ready() -> void:
		_value.text = str(roundi(Engine.get_frames_per_second()))
		_write(0.0)

	func _process(delta: float) -> void:
		_time += delta
		_count += 1
		_worst = maxf(_worst, delta)
		if _time >= 0.5:
			_value.text = str(roundi(_count / _time))
			_write(_worst)
			_time = 0.0
			_count = 0
			_worst = 0.0

	func _write(worst: float) -> void:
		if _main.state == Main.State.MENU:
			_text.text = "images par seconde dans ce menu. Pour juger la fluidité, ouvre cette page depuis la pause, sur la montagne."
			return
		var px := Vector2(get_window().size) * get_viewport().scaling_3d_scale
		_text.text = Langue.t("images par seconde, montagne calculée en %d × %d.", [roundi(px.x), roundi(px.y)])
		if worst > 0.0:
			_text.text += " " + Langue.t("Image la plus lente : %d\u00a0ms.", [roundi(worst * 1000.0)])


# ---------------------------------------------------------------- son

class SoundPage extends Page:
	func fill() -> void:
		dial("Volume général", "Tous les sons du jeu, musique comprise.", "volume", Vector3(0, 1, 0.05))
		dial("Musique", "À 0\u00a0%, il ne reste que la montagne : le vent, la neige et les remontées.", "music", Vector3(0, 1, 0.05))


# ---------------------------------------------------------------- commandes

class KeysPage extends Page:
	var _slots: Array[KeySlot] = []
	var _resets := {}
	var _ask: Control

	func fill() -> void:
		dial("Vitesse de la caméra", "De combien la vue tourne quand tu bouges la souris ou le stick droit.", "sensitivity", Vector3(0.3, 2.5, 0.1), SettingsScreen._times)
		yes_no("Inverser haut et bas", "Pousser la souris vers l'avant fait regarder vers le bas, comme dans un avion.", "invert_y")
		yes_no("Vibrations de la manette", "La manette vibre sur la neige dure, dans les dérapages et aux réceptions.", "rumble")
		Screens._group(self, "Engins et figures")
		for l: Array in [["machine", "Appeler la motoneige, y monter ou en descendre"], ["glider", "Déployer ou replier le parapente"]]:
			if InputMap.has_action(l[0]):
				_aide([UiKit.key_name(l[0], false)], l[1])
		_aide([UiKit.key_name("jump", false)], "Garder puis lâcher pour sauter. En l'air :")
		_aide([UiKit.key_name("steer_left", false), UiKit.key_name("steer_right", false)], "Tourner à plat (360, 540…)")
		_aide([UiKit.key_name("tuck", false), UiKit.key_name("brake", false)], "Saut périlleux avant, arrière")
		_aide([UiKit.key_name("jump", false), UiKit.key_name("tuck", false)], "Petit saut, touche tenue : glisser sur les spatules (nose butter)")
		_aide([UiKit.key_name("jump", false), UiKit.key_name("brake", false)], "Petit saut, touche tenue : glisser sur les talons (tail butter)")
		_aide(["Clic gauche", "Clic droit"], "Attraper les skis ou la planche (grab)")
		add_child(UiKit.wrapped("Repose-toi droit, dans la pente : une figure compte seulement si tu restes debout."))
		Screens._group(self, "Touches")
		add_child(UiKit.wrapped("Choisis une case, puis appuie sur la nouvelle touche ou clique dans la case avec un bouton de la souris. Échap annule. Les flèches du clavier dirigent aussi le skieur, sauf celle à qui tu donnes un autre rôle."))
		_line(UiKit.soft("Action"), UiKit.soft("Clavier, souris"), UiKit.soft("Manette"), Control.new())
		for action: String in GameInput.ACTIONS:
			var fixed := action == "pause"     # toujours Échap et Menu : on ne peut pas s'enfermer dehors
			var pair: Array[KeySlot] = []
			for pad: bool in [false, true]:
				var s := KeySlot.new(action, pad, main, fixed)
				s.caught.connect(_on_caught)
				s.stopped.connect(func(why: String) -> void: note.text = why)
				_slots.append(s)
				pair.append(s)
			var r: Control = UiKit.soft("Fixe") if fixed else UiKit.button("D'origine", _reset.bind(action, pair[0]))
			if not fixed:
				_resets[action] = r
			_line(UiKit.text(GameInput.ACTIONS[action]), pair[0], pair[1], r)
		add_child(UiKit.button("Remettre toutes les touches d'origine", func() -> void:
			GameInput.reset_all()
			_done("Toutes les touches sont revenues à l'origine.")))
		_reread()

	func _aide(touches: Array, quoi: String) -> void:
		var h := UiKit.hbox(UiKit.S2)
		for t: String in touches:
			h.add_child(UiKit.KeyCap.new(t))
		var mot := UiKit.wrapped(quoi, UiKit.T_SMALL, UiKit.SNOW)
		mot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(mot)
		var m := UiKit.margins(18, 0, 0, 0)
		m.add_child(h)
		add_child(m)

	func _line(a: Control, b: Control, c: Control, d: Control) -> void:
		var h := UiKit.hbox(UiKit.S2)
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.x = 172
		c.custom_minimum_size.x = 172
		d.custom_minimum_size.x = 142
		for x: Control in [a, b, c, d]:
			h.add_child(x)
		add_child(h)

	func _reread() -> void:
		for s in _slots:
			s.show_key()
		for action: String in _resets:
			var b: Button = _resets[action]
			b.disabled = not GameInput.changed(action)
			b.focus_mode = Control.FOCUS_NONE if b.disabled else Control.FOCUS_ALL
			b.modulate.a = 0.0 if b.disabled else 1.0

	func _done(what: String) -> void:
		_close_ask()
		main.keys_changed()
		_reread()
		note.text = what

	func _on_caught(slot: KeySlot, e: InputEvent) -> void:
		var action := slot.action
		var code := GameInput.code_of(e)
		var other := GameInput.user_of_pad(code, action) if slot.pad else GameInput.user_of_key(e, action)
		var name_ := GameInput.pad_name(code) if slot.pad else GameInput.key_name(e)
		if other != "":
			_conflict(slot, other, name_)
			return
		if slot.pad:
			GameInput.set_pad(action, code)
		else:
			GameInput.set_key(action, e)
		_done("%s : %s." % [Langue.t(GameInput.ACTIONS[action]), name_])

	## La touche sert déjà : on le dit sous la ligne et on propose l'échange.
	func _conflict(slot: KeySlot, other: String, name_: String) -> void:
		_close_ask()
		note.text = ""
		slot.show_key()
		var mine := GameInput.name_of(slot.action, slot.pad)
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UiKit.flat(UiKit.WELL, UiKit.RADIUS, Vector2(UiKit.S4, UiKit.S3)))
		var v := UiKit.vbox(UiKit.S2)
		p.add_child(v)
		v.add_child(UiKit.wrapped(Langue.t("%s sert déjà à « %s ». Échanger ? « %s » prendra alors %s.", [name_, Langue.t(GameInput.ACTIONS[other]), Langue.t(GameInput.ACTIONS[other]), mine]), UiKit.T_BODY, UiKit.SNOW))
		var h := UiKit.hbox(UiKit.S3)
		v.add_child(h)
		var yes := UiKit.button("Échanger", func() -> void:
			GameInput.swap(slot.action, other, slot.pad)
			slot.grab_focus()
			_done("%s : %s. %s : %s." % [Langue.t(GameInput.ACTIONS[slot.action]), name_, Langue.t(GameInput.ACTIONS[other]), mine]))
		h.add_child(yes)
		h.add_child(UiKit.button("Ne rien changer", func() -> void:
			slot.grab_focus()
			_close_ask()))
		_ask = p
		add_child(p)
		move_child(p, slot.get_parent().get_index() + 1)
		yes.grab_focus()
		await get_tree().process_frame      # la hauteur du bloc n'est connue qu'une fois posé
		await get_tree().process_frame
		if is_instance_valid(p) and p.is_inside_tree():
			(get_parent().get_parent().get_parent() as ScrollContainer).ensure_control_visible(p)

	func _close_ask() -> void:
		if _ask:
			remove_child(_ask)
			_ask.queue_free()
			_ask = null

	func _reset(action: String, slot: KeySlot) -> void:
		slot.grab_focus()
		var moved := GameInput.reset(action)
		var names := PackedStringArray()
		for m in moved:
			names.append(Langue.t(GameInput.ACTIONS[m]))
		var dit := Langue.t("%s : touches d'origine.", [Langue.t(GameInput.ACTIONS[action])])
		if not names.is_empty():
			dit = Langue.t("%s : touches d'origine. Échange fait avec : %s.", [Langue.t(GameInput.ACTIONS[action]), ", ".join(names)])
		_done(dit)


## Une touche modifiable : on l'active, puis on appuie sur la nouvelle.
class KeySlot extends Button:
	signal caught(slot: KeySlot, event: InputEvent)
	signal stopped(why: String)

	const WAIT := 8.0

	var action := ""
	var pad := false
	var _main: Main
	var _left := 0.0                 ## secondes d'écoute restantes
	var _cap: UiKit.KeyCap

	func _init(a: String, p: bool, main: Main, fixed: bool) -> void:
		action = a
		pad = p
		_main = main
		custom_minimum_size.y = UiKit.TARGET
		clip_text = true
		add_theme_font_size_override("font_size", UiKit.T_SMALL)
		tooltip_text = "%s, %s" % [Langue.t(GameInput.ACTIONS[a]), Langue.t("manette" if p else "clavier ou souris")]
		if fixed:
			disabled = true
			focus_mode = Control.FOCUS_NONE
		else:
			for s: String in ["normal", "hover"]:
				add_theme_stylebox_override(s, UiKit.flat(UiKit.WELL, UiKit.RADIUS, Vector2(12, 6)))
		_cap = UiKit.KeyCap.new("", p)
		add_child(_cap)
		pressed.connect(listen)
		focus_entered.connect(func() -> void: Sfx.play("hover"))
		focus_exited.connect(_stop)
		mouse_entered.connect(func() -> void:
			if focus_mode != Control.FOCUS_NONE:
				grab_focus())
		resized.connect(_place)

	func show_key() -> void:
		_left = 0.0
		text = ""
		_cap.visible = true
		_cap.put(GameInput.name_of(action, pad), pad)
		_place()

	func _place() -> void:
		_cap.size = _cap.custom_minimum_size
		_cap.position = Vector2(12.0, (size.y - _cap.size.y) * 0.5)

	func listen() -> void:
		Sfx.play("click")
		if pad and Input.get_connected_joypads().is_empty() and not _main._pad:
			stopped.emit("Aucune manette n'est branchée.")
			return
		stopped.emit("")
		_left = WAIT
		_cap.visible = false

	func _stop() -> void:
		if _left > 0.0:
			show_key()

	func _process(delta: float) -> void:
		if _left <= 0.0:
			return
		_left -= delta
		text = Langue.t("Appuie… %d", [ceili(_left)])
		if _left <= 0.0:
			show_key()
			stopped.emit("Rien n'a été pressé : la touche n'a pas changé.")

	func _input(e: InputEvent) -> void:
		if _left <= 0.0:
			return
		var k := e as InputEventKey
		var joy := e is InputEventJoypadButton or e is InputEventJoypadMotion
		var clic := e as InputEventMouseButton
		if clic and clic.pressed:
			# Un clic gauche ailleurs annule : le joueur voulait autre chose.
			var ici := get_global_rect().has_point(clic.global_position)
			if pad or not GameInput.MOUSE_NAMES.has(clic.button_index) or (clic.button_index == MOUSE_BUTTON_LEFT and not ici):
				show_key()
			else:
				get_viewport().set_input_as_handled()
				_left = 0.0
				caught.emit(self, clic)
		elif k and k.pressed and not k.echo:
			get_viewport().set_input_as_handled()
			if k.keycode == KEY_ESCAPE:
				show_key()
			elif not pad:
				_left = 0.0
				caught.emit(self, k)
		elif joy:
			get_viewport().set_input_as_handled()
			var code := GameInput.code_of(e)
			if code == JOY_BUTTON_START or (not pad and code >= 0):
				show_key()
			elif pad and code >= 0:
				_left = 0.0
				caught.emit(self, e)


# ---------------------------------------------------------------- confort

class ComfortPage extends Page:
	func fill() -> void:
		dial("Taille des textes", "Agrandit ou réduit les textes, les menus et les informations affichées en skiant.", "ui_scale", Vector3(0.85, 1.5, 0.05))
		choice("Informations en skiant", "Nom de la piste, heure et altitude. « Discrètes » : elles s'effacent quand tu prends de la vitesse. « Aucune » : même la vitesse et la petite carte disparaissent.",
			"hud_mode", ["Discrètes", "Toujours", "Aucune"])
		choice("Annonces sur le côté", "« Essentielles » : la sécurité, les épreuves et ce que tu viens de réussir. « Toutes » ajoute les découvertes et les petites aides.",
			"notifications", ["Toutes", "Essentielles", "Aucune"])
		var sample := RunSample.new()
		var d := yes_no("Symboles sur le plan des pistes", "Ajoute un rond sur les vertes, un carré sur les bleues, un triangle sur les rouges et un losange sur les noires. Utile si tu distingues mal certaines couleurs.", "color_shapes")
		d.changed.connect(func(_x: float) -> void: sample.queue_redraw())
		add_child(sample)
		yes_no("Couper les animations des menus", "Les menus et le plan apparaissent d'un coup, sans glisser ni zoomer. À essayer si ces mouvements te donnent mal au cœur. La glisse ne change pas.", "reduce_motion")
		yes_no("Secousses de la caméra", "L'image tremble aux réceptions de saut et aux chutes.", "camera_shake")


# ---------------------------------------------------------------- jeu

class GamePage extends Page:
	func fill() -> void:
		var codes: Array = Langue.NOMS.keys()
		var d := UiKit.Dial.new("Langue", codes.find(Langue.actuelle), Langue.NOMS.values())
		d.explain("Change tous les textes tout de suite.")
		d.changed.connect(func(x: float) -> void:
			Save.settings["langue"] = codes[int(x)]
			Langue.poser(codes[int(x)])
			get_tree().root.propagate_call("queue_redraw")
			Save.store())
		add_child(d)
		Screens._group(self, "Montagne")
		dial("Vitesse de la journée", "À quel rythme le soleil avance. À × 1, une journée entière passe en un quart d'heure environ. À zéro, l'heure reste celle que tu as choisie.",
			"day_speed", Vector3(0, 4, 0.5), func(x: float) -> String: return "Arrêtée" if x <= 0.0 else SettingsScreen._times(x))
		yes_no("Avalanches", "Hors des pistes, une plaque peut partir selon la pente et la neige. Les pistes restent sûres.", "avalanches")
		var offline := yes_no("Hors connexion", "Tout le jeu marche sans Internet. « Oui » : aucune demande n'est envoyée, ni pour la météo réelle ni pour les mises à jour.", "hors_connexion")
		var real := choice("Météo", "« Réelle » suit le temps qu'il fait en ce moment dans la vraie station. Il faut une connexion à Internet.", "meteo_reelle", ["Du jeu", "Réelle"])
		var clock := choice("Heure de la station", "« Réelle » suit l'heure locale de la vraie station. Agit seulement avec la météo réelle.", "heure_reelle", ["Du jeu", "Réelle"])
		Screens._group(self, "Épreuves")
		choice("Niveau des rivaux", "Dans les épreuves : la force de tes adversaires et les temps des médailles.", "difficulte_courses", NIVEAUX)
		yes_no("Présentation télé", "Concurrents présentés avant le départ, bandeau de course et ralenti à l'arrivée. « Non » : seulement le chrono.", "presentation_tele")
		Screens._group(self, "Mises à jour")
		var auto := yes_no("Chercher au lancement", "Le jeu regarde au démarrage si une version plus récente existe. Rien n'est installé sans ton accord.", "updates")
		var box := UpdateBox.new(main, true)
		add_child(box)
		var why := UiKit.wrapped("Le jeu est hors connexion : météo réelle et mises à jour attendent.")
		add_child(why)
		var sort := func(_x: float) -> void:
			for c: Control in [real, clock, auto, box]:
				c.visible = not bool(Save.settings.hors_connexion)
			why.visible = bool(Save.settings.hors_connexion)
		offline.changed.connect(sort)
		sort.call(0.0)


## Aperçu du plan : quatre pistes, avec ou sans leur symbole.
class RunSample extends Control:
	func _init() -> void:
		custom_minimum_size.y = 58
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := minf(150.0, (size.x - 36.0) / 4.0)
		draw_rect(Rect2(18, 4, w * 4.0, 50), Palette.PAPER)
		var i := 0
		for d: String in ["verte", "bleue", "rouge", "noire"]:
			var x := 18.0 + w * i
			var p := PackedVector2Array()
			for k in 13:
				p.append(Vector2(x + 14.0 + (w - 28.0) * k / 12.0, 29.0 + sin(k * 0.5 + i) * 9.0))
			draw_polyline(p, UiKit.run_color(d), 5.0, true)
			if bool(Save.settings.color_shapes):
				UiKit.draw_difficulty(self, d, p[6], 11.0)
			i += 1
