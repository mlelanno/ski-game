class_name Concours
extends Node3D
## Concours du snowpark, trois passages et trois juges. Slopestyle : toute la ligne, la meilleure note compte.
## Big air : un seul gros saut, on additionne les deux meilleurs ; refaire la même figure rapporte moins.
## Au dernier passage on s'élance dans l'ordre inverse du classement provisoire.
## Seules les figures lancées d'un tremplin ou du half-pipe sont notées : sauter sur place vaut zéro.
## Courses l'ouvre (lancer), lui passe la main à chaque image (retient, suivre) et reçoit `fini`.

signal fini(resultat: Dictionary)

enum Phase { ATTENTE, PASSAGE, NOTES, RIVAUX, FINI }

const PASSAGES := 3
const DECOMPTE := 3.0
const NOTES := 4.5
const LIMITE := 75.0               ## durée maximale d'un passage (s)
const CHUTE := 0.45                ## une chute garde moins de la moitié de la note
const REDITE := 0.15               ## une figure déjà faite dans le passage
const REPETE := 0.4                ## big air : une figure déjà posée à un saut précédent, même avec un autre grab
const NOTES_BIG := [0.85, 0.85, 1.0]   ## big air : rivaux abaissés en facile et en normal, deux figures propres suffisent
const ELAN := 12.0                 ## big air : départ lancé, à cette distance du tremplin (m)
const JUGES := ["Difficulté", "Hauteur et style", "Propreté (double)"]
## Ce que montrent les rivaux, de la meilleure note à la plus basse : flips, vrille en degrés, grab.
## Rien que le joueur ne puisse poser lui-même sur le même tremplin.
const FIGURES := [[1.0, 360.0, "a"], [1.0, 360.0, ""], [1.0, 0.0, "b"], [0.0, 360.0, "a"]]

var main: Main
var e: Dictionary
var phase := Phase.ATTENTE
var passage := 0
var totaux: Array[int] = []
var notes: Array[int] = []         ## les trois juges, passage en cours
var figures: Array[Dictionary] = []
var chutes := 0
var big := false                   ## big air
var repete := false                ## big air : la figure notée avait déjà été posée
var _posees: Array[String] = []    ## big air : la figure de chaque saut réussi, "" sinon
var _calme := 0.0                  ## big air : temps depuis la réception
var stade: Stade
var _temps := 0.0
var _compte := 0.0
var _elan := -9.0                  ## dernier instant passé sur une lèvre
var _immobile := 0.0
var _rivaux: Array[Dictionary] = []    ## tous, chacun avec ses trois `passages`
var _file: Array[Dictionary] = []      ## ceux que l'on va voir
var _rival := 0
var _skieur: Skier
var _corps: SkierModel
var _repos := Skier.Controls.new()
var _touches := Skier.Controls.new()   ## celles du rival
var _vol := 0.0                    ## durée du vol des rivaux (s)
var _saut := {}
var _vite := 0.0                   ## élan donné au départ du big air et des rivaux (m/s)
var _pose := 0.0                   ## temps écoulé depuis la réception du rival
var _vue := Vector3.ZERO
var _regard := Vector3.ZERO
var _toile := CanvasLayer.new()
var _carte: Affiche


func _init(m: Main, epreuve_: Dictionary) -> void:
	main = m
	e = epreuve_


## L'épreuve de la station, vide si elle n'a pas de parc.
static func epreuve(m: Main, format := "slopestyle") -> Dictionary:
	var l := m.world.parc.sites()
	if l.is_empty():
		return {}
	var s := l[0]
	var haut := m.world.station.height_at(s.depart.x, s.depart.y)
	return {"genre": "sauts", "format": format, "lieu": s.nom, "niveau": s.niveau, "ligne": s.ligne, "depart": s.depart, "cap": s.cap, "arrivee": s.arrivee,
		"portes": [{"p": s.arrivee, "dir": s.cap, "demi": 22.0}], "long": s.long, "chute": haut - s.arrivee.y, "vite": 12.0, "seuils": [88, 81, 74]}


func commencer() -> void:
	big = e.get("format", "") == "big_air"
	main.skier.connect("figure", noter)
	main.skier.crashed.connect(_tombe)
	stade = Stade.monter(main, e.depart, e.cap, e.arrivee, e.titre, "sauts", [], e.cap, 0.0, _degager())
	_toile.layer = 2
	add_child(_toile)
	_carte = Affiche.new(self)
	_toile.add_child(_carte)
	for x: Dictionary in main.world.parc.sites()[0].modules:
		if x.genre == "tremplin":
			_saut = x                          # le plus gros : celui des rivaux et du big air
	_regler()
	_tirer()
	_partir()


## Ce que le stade laisse libre : la ligne, de l'élan au freinage, et tous les modules du parc.
func _degager() -> Array:
	var bas := Vector2(e.arrivee.x, e.arrivee.z)
	var out: Array = []
	for x: float in [-5.0, 0.0, 5.0]:
		var c: Vector2 = (e.cap as Vector2).orthogonal() * x
		out.append(PackedVector2Array([e.depart - e.cap * 5.0 + c, bas + e.cap * 26.0 + c]))
	for m: Dictionary in main.world.parc.sites()[0].modules:
		var n := ceili(float(m.demi) / 2.0)
		for i in range(-n, n + 1):
			var c: Vector2 = (m.cap as Vector2).orthogonal() * (float(m.demi) * i / n)
			out.append(PackedVector2Array([m.o + c, m.o + m.cap * float(m.long) + c]))
	return out


func arreter() -> void:
	if main.skier.is_connected("figure", noter):
		main.skier.disconnect("figure", noter)
		main.skier.crashed.disconnect(_tombe)
	_congedier()
	if stade:
		stade.demonter()
		stade = null


# ---------------------------------------------------------------- classement

## Les trois passages de chaque rival. Leur total retombe sur le niveau voulu par Courses ;
## les autres passages sont moins bons, parfois une chute.
func _tirer() -> void:
	var h := RandomNumberGenerator.new()
	h.seed = hash(str(e.get("id", "")) + str(e.get("format", "")))
	for a: Dictionary in e.get("adversaires", []):
		var v := roundi(float(a.get("reel", a.v)) * (NOTES_BIG[Courses.niveau()] if big else 1.0))
		var l: Array[int] = [v]
		if big:
			var d := h.randi_range(0, mini(5, 100 - v))
			l = [v + d, v - d]
		else:
			l.append(v - h.randi_range(3, 14))
		l.append(mini(h.randi_range(12, 30), l[1]) if h.randf() < 0.4 else l[1] - h.randi_range(2, 12))
		var k := h.randi_range(0, 2)
		var tout: Array[int] = []
		for i in 3:
			tout.append(clampi(l[(k + i) % 3], 0, 100))
		_rivaux.append({"id": a.id, "nom": a.nom, "pays": a.pays, "dossard": a.dossard, "passages": tout, "moi": false})


## Ce que valent ces passages : le meilleur, ou la somme des deux meilleurs.
func total(l: Array) -> int:
	var t := _trie(l)
	return 0 if t.is_empty() else int(t[0]) + (int(t[1]) if big and t.size() > 1 else 0)


static func _trie(l: Array) -> Array:
	var t := l.duplicate()
	t.sort()
	t.reverse()
	return t


## Classement après `faits` passages des rivaux et tous ceux du joueur. À égalité, la meilleure note suivante départage.
func classer(faits: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var j := Identites.joueur()
	for x: Dictionary in _rivaux + [{"id": "", "nom": j.nom, "pays": j.pays, "dossard": j.dossard, "passages": totaux, "moi": true}]:
		var l: Dictionary = x.duplicate()
		l.passages = (x.passages as Array).slice(0, PASSAGES if x.moi else faits)
		l.v = float(total(l.passages))
		out.append(l)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.v != b.v:
			return a.v > b.v
		var ta := _trie(a.passages)
		var tb := _trie(b.passages)
		for i in mini(ta.size(), tb.size()):
			if ta[i] != tb[i]:
				return ta[i] > tb[i]
		return a.moi and not b.moi)
	for i in out.size():
		out[i].place = i + 1
		out[i].ecart = float(out[0].v) - float(out[i].v)
		out[i].abandon = false
	return out


## Les rivaux partis avant le joueur à ce passage : tous, sauf au dernier où les mieux classés passent après lui.
func _devant() -> Array[Dictionary]:
	if passage < PASSAGES - 1:
		return _rivaux
	var out: Array[Dictionary] = []
	var garde := totaux
	totaux = totaux.slice(0, PASSAGES - 1)
	var l := classer(PASSAGES - 1)
	totaux = garde
	l.reverse()
	for x in l:
		if x.moi:
			break
		for q in _rivaux:
			if q.id == x.id and q.nom == x.nom:
				out.append(q)
	return out


## La phrase du départ : la note qu'il faut pour prendre la tête.
func _but() -> String:
	var partis := _devant()
	var tete := 0
	for q in _rivaux:
		tete = maxi(tete, total(q.passages.slice(0, passage + int(q in partis))))
	if tete < total(totaux):
		return Langue.t("Tu es en tête")
	for n in range(1, 101):
		if total(totaux + [n]) > tete:
			return Langue.t("Pour prendre la tête : %d", n)
	return Langue.t("À battre : %d", tete)


## Touche recommencer pendant les notes : la manche se refait, une fois par concours, sauf au niveau le plus dur.
func peut_refaire() -> bool:
	return phase == Phase.NOTES and not e.get("reprise_prise", false) and Courses.niveau() < 2


func refaire() -> bool:
	if not peut_refaire():
		return false
	e.reprise_prise = true
	totaux.pop_back()
	_posees.pop_back()
	_partir()
	return true


# ---------------------------------------------------------------- passages

func _partir() -> void:
	phase = Phase.ATTENTE
	_compte = DECOMPTE
	_temps = 0.0
	_elan = -9.0
	_immobile = 0.0
	_calme = 0.0
	repete = false
	chutes = 0
	notes.clear()
	figures.clear()
	main.world.tracks.cut()
	var o: Vector2 = _saut.o - _saut.cap * ELAN if big else e.depart
	main.skier.place(o.x, o.y, Vector3(e.cap.x, 0.0, e.cap.y))
	main.model.pose_from(main.skier, _repos, 1.0)
	main.cam.snap(main.skier.pos, main.skier.yaw)
	main._flash(0.4)
	stade.fermer()
	stade.ecran(Langue.t("Passage %d sur %d", [passage + 1, PASSAGES]), "", [_but()])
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
			if big:
				main.skier.vel = _lance()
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


## L'élan qui fait retomber, appel compris, là où la réception est taillée : quelques essais, calculés d'un coup.
func _regler() -> void:
	var allure := float(_saut.allure)
	_vite = sqrt(allure * allure + 12.0 * float(_saut.haut))
	for n in 5:
		var s := _elancer()
		_vol = 0.0
		for i in 600:
			_avancer(s, 1.0 / 60.0)
			if s.airborne:
				_vol = s.air_time
			elif _passe(s) > 2.0:
				break
		_vite += allure * (sqrt(float(_saut.portee) / maxf(_passe(s), float(_saut.portee) * 0.25)) - 1.0)


## Dans la pente : à plat, on s'envolerait avant le tremplin.
func _lance() -> Vector3:
	var bas: Vector2 = _saut.o
	var haut: Vector2 = bas - _saut.cap * ELAN
	var pente := main.world.station.ground(bas.x, bas.y) - main.world.station.ground(haut.x, haut.y)
	return pente.normalized() * _vite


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
	var passe: bool = loin - (_saut.o - e.depart).dot(e.cap) > float(_saut.levre)
	_calme = _calme + delta if passe and not s.airborne and s.fall_timer <= 0.0 else 0.0
	if main.dead():
		chutes = maxi(chutes, 1)
		_juger()
	elif (big and _calme > 1.3) or (loin > float(e.long) and not s.airborne and s.fall_timer <= 0.0) or _temps > LIMITE or _immobile > 6.0:
		_juger()


## Une figure vient de finir. Elle ne compte que si elle partait d'une lèvre du parc.
func noter(f: Dictionary) -> void:
	if f.has("butter") or phase != Phase.PASSAGE or absf(_temps - float(f.air) - _elan) > 0.4 or float(f.distance) < Figures.SUR_PLACE:
		return
	f = f.duplicate()
	f.dur = _dur(f)
	f.redite = figures.any(func(x: Dictionary) -> bool: return x.nom == f.nom and x.reussie)
	figures.append(f)
	if f.reussie:
		stade.acclamer(clampf(float(f.dur) / 60.0, 0.15, 1.0))
		stade.ecran(Langue.t("Passage %d", passage + 1), Langue.t(f.nom), [Langue.t("%.1f m de haut", float(f.hauteur))])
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
	sauts = maxi(sauts, 1)
	var tous := minf(n / sauts, 1.0)
	var garde := pow(CHUTE, nb_chutes)
	out[0] = roundi(100.0 * (1.0 - exp(-dur / (18.0 * sauts + 6.0))) * garde)
	out[1] = roundi((45.0 * haut / n * (1.0 if noms.size() > 0 else 0.35) + 25.0 * style / n + 30.0 * minf(float(noms.size()) / mini(sauts, 3), 1.0)) * lerpf(0.5, 1.0, tous) * garde)
	out[2] = roundi(100.0 * propre / n * tous * clampf(dur / (10.0 * sauts), 0.0, 1.0) * garde)
	return out


func _juger() -> void:
	var sauts := 1 if big else (main.world.parc.sites()[0].modules as Array).filter(func(m: Dictionary) -> bool: return m.genre == "tremplin").size()
	notes = juger(figures, chutes, sauts)
	var note := roundi((notes[0] + notes[1] + 2 * notes[2]) / 4.0)
	var posee := ""
	for f in figures:
		if f.reussie and chutes == 0 and float(f.dur) > 5.0:
			posee = Figures.nom(f.merged({"grab": ""}, true))
	repete = big and posee != "" and posee in _posees
	if repete:
		note = roundi(note * REPETE)
	_posees.append(posee)
	totaux.append(note)
	phase = Phase.NOTES
	_compte = NOTES
	stade.acclamer(note / 100.0)
	stade.ecran(Langue.t("Passage %d", passage + 1), str(note), [Langue.t("sur 100")])
	Sfx.play("chime" if note > 0 else "click")


## Entre deux passages, deux rivaux ; après le dernier, le meilleur de ceux qui s'élancent après le joueur.
func _suite() -> void:
	passage += 1
	_file.clear()
	_rival = 0
	if passage < PASSAGES:
		var l := _devant().duplicate()
		var p := passage
		l.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.passages[p] > b.passages[p])
		_file.assign(l.slice(0, 2))
		_file.reverse()
	else:
		var partis := _devant()
		for x in _rivaux:
			if not x in partis and (_file.is_empty() or x.passages[-1] > _file[0].passages[-1]):
				_file = [x]
	_file.assign(_file.filter(func(x: Dictionary) -> bool: return _note(x) > 35))      # les chutes restent au tableau
	if _file.is_empty():
		_reprendre()
	else:
		_inviter()


func _note(x: Dictionary) -> int:
	return x.passages[mini(passage, PASSAGES - 1)]


func _finir() -> void:
	phase = Phase.FINI
	var v := float(total(totaux))
	var tableau := classer(PASSAGES)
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
		detail.append([Langue.t("Passage %d", i + 1), totaux[i], 100])
	fini.emit({"epreuve": e, "valeur": v, "medaille": medaille, "record": record, "avant": vieux.get("valeur", v), "manquees": 0,
		"tableau": tableau, "detail": detail, "format": e.get("format", "slopestyle"), "sur": 200 if big else 100})


# ---------------------------------------------------------------- rivaux

## Un rival passe sur le plus gros tremplin : même glisse, même physique que le joueur.
func _inviter() -> void:
	_congedier()
	phase = Phase.RIVAUX
	_pose = 0.0
	var qui := _file[_rival]
	_skieur = _elancer()
	var cap: Vector2 = _saut.cap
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
	stade.ecran(qui.nom, "", [Langue.t("Dossard %d", int(qui.dossard))])
	_carte.queue_redraw()


func _elancer() -> Skier:
	var s := Skier.new()
	s.station = main.world.station
	s.snow = main.world.snow
	s.solids = main.world.solids
	s.props = main.world.props
	s.parc = main.world.parc
	var cap: Vector2 = _saut.cap
	var o: Vector2 = _saut.o - cap * ELAN
	s.place(o.x, o.y, Vector3(cap.x, 0.0, cap.y))
	s.vel = _lance()
	return s


## Le rival appuie sur saut avant la lèvre, comme le joueur.
func _avancer(s: Skier, delta: float) -> void:
	var d := _passe(s)
	_touches.jump_held = d > -4.0 and not (s.airborne and d > 0.0)
	s.step(delta, _touches)


## Mètres parcourus depuis la lèvre du gros tremplin.
func _passe(s: Skier) -> float:
	return (Vector2(s.pos.x, s.pos.z) - (_saut.o as Vector2)).dot(_saut.cap) - float(_saut.levre)


func _habiller(pays: String) -> void:
	var c := str(Identites.TEINTES.get(pays, "2f7ec2 f0f0f0")).split(" ")
	_corps.wear({"veste": "arcteryx_sabre", "pantalon": "arcteryx_sabre_pant_noir", "casque": "atomic_four"})
	SkierGear.veste(_corps._mat("VesteSobre"), {"couleurs": [c[0], c[1], c[0]], "coupe": 0})
	SkierGear.colorie(_corps._mat("CasqueLisse"), {"casque": c[1], "decor": c[0]})


func _montrer(delta: float) -> void:
	var volait := _skieur.airborne
	_avancer(_skieur, delta)
	_corps.pose_from(_skieur, _touches, delta)
	var fig: Array = FIGURES[clampi((95 - _note(_file[_rival])) / 8, 0, 3)]
	var passe := _passe(_skieur) > 0.0
	if _skieur.airborne and passe and _pose == 0.0:
		var k := smoothstep(0.06, 0.9, _skieur.air_time / _vol)
		_corps.montrer_figure(fig[0] * k, fig[1] * k, fig[2] if k > 0.25 and k < 0.8 else "")
	if volait and not _skieur.airborne and passe and _pose == 0.0:
		stade.acclamer(0.6)
		stade.ecran(_file[_rival].nom, str(_note(_file[_rival])), [Langue.t("sur 100")])
		_pose = delta
		_carte.queue_redraw()
	elif _pose > 0.0:
		_pose += delta
	_regard = _regard.lerp(_skieur.pos + Vector3.UP, 1.0 - exp(-9.0 * delta))
	main.cam.fov = 46.0                    # la caméra du joueur reprend le sien au retour
	main.cam.global_transform = Transform3D(Basis.IDENTITY, _vue).looking_at(_regard)
	if _passer():
		_reprendre()
	elif _pose > 1.5 or _skieur.speed() < 0.3:
		_rival += 1
		if _rival < _file.size():
			_inviter()
		else:
			_reprendre()


func _reprendre() -> void:
	_congedier()
	if passage < PASSAGES:
		_partir()
	else:
		_finir()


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
		t = Langue.t(t)
		var f := UiKit.font(gras)
		while taille > 14 and f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, taille).x > large:
			taille -= 1
		draw_string(f, at, t, HORIZONTAL_ALIGNMENT_CENTER, large, taille, coul)

	func _draw() -> void:
		var m := size.x * 0.5
		var titre := Langue.t("Passage %d sur %d", [mini(c.passage + 1, PASSAGES), PASSAGES])
		var posees := c.figures.filter(func(f: Dictionary) -> bool: return f.reussie)
		match c.phase:
			Phase.ATTENTE:
				_plaque(Rect2(m - 210, 90, 420, 196))
				_mot(titre, Vector2(m - 210, 132), 420, UiKit.T_STRONG, 700)
				_mot(str(maxi(ceili(c._compte), 1)), Vector2(m - 210, 226), 420, UiKit.T_SPEED, 800, UiKit.HERE)
				_mot(c._but(), Vector2(m - 200, 264), 400, UiKit.T_BODY, 700)
			Phase.PASSAGE:
				_plaque(Rect2(m - 190, 28, 380, 58.0 + 34.0 * (posees.size() + int(c.chutes > 0))))
				_mot(titre, Vector2(m - 180, 66), 360, UiKit.T_BODY, 700)
				var y := 100.0
				for f: Dictionary in posees:
					_mot(f.nom, Vector2(m - 180, y), 360, UiKit.T_BODY, 600, UiKit.SNOW_SOFT if f.redite else UiKit.SNOW)
					y += 34.0
				if c.chutes > 0:
					_mot("Chute", Vector2(m - 180, y), 360, UiKit.T_BODY, 700, UiKit.HERE)
			Phase.NOTES:
				_juges(m, titre)
			Phase.RIVAUX:
				var q := c._file[c._rival]
				var haut := size.y - 250.0
				_plaque(Rect2(m - 300, haut, 600, 110))
				Drapeaux.peindre(self, q.pays, Vector2(m - 276, haut + 20), 30.0)
				_mot(q.nom, Vector2(m - 210, haut + 46), 360, UiKit.T_STRONG, 700)
				if c._pose > 0.0:
					_mot(str(c._note(q)), Vector2(m + 180, haut + 56), 100, UiKit.T_TITLE, 800, UiKit.HERE)
				_mot(Langue.t("%s : passer", UiKit.key_name("jump", c.main._pad)), Vector2(m - 210, haut + 88), 360, UiKit.T_SMALL, 600, UiKit.SNOW_SOFT)

	func _juges(m: float, titre: String) -> void:
		var t := NOTES - c._compte
		var haut := size.y * 0.5 - 200.0
		_plaque(Rect2(m - 390, haut, 780, 400))
		_mot(titre, Vector2(m - 350, haut + 48), 700, UiKit.T_STRONG, 700)
		for i in 3:
			var r := Rect2(m - 350 + 240 * i, haut + 74, 220, 146)
			draw_rect(r, UiKit.WELL)
			_mot(Langue.t("Juge %d", i + 1), r.position + Vector2(0, 30), 220, UiKit.T_SMALL, 600, UiKit.SNOW_SOFT)
			if t > 0.2 + 0.25 * i:
				_mot(str(c.notes[i]), r.position + Vector2(0, 94), 220, UiKit.T_SCREEN, 800)
			_mot(JUGES[i], r.position + Vector2(8, 130), 204, UiKit.T_SMALL)
		if t > 0.95:
			_mot(Langue.t("%d sur 100", c.totaux[-1]), Vector2(m - 350, haut + 284), 700, UiKit.T_TITLE, 800, UiKit.HERE)
			var mot := "Aucune figure lancée d'un tremplin." if c.figures.is_empty() else ", ".join(c.figures.map(func(f: Dictionary) -> String: return Langue.t(f.nom)))
			if c.chutes > 0:
				mot = "Une chute coûte plus de la moitié de la note."
			elif c.repete:
				mot = "Figure déjà posée : la note baisse de 60 %. Varie pour gagner plus."
			_mot(mot, Vector2(m - 350, haut + 324), 700, UiKit.T_SMALL)
		var bilan := Langue.t("Deux meilleurs sauts : %d sur 200", c.total(c.totaux)) if c.big else Langue.t("Meilleure note : %d", c.total(c.totaux))
		_mot(bilan, Vector2(m - 350, haut + 352), 700, UiKit.T_SMALL, 700)
		var touches := Langue.t("%s : continuer", UiKit.key_name("jump", c.main._pad))
		if c.peut_refaire():
			touches += "     " + Langue.t("%s : refaire cette manche (une seule fois)", UiKit.key_name("respawn", c.main._pad))
		_mot(touches, Vector2(m - 350, haut + 382), 700, UiKit.T_SMALL, 600, UiKit.SNOW_SOFT)
