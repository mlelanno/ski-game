class_name CoursesUi
extends RefCounted
## Écrans des épreuves : programme, résultat, et affichage pendant la course.


static func programme(main: Main) -> Control:
	var co := main.courses
	var m := Screens.sheet(Langue.t("Épreuves, %s", [main.world.station.doc.short_name]), 1080, false)
	var doc: Dictionary = main.world.station.doc
	var all: Control = m[1].get_parent()
	var name_ := all.get_child(0)
	var head := UiKit.hbox(UiKit.S3)
	name_.reparent(head, false)
	for c in Drapeaux.station(doc.id, doc.get("country", "")):
		head.add_child(Drapeaux.image(c, 34))
	all.add_child(head)
	all.move_child(head, 0)
	var cols := UiKit.hbox(UiKit.S6)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	(m[1] as VBoxContainer).add_child(cols)
	var list := UiKit.vbox(0)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var gauche := UiKit.vbox(UiKit.S2)
	gauche.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(gauche)
	gauche.add_child(Screens._scroller(list))
	var right := UiKit.vbox(UiKit.S2)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var side := Screens._scroller(right)
	side.custom_minimum_size.x = 390
	side.size_flags_horizontal = Control.SIZE_FILL
	cols.add_child(side)
	var next := co.prochaine()
	var chosen := [next]
	for e in co.liste():
		var row := Row.new(e, co.meilleur(e), e.id == next.id)
		row.focus_entered.connect(func() -> void:
			chosen[0] = e
			_detail(right, main, e))
		row.pressed.connect(co.lancer.bind(e))
		list.add_child(row)
	var rivaux := UiKit.Dial.new("Niveau des rivaux", Courses.niveau(), Courses.DIFFICULTES)
	rivaux.changed.connect(func(v: float) -> void:
		Save.settings.difficulte_courses = int(v)
		co.liste()
		for r in list.get_children():
			if r is Row:
				r._best = co.meilleur(r._e)
				r.queue_redraw()
		if chosen[0]:
			_detail(right, main, chosen[0]))
	gauche.add_child(rivaux)
	var ombres := UiKit.Dial.new("Fantômes", int(Save.settings.get("fantomes", 3)), Fantome.CHOIX)
	ombres.changed.connect(func(v: float) -> void: Save.settings.fantomes = int(v))
	gauche.add_child(ombres)
	(m[0] as Control).tree_exiting.connect(Save.store)
	var foot: HBoxContainer = m[2]
	if next.is_empty():
		list.add_child(UiKit.wrapped("Aucune piste assez longue pour une épreuve ici.", UiKit.T_BODY))
	else:
		_detail(right, main, next)
		foot.add_child(UiKit.button("Partir tout de suite", func() -> void: co.lancer(chosen[0]), true))
	foot.add_child(UiKit.button("Mon identité", func() -> void: main._push(identite(main))))
	foot.add_child(UiKit.button("Fermer", main.back))
	return m[0]


## Nom, pays et dossard du joueur, tels qu'ils paraissent au classement.
static func identite(main: Main) -> Control:
	var j := Identites.joueur()
	Save.settings.joueur = j
	var m := Screens.sheet("Mon identité", 960, false)
	var body: VBoxContainer = m[1]
	var line := UiKit.hbox(UiKit.S5)
	body.add_child(line)
	var who := UiKit.vbox(UiKit.S1)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(who)
	who.add_child(UiKit.soft("Nom"))
	var edit := LineEdit.new()
	edit.text = j.nom
	edit.max_length = 22
	edit.custom_minimum_size.y = UiKit.TARGET
	for s: String in ["normal", "focus"]:
		var box := UiKit.flat(UiKit.WELL, 3, Vector2(16, 6))
		if s == "focus":
			box.border_color = UiKit.HERE
			box.set_border_width_all(2)
		edit.add_theme_stylebox_override(s, box)
	edit.add_theme_color_override("font_color", UiKit.SNOW)
	edit.add_theme_color_override("caret_color", UiKit.HERE)
	edit.text_changed.connect(func(t: String) -> void: j.nom = t.strip_edges())
	who.add_child(edit)
	var bib := UiKit.vbox(UiKit.S1)
	line.add_child(bib)
	bib.add_child(UiKit.soft("Dossard"))
	var num := UiKit.hbox(UiKit.S2)
	bib.add_child(num)
	var n := UiKit.text(str(j.dossard), UiKit.T_TITLE, 700)
	n.custom_minimum_size.x = 64
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var step := func(d: int) -> void:
		j.dossard = posmod(int(j.dossard) - 1 + d, 99) + 1
		n.text = str(j.dossard)
	num.add_child(UiKit.button("-", step.bind(-1)))
	num.add_child(n)
	num.add_child(UiKit.button("+", step.bind(1)))
	var land := UiKit.soft("")
	var name_land := func() -> void:
		for p: Array in Identites.pays():
			if p[0] == j.pays:
				land.text = Langue.t("Pays : %s", [Langue.t(p[1])])
	name_land.call()
	body.add_child(land)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(Screens._scroller(grid))
	for p: Array in Identites.pays():
		var b := UiKit.button(p[1], func() -> void:
			j.pays = p[0]
			name_land.call())
		b.icon = Drapeaux.texture(p[0])
		b.add_theme_constant_override("icon_max_width", 32)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		grid.add_child(b)
	(m[2] as HBoxContainer).add_child(UiKit.button("Valider", main.back, true))
	(m[0] as Control).tree_exiting.connect(Save.store)
	return m[0]


## Dessin de chaque genre d'épreuve, en traits sur 24.
const KINDS := {
	"descente": [[4, 4, 20, 20], [20, 12, 20, 20, 12, 20]],
	"slalom": [[6, 3, 6, 21], [18, 3, 18, 21], [12, 3, 9, 8, 15, 14, 12, 21]],
	"geant": [[4, 4, 4, 12, 10, 12, 10, 4, 4, 4], [14, 12, 14, 20, 20, 20, 20, 12, 14, 12]],
	"parallele": [[8, 3, 5, 9, 9, 15, 6, 21], [18, 3, 15, 9, 19, 15, 16, 21]],
	"course": [[5, 22, 5, 3, 20, 3, 20, 13, 5, 13], [12.5, 3, 12.5, 13], [5, 8, 20, 8]],
	"freeride": [[2, 20, 9, 5, 13, 11, 16, 8, 22, 20], [9, 5, 11, 12, 8, 16, 11, 21]],
	"motoneige": [[2, 20, 17, 20], [3, 16, 9, 11, 15, 12, 20, 16, 3, 16], [15, 12, 13, 7, 10, 7], [17, 20, 22, 17]],
	"sauts": [[2, 21, 10, 19, 14, 13], [15, 9, 21, 4], [16, 4, 21, 4, 21, 9]],
	"vol": [[2, 11, 6, 5, 12, 3, 18, 5, 22, 11, 2, 11], [2, 11, 12, 20, 22, 11], [12, 18, 12, 22]],
	"flambeaux": [[12, 22, 12, 13], [8, 13, 16, 13], [12, 2, 16, 8, 14, 12, 10, 12, 8, 8, 12, 2]],
}

static func draw_kind(c: CanvasItem, genre: String, at: Vector2, taille: float, color: Color) -> void:
	for l: Array in KINDS.get(genre, []):
		var p := PackedVector2Array()
		for i in range(0, l.size(), 2):
			p.append(at + (Vector2(l[i], l[i + 1]) - Vector2(12, 12)) * taille / 24.0)
		c.draw_polyline(p, color, 2.2, true)


## Difficulté de la piste et niveau des rivaux.
static func niveaux(e: Dictionary) -> String:
	return Langue.t("Piste %s, rivaux : %s", [Langue.bas(str(Courses.NIVEAUX.get(e.niveau, "Moyen"))), Langue.bas(str(Courses.DIFFICULTES[Courses.niveau()]))])


static func _detail(v: VBoxContainer, main: Main, e: Dictionary) -> void:
	for c in v.get_children():
		v.remove_child(c)
		c.queue_free()
	v.add_child(UiKit.wrapped(e.titre, UiKit.T_STRONG, UiKit.SNOW))
	v.add_child(UiKit.wrapped(e.lieu, UiKit.T_BODY, UiKit.SNOW))
	v.add_child(UiKit.wrapped(niveaux(e)))
	v.add_child(UiKit.wrapped(Courses.GENRES[e.genre][1]))
	v.add_child(UiKit.soft(Langue.t("%s, %d m de dénivelé", [UiKit.length_text(e.long), int(e.chute)])))
	var non := main.courses.annulee(e)
	if non != "":
		v.add_child(UiKit.wrapped(non, UiKit.T_BODY, UiKit.HERE))
	v.add_child(UiKit.rule())
	_medals(v, e)
	v.add_child(UiKit.rule())
	var best := main.courses.meilleur(e)
	v.add_child(UiKit.wrapped("Pas encore courue." if best.is_empty() else Langue.n("Ton meilleur : %s, en %d essai", "Ton meilleur : %s, en %d essais",
		int(best.essais), [Courses.valeur_texte(e.genre, best.valeur), int(best.essais)]), UiKit.T_BODY, UiKit.SNOW))


static func _medals(v: VBoxContainer, e: Dictionary) -> void:
	for i in 3:
		var h := UiKit.hbox(UiKit.S2)
		h.add_child(Medal.new(3 - i))
		h.add_child(UiKit.soft(Courses.MEDAILLES[3 - i]))
		h.add_child(UiKit.spacer())
		h.add_child(UiKit.text(Courses.valeur_texte(e.genre, e.seuils[i]), UiKit.T_SMALL, 700))
		v.add_child(h)


static func resultat(main: Main, r: Dictionary) -> Control:
	var e: Dictionary = r.epreuve
	var rank: bool = not (r.tableau as Array).is_empty()
	var m := Screens.sheet(["Arrivée", "Médaille de bronze", "Médaille d'argent", "Médaille d'or"][r.medaille], 1080 if rank else 760, false)
	var cols := UiKit.hbox(UiKit.S6)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	(m[1] as VBoxContainer).add_child(cols)
	var v := UiKit.vbox(UiKit.S2)
	v.custom_minimum_size.x = 290
	cols.add_child(v)
	v.add_child(UiKit.wrapped("%s, %s" % [Langue.t(e.titre), e.lieu], UiKit.T_BODY))
	v.add_child(UiKit.soft(niveaux(e)))
	var h := UiKit.hbox(UiKit.S4)
	if r.medaille > 0:
		h.add_child(Medal.new(r.medaille, 64.0))
	h.add_child(UiKit.figure(Courses.valeur_texte(e.genre, r.valeur), "nouveau record" if r.record else Langue.t("record : %s", [Courses.valeur_texte(e.genre, r.avant)]), UiKit.T_TITLE))
	v.add_child(h)
	if r.manquees > 0 and Courses.AMENDE.has(e.genre):
		v.add_child(UiKit.wrapped(Langue.n("%d porte manquée : %d s ajoutées.", "%d portes manquées : %d s ajoutées.", r.manquees, [r.manquees, int(r.manquees * Courses.AMENDE[e.genre])])))
	for l: Array in r.get("detail", []):
		var row := UiKit.hbox(UiKit.S3)
		row.add_child(UiKit.soft(l[0]))
		row.add_child(UiKit.spacer())
		row.add_child(UiKit.text(Langue.t("%d sur %d", [l[1], l[2]]), UiKit.T_SMALL, 700))
		v.add_child(row)
	if rank:
		var t := Ranking.new(r.tableau, e.genre)
		cols.add_child(t)
	else:
		_medals(v, e)
	var foot: HBoxContainer = m[2]
	foot.add_child(UiKit.button("Continuer", main.close_screen, true))
	foot.add_child(UiKit.button("Recommencer", main.courses.lancer.bind(e)))
	foot.add_child(UiKit.button("Programme", func() -> void:
		main.close_screen()
		main.open_courses()))
	return m[0]


## Classement : place, dossard, prénom, temps ou points, écart avec le premier. Le podium porte ses médailles.
class Ranking extends Control:
	var _rows: Array = []
	var _genre := ""

	func _init(rows: Array, genre: String) -> void:
		_rows = rows
		_genre = "descente" if genre == "course" else genre
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var f := UiKit.font(700)
		var g := UiKit.font(600)
		var row := minf(size.y / (_rows.size() + 0.8), 50.0)
		var end := size.x - 14.0
		var gap := end - 112.0
		for c: Array in [["Dossard", 58.0, 90.0, 0], ["Écart", gap, 112.0, 2]]:
			draw_string(g, Vector2(c[1], 16), Langue.t(c[0]), c[3], c[2], 18, UiKit.SNOW_SOFT)
		for i in _rows.size():
			var l: Dictionary = _rows[i]
			var y := row * (i + 0.6)
			var base := y + row * 0.5 + 7.0
			if l.moi:
				draw_rect(Rect2(0, y + 1, size.x, row - 2), UiKit.HERE)
			elif i < 3:
				draw_rect(Rect2(0, y + 1, size.x, row - 2), UiKit.WELL)
			var ink := UiKit.INK if l.moi else UiKit.SNOW
			if i < 3:
				draw_circle(Vector2(26, y + row * 0.5), minf(row * 0.42, 16.0), Courses.COULEURS[3 - i])
			draw_string(f, Vector2(6, base), str(l.place), HORIZONTAL_ALIGNMENT_CENTER, 40, UiKit.T_SMALL, UiKit.INK if i < 3 else ink)
			draw_string(g, Vector2(58, base), str(l.dossard), HORIZONTAL_ALIGNMENT_LEFT, 60, UiKit.T_SMALL, ink)
			Drapeaux.peindre(self, l.pays, Vector2(94, y + row * 0.5 - 10.0), 20.0)
			var t_nom := UiKit.T_BODY
			while t_nom > 17 and f.get_string_size(l.nom, HORIZONTAL_ALIGNMENT_LEFT, -1, t_nom).x > gap - 122.0 - 132.0:
				t_nom -= 1
			draw_string(f, Vector2(132, base), l.nom, HORIZONTAL_ALIGNMENT_LEFT, -1, t_nom, ink)
			draw_string(f, Vector2(gap - 170, base), Courses.valeur_texte(_genre, l.v), HORIZONTAL_ALIGNMENT_RIGHT, 160, UiKit.T_SMALL, ink)
			if i > 0:
				var d: float = l.ecart
				var t := "+ " + (Courses.chrono(d) if Courses.moins_est_mieux(_genre) else str(roundi(d)))
				if not Courses.moins_est_mieux(_genre):
					t = "- %d" % roundi(d) if d > 0.0 else Langue.t("égalité")
				draw_string(g, Vector2(gap, base), t, HORIZONTAL_ALIGNMENT_RIGHT, 112, UiKit.T_SMALL, ink if l.moi else UiKit.SNOW_SOFT)


class Medal extends Control:
	var _m := 0

	func _init(m: int, taille := 26.0) -> void:
		_m = m
		custom_minimum_size = Vector2(taille, taille)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		paint(self, size * 0.5, minf(size.x, size.y) * 0.44, _m)

	static func paint(c: CanvasItem, at: Vector2, r: float, m: int) -> void:
		if m <= 0:
			c.draw_arc(at, r, 0.0, TAU, 32, Color(Courses.COULEURS[0], 0.6), 2.0, true)
			return
		c.draw_circle(at, r, (Courses.COULEURS[m] as Color).darkened(0.3))
		c.draw_circle(at, r * 0.78, Courses.COULEURS[m])


## Une ligne : heure, épreuve et piste, meilleur, médaille.
class Row extends Button:
	var _e := {}
	var _best := {}
	var _next := false

	func _init(e: Dictionary, best: Dictionary, next: bool) -> void:
		_e = e
		_best = best
		_next = next
		custom_minimum_size.y = 66
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		flat = true
		mouse_entered.connect(grab_focus)

	func _draw() -> void:
		var on := has_focus()
		if on:
			draw_rect(Rect2(Vector2.ZERO, size), UiKit.SNOW)
		var ink := UiKit.INK if on else UiKit.SNOW
		var soft := Color(UiKit.INK, 0.8) if on else UiKit.SNOW_SOFT
		var g := UiKit.font(600)
		var best := "" if _best.is_empty() else Courses.valeur_texte(_e.genre, _best.valeur)
		var bw := g.get_string_size(best, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_SMALL).x
		var w := size.x - 178.0 - bw
		_line(Courses.heure_texte(_e.heure), Vector2(12, 6), 96, 700, UiKit.T_SMALL, ink)
		if _next:
			_line("à suivre", Vector2(12, 34), 96, 600, UiKit.T_SMALL, soft)
		_line(_e.titre, Vector2(112, 3), w, 700, UiKit.T_BODY, ink)
		UiKit.draw_difficulty(self, _e.niveau, Vector2(121, 48), 8.0)
		_line(_e.lieu, Vector2(138, 34), w - 26, 600, UiKit.T_SMALL, soft)
		_line(best, Vector2(size.x - 52 - bw, 20), bw + 4, 600, UiKit.T_SMALL, ink)
		Medal.paint(self, Vector2(size.x - 26, 33), 12.0, int(_best.get("medaille", 0)))
		if not on:
			draw_line(Vector2(0, size.y - 1), Vector2(size.x, size.y - 1), UiKit.RULE)

	## Un texte trop long finit par des points de suspension.
	func _line(t: String, at: Vector2, w: float, weight: int, taille: int, c: Color) -> void:
		var l := TextLine.new()
		l.add_string(t, UiKit.font(weight), taille)
		l.width = w
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.draw(get_canvas_item(), at, c)


## En course : décompte, chrono ou points, porte, place, et repère de la prochaine porte.
class Live extends Control:
	var _co: Courses

	func _init(co: Courses) -> void:
		_co = co
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		UiKit.full(self)

	func _process(_d: float) -> void:
		visible = _co.phase != Courses.Phase.LIBRE and _co.main.hud.visible
		if visible:
			queue_redraw()

	func _draw() -> void:
		var e := _co.epreuve
		if e.is_empty():
			return
		_sortie()
		if e.genre == "sauts":               # le concours a son propre affichage
			return
		var f := UiKit.font(700)
		var mid := size.x * 0.5
		var g: String = e.genre
		var top := Courses.chrono(_co.temps)
		var low := Langue.t("Balise %d sur %d" if g == "vol" else "Porte %d sur %d", [mini(_co.porte + 1, e.portes.size()), e.portes.size()])
		if g == "freeride":
			low = "Ligne libre jusqu'à l'arrivée"
		elif g in ["course", "parallele"]:
			top = Courses.valeur_texte("course", _co.rang())
			low += ",  " + Courses.chrono(_co.temps)
		if _co.manquees > 0 and Courses.AMENDE.has(g):
			low += "  + %d s" % int(_co.manquees * float(Courses.AMENDE[g]))
		var pret := _co.phase == Courses.Phase.PRET
		var elan := Depart.force(g) > 0.0 and _co.main.skier.engin == null
		if pret:
			top = str(clampi(ceili(_co.compte), 1, 9)) if not g in Depart.GRILLE else "Prêts" if _co.compte > _co._attention else "Attention"
			low = Langue.t("%s au signal pour pousser", [UiKit.key_name("tuck", _co.main._pad)]) if elan else Langue.t(str(Courses.GENRES[g][1]))
		elif _co.depuis < 0.9 or not _co._franchi:
			top = "Partez"
		if not pret and _co.mot != "" and _co.temps < 1.8:
			low = _co.mot
		var w := maxf(f.get_string_size(top, HORIZONTAL_ALIGNMENT_LEFT, -1, 46).x, f.get_string_size(low, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_SMALL).x) + 56
		if pret or _co.depuis < 1.8 or not _co._franchi or not Direct.actif(e):      # ensuite, le bandeau du direct prend la place
			draw_rect(Rect2(mid - w * 0.5, 22, w, 92), UiKit.INK if pret else UiKit.PLATE)      # l'arche est juste derrière
			draw_string(f, Vector2(mid - w * 0.5, 68), top, HORIZONTAL_ALIGNMENT_CENTER, w, 46, UiKit.SNOW)
			draw_string(f, Vector2(mid - w * 0.5, 100), low, HORIZONTAL_ALIGNMENT_CENTER, w, UiKit.T_SMALL, UiKit.SNOW_SOFT)
		if pret:
			if elan and _co.compte < 1.0 and not g in Depart.GRILLE:      # deux traits se rejoignent au signal
				var loin := _co.compte * (w * 0.5 - 12.0)
				for k: float in [-1.0, 1.0]:
					draw_rect(Rect2(mid + k * loin - 5.0, 108, 10, 6), UiKit.ACCENT)
				draw_rect(Rect2(mid - 1.5, 105, 3, 9), UiKit.SNOW)
			return
		if g == "vol" and _co.main.skier.engin == null and _co.porte == 0:
			_big(f, Langue.t("%s : sortir la voile", [UiKit.key_name("glider" if InputMap.has_action("glider") else "machine", _co.main._pad)]), 156, 34)
		if _co.porte < e.portes.size():
			_next(f, e.portes[_co.porte])

	## En bas : comment sortir de l'épreuve ; la question reste trois secondes.
	func _sortie() -> void:
		var pad: bool = _co.main._pad
		var f := UiKit.font(600)
		var r := UiKit.key_name("respawn", pad)
		var ouvert := _co.question > 0.0
		var mot := Langue.t("%s : recommencer     %s : quitter", [r, UiKit.key_name("interact", pad)]) if ouvert else Langue.t("%s : recommencer ou quitter", [r])
		if ouvert and _co.epreuve.has("circuit"):
			mot = Langue.t("%s : refaire la manche, une fois par étape     %s : abandonner la manche", [r, UiKit.key_name("interact", pad)])
		var taille := UiKit.T_BODY if ouvert else UiKit.T_SMALL
		var w := f.get_string_size(mot, HORIZONTAL_ALIGNMENT_LEFT, -1, taille).x + 32.0
		var h := 50.0 if ouvert else 34.0
		var o := Vector2((size.x - w) * 0.5, size.y - 84.0 - h)              # au-dessus de l'invite des touches
		draw_rect(Rect2(o, Vector2(w, h)), Color(UiKit.INK, 0.92 if ouvert else 0.55))
		if ouvert:
			draw_rect(Rect2(o + Vector2(0, h - 4.0), Vector2(w * _co.question / Courses.QUESTION, 4.0)), UiKit.HERE)
		draw_string(f, o + Vector2(16.0, h * 0.5 + taille * 0.36), mot, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, UiKit.SNOW)

	func _big(f: Font, t: String, y: float, s: int) -> void:
		while s > 18 and f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x > size.x - 80:
			s -= 1
		draw_string_outline(f, Vector2(0, y), t, HORIZONTAL_ALIGNMENT_CENTER, size.x, s, 12, UiKit.INK)
		draw_string(f, Vector2(0, y), t, HORIZONTAL_ALIGNMENT_CENTER, size.x, s, UiKit.SNOW)

	func _next(f: Font, g: Dictionary) -> void:
		var cam := get_viewport().get_camera_3d()
		if cam == null:
			return
		var p: Vector3 = g.p + Vector3(0, 0.0 if _co.epreuve.genre == "vol" else 3.4, 0)
		var local := cam.global_transform.affine_inverse() * p
		var zone := Rect2(Vector2(90, 150), size - Vector2(230, 440))
		var at := Vector2(zone.end.x if local.x > 0.0 else zone.position.x, zone.get_center().y)
		if local.z < -1.0:
			at = cam.unproject_position(p).clamp(zone.position, zone.end)
		draw_colored_polygon(PackedVector2Array([at + Vector2(-11, -18), at + Vector2(11, -18), at]), UiKit.HERE)
		var t := UiKit.length_text(_co.main.skier.pos.distance_to(g.p))
		draw_string_outline(f, at + Vector2(16, -4), t, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_SMALL, 8, UiKit.INK)
		draw_string(f, at + Vector2(16, -4), t, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_SMALL, UiKit.SNOW)
