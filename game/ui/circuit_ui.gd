class_name CircuitUi
extends RefCounted
## Écrans du Grand Circuit : calendrier et classements, manche, tableau du skicross, globe.
## Les données viennent de `circuit` (activities/circuit.gd) ; ici, rien que l'affichage.

const NOM := "Grand Circuit"
const DISCIPLINES := {"skicross": "Skicross", "slopestyle": "Slopestyle", "big_air": "Big air"}      ## absents du programme du jour
const TOURS := {"huitiemes": "Huitièmes de finale", "quarts": "Quarts de finale", "demies": "Demi-finales", "finales": "Finales"}

static var circuit: Object            ## null : pas de compétition dans cette version


static func discipline(genre: String, format := "") -> String:
	if DISCIPLINES.has(format):
		return DISCIPLINES[format]
	return Courses.GENRES[genre][0] if Courses.GENRES.has(genre) else DISCIPLINES.get(genre, genre.capitalize())


## L'écran demandé par le circuit : « manche », « tableau » ou « saison ».
static func ecran(main: Main, nom: String) -> Control:
	match nom:
		"manche": return manche(main)
		"tableau": return tableau(main)
	return globe(main) if circuit.etat().finie else saison(main)


# ---------------------------------------------------------------- saison

static func saison(main: Main) -> Control:
	var s: Dictionary = circuit.etat()
	var m := Screens.sheet(NOM, 1240, false)
	var corps: VBoxContainer = m[1]
	var pied: HBoxContainer = m[2]
	if not s.en_cours:
		corps.add_child(UiKit.wrapped("Une saison entière, de station en station. Chaque épreuve donne des points, sur le même barème pour toutes. Le meilleur total gagne le globe.", UiKit.T_BODY, UiKit.SNOW))
		if not s.etapes.is_empty():
			corps.add_child(UiKit.rule())
			corps.add_child(Screens._scroller(Etapes.new(s.etapes.map(func(e: Dictionary) -> Dictionary: return e.merged({"faite": false}, true)), -1)))
		pied.add_child(UiKit.button("Commencer la saison", func() -> void:
			circuit.commencer()
			main.back()
			main.open_circuit(), true))
		pied.add_child(UiKit.button("Fermer", main.back))
		return m[0]
	var suite: Dictionary = {} if s.finie or s.etape >= s.etapes.size() else s.etapes[s.etape]
	if not suite.is_empty():
		corps.add_child(UiKit.wrapped(Langue.t("Étape %d sur %d : %s, %s", [s.etape + 1, s.etapes.size(), _station(suite.station), Langue.t(discipline(suite.genre, suite.get("format", "")))]), UiKit.T_STRONG, UiKit.HERE))
	var cols := UiKit.hbox(UiKit.S6)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	corps.add_child(cols)
	var etapes := Etapes.new(s.etapes, s.etape)
	var gauche := Screens._scroller(etapes)
	cols.add_child(gauche)
	_montrer(gauche, etapes, etapes.HAUT * int(s.etape), etapes.HAUT)

	var droite := UiKit.vbox(UiKit.S2)
	droite.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(droite)
	var genres: Array = (s.disciplines as Dictionary).keys()
	var choix := UiKit.Dial.new("Classement", 0, ["Général"] + genres.map(discipline))
	droite.add_child(choix)
	var place := VBoxContainer.new()
	place.size_flags_vertical = Control.SIZE_EXPAND_FILL
	droite.add_child(place)
	var ecrire := func(x: float) -> void:
		for c in place.get_children():
			c.queue_free()
		var l: Array = s.general if int(x) == 0 else s.disciplines[genres[int(x) - 1]]
		if l.is_empty():
			place.add_child(UiKit.wrapped("Pas encore courue.", UiKit.T_BODY))
			return
		var tete: int = l[0].points
		var t := Table.new(["Points", "Écart"], l, func(r: Dictionary) -> Array:
			return [str(int(r.points)), "" if r.points == tete else "- %d" % (tete - r.points)])
		var sc := Screens._scroller(t)
		place.add_child(sc)
		_montrer(sc, t, t.y_du_joueur(), Table.HAUT)
	choix.changed.connect(ecrire)
	ecrire.call(0.0)

	if not suite.is_empty():
		pied.add_child(UiKit.button("Prendre le départ", _partir.bind(main), true))
	else:
		pied.add_child(UiKit.button("Voir le globe", func() -> void: main.open_ecran_circuit("saison"), true))
	pied.add_child(UiKit.button("Fermer", main.back))
	pied.add_child(UiKit.spacer())
	var fin := UiKit.button("Abandonner la saison", func() -> void: pass)
	fin.pressed.connect(func() -> void:
		if fin.get_meta("sur", false):
			circuit.abandonner()
			main.back()
			return
		fin.set_meta("sur", true)
		fin.text = "Tout effacer ?")
	fin.focus_exited.connect(func() -> void:
		fin.set_meta("sur", false)
		fin.text = "Abandonner la saison")
	pied.add_child(fin)
	return m[0]


static func _partir(main: Main) -> void:
	main.close_screen()
	circuit.partir()


static func _station(id: String) -> String:
	return str(PlanData.brief(id).get("short_name", id))


## Fait défiler jusqu'à la ligne utile, une fois la page en place.
static func _montrer(s: ScrollContainer, c: Control, y: float, haut: float) -> void:
	c.ready.connect(func() -> void:
		await c.get_tree().process_frame
		await c.get_tree().process_frame
		if is_instance_valid(s):
			s.scroll_vertical = int(maxf(y - (s.size.y - haut) * 0.5, 0.0)), CONNECT_ONE_SHOT)


# ---------------------------------------------------------------- manche

static func manche(main: Main) -> Control:
	var r: Dictionary = circuit.manche()
	var m := Screens.sheet(discipline(r.genre), 1080, false)
	var corps: VBoxContainer = m[1]
	var pied: HBoxContainer = m[2]
	var temps: bool = r.unite == "temps"
	var ou := UiKit.hbox(UiKit.S4)
	corps.add_child(ou)
	var lieu := UiKit.wrapped(Langue.lieu(r.lieu) if r.manches < 2 else Langue.t("%s, manche %d sur %d", [Langue.lieu(r.lieu), r.numero, r.manches]), UiKit.T_BODY)
	lieu.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	lieu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ou.add_child(lieu)
	var i := (r.lignes as Array).find_custom(func(l: Dictionary) -> bool: return l.moi)
	if i >= 0:
		var moi: Dictionary = r.lignes[i]
		var bilan := Langue.t(r.get("motif", "Hors course")) if moi.sorti else Langue.t("Place %d sur %d", [i + 1, r.lignes.size()])
		if r.get("repeche", false):
			bilan = Langue.t("Place %d sur %d, repêché", [i + 1, r.lignes.size()])
		if r.derniere and moi.points > 0:
			bilan = Langue.n("%s, %d point", "%s, %d points", moi.points, [bilan, moi.points])
		var b := UiKit.text(bilan, UiKit.T_STRONG, 700, UiKit.HERE)
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		ou.add_child(b)
	var t := Table.new(["Temps" if temps else Langue.t("Note sur %d", [r.get("sur", 100)]), "Écart"] + (["Points"] if r.derniere else []), r.lignes, func(l: Dictionary) -> Array:
		var valeur: String = Langue.t("non qualifié" if l.get("elimine", false) else "sorti") if l.sorti else (_chrono(l.valeur) if temps else str(roundi(l.valeur)))
		var ecart: String = "" if l.sorti or l.ecart == 0.0 else ("+ " + _chrono(l.ecart) if temps else "- %d" % roundi(absf(l.ecart)))
		return [valeur, ecart] + ([str(l.points) if l.points > 0 else ""] if r.derniere else []))
	var s := Screens._scroller(t)
	corps.add_child(s)
	_montrer(s, t, t.y_du_joueur(), Table.HAUT)
	pied.add_child(UiKit.button("Continuer", _suite.bind(main, r.derniere), true))
	if r.refaire:
		pied.add_child(UiKit.button("Refaire la manche", func() -> void:
			main.close_screen()
			circuit.refaire(), false, "horloge"))
	return m[0]


## Une étape finie rend le calendrier ; sinon la manche suivante part tout de suite.
static func _suite(main: Main, finie: bool) -> void:
	if finie:
		main.close_screen()
		main.open_ecran_circuit("saison")
	else:
		_partir(main)


static func _chrono(v: float) -> String:
	var s := Langue.decimal(fmod(v, 60.0), 2)
	return s if v < 60.0 else "%d:%s" % [int(v) / 60, s.lpad(5, "0")]


# ---------------------------------------------------------------- tableau du skicross

static func tableau(main: Main) -> Control:
	var d: Dictionary = circuit.tableau()
	var m := Screens.sheet("Skicross", 0, false)
	var racine: Control = m[0]
	(racine.get_child(0) as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var corps: VBoxContainer = m[1]
	var pied: HBoxContainer = m[2]
	var tour: Dictionary = d.tours[d.tour]
	var mienne := {}
	for s: Dictionary in tour.series:
		if (s.coureurs as Array).any(func(c: Dictionary) -> bool: return c.get("moi", false)):
			mienne = s
	var mot := "Tu regardes la suite : ton skicross est fini."
	if not mienne.is_empty():
		if tour.cle != "finales":
			mot = "%s : les deux premiers de ta série passent au tour suivant."
		else:
			mot = "Petite finale : pour les places 5 à 8." if mienne.petite else "Grande finale : pour la victoire."
	var fini: bool = tour.cle == "finales" and (tour.series as Array).all(func(s: Dictionary) -> bool: return s.finie)
	var dit := Langue.t(mot, [Langue.t(TOURS[tour.cle])]) if "%s" in mot else Langue.t(mot)
	if fini and not mienne.is_empty():
		var moi: Dictionary = mienne.coureurs[(mienne.coureurs as Array).find_custom(func(c: Dictionary) -> bool: return c.get("moi", false))]
		dit = Langue.t("Skicross terminé : place %d sur %d", [int(moi.rang) + (4 if mienne.petite else 0), 32])
	var l := UiKit.wrapped(dit, UiKit.T_STRONG, UiKit.SNOW)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	corps.add_child(l)
	corps.add_child(Tableau.new(d))
	pied.add_child(UiKit.button("Continuer", _suite.bind(main, fini), true))
	return racine


## Tableau en miroir : les tours avancent des deux bords vers les finales, au centre.
class Tableau extends Control:
	const COLONNES := 7
	var _d := {}

	func _init(d: Dictionary) -> void:
		_d = d
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		resized.connect(queue_redraw)

	func _case(tour: int, i: int) -> Rect2:
		var w := size.x / COLONNES
		var ligne := clampf((size.y - 40.0 - 4 * 22.0) / 16.0, 24.0, 40.0)
		var h := ligne * 4.0
		var utile := size.y - 40.0
		if tour == 3:                      # la grande finale au-dessus de la petite
			return Rect2(w * 3.0 + 9.0, 40.0 + utile * 0.5 + (-h - 30.0 if i == 0 else 30.0), w - 18.0, h)
		var par_bord := [4, 2, 1][tour] as int
		var col := tour if i < par_bord else COLONNES - 1 - tour
		var pas := utile / par_bord
		return Rect2(w * col + 9.0, 40.0 + pas * (i % par_bord + 0.5) - h * 0.5, w - 18.0, h)

	func _moi(s: Dictionary) -> bool:
		return (s.coureurs as Array).any(func(c: Dictionary) -> bool: return c.get("moi", false))

	func _draw() -> void:
		var f := UiKit.font(700)
		var tours: Array = _d.tours
		for t in tours.size():
			var titre := Langue.t(TOURS[tours[t].cle])
			var pose := {}
			for i in (tours[t].series as Array).size():
				var r := _case(t, i)
				if not pose.has(r.position.x):
					pose[r.position.x] = true
					var taille := 21
					while taille > 14 and f.get_string_size(titre, HORIZONTAL_ALIGNMENT_LEFT, -1, taille).x > r.size.x:
						taille -= 1
					draw_string(f, Vector2(r.position.x, 24), titre, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, taille, UiKit.HERE if t == _d.tour else UiKit.SNOW_SOFT)
				if t < 3:
					_lien(r, _case(t + 1, i / 2 if t < 2 else 0), i, t)
		for t in tours.size():
			for i in (tours[t].series as Array).size():
				_serie(tours[t], i, _ordre(t, i), t == _d.tour)

	## La grande finale est dessinée en haut, quel que soit son rang dans la liste.
	func _ordre(t: int, i: int) -> int:
		return i if t < 3 else (1 if _d.tours[3].series[i].petite else 0)

	func _lien(de: Rect2, vers: Rect2, i: int, t: int) -> void:
		var gauche := de.position.x < vers.position.x
		var a := Vector2(de.end.x if gauche else de.position.x, de.get_center().y)
		var b := Vector2(vers.position.x if gauche else vers.end.x, vers.get_center().y if t < 2 else de.get_center().y)
		var x := (a.x + b.x) * 0.5
		var suite: Array = _d.tours[t + 1].series
		var mien := _moi(_d.tours[t].series[i]) and (_moi(suite[i / 2]) if t < 2 else suite.any(_moi))
		draw_polyline(PackedVector2Array([a, Vector2(x, a.y), Vector2(x, b.y), b]), UiKit.HERE if mien else Color(UiKit.SNOW, 0.3), 3.0 if mien else 2.0)

	func _serie(tour: Dictionary, i: int, ou: int, courante: bool) -> void:
		var s: Dictionary = tour.series[i]
		var r := _case(3 if tour.cle == "finales" else (_d.tours as Array).find(tour), ou)
		var h := r.size.y / 4.0
		var f := UiKit.font(700)
		if tour.cle == "finales":
			draw_string(UiKit.font(600), r.position - Vector2(0, 7), Langue.t("Petite finale") if s.petite else Langue.t("Grande finale"), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 18, UiKit.SNOW)
		draw_rect(r, UiKit.WELL)
		for k in 4:
			var c: Dictionary = s.coureurs[k] if k < s.coureurs.size() else {}
			var y := r.position.y + h * k
			if k > 0:
				draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), UiKit.RULE)
			if c.is_empty():
				continue
			var ink := UiKit.SNOW
			if c.moi:
				draw_rect(Rect2(r.position.x, y + 1, r.size.x, h - 2), UiKit.HERE)
				ink = UiKit.INK
			elif s.finie and not c.qualifie and tour.cle != "finales":
				ink = Color(UiKit.SNOW, 0.5)
			var base := y + h * 0.5 + 7.0
			Drapeaux.peindre(self, c.pays, Vector2(r.position.x + 8, y + h * 0.5 - 8.0), 16.0)
			var bord := r.end.x - 34.0
			_nom(_court(Langue.t(c.nom)), Vector2(r.position.x + 42, base), bord - r.position.x - 46.0, f, ink)
			if c.rang > 0:
				if c.qualifie and tour.cle != "finales":
					draw_circle(Vector2(r.end.x - 18, y + h * 0.5), 12.0, UiKit.INK if c.moi else UiKit.SNOW)
					ink = UiKit.HERE if c.moi else UiKit.INK
				draw_string(f, Vector2(r.end.x - 32, base), str(c.rang), HORIZONTAL_ALIGNMENT_CENTER, 28, 19, ink)
		if courante and _moi(s):
			draw_rect(r.grow(3.0), UiKit.HERE, false, 3.0)

	func _nom(nom: String, at: Vector2, w: float, f: Font, c: Color) -> void:
		UiKit.draw_fit(self, f, at, nom, w, 20, c)

	## « Reto Brunnschweiler » devient « R. Brunnschweiler ».
	static func _court(nom: String) -> String:
		var p := nom.find(" ")
		return nom if p < 1 else "%s. %s" % [nom[0], nom.substr(p + 1)]


# ---------------------------------------------------------------- globe

static func globe(main: Main) -> Control:
	var s: Dictionary = circuit.etat()
	var place: int = (s.general as Array).find_custom(func(l: Dictionary) -> bool: return l.moi) + 1
	var m := Screens.sheet("Le globe est à toi" if place == 1 else "Fin de saison", 1080, false)
	var corps: VBoxContainer = m[1]
	var cols := UiKit.hbox(UiKit.S6)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	corps.add_child(cols)
	var gauche := UiKit.vbox(UiKit.S3)
	gauche.custom_minimum_size.x = 340
	cols.add_child(gauche)
	gauche.add_child(Globe.new(place == 1))
	gauche.add_child(UiKit.wrapped(Langue.n("Place %d sur %d, avec %d point.", "Place %d sur %d, avec %d points.", s.general[place - 1].points, [place, s.general.size(), s.general[place - 1].points])
		if place > 0 else Langue.t("Tu n'as marqué aucun point cette saison."), UiKit.T_BODY, UiKit.SNOW))
	for g: String in s.disciplines:
		var l: Array = s.disciplines[g]
		if not l.is_empty() and l[0].moi:
			gauche.add_child(UiKit.wrapped(Langue.t("Petit globe : %s", [Langue.t(discipline(g))]), UiKit.T_BODY, UiKit.HERE))
	var t := Table.new(["Points"], s.general, func(r: Dictionary) -> Array: return [str(int(r.points))])
	var sc := Screens._scroller(t)
	cols.add_child(sc)
	_montrer(sc, t, t.y_du_joueur(), Table.HAUT)
	(m[2] as HBoxContainer).add_child(UiKit.button("Nouvelle saison", func() -> void:
		circuit.commencer()
		main.close_screen()
		main.open_circuit(), true))
	(m[2] as HBoxContainer).add_child(UiKit.button("Fermer", main.close_screen))
	return m[0]


## Le globe de cristal, taillé en facettes comme le reste du jeu.
class Globe extends Control:
	var _gagne := false

	func _init(gagne: bool) -> void:
		_gagne = gagne
		custom_minimum_size = Vector2(300, 340)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := Vector2(size.x * 0.5, 145.0)
		var r := 118.0
		var clair := Palette.SNOW_HALF if _gagne else Color(UiKit.SNOW, 0.35)
		var lumiere := Vector3(-0.5, -0.65, 0.57)
		for i in 8:
			for k in 12:
				var q := PackedVector2Array()
				var n := Vector3.ZERO
				for p: Vector2i in [Vector2i(i, k), Vector2i(i, k + 1), Vector2i(i + 1, k + 1), Vector2i(i + 1, k)]:
					var lat := PI * p.x / 8.0 - PI * 0.5
					var lon := PI * p.y / 12.0 - PI * 0.5
					var v := Vector3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon))
					n += v
					q.append(c + Vector2(v.x, v.y) * r)
				if i == 0 or i == 7:
					q.remove_at(0 if i == 0 else 2)
				draw_colored_polygon(q, (clair as Color).darkened(clampf(0.42 - n.normalized().dot(lumiere) * 0.42, 0.0, 0.7)))
				draw_polyline(q, Color(UiKit.SNOW, 0.35), 1.0, true)
		var or_ := UiKit.HERE if _gagne else UiKit.SNOW_SOFT
		draw_colored_polygon(PackedVector2Array([c + Vector2(-30, r - 4), c + Vector2(30, r - 4), c + Vector2(14, r + 40), c + Vector2(-14, r + 40)]), or_)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-46, r + 40), c + Vector2(46, r + 40), c + Vector2(62, r + 66), c + Vector2(-62, r + 66)]), (or_ as Color).darkened(0.18))


# ---------------------------------------------------------------- listes

## Étapes de la saison : drapeau, station, discipline, place obtenue.
class Etapes extends Control:
	const HAUT := 66.0
	var _l: Array = []
	var _ici := 0

	func _init(l: Array, ici: int) -> void:
		_l = l
		_ici = ici
		custom_minimum_size = Vector2(430, HAUT * l.size())
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for i in _l.size():
			var e: Dictionary = _l[i]
			var y := HAUT * i
			var on := i == _ici
			if on:
				draw_rect(Rect2(0, y + 1, size.x, HAUT - 2), UiKit.HERE)
			var ink := UiKit.INK if on else (Color(UiKit.SNOW, 0.72) if e.faite else UiKit.SNOW)
			draw_string(UiKit.font(700), Vector2(8, y + 40), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 34, UiKit.T_BODY, ink)
			var pays := Drapeaux.station(e.station, PlanData.brief(e.station).get("country", ""))
			if not pays.is_empty():
				Drapeaux.peindre(self, pays[0], Vector2(52, y + 14), 20.0)
			CoursesUi.draw_kind(self, "course" if e.genre == "skicross" else e.genre, Vector2(size.x - 78, y + 33), 26.0, ink)
			_mot(CircuitUi._station(e.station), Vector2(92, y + 3), size.x - 196.0, 700, UiKit.T_BODY, ink)
			_mot(Langue.t(CircuitUi.discipline(e.genre, e.get("format", ""))), Vector2(92, y + 34), size.x - 196.0, 600, UiKit.T_SMALL, Color(UiKit.INK, 0.8) if on else UiKit.SNOW_SOFT)
			if e.faite:
				draw_string(UiKit.font(700), Vector2(size.x - 52, y + 41), str(e.place) if e.place > 0 else "-", HORIZONTAL_ALIGNMENT_CENTER, 44, UiKit.T_BODY, ink)
			if not on:
				draw_line(Vector2(0, y + HAUT - 1), Vector2(size.x, y + HAUT - 1), UiKit.RULE)

	func _mot(t: String, at: Vector2, w: float, graisse: int, taille: int, c: Color) -> void:
		var l := TextLine.new()
		l.add_string(t, UiKit.font(graisse), taille)
		l.width = w
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.draw(get_canvas_item(), at, c)


## Classement : place, drapeau, nom, puis des colonnes chiffrées larges comme leur plus long texte.
class Table extends Control:
	const HAUT := 42.0
	const TETE := 30.0
	var _titres: Array = []
	var _l: Array = []
	var _cases: Array = []

	func _init(titres: Array, lignes: Array, cases: Callable) -> void:
		_titres = titres
		_l = lignes
		_cases = lignes.map(func(l: Dictionary) -> Array: return cases.call(l))
		custom_minimum_size = Vector2(430, TETE + HAUT * lignes.size())
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func y_du_joueur() -> float:
		return TETE + HAUT * maxi(_l.find_custom(func(l: Dictionary) -> bool: return l.moi), 0)

	func _draw() -> void:
		var f := UiKit.font(700)
		var g := UiKit.font(600)
		var x := size.x - 10.0
		for k in range(_titres.size() - 1, -1, -1):
			var titre := Langue.t(_titres[k])
			var w := g.get_string_size(titre, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
			for c: Array in _cases:
				w = maxf(w, f.get_string_size(c[k], HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_SMALL).x)
			draw_string(g, Vector2(x - w, 18), titre, HORIZONTAL_ALIGNMENT_RIGHT, w, 18, UiKit.SNOW_SOFT)
			for i in _l.size():
				if i < 3 and not _l[i].moi and k == _titres.size() - 1:
					draw_rect(Rect2(0, TETE + HAUT * i + 1, size.x, HAUT - 2), UiKit.WELL)
				elif _l[i].moi and k == _titres.size() - 1:
					draw_rect(Rect2(0, TETE + HAUT * i + 1, size.x, HAUT - 2), UiKit.HERE)
				draw_string(f if k == 0 else g, Vector2(x - w, TETE + HAUT * i + 29), _cases[i][k], HORIZONTAL_ALIGNMENT_RIGHT, w, UiKit.T_SMALL, UiKit.INK if _l[i].moi else (UiKit.SNOW if k == 0 else UiKit.SNOW_SOFT))
			x -= w + 26.0
		for i in _l.size():
			var l: Dictionary = _l[i]
			var y := TETE + HAUT * i
			var ink := UiKit.INK if l.moi else UiKit.SNOW
			if i < 3:
				draw_circle(Vector2(26, y + HAUT * 0.5), 16.0, Courses.COULEURS[3 - i])
			draw_string(f, Vector2(6, y + 29), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 40, UiKit.T_SMALL, UiKit.INK if i < 3 else ink)
			Drapeaux.peindre(self, l.pays, Vector2(56, y + HAUT * 0.5 - 10.0), 20.0)
			UiKit.draw_fit(self, f, Vector2(94, y + 29), Langue.t(l.nom), x - 94.0, UiKit.T_BODY, ink)
