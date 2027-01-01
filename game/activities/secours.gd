class_name Secours
extends Node3D
## Panneau du risque, parc d'entraînement et recherche au DVA (signal, sonde, pelle).
## Le temps de recherche compte quatre fois plus vite que la montre. Sources : docs/credits/v31_avalanche.md.

signal annonce(titre: String, texte: String, couleur: Color)
signal sauve(exercice: bool, minutes: float)

enum Etape { REPOS, SIGNAL, PELLE, FIN }

const PORTEE := 50.0           ## portée d'un DVA courant (m)
const TEMPS := 4.0
const BUT := 10.0              ## minutes : 91 % de survie jusque-là
const RELAIS := 20.0
const TOUCHE := 0.7            ## la sonde bute sur la victime à moins de (m)
const PELLETER := 7.0          ## secondes de pelle

var avalanche := Avalanche.new()
var ecran := Dva.new()
var etape := Etape.REPOS
var exercice := false
var minutes := 0.0
var victime := Vector2.ZERO
var parc := Vector2.INF
var rayon := 22.0              ## du parc ; 14 m là où la place manque
var chance_victime := 0.5      ## les tests l'imposent
var _station: StationData
var _sky: SkyCycle
var _corps: Node3D
var _sonde: Node3D
var _axe := 0.0                ## orientation de l'émetteur enfoui
var _pelle := 0.0
var _creuse := 0
var _sonde_t := 0.0
var _bip := 0.0
var _debout := -1.0
var _cache := -1.0             ## ensevelissement du joueur
var _borne: Node3D
var _depart: Node3D
var _chiffre: Label3D
var _nom: Label3D
var _pentes: Label3D
var _bande: MeshInstance3D
var _drapeau: MeshInstance3D
var _vu := -1
var _tick := 0.0


func setup(data: StationData, cycle: SkyCycle, murs: Solids) -> void:
	_station = data
	_sky = cycle
	add_child(avalanche)
	add_child(ecran)
	avalanche.setup(data, cycle)
	avalanche.annonce.connect(func(a: String, b: String, c: Color) -> void: annonce.emit(a, b, c))
	avalanche.enseveli.connect(func() -> void: _cache = 0.0)
	avalanche.finie.connect(_apres)
	_pose_panneau(murs)
	_pose_parc(murs)


func update(delta: float, s: Skier, monte: bool) -> void:
	avalanche.update(delta, s, monte)
	_tick -= delta
	if _tick <= 0.0:
		_tick = 4.0
		_actualise(s)
	if _cache >= 0.0:
		_sous_la_neige(delta, s)
		return
	var ici := Vector2(s.pos.x, s.pos.z)
	if etape == Etape.REPOS:
		if avalanche.sac_pret(s) and not monte:
			ecran.invite("airbag", "Sac airbag")
		elif not monte and parc != Vector2.INF and not avalanche.active and s.engin == null and _depart.position.distance_squared_to(s.pos) < 36.0 and s.speed() < 3.0:
			ecran.invite("interact", "Exercice de recherche au DVA")
			if Input.is_action_just_pressed("interact"):
				_exercice(s)
		else:
			ecran.invite("", "")
		return
	if etape == Etape.FIN:
		ecran.invite("", "")
		if _debout >= 0.0:
			_releve(delta)
		if is_instance_valid(_corps) and ici.distance_to(victime) > 120.0:
			_range()
		return
	_cherche(delta, s, ici, monte)


## Emporté, enseveli ou en pleine recherche : les autres messages attendent.
func occupe() -> bool:
	return avalanche.emporte or _cache >= 0.0 or etape in [Etape.SIGNAL, Etape.PELLE]


# ---------------------------------------------------------------- recherche

func _apres(depot: Array[Vector2], enseveli: bool) -> void:
	if enseveli or depot.size() < 12 or etape in [Etape.SIGNAL, Etape.PELLE] or avalanche.hasard.randf() > chance_victime:
		return
	_range()
	exercice = false
	_enfouit(depot)
	annonce.emit("Un skieur est enseveli", "Cherche-le au DVA. Moins de 10 minutes.", UiKit.ACCENT)


func _exercice(_s: Skier) -> void:
	_range()
	if not _parc_pret():
		_remue()
	exercice = true
	var pres: Array[Vector2] = []
	for q in avalanche.depot:
		if q.distance_to(parc) < rayon - 6.0:
			pres.append(q)
	_enfouit(pres)
	annonce.emit("Exercice DVA", "Un mannequin est enfoui dans la neige remuée. Moins de 10 minutes.", UiKit.ACCENT)


func _enfouit(points: Array[Vector2]) -> void:
	var h := avalanche.hasard
	victime = points[0]
	var mieux := 0.0
	for i in 12:                    # là où la neige est épaisse, mais pas toujours au plus profond
		var q := points[h.randi() % points.size()]
		var e := avalanche.epaisseur(q.x, q.y) * h.randf_range(0.7, 1.0)
		if e > mieux:
			mieux = e
			victime = q
	_axe = h.randf() * TAU
	minutes = 0.0
	_pelle = 0.0
	_creuse = 0
	_debout = -1.0
	etape = Etape.SIGNAL


## Ce que lit l'appareil : [distance, direction]. Le champ d'un émetteur est courbe : la flèche suit ses lignes.
func signal_dva(ici: Vector2, haut: float) -> Array:
	var r := victime - ici
	var d := maxf(r.length(), 0.01)
	var u := r / d
	var m := Vector2.from_angle(_axe)
	var champ := u * 3.0 * m.dot(u) - m
	if champ.dot(u) < 0.0:
		champ = -champ
	var vers := (champ.normalized() + u * 0.7).normalized()
	var affiche := d * pow(2.0 / sqrt(1.0 + 3.0 * pow(m.dot(u), 2.0)), 1.0 / 3.0) if d > 3.0 else d
	return [Vector2(affiche, haut).length(), vers]


func _cherche(delta: float, s: Skier, ici: Vector2, monte: bool) -> void:
	minutes += delta * TEMPS / 60.0
	var loin := ici.distance_to(victime)
	if minutes > RELAIS or loin > 160.0:
		annonce.emit("Recherche terminée", "Le mannequin reste sur place, reviens quand tu veux." if exercice else "Les secours prennent le relais.", UiKit.SNOW_SOFT)
		_range()
		return
	var profond := avalanche.epaisseur(victime.x, victime.y)
	var lu := signal_dva(ici, profond)
	var d: float = lu[0]
	if loin > PORTEE:
		ecran.montre(-1.0, 0.0, minutes)
	else:
		var f := s.forward()
		ecran.montre(d, Vector2(f.x, f.z).angle_to(lu[1]), minutes)
		_bip -= delta
		if _bip <= 0.0 and etape == Etape.SIGNAL:
			_bip = clampf(d / 28.0, 0.09, 1.3)
			Sfx.play("click", 0.35, lerpf(1.7, 1.1, clampf(d / PORTEE, 0.0, 1.0)))
	var a_l_arret := not monte and s.engin == null and s.speed() < 1.5 and s.fall_timer <= 0.0
	_sonde_t = maxf(_sonde_t - delta, 0.0)
	if etape == Etape.SIGNAL:
		if not a_l_arret or d > 5.0:
			ecran.invite("", "")
			if is_instance_valid(_sonde) and _sonde_t <= 0.0:
				_sonde.queue_free()
			return
		ecran.invite("interact", "Sonder")
		if _sonde_t <= 0.0 and Input.is_action_just_pressed("interact"):
			sonde(s)
		return
	ecran.invite("interact" if a_l_arret and loin < 4.0 else "", "Maintenir pour pelleter", _pelle)
	if a_l_arret and loin < 4.0 and Input.is_action_pressed("interact"):
		pelle(delta)


## Un coup de sonde devant les pieds.
func sonde(s: Skier) -> void:
	var f := s.forward()
	var q := Vector2(s.pos.x, s.pos.z) + Vector2(f.x, f.z).normalized() * 0.5
	if q.distance_to(victime) > Vector2(s.pos.x, s.pos.z).distance_to(victime):
		q = Vector2(s.pos.x, s.pos.z)
	_sonde_t = 0.7
	if is_instance_valid(_sonde):
		_sonde.queue_free()
	_sonde = _baton_sonde()
	add_child(_sonde)
	var bas := _station.height_at(q.x, q.y)
	var touche := q.distance_to(victime) < TOUCHE
	_sonde.position = Vector3(q.x, bas + 1.2, q.y)
	create_tween().tween_property(_sonde, "position:y", bas + (0.25 if touche else -0.15), 0.4)
	Sfx.play("land_soft" if not touche else "ice", 0.6, 1.3 if not touche else 0.7)
	if touche:
		etape = Etape.PELLE
		annonce.emit("Touché", "Laisse la sonde en place et pellette.", UiKit.TEAL)


func pelle(delta: float) -> void:
	_pelle = minf(_pelle + delta / PELLETER, 1.0)
	if floori(_pelle * 4.0) > _creuse:
		_creuse = floori(_pelle * 4.0)
		if _creuse == 1:
			_corps = _mannequin() if exercice else _skieur()
			add_child(_corps)
			_couche()
		avalanche.creuse(victime, 3.4, _creuse / 4.0)
		Sfx.play("step", 1.0, 0.6)
	if _pelle >= 1.0:
		_degage()


func _degage() -> void:
	etape = Etape.FIN
	ecran.cache()
	if is_instance_valid(_sonde):
		_sonde.queue_free()
	var vite := minutes <= BUT
	var temps := Langue.n("En %d minute.", "En %d minutes.", maxi(ceili(minutes), 1))
	if exercice:
		annonce.emit("Mannequin dégagé", temps if vite else temps + " " + Langue.t("Vise moins de 10."), UiKit.TEAL)
	elif vite:
		_debout = 0.0
		annonce.emit("Skieur sauvé", temps, UiKit.TEAL)
	else:
		annonce.emit("Skieur dégagé", temps + " " + Langue.t("Les secours le prennent en charge."), UiKit.TEAL)
	Sfx.play("chime")
	sauve.emit(exercice, minutes)


func _range() -> void:
	for n: Variant in [_corps, _sonde]:
		if is_instance_valid(n):
			(n as Node).queue_free()
	_corps = null
	_sonde = null
	etape = Etape.REPOS
	ecran.cache()
	ecran.invite("", "")


# ---------------------------------------------------------------- victime et outils

func _couche() -> void:
	var n := _station.normal_at(victime.x, victime.y, 3.0)
	var b := Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, _axe) * Basis(Vector3.RIGHT, PI * 0.5)
	_corps.transform = Transform3D(b, Vector3(victime.x, _station.height_at(victime.x, victime.y) + 0.16, victime.y) - b.y * 0.85)


## Le skieur se relève, un peu à l'écart du trou.
func _releve(delta: float) -> void:
	_debout += delta
	if _debout < 1.4 or not is_instance_valid(_corps):
		return
	var k := smoothstep(1.4, 3.0, _debout)
	var but := Transform3D(Basis(Vector3.UP, _axe), avalanche._sol(victime))
	var depuis: Transform3D = _corps.get_meta("couche", _corps.transform)
	_corps.set_meta("couche", depuis)
	_corps.transform = depuis.interpolate_with(but, k)
	if k >= 1.0:
		_debout = -1.0


func _skieur() -> Node3D:
	var m := SkierModel.new(true)
	m.ready.connect(func() -> void:
		m.dress(2, false)
		m.pose_idle(0.02))
	return m


## Mannequin d'exercice en toile orange, à plat le long de Y comme un corps debout.
static func _mannequin() -> Node3D:
	var k := MeshKit.new()
	var toile := Color("d9672a").srgb_to_linear()
	var clair := Color("e5803c").srgb_to_linear()
	k.blob(Vector3(0, 1.62, 0), Vector3(0.12, 0.15, 0.13), clair, clair)
	k.blob(Vector3(0, 1.18, 0), Vector3(0.23, 0.36, 0.15), toile, clair)
	k.blob(Vector3(0, 0.84, 0), Vector3(0.20, 0.16, 0.14), toile, clair)
	for x: float in [-1.0, 1.0]:
		k.blob(Vector3(x * 0.30, 1.10, 0.02), Vector3(0.075, 0.38, 0.08), toile, clair)
		k.blob(Vector3(x * 0.12, 0.42, 0), Vector3(0.10, 0.46, 0.10), toile, clair)
	k.at(Vector3(0, 1.2, -0.15), Vector3(0.3, 0.05, 0.03), Color("2a2d33"))
	return MeshKit.instance(k.mesh())


static func _baton_sonde() -> Node3D:
	var k := MeshKit.new()
	for i in 6:
		k.at(Vector3(0, 0.2 + i * 0.4, 0), Vector3(0.022, 0.4, 0.022), Color("c8482c") if i % 2 == 0 else Color("d5d9de"))
	return MeshKit.instance(k.mesh())


## Le joueur est enseveli : voile blanc, puis il se relève, dégagé.
func _sous_la_neige(delta: float, s: Skier) -> void:
	if _cache == 0.0:
		annonce.emit("Enseveli", "Les secours te localisent au DVA.", UiKit.ACCENT)
	_cache += delta
	s.vel = Vector3.ZERO
	ecran.invite("", "")
	ecran.voile(0.94 * smoothstep(0.0, 0.5, _cache) * (1.0 - smoothstep(3.6, 4.6, _cache)))
	if _cache < 3.6:
		s.fall_timer = Tuning.RISE_TIME + 0.2
	elif _cache > 4.6:
		_cache = -1.0
		ecran.voile(0.0)
		annonce.emit("Dégagé par les secours", "Tu peux repartir.", UiKit.TEAL)


# ---------------------------------------------------------------- parc d'entraînement

func _pose_parc(murs: Solids) -> void:
	for r: Vector2 in [Vector2(22, 1200), Vector2(14, 1200), Vector2(14, 2500)]:
		rayon = r.x
		if _place_parc(murs, r.y):
			return


func _place_parc(murs: Solids, loin: float) -> bool:
	var d := _station
	var ici := Vector2(d.doc.spawn[0], d.doc.spawn[1])
	for k in range(12, 2400):
		var r := 60.0 + (loin - 60.0) * pow(k / 2400.0, 0.7)
		var q := ici + Vector2.from_angle(k * 2.4) * r
		if not d.inside(q.x, q.y, 80.0) or d.piste_distance(q.x, q.y) > -rayon - 2.0:
			continue
		var n := d.normal_at(q.x, q.y, 16.0)
		if n.y > 0.9994 or n.y < 0.95 or not _degagee(q, murs):
			continue
		parc = q
		var aval := Vector2(n.x, n.z).normalized()
		var p := q + aval * (rayon + 4.0)
		_depart = _panneau_parc()
		_depart.position = Vector3(p.x, d.footprint(p.x, p.y, 1.6, 0.4).x - 0.05, p.y)
		_depart.rotation.y = atan2(-aval.x, -aval.y)
		add_child(_depart)
		if murs:
			murs.add_box(p.x, p.y, 1.5, 0.3, -_depart.rotation.y, _depart.position.y - 1.0, _depart.position.y + 2.0, "panneau")
		return true
	return false

func _degagee(q: Vector2, murs: Solids) -> bool:
	for i in 17:
		var r := q + (Vector2.ZERO if i == 0 else Vector2.from_angle(i * PI / 4.0) * (rayon if i > 8 else 11.0))
		if _station.is_water(r.x, r.y) or _station.forest_at(r.x, r.y) > 0.2 or _station.piste_distance(r.x, r.y) > -3.0:
			return false
		if absf(_station.height_at(r.x, r.y) - _station.height_at(q.x, q.y)) > rayon * 0.42:
			return false
		if murs and not murs.near(r.x, r.y, 9.0).is_empty():
			return false
		for a: Vector3 in _station.solids_near(r.x, r.y):
			if Vector2(a.x, a.y).distance_to(q) < rayon + a.z:
				return false
	for l: Dictionary in _station.doc.lifts:
		for p: Array in l.points:
			if Vector2(p[0], p[2]).distance_to(q) < rayon + 14.0:
				return false
	return true


func _parc_pret() -> bool:
	return avalanche._tas != null and is_instance_valid(avalanche._tas) and not avalanche.depot.is_empty() and avalanche.depot[0].distance_to(parc) < rayon + 1.0


## Neige remuée du parc, seulement quand on en est proche.
func _remue(doux := false) -> void:
	var h := RandomNumberGenerator.new()
	h.seed = hash(_station.id)
	var points: Array[Vector2] = []
	for i in roundi(rayon * rayon / 6.0):
		points.append(parc + Vector2.from_angle(i * 2.4) * sqrt(i * 6.0) + Vector2(h.randf_range(-1, 1), h.randf_range(-1, 1)))
	avalanche.depose(points, 0.45, doux)


# ---------------------------------------------------------------- panneaux

func _pose_panneau(murs: Solids) -> void:
	var s: Array = _station.doc.spawn
	var ici := Vector2(s[0], s[1])
	var p := Objets.place(_station, murs, ici)
	_borne = Node3D.new()
	var k := MeshKit.new()
	for x: float in [-0.62, 0.62]:
		k.at(Vector3(x, 1.0, 0.05), Vector3(0.09, 2.1, 0.09), Palette.WOOD_OLD)
	k.at(Vector3(0, 1.55, -0.02), Vector3(1.5, 1.15, 0.05), Palette.PAPER)
	k.at(Vector3(0, 2.14, 0.0), Vector3(1.6, 0.06, 0.16), Palette.WOOD_OLD)
	k.at(Vector3(0.95, 2.4, 0.05), Vector3(0.06, 4.9, 0.06), Palette.STEEL)
	_borne.add_child(MeshKit.instance(k.mesh()))
	_texte(_borne, "RISQUE D'AVALANCHE", Vector3(0, 2.02, -0.055), 0.10)
	_chiffre = _texte(_borne, "", Vector3(0.44, 1.64, -0.062), 0.46)
	_nom = _texte(_borne, "", Vector3(-0.22, 1.66, -0.062), 0.21)
	_pentes = _texte(_borne, "", Vector3(0, 1.27, -0.055), 0.085, 600)
	_texte(_borne, "Estimation du jeu", Vector3(0, 1.05, -0.055), 0.075, 600)
	_borne.position = Vector3(p.x, _station.footprint(p.x, p.y, 1.6, 0.6).x - 0.05, p.y)
	var vers := ici - p
	_borne.rotation.y = atan2(-vers.x, -vers.y)
	add_child(_borne)
	if murs:
		murs.add_box(p.x, p.y, 1.6, 0.3, -_borne.rotation.y, _borne.position.y - 1.0, _borne.position.y + 2.2, "panneau")


func _panneau_parc() -> Node3D:
	var n := Node3D.new()
	var k := MeshKit.new()
	for x: float in [-0.55, 0.55]:
		k.at(Vector3(x, 0.85, 0.05), Vector3(0.08, 1.8, 0.08), Palette.WOOD_OLD)
	k.at(Vector3(0, 1.4, -0.02), Vector3(1.4, 0.75, 0.05), Color("d9672a").srgb_to_linear())
	n.add_child(MeshKit.instance(k.mesh()))
	_texte(n, "PARC DVA", Vector3(0, 1.53, -0.055), 0.24, 900, Palette.PAPER)
	_texte(n, "Entraînement à la recherche", Vector3(0, 1.22, -0.055), 0.085, 700, Palette.PAPER)
	return n


static func _texte(n: Node3D, contenu: String, ou: Vector3, haut: float, gras := 900, encre := Palette.INK) -> Label3D:
	var l := Label3D.new()
	Texte3D.regler(l, {
		text = contenu, font = UiKit.font(gras), font_size = 96, outline_size = 0, pixel_size = haut / 96.0,
		line_spacing = -16.0, modulate = encre, shaded = true, double_sided = false,
	})
	l.position = ou
	l.rotation.y = PI
	l.visibility_range_end = 160.0
	if contenu:
		Texte3D.ajuster(l, func() -> String: return Langue.t(contenu), gras, 96, haut, 1.36)
	n.add_child(l)
	return l


func _actualise(s: Skier) -> void:
	if parc != Vector2.INF and etape == Etape.REPOS and not avalanche.active and not _parc_pret() and avalanche.snow:
		var d := parc.distance_to(Vector2(s.pos.x, s.pos.z))
		if d < 320.0 and (d > 140.0 or avalanche.depot.is_empty()):
			_remue(true)
	if avalanche.snow == null:
		_tick = 0.2
		return
	var j := avalanche.du_jour()
	var d: int = j.degre
	var ou: Array = j.versants.map(func(v: String) -> String: return Langue.t(v))
	var ligne := Langue.t("Tous versants") if ou.size() >= 7 else Langue.t("Versants : %s", ", ".join(ou))
	if ligne.length() > 34:
		ligne = ligne.replace(", " + str(ou[ceili(ou.size() / 2.0)]), ",\n" + str(ou[ceili(ou.size() / 2.0)]))
	Texte3D.regler(_pentes, {text = ligne})
	if d == _vu:
		return
	_vu = d
	var encre := Palette.INK if d < 5 else Palette.PAPER
	Texte3D.regler(_chiffre, {text = str(d), modulate = encre})
	Texte3D.regler(_nom, {modulate = encre})
	Texte3D.ajuster(_nom, func() -> String: return Langue.t(Avalanche.NOMS[d], null, "risque"), 900, 96, 0.21, 0.92)
	for n: Variant in [_bande, _drapeau]:
		if is_instance_valid(n):
			(n as Node).queue_free()
	var k := MeshKit.new()
	k.at(Vector3(0, 1.65, -0.052), Vector3(1.4, 0.54, 0.01), (Avalanche.COULEURS[d] as Color).srgb_to_linear())
	_bande = MeshKit.instance(k.mesh())
	_borne.add_child(_bande)
	_drapeau = MeshKit.instance(_toile(d))
	_drapeau.position = Vector3(0.95, 4.78, 0.05)
	_borne.add_child(_drapeau)


## Drapeau : jaune (1 et 2), damier jaune et noir (3 et 4), noir (5).
static func _toile(d: int) -> ArrayMesh:
	var k := MeshKit.new()
	var jaune := Color("f2c81e")
	var noir := Color("1d1d22")
	for i in 8:
		for j in 6:
			var c := jaune if d <= 2 else (noir if d == 5 or (i / 2 + j / 2) % 2 == 0 else jaune)
			var coin := func(x: int, y: int) -> Vector3:
				return Vector3(x * 0.15, -y * 0.14 - x * x * 0.004, sin(x * 0.9 + y * 0.25) * 0.012 * x)
			for cote: float in [-1.0, 1.0]:
				var e := Vector3(0, 0, 0.004 * cote)
				k.quad_out(coin.call(i, j) + e, coin.call(i + 1, j) + e, coin.call(i + 1, j + 1) + e, coin.call(i, j + 1) + e, coin.call(i, j) - Vector3(0, 0, cote), c)
	return k.mesh()
