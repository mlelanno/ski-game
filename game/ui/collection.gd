class_name Collection
extends RefCounted
## Pages du carnet : objectifs, et collection (objets rares, légendes) en vitrines.

const VITRINE := Vector2(196, 176)


# ---------------------------------------------------------------- objectifs

static func objectifs(main: Node, act: Activities) -> Control:
	var m := Screens.sheet("Objectifs", 900)
	var v: VBoxContainer = m[1]
	v.add_theme_constant_override("separation", 0)
	var obj := act.objectifs
	var rangs: Array[Rang] = []
	var tous := obj.liste()
	for lot: String in ["station", Objectifs.PARTOUT]:
		var ici := tous.filter(func(o: Dictionary) -> bool: return o.portee == lot)
		var faits := ici.filter(func(o: Dictionary) -> bool: return obj.est_fini(o)).size()
		Screens._group(v, Langue.t("%s, %d sur %d", [act.station.doc.short_name if lot == "station" else Langue.t("Toute la partie"), faits, ici.size()]))
		ici.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return tous.find(a) + 1000 * int(obj.est_fini(a)) < tous.find(b) + 1000 * int(obj.est_fini(b)))
		for o: Dictionary in ici:
			var r := Rang.new(o, obj)
			r.pressed.connect(func() -> void:
				if not obj.est_fini(o):
					obj.choisir(o)
					for x in rangs:
						x.queue_redraw())
			rangs.append(r)
			v.add_child(r)
	var pied: HBoxContainer = m[2]
	pied.add_child(UiKit.button("Retour", main.back, true))
	pied.add_child(UiKit.key_row([["A" if main._pad else "Entrée", "Suivre ou ne plus suivre"]], main._pad))
	return m[0]


## Un objectif : icône, titre, avancée, fanion s'il est suivi à l'écran, coche s'il est fini.
class Rang extends Button:
	var o: Dictionary
	var obj: Objectifs

	func _init(objectif: Dictionary, suivi: Objectifs) -> void:
		o = objectif
		obj = suivi
		custom_minimum_size.y = 50
		mouse_entered.connect(grab_focus)
		focus_entered.connect(func() -> void: Sfx.play("hover"))
		pressed.connect(func() -> void: Sfx.play("click"))
		for s: String in ["normal", "hover", "pressed", "focus"]:
			add_theme_stylebox_override(s, StyleBoxEmpty.new())

	func _draw() -> void:
		var fini := obj.est_fini(o)
		var encre := UiKit.INK if has_focus() else (UiKit.SNOW_SOFT if fini else UiKit.SNOW)
		if has_focus():
			draw_rect(Rect2(Vector2.ZERO, size), UiKit.HERE)
		else:
			draw_rect(Rect2(0, size.y - 1, size.x, 1), UiKit.RULE)
		UiKit.draw_icon(self, o.icone, Vector2(14, 12), 26.0, encre)
		var bas := size.y * 0.5 + 8.0
		UiKit.draw_fit(self, UiKit.font(700), Vector2(56, bas), Langue.t(o.titre), size.x - 330, UiKit.T_BODY, encre)
		if fini:
			UiKit.draw_icon(self, "fait", Vector2(size.x - 46, 12), 26.0, encre)
			return
		var part := clampf(obj.valeur(o) / float(o.but), 0.0, 1.0)
		var droite := size.x - 64.0
		var t := obj.avancee(o)
		if t != "":
			draw_string(UiKit.font(600), Vector2(droite - 220, bas - 3), t, HORIZONTAL_ALIGNMENT_RIGHT, 220, UiKit.T_SMALL, encre)
			draw_rect(Rect2(droite - 150, size.y - 10, 150, 4), Color(encre, 0.25))
			draw_rect(Rect2(droite - 150, size.y - 10, 150 * part, 4), encre)
		if o in obj.suivis():
			UiKit.draw_pin(self, Vector2(size.x - 36, size.y - 12), 24.0)


# ---------------------------------------------------------------- collection

static func page(main: Node, act: Activities) -> Control:
	var m := Screens.sheet("Collection", 1080, false)
	var cols := UiKit.hbox(UiKit.S5)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	(m[1] as Container).add_child(cols)
	var gauche := UiKit.vbox(UiKit.S2)
	gauche.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(gauche)
	var onglets := Screens.Tabs.new(["Objets rares", "Légendes"])
	gauche.add_child(onglets)
	var liste := UiKit.vbox(UiKit.S2)
	liste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gauche.add_child(Screens._scroller(liste))
	var fiche := UiKit.vbox(UiKit.S3)
	fiche.custom_minimum_size.x = 350
	# Un texte à la ligne sans largeur connue se croit haut de 3 000 px et pousse « Retour » hors de l'écran.
	fiche.child_entered_tree.connect(func(c: Node) -> void:
		if c is Label:
			c.custom_minimum_size.x = 350
			c.size.x = 350)
	cols.add_child(fiche)
	var photo := Photographe.new()
	(m[0] as Control).add_child(photo)
	var remplir := func(quoi: int) -> void:
		for c in liste.get_children():
			liste.remove_child(c)
			c.queue_free()
		var toutes: Array = Objets.fiches() if quoi == 0 else Legendes.fiches()
		var lot := "objets" if quoi == 0 else "legendes"
		var ids := [act.station.id]
		for f: Dictionary in toutes:
			if not f.station in ids:
				ids.append(f.station)
		for id: String in ids:
			var ici := toutes.filter(func(f: Dictionary) -> bool: return f.station == id)
			var n := ici.filter(func(f: Dictionary) -> bool: return Save.done("partout", lot, f.id)).size()
			Screens._group(liste, Langue.t("%s, %d sur %d", [PlanData.header(id).short_name, n, ici.size()]))
			var grille := GridContainer.new()
			grille.columns = 3
			grille.add_theme_constant_override("h_separation", UiKit.S2)
			grille.add_theme_constant_override("v_separation", UiKit.S2)
			liste.add_child(grille)
			for f: Dictionary in ici:
				var x := Vitrine.new(f, lot, photo)
				x.focus_entered.connect(_fiche.bind(fiche, f, lot, main))
				grille.add_child(x)
		var total := toutes.filter(func(f: Dictionary) -> bool: return Save.done("partout", lot, f.id)).size()
		_accueil(fiche, quoi, total, toutes.size())
	onglets.picked.connect(remplir)
	remplir.call(0)
	(m[2] as Container).add_child(UiKit.button("Retour", main.back, true))
	return m[0]


static func _vide(v: VBoxContainer) -> void:
	for c in v.get_children():
		v.remove_child(c)
		c.queue_free()


static func _accueil(v: VBoxContainer, quoi: int, n: int, total: int) -> void:
	_vide(v)
	v.add_child(UiKit.figure(Langue.t("%d sur %d", [n, total]), "objets trouvés" if quoi == 0 else "légendes croisées", UiKit.T_SCREEN))
	v.add_child(UiKit.rule())
	v.add_child(UiKit.wrapped("Des répliques liées à l'histoire du lieu, posées loin des pistes. Un reflet les trahit de près." if quoi == 0
		else "De vrais skieurs, chacun à son départ. Suis-les ou prends-les en photo.", UiKit.T_BODY))


static func _fiche(v: VBoxContainer, f: Dictionary, lot: String, main: Node) -> void:
	_vide(v)
	var trouve := Save.done("partout", lot, f.id)
	var t := UiKit.title(f.nom if trouve else ("Objet à trouver" if lot == "objets" else "Légende à croiser"), 40)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(t)
	if not trouve:
		v.add_child(UiKit.wrapped(f.indice, UiKit.T_BODY))
		if lot == "legendes":
			v.add_child(UiKit.wrapped(Legendes.quand(f)))
		return
	if lot == "objets":
		v.add_child(UiKit.soft("%s, %s" % [f.annee, Langue.t(f.lieu)]))
		v.add_child(UiKit.wrapped(f.texte, UiKit.T_BODY))
		_source(v, [f.source])
	else:
		v.add_child(UiKit.soft("%s. %s" % [Langue.t(f.vie), Langue.t(f.specialite)]))
		if f.get("memoire", false):
			v.add_child(UiKit.text("En souvenir", UiKit.T_BODY, 700))
		var sources := []
		for x: Array in f.faits:
			v.add_child(UiKit.wrapped(x[0], UiKit.T_BODY))
			if not x[1] in sources:
				sources.append(x[1])
		_source(v, sources)
		v.add_child(UiKit.soft("Tenue et matériel choisis pour le jeu."))


static func _source(v: VBoxContainer, liens: Array) -> void:
	var noms := PackedStringArray()
	for l: String in liens:
		var hote := l.get_slice("/", 2).trim_prefix("www.")
		if not hote in noms:
			noms.append(hote)
	v.add_child(UiKit.wrapped(Langue.t("D'après %s", [", ".join(noms)])))


## Vitrine : l'objet éclairé s'il est trouvé, sa silhouette sinon.
class Vitrine extends Button:
	var f: Dictionary
	var trouve := false
	var _photo: Photographe
	var _cle := ""
	var _image := TextureRect.new()

	func _init(fiche: Dictionary, lot: String, photo: Photographe) -> void:
		f = fiche
		_photo = photo
		_cle = lot + ":" + str(f.id)
		trouve = Save.done("partout", lot, f.id)
		custom_minimum_size = VITRINE
		mouse_entered.connect(grab_focus)
		focus_entered.connect(func() -> void: Sfx.play("hover"))
		for s: String in ["normal", "hover", "pressed", "focus"]:
			add_theme_stylebox_override(s, StyleBoxEmpty.new())
		_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_image.position = Vector2(4, 6)
		_image.size = Vector2(VITRINE.x - 8, VITRINE.y - 50)
		if not trouve:
			var m := ShaderMaterial.new()
			m.shader = load("res://shaders/silhouette.gdshader")
			_image.material = m
		add_child(_image)
		photo.ready_.connect(_montrer)
		photo.ask(_cle, lot, f.id)
		_montrer(_cle)

	func _montrer(cle: String) -> void:
		if cle == _cle and Photographe.shots.has(cle):
			_image.texture = Photographe.shots[cle]

	func _draw() -> void:
		var ici := has_focus()
		draw_rect(Rect2(Vector2.ZERO, size), UiKit.WELL)
		draw_rect(Rect2(8, size.y - 47, size.x - 16, 3), UiKit.RULE)       # la tablette
		if ici:
			draw_rect(Rect2(0, size.y - 42, size.x, 42), UiKit.HERE)
			draw_rect(Rect2(Vector2(1.5, 1.5), size - Vector2(3, 3)), UiKit.HERE, false, 3.0)
		var nom := Langue.t(f.nom if trouve else "À trouver")
		var police := UiKit.font(700)
		var corps := UiKit.T_SMALL
		while corps > 15 and police.get_string_size(nom, HORIZONTAL_ALIGNMENT_LEFT, -1, corps).x > size.x - 16:
			corps -= 1
		draw_string(police, Vector2(8, size.y - 14), nom, HORIZONTAL_ALIGNMENT_CENTER, size.x - 16, corps,
			UiKit.INK if ici else (UiKit.SNOW if trouve else UiKit.SNOW_SOFT))


## La cabine photo du vestiaire, pour les objets et les légendes. Les légendes sont prises de trois quarts dos : pas de portrait.
class Photographe extends Wardrobe.Booth:
	var _corps := {}           ## board -> SkierModel

	func _shoot(job: Array) -> void:
		var n: Node3D
		if job[1] == "objets":
			var f: Dictionary = Objets.fiches().filter(func(x: Dictionary) -> bool: return x.id == job[2])[0]
			n = Objets.modele(f.modele)
			add_child(n)
			var b := Wardrobe.box_of(n)
			var bas := maxf(b.position.y, -0.12)          # ce qui est sous la neige reste hors du cadre
			b.size.y -= bas - b.position.y
			b.position.y = bas
			_aim(b, Vector3(0.45, 0.22, -1.0))
		else:
			var f: Dictionary = Legendes.fiches().filter(func(x: Dictionary) -> bool: return x.id == job[2])[0]
			var tenue: Dictionary = (SkierModel.OUTFITS[0].choix as Dictionary).duplicate()
			tenue.merge(f.tenue, true)
			if not _corps.has(f.board):
				var neuf := SkierModel.new()
				neuf.board = f.board
				add_child(neuf)
				_corps[f.board] = neuf
			var k: SkierModel = _corps[f.board]
			k.visible = true
			k.wear(tenue)
			k.pose_idle(0.02)
			n = k
			_aim(AABB(Vector3(-0.45, 0.0, -0.3), Vector3(0.9, 1.85, 0.6)), Vector3(0.75, 0.16, 1.0))
		render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		if not is_inside_tree():
			return
		shots[job[0]] = ImageTexture.create_from_image(get_texture().get_image())
		if n is SkierModel:
			n.visible = false
		else:
			n.queue_free()
		ready_.emit(job[0])
