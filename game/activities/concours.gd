class_name Concours
extends Node3D
## Concours de sauts et de figures sur la ligne du snowpark : trois passages, trois juges, la meilleure note compte.
## Seules les figures lancées d'un tremplin ou du half-pipe sont notées : sauter sur place vaut zéro.
## Courses l'ouvre (lancer), lui passe la main à chaque image (retient, suivre) et reçoit `fini`.

signal fini(resultat: Dictionary)

enum Phase { ATTENTE, PASSAGE, NOTES, RIVAUX, FINI }

const PASSAGES := 3
const DECOMPTE := 3.0
const NOTES := 6.0
const LIMITE := 75.0               ## durée maximale d'un passage (s)
const CHUTE := 0.45                ## une chute garde moins de la moitié de la note
const REDITE := 0.15               ## une figure déjà faite dans le passage
const JUGES := ["Difficulté", "Hauteur et style", "Propreté, compte double"]
## Ce que montrent les rivaux, du premier au quatrième : flips, vrille en degrés, grab.
const FIGURES := [[1.0, 720.0, "a"], [1.0, 360.0, "b"], [0.0, 720.0, "a"], [1.0, 0.0, "b"]]

var main: Main
var e: Dictionary
var phase := Phase.ATTENTE
var passage := 0
var totaux: Array[int] = []
var notes: Array[int] = []         ## les trois juges, passage en cours
var figures: Array[Dictionary] = []
var chutes := 0
var stade: Stade
var _temps := 0.0
var _compte := 0.0
var _elan := -9.0                  ## dernier instant passé sur une lèvre
var _immobile := 0.0
var _rivaux: Array[Dictionary] = []
var _rival := 0
var _skieur: Skier
var _corps: SkierModel
var _repos := Skier.Controls.new()
var _saut := {}
var _pose := 0.0                   ## temps écoulé depuis la réception du rival
var _vue := Vector3.ZERO
var _regard := Vector3.ZERO
var _toile := CanvasLayer.new()
var _carte: Affiche


func _init(m: Main, epreuve_: Dictionary) -> void:
	main = m
	e = epreuve_


## L'épreuve de la station, vide si elle n'a pas de parc.
static func epreuve(m: Main) -> Dictionary:
	var l := m.world.parc.sites()
	if l.is_empty():
		return {}
	var s := l[0]
	var haut := m.world.station.height_at(s.depart.x, s.depart.y)
	return {"genre": "sauts", "lieu": s.nom, "niveau": s.niveau, "ligne": s.ligne, "depart": s.depart, "cap": s.cap, "arrivee": s.arrivee,
		"portes": [{"p": s.arrivee, "dir": s.cap, "demi": 22.0}], "long": s.long, "chute": haut - s.arrivee.y, "vite": 12.0, "seuils": [88, 81, 74]}


func commencer() -> void:
	main.skier.connect("figure", noter)
	main.skier.crashed.connect(_tombe)
	stade = Stade.monter(main, e.depart, e.cap, e.arrivee, e.titre, "sauts")
	_toile.layer = 2
	add_child(_toile)
	_carte = Affiche.new(self)
	_toile.add_child(_carte)
	_rivaux.assign((e.get("adversaires", []) as Array).slice(0, 4))
	_partir()


func arreter() -> void:
	if main.skier.is_connected("figure", noter):
		main.skier.disconnect("figure", noter)
		main.skier.crashed.disconnect(_tombe)
	_congedier()
	if stade:
		stade.demonter()
		stade = null


# ---------------------------------------------------------------- passages

func _partir() -> void:
	phase = Phase.ATTENTE
	_compte = DECOMPTE
	_temps = 0.0
	_elan = -9.0
	_immobile = 0.0
	chutes = 0
	notes.clear()
	figures.clear()
	main.world.tracks.cut()
	main.skier.place(e.depart.x, e.depart.y, Vector3(e.cap.x, 0.0, e.cap.y))
	main.model.pose_from(main.skier, _repos, 1.0)
	main.cam.snap(main.skier.pos, main.skier.yaw)
	main._flash(0.4)
	stade.fermer()
	stade.ecran("Passage %d sur %d" % [passage + 1, PASSAGES], "", ["Prêt au départ"])
	_carte.queue_redraw()


## Vrai tant que le skieur doit attendre son tour.
func retient(delta: float) -> bool:
	if phase == Phase.ATTENTE:
		var avant := ceili(_compte)
		_compte -= delta
		if ceili(_compte) != avant:
			Sfx.play("chime" if _compte <= 0.0 else "click")
			_carte.queue_redraw()
		if _compte <= 0.0:
			phase = Phase.PASSAGE
			stade.ouvrir()
	return phase != Phase.PASSAGE


func suivre(delta: float) -> void:
	_carte.visible = main.hud.visible
	match phase:
		Phase.PASSAGE:
			_glisser(delta)
		Phase.NOTES:
			_compte -= delta
			_carte.queue_redraw()
			if _compte <= 0.0 or _passer():
				_suite()
		Phase.RIVAUX:
			_montrer(delta)


static func _passer() -> bool:
	return Input.is_action_just_pressed("jump") or Input.is_action_just_pressed("ui_accept")


func _glisser(delta: float) -> void:
	_temps += delta
	var s := main.skier
	var q := Vector2(s.pos.x, s.pos.z) - (e.depart as Vector2)
	var loin := q.dot(e.cap)
	if main.riding or loin < -60.0 or absf((e.cap as Vector2).cross(q)) > 90.0:
		main.hud.toast("Concours abandonné", "Tu peux le relancer depuis le programme.", UiKit.TEAL)
		main.courses.arreter()
		return
	if not s.airborne and main.world.parc.levre(s.pos):
		_elan = _temps
	_immobile = _immobile + delta if s.speed() < 0.6 and _temps > 5.0 and s.fall_timer <= 0.0 else 0.0
	if main.dead():
		chutes = maxi(chutes, 1)
		_juger()
	elif (loin > float(e.long) and not s.airborne and s.fall_timer <= 0.0) or _temps > LIMITE or _immobile > 6.0:
		_juger()


## Une figure vient de finir. Elle ne compte que si elle partait d'une lèvre du parc.
func noter(f: Dictionary) -> void:
	if phase != Phase.PASSAGE or absf(_temps - float(f.air) - _elan) > 0.4 or float(f.distance) < Figures.SUR_PLACE or not f.reussie:
		return
	f = f.duplicate()
	f.dur = _dur(f)
	f.redite = figures.any(func(x: Dictionary) -> bool: return x.nom == f.nom)
	figures.append(f)
	stade.acclamer(clampf(float(f.dur) / 60.0, 0.15, 1.0))
	stade.ecran("Passage %d" % (passage + 1), f.nom, ["%.1f m de haut" % float(f.hauteur)])
	_carte.queue_redraw()


func _tombe(_raison: String) -> void:
	if phase == Phase.PASSAGE:
		chutes += 1
		_carte.queue_redraw()


## Le premier tour vaut l'essentiel : en ajouter rapporte peu.
static func _dur(f: Dictionary) -> float:
	var n := absf(roundf(f.flips))
	var demis := absf(roundf(float(f.vrilles) / 180.0))
	var d := 30.0 * minf(n, 1.0) + 10.0 * maxf(n - 1.0, 0.0) + 10.0 * minf(demis, 2.0) + 4.0 * maxf(demis - 2.0, 0.0)
	if f.get("desaxe", false) and n > 0.0 and demis > 0.0:
		d *= 1.15
	return d + (8.0 if f.get("grab", "") else 0.0) + 2.0


## Les trois notes sur 100 d'un passage : bien poser une figure simple vaut mieux que mal finir un tour de plus.
## `sauts` : nombre de tremplins de la ligne.
static func juger(l: Array[Dictionary], nb_chutes: int, sauts: int) -> Array[int]:
	var out: Array[int] = [0, 0, 0]
	if l.is_empty():
		return out
	var dur := 0.0
	var haut := 0.0
	var propre := 0.0
	var style := 0.0
	var noms := {}
	for f in l:
		dur += float(f.dur) * (REDITE if f.redite else 1.0)
		haut += clampf(float(f.hauteur) / 2.2, 0.0, 1.0)
		propre += clampf(f.proprete, 0.0, 1.0)
		style += 1.0 if f.get("grab", "") or f.get("desaxe", false) else 0.0
		if float(f.dur) > 5.0:
			noms[f.nom] = true
	var n := float(l.size())
	var tous := minf(n / maxf(sauts, 1.0), 1.0)
	var garde := pow(CHUTE, nb_chutes)
	out[0] = roundi(100.0 * (1.0 - exp(-dur / 60.0)) * garde)
	out[1] = roundi((45.0 * haut / n * (1.0 if noms.size() > 0 else 0.35) + 25.0 * style / n + 10.0 * minf(noms.size(), 3.0)) * lerpf(0.5, 1.0, tous) * garde)
	out[2] = roundi(100.0 * propre / n * tous * clampf(dur / 30.0, 0.0, 1.0) * garde)
	return out


func _juger() -> void:
	var sauts := (main.world.parc.sites()[0].modules as Array).filter(func(m: Dictionary) -> bool: return m.genre == "tremplin").size()
	notes = juger(figures, chutes, sauts)
	var total := roundi((notes[0] + notes[1] + 2 * notes[2]) / 4.0)
	totaux.append(total)
	phase = Phase.NOTES
	_compte = NOTES
	stade.acclamer(total / 100.0)
	stade.ecran("Passage %d" % (passage + 1), str(total), ["sur 100"])
	Sfx.play("chime" if total > 0 else "click")


func _suite() -> void:
	passage += 1
	if passage >= PASSAGES:
		_finir()
	elif _rivaux.size() >= passage * 2:
		_rival = (passage - 1) * 2
		_inviter()
	else:
		_partir()


func _finir() -> void:
	phase = Phase.FINI
	var v := float(totaux.max())
	var tableau := main.courses.classement(e, v)
	var medaille := 0
	for l in tableau:
		if l.moi and v > 0.0:
			medaille = maxi(4 - int(l.place), 0)
	var vieux := main.courses.meilleur(e)
	var record := vieux.is_empty() or v > float(vieux.valeur)
	Save.items(main.world.station.id, "epreuves")[e.id] = {"valeur": v if record else vieux.valeur,
		"medaille": maxi(medaille, int(vieux.get("medaille", 0))), "essais": int(vieux.get("essais", 0)) + 1}
	Identites.noter(tableau)
	Save.store()
	var detail := []
	for i in totaux.size():
		detail.append(["Passage %d" % (i + 1), totaux[i], 100])
	fini.emit({"epreuve": e, "valeur": v, "medaille": medaille, "record": record, "avant": vieux.get("valeur", v), "manquees": 0,
		"tableau": tableau, "detail": detail})


# ---------------------------------------------------------------- rivaux

## Un rival passe sur le plus gros tremplin : même glisse, même physique que le joueur.
func _inviter() -> void:
	_congedier()
	phase = Phase.RIVAUX
	_pose = 0.0
	for x: Dictionary in main.world.parc.sites()[0].modules:
		if x.genre == "tremplin":
			_saut = x
	var qui := _rivaux[_rival]
	_skieur = Skier.new()
	_skieur.station = main.world.station
	_skieur.snow = main.world.snow
	_skieur.solids = main.world.solids
	_skieur.props = main.world.props
	_skieur.parc = main.world.parc
	var cap: Vector2 = _saut.cap
	var o: Vector2 = _saut.o - cap * 12.0
	_skieur.place(o.x, o.y, Vector3(cap.x, 0.0, cap.y))
	_skieur.vel = Vector3(cap.x, 0.0, cap.y) * sqrt(pow(float(_saut.allure), 2.0) + 12.0 * float(_saut.haut))
	_corps = SkierModel.new(true)
	add_child(_corps)
	_habiller(str(qui.pays))
	var r := Vector2(-cap.y, cap.x)
	var milieu: Vector2 = _saut.o + cap * (float(_saut.levre) + float(_saut.portee) * 0.55)
	var cote := milieu + r * 11.0
	if main.world.solids.blocks(main.world.station.ground(cote.x, cote.y), 2.0) or not main.world.station.solids_near(cote.x, cote.y).is_empty():
		cote = milieu - r * 11.0
	_vue = main.world.station.ground(cote.x, cote.y) + Vector3(0.0, 2.6, 0.0)
	_regard = _skieur.pos + Vector3.UP
	main._flash(0.3)
	stade.ecran(qui.nom, "", ["Dossard %d" % int(qui.dossard)])
	_carte.queue_redraw()


func _habiller(pays: String) -> void:
	var c := str(Identites.TEINTES.get(pays, "2f7ec2 f0f0f0")).split(" ")
	_corps.wear({"veste": "arcteryx_sabre", "pantalon": "arcteryx_sabre_pant_noir", "casque": "atomic_four"})
	SkierGear.veste(_corps._mat("VesteSobre"), {"couleurs": [c[0], c[1], c[0]], "coupe": 0})
	SkierGear.colorie(_corps._mat("CasqueLisse"), {"casque": c[1], "decor": c[0]})


func _montrer(delta: float) -> void:
	var volait := _skieur.airborne
	_skieur.step(delta, _repos)
	_corps.pose_from(_skieur, _repos, delta)
	var fig: Array = FIGURES[_rival]
	var passe := (Vector2(_skieur.pos.x, _skieur.pos.z) - (_saut.o as Vector2)).dot(_saut.cap) > float(_saut.levre)
	if _skieur.airborne and passe and _pose == 0.0:
		var k := smoothstep(0.06, 0.9, _skieur.air_time / float(_saut.air))
		_corps.montrer_figure(fig[0] * k, fig[1] * k, fig[2] if k > 0.25 and k < 0.8 else "")
	if volait and not _skieur.airborne and passe and _pose == 0.0:
		stade.acclamer(0.6)
		stade.ecran(_rivaux[_rival].nom, str(int(_rivaux[_rival].v)), ["sur 100"])
		_pose = delta
		_carte.queue_redraw()
	elif _pose > 0.0:
		_pose += delta
	_regard = _regard.lerp(_skieur.pos + Vector3.UP, 1.0 - exp(-9.0 * delta))
	main.cam.fov = 46.0                    # la caméra du joueur reprend le sien au retour
	main.cam.global_transform = Transform3D(Basis.IDENTITY, _vue).looking_at(_regard)
	if _passer():
		_congedier()
		_partir()
	elif _pose > 1.8 or _skieur.speed() < 0.3:
		_rival += 1
		if _rival < passage * 2:
			_inviter()
		else:
			_congedier()
			_partir()


func _congedier() -> void:
	if _corps:
		_corps.queue_free()
		_corps = null
	_skieur = null


# ---------------------------------------------------------------- affichage

class Affiche extends Control:
	var c: Concours

	func _init(concours: Concours) -> void:
		c = concours
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _plaque(r: Rect2) -> void:
		draw_style_box(UiKit.flat(UiKit.PLATE), r)

	## Une ligne centrée dans `large` ; `taille` baisse si elle déborde.
	func _mot(t: String, at: Vector2, large: float, taille: int, gras := 600, coul := UiKit.SNOW) -> void:
		var f := UiKit.font(gras)
		while taille > 14 and f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, taille).x > large:
			taille -= 1
		draw_string(f, at, t, HORIZONTAL_ALIGNMENT_CENTER, large, taille, coul)

	func _draw() -> void:
		var m := size.x * 0.5
		var titre := "Passage %d sur %d" % [c.passage + 1, PASSAGES]
		match c.phase:
			Phase.ATTENTE:
				_plaque(Rect2(m - 210, 90, 420, 160))
				_mot(titre, Vector2(m - 210, 132), 420, UiKit.T_STRONG, 700)
				_mot(str(maxi(ceili(c._compte), 1)), Vector2(m - 210, 226), 420, UiKit.T_SPEED, 800, UiKit.HERE)
			Phase.PASSAGE:
				_plaque(Rect2(m - 190, 28, 380, 58.0 + 34.0 * (c.figures.size() + int(c.chutes > 0))))
				_mot(titre, Vector2(m - 180, 66), 360, UiKit.T_BODY, 700)
				var y := 100.0
				for f in c.figures:
					_mot(f.nom, Vector2(m - 180, y), 360, UiKit.T_BODY, 600, UiKit.SNOW_SOFT if f.redite else UiKit.SNOW)
					y += 34.0
				if c.chutes > 0:
					_mot("Chute", Vector2(m - 180, y), 360, UiKit.T_BODY, 700, UiKit.HERE)
			Phase.NOTES:
				_juges(m, titre)
			Phase.RIVAUX:
				var q := c._rivaux[c._rival]
				var haut := size.y - 210.0
				_plaque(Rect2(m - 300, haut, 600, 110))
				Drapeaux.peindre(self, q.pays, Vector2(m - 276, haut + 20), 30.0)
				_mot(q.nom, Vector2(m - 210, haut + 46), 360, UiKit.T_STRONG, 700)
				if c._pose > 0.0:
					_mot(str(int(q.v)), Vector2(m + 180, haut + 56), 100, UiKit.T_TITLE, 800, UiKit.HERE)
				_mot("%s : passer" % UiKit.key_name("jump", c.main._pad), Vector2(m - 210, haut + 88), 360, UiKit.T_SMALL, 600, UiKit.SNOW_SOFT)

	func _juges(m: float, titre: String) -> void:
		var t := NOTES - c._compte
		var haut := size.y * 0.5 - 200.0
		_plaque(Rect2(m - 390, haut, 780, 400))
		_mot(titre, Vector2(m - 350, haut + 48), 700, UiKit.T_STRONG, 700)
		for i in 3:
			var r := Rect2(m - 350 + 240 * i, haut + 74, 220, 146)
			draw_rect(r, UiKit.WELL)
			_mot("Juge %d" % (i + 1), r.position + Vector2(0, 30), 220, UiKit.T_SMALL, 600, UiKit.SNOW_SOFT)
			if t > 0.35 + 0.45 * i:
				_mot(str(c.notes[i]), r.position + Vector2(0, 94), 220, UiKit.T_SCREEN, 800)
			_mot(JUGES[i], r.position + Vector2(8, 130), 204, UiKit.T_SMALL)
		if t > 1.75:
			_mot("%d sur 100" % c.totaux[-1], Vector2(m - 350, haut + 284), 700, UiKit.T_TITLE, 800, UiKit.HERE)
			var mot := "Aucune figure lancée d'un tremplin." if c.figures.is_empty() else ", ".join(c.figures.map(func(f: Dictionary) -> String: return f.nom))
			if c.chutes > 0:
				mot = "Une chute coûte plus de la moitié de la note."
			_mot(mot, Vector2(m - 350, haut + 324), 700, UiKit.T_SMALL)
		_mot("Meilleure note : %d.   %s : continuer" % [c.totaux.max(), UiKit.key_name("jump", c.main._pad)], Vector2(m - 350, haut + 372), 700, UiKit.T_SMALL, 600, UiKit.SNOW_SOFT)
