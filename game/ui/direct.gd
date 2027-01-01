class_name Direct
extends Control
## « Grand Domaine en direct » : les courses comme à la télé. Générique avant le départ, bandeau pendant
## la course, ralenti de l'arrivée, podium, puis l'écran de résultat habituel. Réglage : presentation_tele.

const CHAINE := "Grand Domaine en direct"
const ROUGE := Color("d8322f")
const AVANCE := Color("5fd38a")
const RETARD := Color("ff8a70")
const BANDEAU := Vector2(720, 92)
const TENUE := 5.0                    ## durée d'affichage d'un temps intermédiaire (s)
const APRES := 1.6                    ## on laisse glisser le joueur après la ligne

var _co: Courses
var _fin := {}                        ## résultat en attente du ralenti
var _reste := 0.0
var _vus := {}                        ## épreuves déjà présentées : générique court
var _ecrit: Array = []                 ## ce que dit le bandeau
var _k := 0
var _inter := []                      ## [texte, couleur, instant]
var _place := 0
var _manquees := 0


const SERRE := 0.12                    ## s : arrivée jugée à la photo


static func actif(e: Dictionary) -> bool:
	return not e.is_empty() and e.genre != "sauts" and bool(Save.settings.get("presentation_tele", true))


func _init(co: Courses) -> void:
	_co = co
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiKit.full(self)
	co.presente.connect(_ouvrir)
	co.finie.connect(_arrivee)


func _ouvrir(e: Dictionary) -> void:
	_fin = {}
	_inter = []
	_place = 0
	_manquees = 0
	_k = 0
	if actif(e):
		var cle := "%s/%s" % [_co.main.world.station.id, e.id]
		_co.main._push(Generique.new(_co.main, e, _vus.has(cle)))
		_vus[cle] = true


func _arrivee(r: Dictionary) -> void:
	if actif(r.epreuve):
		_fin = r
		_reste = INF if r.epreuve.has("circuit") else APRES      # le circuit montre ses propres écrans


func _process(delta: float) -> void:
	var main := _co.main
	if _fin:
		if main.state == Main.State.MENU or _co.epreuve != _fin.epreuve or _co.phase != Courses.Phase.LIBRE:
			if main.state == Main.State.MENU:
				_co.arreter()
			_fin = {}
		elif not main.ui_open():
			_reste -= delta
			if _reste <= 0.0:
				var r := _fin
				_fin = {}
				main._push(Arrivee.new(main, r))
	var course := _co.phase == Courses.Phase.COURSE and _co.temps >= 0.9 and actif(_co.epreuve)
	visible = main.hud.visible and (course or not _fin.is_empty())
	if not visible:
		return
	if course:
		_mesurer()
		var amende: float = Courses.AMENDE.get(_co.epreuve.genre, 0.0)
		if _co.manquees > _manquees and amende > 0.0:
			_inter = [Langue.t("Porte manquée : +%d s", int((_co.manquees - _manquees) * amende)), RETARD, _co.temps]
		_manquees = _co.manquees
	var l := _textes()
	if l != _ecrit:                    # on ne redessine que si un chiffre a changé
		_ecrit = l
		queue_redraw()


## Temps intermédiaires au quart, à la moitié et aux trois quarts : écart avec le meilleur au même endroit.
func _mesurer() -> void:
	var e := _co.epreuve
	if not e.genre in Courses.CHRONO or (e.get("adversaires", []) as Array).is_empty():
		return
	var n := (e.portes as Array).size()
	var i := int(_co.porte * 4 / maxi(n, 1))
	if i <= _k or i > 3 or _co.porte == 0:
		return
	_k = i
	if not e.has("profil"):
		e.profil = _co.profil(e)
	var c := comparer(e, float(_co.porte) / n, _co.score())
	_place = c[1]
	_inter = [Langue.t("Intermédiaire %d : %s", [i, ecart(c[0])]), AVANCE if c[0] <= 0.0 else RETARD, _co.temps]


## [écart avec le meilleur, place] d'un temps `t` à la fraction `x` du parcours, selon l'allure de chacun.
static func comparer(e: Dictionary, x: float, t: float) -> Array:
	var mieux := INF
	var place := 1
	var profil: PackedFloat32Array = e.get("profil", PackedFloat32Array())      # on part arrêté : le premier quart dure plus longtemps
	if profil:
		x = profil[roundi(clampf(x, 0.0, 1.0) * (profil.size() - 1))]
	for a: Dictionary in e.adversaires:
		var avance := float(a.get("avance", 0.0))      # seconde manche : ce qu'il avait déjà perdu
		var u := avance + (float(a.v) - avance) * Identites.cumul(str(a.get("id", "")), x)
		mieux = minf(mieux, u)
		place += int(u < t)
	return [t - mieux, place]


static func ecart(d: float) -> String:
	return ("+" if d >= 0.005 else ("−" if d <= -0.005 else "")) + Langue.t("%s s", [Langue.decimal(absf(d), 2)])


## [grand texte, ligne du bas, place, intermédiaire ou rien]
func _textes() -> Array:
	if _fin:
		var bas := Langue.t("Arrivée")
		for l: Dictionary in _fin.tableau:
			if l.moi:
				var seul: bool = _fin.epreuve.get("circuit", false) and _fin.epreuve.genre != "course"      # d'autres doivent encore passer
				bas = Langue.t("Meilleur temps" if seul else "Vainqueur") if l.place == 1 else Langue.t("Arrivée, à %s du premier", _valeur(_fin.epreuve.genre, float(l.ecart)))
				if Courses.moins_est_mieux(_fin.epreuve.genre):
					for x: Dictionary in _fin.tableau:
						if not x.moi and absf(float(x.v) - float(l.v)) < SERRE:
							bas = Langue.t("Photo-finish, %s sur %s", [ecart(float(l.v) - float(x.v)), x.nom])
				return [_valeur(_fin.epreuve.genre, float(l.v)), bas, rang(l.place), []]
		return [Courses.valeur_texte(_fin.epreuve.genre, float(_fin.valeur)), bas, "", []]
	var e := _co.epreuve
	var g: String = e.genre
	var haut := Courses.chrono(_co.temps)
	var n := (e.portes as Array).size()
	var bas := Langue.t("Balise %d sur %d" if g == "vol" else "Porte %d sur %d", [mini(_co.porte + 1, n), n])
	var place := rang(_place) if _place else ""
	match g:
		"freeride":
			bas = Langue.t("Ligne libre jusqu'à l'arrivée")
		"course", "parallele":
			place = rang(_co.rang())
			bas = _poursuite(bas)
	if _co.manquees > 0 and Courses.AMENDE.has(g):
		bas = Langue.t("%s, %d s de pénalité", [bas, int(_co.manquees * float(Courses.AMENDE[g]))])
	return [haut, bas, place, _inter if _inter and _co.temps - float(_inter[2]) < TENUE else []]


## Celui qui précède, ou celui qui suit quand on mène.
func _poursuite(bas: String) -> String:
	var ici := _co._fait(_co._k, _co.main.skier.pos)
	var pres := INF
	var qui := ""
	var devant := false
	for r: Dictionary in _co.rivaux:
		var d := float(r.d) - ici
		var av := d > 0.0 or float(r.temps) > 0.0
		if (av and not devant) or (av == devant and absf(d) < pres):
			pres = absf(d)
			devant = av
			qui = r.qui.nom
	if qui == "":
		return bas
	return Langue.t("%s, %s à %d m devant" if devant else "%s, %s à %d m derrière", [bas, qui.get_slice(" ", 0), int(pres / 5.0) * 5])


static func rang(n: int) -> String:
	return Langue.t("1er") if n == 1 else Langue.t("%de", [n])


## Un temps ou des points, dans l'unité du classement (une course en ligne se classe au temps).
static func _valeur(genre: String, v: float) -> String:
	return Courses.valeur_texte("descente" if genre == "course" else genre, v)


func _draw() -> void:
	var l := _ecrit
	if l.is_empty():
		return
	var j := Identites.joueur()
	var f := UiKit.font(700)
	var x := (size.x - BANDEAU.x) * 0.5
	var y := 34.0
	_etiquette(self, Vector2(x, y - 24.0))
	draw_rect(Rect2(x, y, BANDEAU.x, 58), UiKit.INK_DEEP)
	draw_rect(Rect2(x, y + 58, BANDEAU.x, 34), Color(UiKit.INK, 0.72))
	var u := x + 12.0 + Drapeaux.peindre(self, j.pays, Vector2(x + 12, y + 13), 32.0) + 12.0
	_dossard(self, Vector2(u, y + 13), j.dossard, 32.0)
	draw_string(f, Vector2(u + 58, y + 39), Langue.t(j.nom), HORIZONTAL_ALIGNMENT_LEFT, x + BANDEAU.x - 330.0 - u, UiKit.T_STRONG, UiKit.SNOW)
	var bout := x + BANDEAU.x - 14.0
	if l[2]:
		draw_rect(Rect2(bout - 74, y + 8, 80, 42), UiKit.HERE)
		draw_string(f, Vector2(bout - 74, y + 39), l[2], HORIZONTAL_ALIGNMENT_CENTER, 80, UiKit.T_STRONG, UiKit.INK)
	draw_string(f, Vector2(bout - 330, y + 42), l[0], HORIZONTAL_ALIGNMENT_RIGHT, 240, 38, UiKit.SNOW)
	UiKit.draw_fit(self, UiKit.font(600), Vector2(x + 14, y + 83), l[1], BANDEAU.x - (290 if l[3] else 28), UiKit.T_SMALL, UiKit.SNOW)
	if l[3]:
		draw_string(f, Vector2(bout - 270, y + 83), Langue.t(l[3][0]), HORIZONTAL_ALIGNMENT_RIGHT, 270, UiKit.T_SMALL, l[3][1])


# ---------------------------------------------------------------- dessin commun

static func _etiquette(c: CanvasItem, at: Vector2) -> void:
	var f := UiKit.font(700)
	var nom := Langue.t(CHAINE)
	var w := f.get_string_size(nom, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	c.draw_rect(Rect2(at, Vector2(w + 36, 24)), ROUGE)
	c.draw_circle(at + Vector2(14, 12), 5.0, Color.WHITE)
	c.draw_string(f, at + Vector2(26, 18), nom, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)


static func _dossard(c: CanvasItem, at: Vector2, n: int, h: float) -> void:
	c.draw_rect(Rect2(at, Vector2(46, h)), UiKit.SNOW)
	c.draw_string(UiKit.font(700), at + Vector2(0, h * 0.5 + 9.0), str(n), HORIZONTAL_ALIGNMENT_CENTER, 46, UiKit.T_BODY, UiKit.INK)


# ---------------------------------------------------------------- écrans filmés

## Base du générique et de l'arrivée : prend la caméra, la rend en partant, se passe d'une touche.
class Film extends Control:
	var main: Main
	var e: Dictionary
	var t := 0.0
	var _passe := "Passer : n'importe quelle touche"
	var _lentille := true
	var _fini := false

	func _init(m: Main, epreuve: Dictionary) -> void:
		main = m
		e = epreuve

	func _ready() -> void:
		UiKit.full(self)
		mouse_filter = Control.MOUSE_FILTER_STOP
		_lentille = main.lens.visible
		main.lens.visible = false

	func _input(ev: InputEvent) -> void:
		var clic := ev is InputEventKey or ev is InputEventJoypadButton or ev is InputEventMouseButton
		if clic and is_visible_in_tree():
			get_viewport().set_input_as_handled()
			if ev.is_pressed() and not ev.is_echo() and not _fini:
				_suite()

	func _suite() -> void:
		_fermer()

	func _fermer() -> void:
		if not _fini:
			_fini = true
			_rendre()
			main.back()

	func _rendre() -> void:
		main.lens.visible = _lentille
		if is_instance_valid(main.cam) and main.state != Main.State.MENU:
			main.cam.snap(main.skier.view_pos, main.skier.view_yaw)

	func _exit_tree() -> void:
		if not _fini:
			_fini = true
			_rendre()

	## Avancée d'un élément qui entre à l'instant `quand`, 0 à 1.
	func _entree(quand: float) -> float:
		return 1.0 if UiKit.calm() else ease(clampf((t - quand) / 0.35, 0.0, 1.0), 0.35)

	func _plaque(r: Rect2, k := 1.0) -> void:
		draw_rect(r, Color(UiKit.INK, 0.90 * k))

	func _dit(s: String, at: Vector2, taille := UiKit.T_BODY, couleur := UiKit.SNOW, large := -1.0, gras := 700, cote := HORIZONTAL_ALIGNMENT_LEFT) -> void:
		s = Langue.t(s)
		while large > 0.0 and taille > 17 and UiKit.font(gras).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, taille).x > large:
			taille -= 1
		draw_string(UiKit.font(gras), at, s, cote, large, taille, couleur)

	func _pied() -> void:
		Direct._etiquette(self, Vector2(48, 40))
		var w := UiKit.font(600).get_string_size(Langue.t(_passe), HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_SMALL).x
		_plaque(Rect2(size.x - w - 76, 34, w + 28, 36), 0.8)
		_dit(Langue.t(_passe), Vector2(size.x - w - 62, 59), UiKit.T_SMALL, UiKit.SNOW, -1, 600)


## Dix secondes au plus : la station, la piste et la liste de départ, puis le joueur et son rival.
## Une épreuve déjà présentée ne garde que la dernière vue.
class Generique extends Film:
	const VUES := [3.0, 3.4, 3.4]
	var _vue := -1
	var _liste: Array = []
	var _rival: Array = []
	var _bas := ""
	var _coupe := 0.0

	func _init(m: Main, epreuve: Dictionary, court := false) -> void:
		super(m, epreuve)
		t = VUES[0] + VUES[1] if court else 0.0

	func _ready() -> void:
		super()
		_liste = (e.get("adversaires", []) as Array).duplicate()
		if e.genre == "parallele":
			_liste = _liste.slice(1, 2)
		var j := Identites.joueur()
		j.moi = true
		if _liste:
			_liste.append(j)
		_liste.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.dossard) < int(b.dossard))
		_rival = Identites.rival(e)
		var ciel: SkyCycle = main.world.sky
		_bas = Langue.t("%s, %d °C au départ, %s", [Langue.t(ciel.label()), roundi(ciel.temperature_at(main.skier.pos.y)), ciel.clock()])
		_filmer(0.0)

	func _process(delta: float) -> void:
		t += minf(delta, 0.1)
		if t >= VUES[0] + VUES[1] + VUES[2]:
			_fermer()
			return
		_filmer(delta)
		queue_redraw()

	func _filmer(delta: float) -> void:
		var v := 0 if t < VUES[0] else (1 if t < VUES[0] + VUES[1] else 2)
		if v != _vue:
			_vue = v
			_coupe = t
		var u := 0.5 if UiKit.calm() else t - _coupe
		var c := main.cam
		match v:
			0:
				var g := Vector3(e.cap.x, 0, e.cap.y).normalized()      # le stade de départ, vu d'en haut et de côté
				var pied := main.skier.pos
				var o := pied + g * (19.0 - u * 1.6) + g.cross(Vector3.UP) * (9.0 - u * 1.2)
				o.y = maxf(pied.y + 5.0, c._floor(o.x, o.z) + 3.0)
				c.global_position = o
				c.look_at(pied + Vector3.UP * 1.6 - g * 2.0)
				c.fov = 55.0
			1:
				var long := minf(float(e.long) * 0.3, 150.0)
				var a := _point(u / VUES[1] * long)
				var b := _point(u / VUES[1] * long + 90.0)
				a.y = maxf(a.y, c._floor(a.x, a.z)) + 20.0
				c.global_position = a
				c.look_at(b + Vector3.UP * 2.0)
				c.fov = 58.0
			2:
				var s := main.skier.pos
				var f := Vector3(e.cap.x, 0, e.cap.y).normalized()
				var d := f.rotated(Vector3.UP, 0.16 - u * 0.05) * 5.6      # face au skieur, entre les pieds du portique
				var o := s + d
				o.y = maxf(s.y + 1.0, c._floor(o.x, o.z) + 1.1)
				c.global_position = o
				c.look_at(s + Vector3.UP * 1.05)
				c.fov = 44.0

	## Un point de la piste à `d` mètres du départ, lissé pour que la caméra glisse.
	func _point(d: float) -> Vector3:
		var l: PackedVector2Array = e.ligne
		var p := Vector2.ZERO
		for i in 5:
			var k := clampf((d + (i - 2) * 14.0) / Activities.CHECK, 0.0, l.size() - 1.001)
			p += l[int(k)].lerp(l[int(k) + 1], k - int(k)) / 5.0
		return Vector3(p.x, main.world.station.height_at(p.x, p.y), p.y)

	func _draw() -> void:
		_pied()
		var h := size.y
		match _vue:
			0:
				var k := _entree(_coupe + 0.1)
				var doc: Dictionary = main.world.station.doc
				var x := lerpf(0.0, 90.0, k)
				var nom: String = doc.name
				var taille := 84
				while taille > 44 and UiKit.display().get_string_size(nom, HORIZONTAL_ALIGNMENT_LEFT, -1, taille).x > size.x - 480.0:
					taille -= 4
				var large := maxf(UiKit.display().get_string_size(nom, HORIZONTAL_ALIGNMENT_LEFT, -1, taille).x + 60.0, 760.0)
				_plaque(Rect2(x, h - 300, large, 214), k)
				var u := x + 30.0
				for p: String in Drapeaux.station(str(main.world.station.id), str(doc.get("country", ""))):
					u += Drapeaux.peindre(self, p, Vector2(u, h - 280), 42.0) + 12.0
				_dit(" / ".join(Drapeaux.station(str(main.world.station.id), str(doc.get("country", ""))).map(func(p: String) -> String: return Langue.t(Identites.nom_pays(p)))), Vector2(u + 4, h - 250), UiKit.T_STRONG)
				draw_string(UiKit.display(), Vector2(x + 30, h - 150), nom, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, UiKit.SNOW)
				_dit(_bas, Vector2(x + 30, h - 104), UiKit.T_BODY, UiKit.SNOW_SOFT, -1, 600)
			1:
				var k := _entree(_coupe + 0.1)
				var titre: String = e.titre
				_plaque(Rect2(90, h - 232, 900, 146), k)
				_dit(Langue.t(titre), Vector2(120, h - 176), UiKit.T_TITLE, UiKit.SNOW, 850)
				_dit(Langue.t("%s, %s, %d m de dénivelé", [Langue.lieu(e.lieu), UiKit.length_text(e.long), absi(int(e.chute))]) if e.lieu != titre else Langue.t("%s, %d m de dénivelé", [UiKit.length_text(e.long), absi(int(e.chute))]),
					Vector2(120, h - 132), UiKit.T_BODY, UiKit.SNOW_SOFT, 850, 600)
				_dit(CoursesUi.niveaux(e), Vector2(120, h - 102), UiKit.T_SMALL, UiKit.HERE, 850)
				_depart()
			2:
				if _rival.is_empty():
					_carte_joueur(Rect2(90, h - 330, 560, 244))
				else:
					_carte_joueur(Rect2(90, h - 390, 600, 304))
					_carte_rival(Rect2(size.x - 690, h - 390, 600, 304))

	func _depart() -> void:
		if _liste.is_empty():
			return
		var haut := 58.0 + 46.0 * _liste.size()
		var x := size.x - 610.0
		var y := (size.y - haut) * 0.5
		_plaque(Rect2(x, y, 520, haut))
		_dit(Langue.t("Liste de départ"), Vector2(x + 24, y + 38), UiKit.T_BODY, UiKit.HERE)
		for i in _liste.size():
			var a: Dictionary = _liste[i]
			var k := _entree(_coupe + 0.25 + i * 0.07)
			if k <= 0.0:
				continue
			var b := y + 54.0 + i * 46.0
			if a.get("moi", false):
				draw_rect(Rect2(x, b, 520, 44), Color(UiKit.HERE, 0.22))
			Direct._dossard(self, Vector2(x + 24, b + 7), int(a.dossard), 30.0)
			Drapeaux.peindre(self, a.pays, Vector2(x + 86, b + 7), 30.0)
			_dit(a.nom, Vector2(x + 142, b + 31), UiKit.T_BODY, UiKit.SNOW, 366)

	func _carte(r: Rect2, sur: String, p: String, nom: String, dossard: int) -> float:
		_plaque(r)
		draw_rect(Rect2(r.position, Vector2(6, r.size.y)), UiKit.HERE)
		var x := r.position.x + 32.0
		_dit(Langue.t(sur), Vector2(x, r.position.y + 36), UiKit.T_SMALL, UiKit.HERE)
		Drapeaux.peindre(self, p, Vector2(x, r.position.y + 54), 48.0)
		_dit(nom, Vector2(x + 82, r.position.y + 91), 36, UiKit.SNOW, r.size.x - 190)
		Direct._dossard(self, Vector2(r.end.x - 70, r.position.y + 60), dossard, 36.0)
		return r.position.y + 138.0

	func _carte_joueur(r: Rect2) -> void:
		var j := Identites.joueur()
		var y := _carte(r, "Au départ", j.pays, j.nom, j.dossard)
		var x := r.position.x + 32.0
		_dit(Langue.t(Identites.nom_pays(j.pays)), Vector2(x, y), UiKit.T_BODY, UiKit.SNOW, -1, 600)
		var v := main.courses.meilleur(e)
		_dit(Langue.t("Première tentative ici") if v.is_empty() else Langue.t("Ton record : %s", Courses.valeur_texte(e.genre, float(v.valeur))), Vector2(x, y + 36), UiKit.T_BODY, UiKit.SNOW_SOFT, r.size.x - 60, 600)
		_dit(Langue.lieu(e.lieu), Vector2(x, y + 72), UiKit.T_SMALL, UiKit.SNOW_SOFT, r.size.x - 60, 600)

	func _carte_rival(r: Rect2) -> void:
		var a: Dictionary = _rival[0]
		var g := Identites.fiche(str(a.get("id", "")))
		if g.is_empty():
			return
		var y := _carte(r, "À surveiller", g.pays, g.nom, int(a.dossard))
		var x := r.position.x + 32.0
		_dit(Langue.t("%s, %d ans, %s", [Identites.nationalite(g.pays, g.femme), g.age, Langue.bas(str(Identites.TERRAINS[g.specialite][0]))]), Vector2(x, y), UiKit.T_BODY, UiKit.SNOW, r.size.x - 60, 600)
		_dit("%s. %s" % [Langue.t(Identites.TRAITS[g.trait][0]), Langue.t(_rival[1])], Vector2(x, y + 36), UiKit.T_BODY, UiKit.HERE, r.size.x - 60, 600)
		draw_multiline_string(UiKit.font(500), Vector2(x, y + 74), Langue.t(g.phrase), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 60, UiKit.T_SMALL, 3, UiKit.SNOW_SOFT)


## Ralenti du passage de la ligne, podium en plein air, puis l'écran de résultat.
class Arrivee extends Film:
	const LENTEUR := 0.42
	const PODIUM := 5.0
	var r: Dictionary
	var _q := 0.0                      ## instant rejoué
	var _filme := false
	var _oeil := Vector3.ZERO
	var _estrade: Node3D
	var _corps: Array[SkierModel] = []
	var _regard := Vector3.ZERO
	var _trois: Array = []
	var _vitesse := 1.0

	func _init(m: Main, resultat: Dictionary) -> void:
		super(m, resultat.epreuve)
		r = resultat

	func _ready() -> void:
		super()
		_vitesse = Engine.time_scale
		_trois = (r.tableau as Array).slice(0, 3)
		var film := main.replay
		if film.duree() < 2.5 or main.riding or main.dead():
			_podium()
			return
		_filme = true
		film.entrer()
		_q = maxf(film.debut(), film.fin() - Direct.APRES - 1.5)
		_oeil = _bord(film)
		Engine.time_scale = LENTEUR        # neige et tissus suivent
		_filmer(0.0)

	## Un point au bord de la ligne d'arrivée, d'où l'on voit tout le passage.
	func _bord(film: Replay) -> Vector3:
		var bout := film.fin() - 0.4
		var p := film.position(film.fin() - Direct.APRES + 0.5)
		var va := film.position(bout) - film.position(_q)
		var f := Vector3(va.x, 0, va.z).normalized() if va.length() > 1.0 else Vector3(e.cap.x, 0, e.cap.y).normalized()
		var mieux := -1.0
		var choix := p + f * 9.0
		for large: float in [5.0, 7.5, 11.0]:
			for cote: float in [1.0, -1.0]:
				for avant: float in [7.0, 2.0, 12.0]:
					var o := p + f.cross(Vector3.UP) * cote * large + f * avant
					o.y = main.cam._floor(o.x, o.z) + 1.5
					if main.cam._hits(o, 0.7):
						continue
					var note := 0.0
					for i in 5:
						note += float(_libre(o, film.position(lerpf(_q, bout, i / 4.0)) + Vector3.UP))
					note -= large * 0.03
					if note > mieux:
						mieux = note
						choix = o
		choix.y = main.cam._floor(choix.x, choix.z) + 1.5
		return choix

	func _libre(o: Vector3, p: Vector3) -> bool:
		for i in range(1, 8):
			var m := o.lerp(p, i / 8.0)
			if main.world.station.height_at(m.x, m.z) > m.y - 0.2 or main.cam._hits(m, 0.15):
				return false
		return true

	func _process(delta: float) -> void:
		var pas := minf(delta / maxf(Engine.time_scale, 0.01), 0.1)
		t += pas
		if _filme:
			_q += pas * LENTEUR
			if _q >= main.replay.fin() - 0.3:
				_podium()
			else:
				_filmer(pas * LENTEUR)
		elif _estrade:
			for m in _corps:
				m.pose_idle(pas)
			var d := Vector3(sin(t * 0.12) * 0.7, 0, 0) if not UiKit.calm() else Vector3.ZERO
			main.cam.global_position = _oeil + _estrade.basis * d
			main.cam.look_at(_regard)
			if t > PODIUM:
				_fermer()
				return
		queue_redraw()

	func _filmer(pas: float) -> void:
		var film := main.replay
		film.poser(_q, pas)
		var c := main.cam
		var but := film.position(_q) + Vector3.UP * 0.95
		c.global_position = _oeil
		c.look_at(but)
		c.fov = clampf(rad_to_deg(2.0 * atan(3.6 / maxf(_oeil.distance_to(but), 1.0))), 16.0, 60.0)

	func _suite() -> void:
		if _filme:
			_podium()
		else:
			_fermer()

	func _arreter_film() -> void:
		if _filme:
			_filme = false
			Engine.time_scale = _vitesse
			main.replay.sortir()

	func _podium() -> void:
		_arreter_film()
		t = 0.0
		if _trois.size() < 3:
			_fermer.call_deferred()
			return
		main.courses.arreter(true)         # les rivaux ont fini leur journée, le stade reste
		main.courses._congedier()
		_dresser()

	## Trois marches de neige et de bois, au plus plat, près de l'arrivée, dos à la piste.
	func _dresser() -> void:
		var st := main.world.station
		var l: PackedVector2Array = e.ligne
		var bas: Vector2 = l[-1]
		var f := (l[-1] - l[maxi(l.size() - 4, 0)]).normalized()
		if e.genre == "motoneige":
			f = -f
		var pied := bas + f * 10.0
		var pire := INF
		for d: float in [8.0, 14.0, 20.0, 28.0]:
			for c: float in [0.0, 8.0, -8.0, 15.0, -15.0]:
				var p := bas + f * d + f.orthogonal() * c
				var q := Vector3(p.x, st.height_at(p.x, p.y), p.y)
				var pris := 0
				for u: Vector2 in [Vector2.ZERO, f * 3.0, f * 6.5, f.orthogonal() * 2.0, -f.orthogonal() * 2.0]:
					var v := Vector3(p.x + u.x, 0, p.y + u.y)
					v.y = st.height_at(v.x, v.z) + 1.4
					pris += int(main.cam._hits(v, 0.9))
				var note := (1.0 - st.normal_at(q.x, q.z, 4.0).y) * 60.0 + pris * 10.0 + absf(c) * 0.05 + d * 0.03
				if note < pire:
					pire = note
					pied = p
		_estrade = Node3D.new()
		main.world.add_child(_estrade)
		var sol := -INF
		for u: Vector2 in [Vector2(1.7, 0.9), Vector2(-1.7, 0.9), Vector2(1.7, -0.9), Vector2(-1.7, -0.9)]:
			var p := pied + f.orthogonal() * u.x + f * u.y
			sol = maxf(sol, main.cam._floor(p.x, p.y))
		_estrade.position = Vector3(pied.x, sol, pied.y)
		_estrade.basis = Basis.looking_at(Vector3(f.x, 0, f.y))
		for i in 3:
			_marche(i, _trois[i])
		main.model.visible = false
		var o := _estrade.to_global(Vector3(0.0, 1.55, -7.4))
		o.y = maxf(o.y, main.cam._floor(o.x, o.z) + 1.1)
		_oeil = o
		_regard = _estrade.to_global(Vector3(0, 1.12, 0))
		main.cam.fov = 42.0
		main.cam.global_position = o
		main.cam.look_at(_regard)

	func _marche(i: int, l: Dictionary) -> void:
		var x: float = [0.0, 1.25, -1.25][i]             # vu de face, le deuxième est à gauche du premier
		var haut: float = [0.72, 0.48, 0.30][i]
		_estrade.add_child(Courses._boite(Vector3(1.2, haut + 2.0, 1.9), Vector3(x, haut * 0.5 - 1.0, 0), Courses._mat(Color("8a6a48"))))
		_estrade.add_child(Courses._boite(Vector3(1.24, 0.07, 1.94), Vector3(x, haut, 0), Courses._mat(Color("f1f4fa"))))
		var n := Label3D.new()
		n.text = str(i + 1)
		n.font = UiKit.font(700)
		n.font_size = 96
		n.pixel_size = 0.0028
		n.modulate = Courses.COULEURS[3 - i]
		n.outline_modulate = UiKit.INK
		n.position = Vector3(x, haut - 0.19, -0.962)
		n.rotation.y = PI
		_estrade.add_child(n)
		var tissu := MeshInstance3D.new()
		var plan := QuadMesh.new()
		plan.size = Vector2(1.0, 0.75)
		var m := Courses._mat(Color.WHITE)
		m.albedo_texture = Drapeaux.texture(str(l.get("pays", "")))
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		plan.material = m
		tissu.mesh = plan
		tissu.position = Vector3(x, 3.05 + haut * 0.6, 1.25)
		tissu.rotation.y = PI
		_estrade.add_child(tissu)
		_estrade.add_child(Courses._boite(Vector3(0.05, 5.4 + haut * 0.6, 0.05), Vector3(x + 0.53, 0.75 + haut * 0.3, 1.25), Courses._mat(Color("d8dde6"))))
		var corps := SkierModel.new()
		_estrade.add_child(corps)
		if l.moi:
			corps.board = Save.settings.gear == "snowboard"
			corps.wear(Wardrobe.look())
		else:
			var g := Identites.fiche(str(l.get("id", "")))
			var p := Pnj.new()
			p.graine = hash(l.nom) & 0xffff
			corps.wear({})
			if g:
				p.habiller(g.veste, g.pantalon, g.casque, g.ski)
				p.vetir(corps)
		corps.position = Vector3(x, haut + 0.035, 0)
		corps.pose_idle(0.0)
		_corps.append(corps)

	func _rendre() -> void:
		_arreter_film()
		Engine.time_scale = _vitesse
		if _estrade:
			_estrade.queue_free()
			_estrade = null
			main.model.visible = true
		super()

	func _fermer() -> void:
		if _fini:
			return
		super()
		main.courses.arreter()
		main._push(CoursesUi.resultat(main, r))

	func _exit_tree() -> void:
		if not _fini:                      # partie quittée en plein film
			super()
			if is_instance_valid(main.world):
				main.courses.arreter()

	func _draw() -> void:
		_pied()
		var h := size.y
		if _filme:
			var j := Identites.joueur()
			_plaque(Rect2(90, h - 196, 820, 110))
			_dit(Langue.t("Ralenti"), Vector2(120, h - 158), UiKit.T_SMALL, UiKit.HERE)
			Drapeaux.peindre(self, j.pays, Vector2(120, h - 142), 36.0)
			_dit(j.nom, Vector2(184, h - 112), 36, UiKit.SNOW, 400)
			_dit(Courses.valeur_texte(e.genre, float(r.valeur)), Vector2(590, h - 112), 36, UiKit.SNOW, 290, 700, HORIZONTAL_ALIGNMENT_RIGHT)
			return
		if _estrade == null:
			return
		var w := minf(size.x - 180.0, 1500.0) / 3.0
		var x0 := (size.x - w * 3.0) * 0.5
		for i in 3:
			var l: Dictionary = _trois[[1, 0, 2][i]]
			var k := _entree([0.7, 1.1, 0.3][i])
			if k <= 0.0:
				continue
			var x := x0 + w * i
			var y := h - 190.0 + (1.0 - k) * 40.0
			_plaque(Rect2(x + 6, y, w - 12, 104), k)
			draw_rect(Rect2(x + 6, y, w - 12, 5), Courses.COULEURS[4 - int(l.place)])
			Drapeaux.peindre(self, l.pays, Vector2(x + 26, y + 24), 36.0)
			_dit(l.nom, Vector2(x + 88, y + 51), UiKit.T_STRONG, UiKit.HERE if l.moi else UiKit.SNOW, w - 114)
			_dit("%s, %s" % [Direct.rang(l.place), Direct._valeur(e.genre, float(l.v))], Vector2(x + 26, y + 88), UiKit.T_BODY, UiKit.SNOW_SOFT, w - 50, 600)
