extends Node
## Figures au clavier simulé : godot --headless --fixed-fps 60 res://tests/v4_figures.tscn

const SIM := preload("res://tests/glide_tests.gd")
const DT := 1.0 / 60.0
const TOUCHES := {"W": KEY_W, "S": KEY_S, "A": KEY_A, "D": KEY_D, "E": KEY_SPACE}


## Pente avec un tremplin en travers (lèvre à LEVRE) et de petites bosses avant.
class Rampe extends SIM.Slope:
	const LEVRE := 40.0
	var haut := 0.0
	var long := 7.0
	var bosse := 0.0

	func _init(deg: float, h: float, b := 0.0) -> void:
		super(deg)
		haut = h
		bosse = b

	func height_at(x: float, z: float) -> float:
		var y := super(x, z)
		var u := (z - LEVRE + long) / long
		if haut > 0.0 and u > 0.0 and u <= 1.0:
			y += haut * u * u * (1.6 - 0.6 * u)
		if bosse > 0.0 and absf(z - 25.0) < 2.0:
			y += bosse * (0.5 + 0.5 * cos((z - 25.0) / 2.0 * PI))
		return y

	func normal_at(x: float, z: float, _e := 1.0) -> Vector3:      # sans mélanger les deux côtés de la lèvre
		return Vector3(0.0, 0.05, height_at(x, z - 0.05) - height_at(x, z)).normalized()


class Essai extends Skier:
	var module := false

	func sur_tremplin() -> bool:
		return module and absf(pos.z - Rampe.LEVRE) < 3.0


var passed := 0
var failed := 0
var _keep: Array[Node] = []
var _course := false             ## prochain essai en course chronométrée


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  ÉCHEC : ", what)


func _ready() -> void:
	Save.persistent = false
	GameInput.install()
	_physique()
	_ouvertures()
	_petits()
	_ligne()
	await _clavier()
	await _bosses()
	await _arriere()
	_animation(false)
	_animation(true)
	_chute_en_vol()
	_rival()
	_noms()
	await _butters()
	print("Figures : %d réussis, %d échecs" % [passed, failed])
	get_tree().quit(1 if failed else 0)


func _touche(nom: String, bas: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = TOUCHES[nom]
	e.keycode = TOUCHES[nom]
	e.pressed = bas
	Input.parse_input_event(e)
	Input.flush_buffered_events()


## `plan` : [quand, touche, enfoncée]. quand : "avant" (dès le départ), "bord" (1,5 m avant la lèvre) ou secondes de vol.
func _jouer(sol: StationData, v: float, plan: Array, module := false, duree := 7.0) -> Dictionary:
	var s := Essai.new()
	s.module = module
	s.figure_air.garde_vitesse = _course
	var neige: SnowField = SIM.Fixed.new("damée")
	_keep.append(neige)
	s.setup(sol, neige)
	s.place(0.0, 5.0, Vector3(0, 0, 1))
	s.vel = (s.forward() - s.normal * s.forward().dot(s.normal)).normalized() * v
	var c := Skier.Controls.new()
	var out := {"figures": [], "chutes": [], "air": 0.0, "flip": 0.0, "vrille": 0.0, "arriere": false, "cap": 0.0, "skieur": s}
	s.figure.connect(func(f: Dictionary) -> void: out.figures.append(f))
	s.crashed.connect(func(r: String) -> void: out.chutes.append(r))
	var fait := {}
	var pris := false
	var t := 0.0
	while t < duree:
		await get_tree().process_frame
		pris = pris or s.airborne and s.pos.z > Rampe.LEVRE - 4.0
		for i in plan.size():
			var q: Variant = plan[i][0]
			var la: bool = s.pos.z > Rampe.LEVRE - 1.5 if q is String and q == "bord" else s.pos.z > 21.5 if q is String and q == "bosse" else q is String or pris and s.airborne and s.air_time >= float(q)
			if la and not fait.has(i):
				fait[i] = true
				_touche(plan[i][1], plan[i][2])
		c.lire()
		var vol := s.airborne
		s.step(DT, c)
		t += DT
		if s.airborne:
			out.air = maxf(out.air, s.air_time)
			out.flip = maxf(out.flip, absf(s.figure_air.flip))
			out.vrille = maxf(out.vrille, absf(s.figure_air.vrille))
			if vol:
				out.cap = maxf(out.cap, absf(s.turn))
		elif vol:
			out.arriere = s.arriere
			if s.pos.z > Rampe.LEVRE + 1.0:
				_finir_apres(out)
		if out.has("fin"):
			out.fin -= 1
			if out.fin == 60:
				for k: String in TOUCHES:
					_touche(k, false)
			if out.fin <= 0:
				break
	for k: String in TOUCHES:
		_touche(k, false)
	return out


func _finir_apres(out: Dictionary) -> void:
	if not out.has("fin"):
		out["fin"] = 61


func _voir(titre: String, o: Dictionary) -> String:
	var l: Array[String] = []
	for f: Dictionary in o.figures:
		l.append("%s (%.2f s, %.1f m, %d pts, net %.2f%s)" % [f.nom, f.air, f.distance, f.points, f.proprete, "" if f.reussie else ", ratée"])
	print("%s : %s %s" % [titre, ", ".join(l), o.chutes])
	return o.figures[-1].nom if not o.figures.is_empty() and o.figures[-1].reussie else ""


## Un saut touches directes : [salto, vrille, début, fin] en secondes de vol, touche déjà tenue à la lèvre si début vaut 0.
func _vol(haut: float, v: float, salto: float, cote: float, debut: float, fin: float, suivi := Callable()) -> Dictionary:
	var s := Essai.new()
	s.module = true
	var neige: SnowField = SIM.Fixed.new("damée")
	_keep.append(neige)
	s.setup(Rampe.new(20.0, haut), neige)
	s.place(0.0, 25.0, Vector3(0, 0, 1))
	s.vel = (s.forward() - s.normal * s.forward().dot(s.normal)).normalized() * v
	var c := Skier.Controls.new()
	var o := {"nom": "", "etat": "", "penche": 0.0, "air": 0.0, "vite": 0.0, "accel": 0.0, "moment": 0.0, "gain": 0.0, "tour": 0.0, "flip": 0.0, "vrille": 0.0}
	s.figure.connect(func(f: Dictionary) -> void: o.nom = f.nom)
	var w := Vector3.ZERO
	var l := 0.0
	var e := INF
	for i in 1200:
		var la := s.pos.z > Rampe.LEVRE - 1.5
		var t := s.air_time if s.airborne and la else -1.0
		var tient := la and (t < 0.0 and debut == 0.0 or t >= debut and t < fin)
		c.jump_held = s.pos.z > Rampe.LEVRE - 5.0
		c.brake = float(tient and salto > 0.0)
		c.tuck = float(tient and salto < 0.0)
		c.steer = cote * float(tient)
		s.step(1.0 / 120.0, c)
		if suivi.is_valid():
			suivi.call(s, c)
		var a := s.figure_air
		if s.airborne and la:
			var en := 0.5 * s.vel.length_squared() + 9.81 * s.pos.y
			if t > 0.02:
				o.accel = maxf(o.accel, (a.vitesse - w).length() * 120.0)
				o.gain = maxf(o.gain, en - e)
			e = en
			w = a.vitesse
			o.vite = maxf(o.vite, w.length())
			if t > maxf(debut, 0.0) + 1.1:      # l'élan est donné : plus rien ne doit le changer
				o.moment = maxf(o.moment, absf(a.moment.length() / l - 1.0) if l > 0.0 else 0.0)
				l = a.moment.length()
			o.penche = a.penche()
			o.air = s.air_time
			o.flip = a.flip / TAU
			o.vrille = rad_to_deg(a.vrille)
			if o.tour == 0.0 and (absf(a.flip) >= TAU or absf(a.vrille) >= TAU):
				o.tour = s.air_time
		elif s.pos.z > Rampe.LEVRE + 2.0:
			o.etat = "chute" if s.fall_timer > 0.0 else "main" if s.recu_main > 0.0 else "flexion" if s.recu.length() > Tuning.FIG_PROPRE else "propre"
			if suivi.is_valid():
				for k in 120:
					s.step(1.0 / 120.0, c)
					suivi.call(s, c)
			break
	return o


## Rythme, moment cinétique et trajectoire.
func _physique() -> void:
	for cas: Array in [["backflip", 1.0, 0.0], ["frontflip", -1.0, 0.0], ["360", 0.0, 1.0], ["cork", 1.0, 1.0]]:
		var o := _vol(2.2, 13.5, cas[1], cas[2], 0.0, 9.0)
		print("%s tenu : %.2f s d'air, premier tour en %.2f s, %.1f rad/s, accélération %.0f rad/s²" % [cas[0], o.air, o.tour, o.vite, o.accel])
		check(o.tour > 1.35 and o.tour < 1.65, "%s : un tour, élan compris, en %.2f s" % [cas[0], o.tour])
		check(o.accel < (20.0 if cas[2] == 0.0 or cas[1] == 0.0 else 38.0), "%s sans à-coup : %.0f rad/s²" % [cas[0], o.accel])
		check(o.moment < 0.001, "%s : moment cinétique conservé (%.4f)" % [cas[0], o.moment])
		check(o.gain < 0.01, "%s : aucune énergie gagnée en l'air (%.3f)" % [cas[0], o.gain])
	var groupe := _vol(2.2, 13.5, 1.0, 0.0, 0.0, 9.0)
	var ouvert := _vol(2.2, 13.5, 1.0, 0.0, 0.0, 0.35)
	check(absf(ouvert.flip) < absf(groupe.flip) * 0.75 and absf(ouvert.flip) > 0.5, "ouvert, ça ralentit sans s'arrêter : %.2f contre %.2f tour" % [ouvert.flip, groupe.flip])
	var tard := _vol(2.2, 13.5, -1.0, 0.0, 0.3, 9.0)
	var tot := _vol(2.2, 13.5, -1.0, 0.0, 0.0, 9.0)
	print("W pressé en l'air : %.2f tour contre %.2f à la lèvre" % [tard.flip, tot.flip])
	check(tard.vite < tot.vite * 0.95 and tard.flip < -0.9, "W pressé en l'air : frontflip plus lent (%.1f contre %.1f rad/s)" % [tard.vite, tot.vite])


## Le joueur dose son ouverture : trop tôt et trop tard tombent, entre les deux il y a de la place.
func _ouvertures() -> void:
	for cas: Array in [["Backflip", 1.0, 0.0], ["Frontflip", -1.0, 0.0], ["Cork 360", 1.0, 1.0], ["360", 0.0, 1.0]]:
		var vus := []
		var bons := 0
		var etats := {}
		for i in 16:
			var o := _vol(2.2, 13.5, cas[1], cas[2], 0.0, 0.3 + i * 0.1)
			vus.append("%.1f %s" % [0.3 + i * 0.1, o.etat])
			etats[o.etat] = true
			bons += int(o.nom == cas[0] and o.etat in ["propre", "flexion"])
		print("%s, ouverture : %s" % [cas[0], ", ".join(vus)])
		check(bons >= 3, "%s : au moins 0,3 s pour bien ouvrir (%d)" % [cas[0], bons])
		if cas[1] != 0.0:
			check(etats.has("chute") and etats.has("propre"), "%s : on peut réussir et rater" % cas[0])


## Trop court pour un salto : la touche ne lance rien, une vrille reste à plat.
func _petits() -> void:
	for cas: Array in [["S", 1.0, 0.0], ["W", -1.0, 0.0], ["S+D", 1.0, 1.0], ["W+A", -1.0, -1.0]]:
		for haut: float in [0.5, 0.8]:
			var o := _vol(haut, 9.0, cas[1], cas[2], 0.0, 0.3)
			print("Petit %.1f, %s : %.2f s, %s, %s" % [haut, cas[0], o.air, o.nom, o.etat])
			check(absf(o.flip) < 0.05 and o.etat != "chute", "petit saut, %s : pas de salto (%.2f), %s" % [cas[0], o.flip, o.etat])
			if cas[2] != 0.0:
				check(o.nom == "180", "petit saut, %s : %s" % [cas[0], o.nom])


## Corriger sa ligne jusqu'à la lèvre ne lance rien.
func _ligne() -> void:
	for cas: Array in [[0.25, 9.0], [1.0, 0.03]]:
		var o := _vol(2.2, 13.5, 0.0, cas[0], 0.0, cas[1])
		check(absf(o.vrille) < 5.0 and o.etat == "propre", "ligne corrigée (%.2f, %.2f s) : %.0f°, %s" % [cas[0], cas[1], o.vrille, o.etat])


func _clavier() -> void:
	const E := [["avant", "E", true], [0.1, "E", false]]
	for cas: Array in [
			["Backflip", [["bord", "S", true], [1.0, "S", false]]],
			["Frontflip", [["bord", "W", true], [0.8, "W", false]]],
			["Frontflip", [["avant", "W", true], [0.8, "W", false]]],
			["360", [["bord", "A", true], [0.8, "A", false]]],
			["Cork 360", [["bord", "S", true], ["bord", "D", true], [0.9, "S", false], [0.9, "D", false]]]]:
		var o: Dictionary = await _jouer(Rampe.new(20.0, 2.0), 9.0, E + cas[1], true)
		var nom := _voir("Clavier, %s" % cas[0], o)
		check(nom == cas[0] and o.figures.size() == 1, "%s au clavier : %s %s" % [cas[0], nom, o.chutes])
		check(o.cap < 0.5, "le cap reste stable : %.2f" % o.cap)
	_course = true
	var w: Dictionary = await _jouer(Rampe.new(20.0, 2.0), 9.0, E + [["avant", "W", true]], true)
	check(w.flip < 0.2 and w.chutes.is_empty(), "W tenu en course : pas de frontflip")
	w = await _jouer(Rampe.new(20.0, 2.0), 9.0, E + [["avant", "W", true], [0.05, "W", false], [0.12, "W", true], [1.0, "W", false]], true)
	check(_voir("W repressé en course", w) == "Frontflip", "W pressé en l'air, en course : frontflip")
	_course = false

func _bosses() -> void:
	for touche: String in ["S", "W", "D"]:
		for h: float in [0.25, 0.5]:
			var o: Dictionary = await _jouer(Rampe.new(14.0, 0.0, h), 13.0, [["bosse", touche, true]], false, 3.0)
			print("Bosse %.2f m, %s tenue : %.2f s en l'air, salto %.2f, vrille %.2f" % [h, touche, o.air, o.flip, o.vrille])
			check(o.flip < 0.1 and o.vrille < 0.3 and o.chutes.is_empty(), "petite bosse sans figure (%s, %.2f)" % [touche, h])
	var plat: Dictionary = await _jouer(Rampe.new(0.0, 0.0), 0.0, [["avant", "E", true], ["avant", "E", false]], false, 3.0)
	for f: Dictionary in plat.figures:
		check(f.points == 0, "sauter sur place ne rapporte rien")


func _arriere() -> void:
	var o: Dictionary = await _jouer(Rampe.new(14.0, 1.0), 11.0, [["bord", "D", true], [0.6, "D", false]], true)
	_voir("180", o)
	check(o.arriere, "180 : réception en marche arrière")
	var s: Skier = o.skieur
	var c := Skier.Controls.new()
	var pire := 0.0
	for i in 240:
		s.step(DT, c)
		pire = maxf(pire, absf(wrapf(s.yaw - atan2(-s.vel.x, -s.vel.z) - PI, -PI, PI)))
	check(s.arriere and pire < 0.25 and s.fall_timer <= 0.0, "glisse en arrière stable : écart %.2f" % pire)
	c.steer = 1.0
	var avant := atan2(-s.vel.x, -s.vel.z)
	for i in 30:
		s.step(DT, c)
	check(wrapf(avant - atan2(-s.vel.x, -s.vel.z), -PI, PI) > 0.1, "en arrière, D tourne toujours à droite de la course")
	c.steer = 0.0
	c.brake = 1.0
	for i in 420:
		s.step(DT, c)
	check(s.speed() < 1.0, "on s'arrête en marche arrière : %.1f" % s.speed())


## Aucun changement de pose sec : vitesse et à-coups des mains, de la tête et des skis, vus du bassin.
func _animation(board: bool) -> void:
	for cas: Array in [["backflip", 1.0, 0.0, 1.0], ["cork", 1.0, 1.0, 0.9], ["360", 0.0, 1.0, 0.9]]:
		var m := SkierModel.new()
		add_child(m)
		m.dress(0, board)
		var mem := {"n": 0, "v": 0.0, "p": {}, "os": "", "tour": 0.0, "quand": "", "b": Quaternion.IDENTITY}
		_vol(2.2, 13.5, cas[1], cas[2], 0.0, cas[3], func(s: Skier, c: Skier.Controls) -> void:
			s.board = board
			mem.n += 1
			if mem.n % 2:
				return
			m.pose_from(s, c, DT)
			m._skeleton.force_update_transform()
			var bassin: Transform3D = m._skeleton.get_bone_global_pose(m._bone["bassin"][0]).affine_inverse()
			var q := (m._au_monde() * m._skeleton.transform * m._skeleton.get_bone_global_pose(m._bone["buste"][0])).basis.get_rotation_quaternion()
			if mem.n > 40 and mem.b.angle_to(q) / DT > mem.tour:
				mem.tour = mem.b.angle_to(q) / DT
				mem.quand = "%.2f s, en l'air %s" % [s.air_time, s.airborne]
			mem.b = q
			for n: String in ["main_g", "main_d", "tete", "pied_g", "pied_d"]:
				var ou: Vector3 = bassin * m._skeleton.get_bone_global_pose(m._bone[n][0]).origin
				if mem.p.has(n) and mem.n > 40 and (ou - mem.p[n]).length() / DT > mem.v:
					mem.v = (ou - mem.p[n]).length() / DT
					mem.os = "%s à %.2f s" % [n, s.air_time]
				mem.p[n] = ou)
		print("Animation %s %s : au plus %.1f m/s (%s), buste %.1f rad/s (%s)" % ["snowboard" if board else "ski", cas[0], mem.v, mem.os, mem.tour, mem.quand])
		check(mem.tour < 11.0, "buste sans à-coup, %s : %.1f rad/s (%s)" % [cas[0], mem.tour, mem.quand])
		check(mem.v < 6.5, "pose sans à-coup, %s : %.1f m/s (%s)" % [cas[0], mem.v, mem.os])
		m.free()

func _noms() -> void:
	var f := {"flips": 1.0, "vrilles": 0.0, "desaxe": false, "grab": "", "air": 1.1, "hauteur": 2.0, "distance": 15.0, "proprete": 1.0, "reussie": true}
	var p := Figures.points(f, [])
	check(Figures.nom(f) == "Backflip" and p > 200, "backflip : %d" % p)
	check(Figures.points(f, ["Backflip"]) < p * 0.15, "répéter ne vaut presque rien")
	f.vrilles = -540.0
	check(Figures.nom(f) == "Rodeo 540" and Figures.points(f, []) > p, "rodeo 540")
	f.flips = 0.0
	f.vrilles = 720.0
	f.grab = "Mute"
	check(Figures.nom(f) == "720 Mute", Figures.nom(f))
	f.distance = 1.0
	check(Figures.points(f, []) == 0, "sur place : 0")


func _en_vol() -> Skier:
	var s := Skier.new()
	var neige: SnowField = SIM.Fixed.new("damée")
	_keep.append(neige)
	s.setup(SIM.Slope.new(12.0, 0.0), neige)
	s.place(0.0, 5.0, Vector3(0, 0, 1))
	s.vel = s.forward() * 14.0 + Vector3.UP * 8.0
	s._take_off(0.0, true)
	return s


## Un arbre en plein flip : une seule figure, ratée, sans point.
func _chute_en_vol() -> void:
	var s := _en_vol()
	var dites := []
	s.figure.connect(func(f: Dictionary) -> void: dites.append(f))
	var c := Skier.Controls.new()
	c.brake = 1.0
	for i in 40:
		s.step(DT, c)
	s._crash("Un arbre")
	for i in 240:
		s.step(DT, c)
	check(dites.size() == 1 and not dites[0].reussie and dites[0].points == 0, "chute en vol : %s" % [dites])


## La figure imposée d'un rival tourne le corps, avant ou après pose_from, puis s'efface au sol.
## Un butter au clavier. `plan` : [secondes depuis le départ, touche, enfoncée]. L'élan du saut est relâché à 0,35 s.
func _butter(deg: float, v: float, plan: Array, duree: float, board := false, modele := false) -> Dictionary:
	var s := Essai.new()
	s.board = board
	s.figure_air.garde_vitesse = _course
	var neige: SnowField = SIM.Fixed.new("damée")
	_keep.append(neige)
	s.setup(Rampe.new(deg, 0.0), neige)
	s.place(0.0, 5.0, Vector3(0, 0, 1))
	s.vel = (s.forward() - s.normal * s.forward().dot(s.normal)).normalized() * v
	var m: SkierModel = null
	if modele:
		m = SkierModel.new()
		add_child(m)
		m.dress(0, board)
	var c := Skier.Controls.new()
	var o := {"figures": [], "chutes": [], "temps": 0.0, "sens": 0.0, "flip": 0.0, "cap": 0.0, "course": 0.0, "vite": 0.0, "fin": -1.0, "sauts": 0, "bas": 9.0, "haut": -9.0, "leve": 9.0, "skieur": s}
	s.figure.connect(func(f: Dictionary) -> void:
		if f.has("butter"):
			o.figures.append(f))
	s.crashed.connect(func(r: String) -> void: o.chutes.append(r))
	var ligne := [[0.15, "E", true], [0.35, "E", false]] + plan
	var fait := 0
	var t := 0.0
	ligne.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	while t < duree:
		await get_tree().process_frame
		while fait < ligne.size() and t >= float(ligne[fait][0]):
			_touche(ligne[fait][1], ligne[fait][2])
			fait += 1
		c.lire()
		var vol := s.airborne
		var yaw := s.yaw
		var en := s.butter.sens
		s.step(DT, c)
		t += DT
		o.sauts += int(s.airborne and not vol)
		if s.airborne:
			o.flip = maxf(o.flip, absf(s.figure_air.flip))
		if m:
			m.pose_from(s, c, DT)
		if s.butter.sens != 0.0:
			o.temps += DT
			o.sens = s.butter.sens
			o.vite = s.speed()
			o.course = maxf(o.course, absf(s.pos.x))
			if en != 0.0:
				o.cap = maxf(o.cap, absf(wrapf(s.yaw - yaw, -PI, PI)))
			if m and s.butter._temps > 0.8:
				_toucher(s, m, o, board)
		elif en != 0.0 and o.fin < 0.0:
			o.fin = t
	for k: String in TOUCHES:
		_touche(k, false)
	if m:
		m.queue_free()
	return o


## Hauteur des skis au-dessus de la neige : point le plus bas, et bout levé.
func _toucher(s: Skier, m: SkierModel, o: Dictionary, board: bool) -> void:
	for n: MeshInstance3D in ([m._plank] if board else m._skis):
		var flex: float = (n.material_override as ShaderMaterial).get_shader_parameter("flex")
		var bas := 9.0
		var bouts := [0.0, 0.0]
		for i in 33:
			var z := lerpf(-1.0, 1.0, i / 32.0) * (0.72 if board else 0.80)
			var p := n.global_transform * Vector3(0.0, flex * z * z * 1.3, z)
			var h := (p - Vector3(p.x, s.station.height_at(p.x, p.z), p.z)).dot(s.normal)
			bas = minf(bas, h)
			bouts[0 if i == 0 else 1] = h
		o.bas = minf(o.bas, bas)
		o.haut = maxf(o.haut, bas)
		o.leve = minf(o.leve, bouts[1] if s.butter.sens > 0.0 else bouts[0])


func _butters() -> void:
	for board: bool in [false, true]:
		for deg: float in [0.0, 14.0]:
			for cas: Array in [["W", 1.0, "Nose butter"], ["S", -1.0, "Tail butter"]]:
				for quand: float in [0.0, 0.5]:      # tenue avant le saut, puis pressée en l'air
					var o: Dictionary = await _butter(deg, 9.0, [[quand, cas[0], true], [2.6, cas[0], false]], 3.2, board, true)
					var titre := "%s, %.0f°, %s à %.1f s" % ["Snowboard" if board else "Ski", deg, cas[2], quand]
					print("%s : %.2f s, %.1f m/s, appui %.3f à %.3f m, bout levé %.2f m, %s" % [titre, o.temps, o.vite, o.bas, o.haut, o.leve, o.figures.map(func(f: Dictionary) -> String: return "%s %d pts" % [f.nom, f.points])])
					check(o.sens == cas[1] and o.temps > 1.0 and absf(o.fin - 2.6) < 0.1, "%s : tenu %.2f s, fini à %.2f" % [titre, o.temps, o.fin])
					check(o.flip < 0.1 and o.chutes.is_empty(), "%s : ni salto ni chute" % titre)
					check(o.figures.size() == 1 and o.figures[0].nom == cas[2] and o.figures[0].points > 0, "%s : annoncé une fois" % titre)
					check(o.bas > -0.03 and o.haut < 0.04 and o.leve > 0.2, "%s : en appui sur la neige (%.3f à %.3f, levé %.2f)" % [titre, o.bas, o.haut, o.leve])
					if deg == 0.0:
						check(o.vite > 4.0 and o.vite < 9.0, "%s : ni poussée ni frein (%.1f m/s)" % [titre, o.vite])
		var tour: Dictionary = await _butter(6.0, 9.0, [[0.5, "W", true], [1.2, "D", true], [2.95, "D", false], [3.2, "W", false]], 5.0, board, true)
		print("Pivot : ", tour.figures)
		check(tour.figures.size() == 1 and tour.figures[0].nom == "Nose butter 360" and tour.chutes.is_empty(), "nose butter 360 %s" % [tour.figures])
		check(tour.cap < 0.01 and tour.course < 0.1, "pivot : cap et course inchangés (%.3f, %.2f m)" % [tour.cap, tour.course])
		var demi: Dictionary = await _butter(6.0, 9.0, [[0.5, "S", true], [1.2, "A", true], [2.1, "A", false], [2.3, "S", false]], 4.0, board)
		check(demi.figures.size() == 1 and demi.figures[0].nom == "Tail butter 180" and demi.skieur.arriere and demi.chutes.is_empty(), "tail butter 180 : sortie en arrière %s" % [demi.figures])
	var travers: Dictionary = await _butter(10.0, 9.0, [[0.5, "W", true], [1.2, "D", true], [1.75, "D", false], [1.8, "W", false]], 4.0)
	var s: Skier = travers.skieur
	check(travers.chutes.is_empty() and s.fall_timer <= 0.0, "fini en travers : pas de chute")
	var saut: Dictionary = await _butter(6.0, 9.0, [[0.5, "W", true], [1.6, "D", true], [2.0, "E", true], [2.2, "E", false], [2.4, "D", false], [2.5, "W", false], [2.5, "S", true], [3.8, "S", false]], 4.5)
	print("Enchaînés : ", saut.figures.map(func(f: Dictionary) -> String: return f.nom), ", sauts ", saut.sauts)
	check(saut.sauts == 2 and saut.figures.size() == 2 and str(saut.figures[1].nom).begins_with("Tail") and saut.chutes.is_empty() and saut.flip < 0.1, "nose, saut, tail : enchaînés")
	_course = true
	var w: Dictionary = await _butter(10.0, 12.0, [[0.0, "W", true]], 2.5)
	check(w.temps == 0.0 and w.chutes.is_empty(), "W tenu en course : pas de butter")
	w = await _butter(10.0, 12.0, [[0.0, "W", true], [0.4, "W", false], [0.55, "W", true]], 2.5)
	check(w.temps > 0.5, "W repressé en course : butter")
	_course = false
	var lent: Dictionary = await _butter(0.0, 1.0, [[0.5, "S", true]], 7.0)
	check(lent.temps > 0.5 and lent.fin > 0.0 and lent.figures.is_empty(), "presque à l'arrêt, les skis se reposent (%.1f s)" % lent.fin)
	var b := {"butter": "nose", "nom": "Nose butter", "duree": 2.0, "flips": 0.0, "vrilles": 0.0, "distance": 12.0}
	check(Figures.points(b, ["Nose butter"]) * 5 < Figures.points(b, []), "butter répété : presque rien")
	b.duree = 0.3
	check(Figures.points(b, []) == 0, "butter très court : rien")


func _rival() -> void:
	for apres in [false, true]:
		var s := _en_vol()
		var m := SkierModel.new()
		add_child(m)
		m.dress(0, false)
		var c := Skier.Controls.new()
		var envers := 1.0
		var saut := 0.0
		var vu := Basis.IDENTITY
		for i in 60:
			s.step(DT, c)
			if not s.airborne:
				break
			if not apres:
				m.montrer_figure(i / 60.0, 0.0, "a")
			m.pose_from(s, c, DT)
			if apres:
				m.montrer_figure(i / 60.0, 0.0, "a")
			var b := m._root.global_basis.orthonormalized()
			if i > 15:      # le modèle neuf rejoint d'abord le cap du skieur
				saut = maxf(saut, Quaternion(b).angle_to(Quaternion(vu)))
			vu = b
			envers = minf(envers, b.y.y)
		check(envers < -0.9 and saut < 0.25 and m._grab_a > 0.5, "rival (%s) : envers %.2f, saut %.2f, grab %.2f" % [apres, envers, saut, m._grab_a])
		var t := 0
		while s.airborne and t < 300:
			s.step(DT, c)
			t += 1
		for i in 60:
			s.step(DT, c)
			m.pose_from(s, c, DT)
		check(m._root.global_basis.y.normalized().y > 0.8, "rival debout après le saut")
		m.free()
