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
	await _simples()
	await _tenues()
	await _petits()
	await _relaches()
	await _bosses()
	await _receptions()
	await _arriere()
	await _hasard()
	_chute_en_vol()
	_rival()
	_noms()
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
	var out := {"figures": [], "chutes": [], "air": 0.0, "flip": 0.0, "vrille": 0.0, "vif": 0.0, "arriere": false, "cap": 0.0, "skieur": s}
	s.figure.connect(func(f: Dictionary) -> void: out.figures.append(f))
	s.crashed.connect(func(r: String) -> void: out.chutes.append(r))
	var fait := {}
	var pris := false
	var corps := Basis.IDENTITY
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
		var b := Basis(Vector3.UP, s.view_yaw) * s.figure_air.corps()
		if s.fall_timer <= 0.0:
			out.vif = maxf(out.vif, Quaternion(corps.orthonormalized()).angle_to(Quaternion(b.orthonormalized())) / DT) if t > DT * 2 else 0.0
		corps = b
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
	print("%s : %s %s, rotation max %.1f rad/s" % [titre, ", ".join(l), o.chutes, o.vif])
	return o.figures[-1].nom if not o.figures.is_empty() and o.figures[-1].reussie else ""


func _simples() -> void:
	for cas: Array in [
			["Backflip", [[0.05, "S", true], [0.75, "S", false]]],
			["Frontflip", [[0.05, "W", true], [0.75, "W", false]]],
			["180", [[0.05, "D", true], [0.40, "D", false]]],
			["360", [[0.05, "A", true], [0.85, "A", false]]],
			["Cork 360", [[0.05, "S", true], [0.05, "D", true], [0.8, "S", false], [0.8, "D", false]]],
			["Rodeo 180", [[0.05, "S", true], [0.05, "A", true], [0.4, "A", false], [0.8, "S", false]]],
			["Misty 360", [[0.05, "W", true], [0.05, "D", true], [0.8, "W", false], [0.8, "D", false]]]]:
		var o: Dictionary = await _jouer(Rampe.new(14.0, 1.7), 13.0, cas[1], true)
		var nom := _voir("Moyen, %s" % cas[0], o)
		check(nom == cas[0], "%s au clavier : %s %s" % [cas[0], nom, o.chutes])
		check(o.figures.size() == 1, "une annonce par saut")
		check(o.vif < 16.0, "%s sans à-coup : %.1f rad/s" % [cas[0], o.vif])
		check(o.cap < 0.4 or cas[1][0][1] == "Z", "le cap reste stable : %.2f" % o.cap)


func _tenues() -> void:
	for cas: Array in [["D", "360"], ["A", "360"], ["S", "Backflip"]]:
		var o: Dictionary = await _jouer(Rampe.new(14.0, 1.7), 14.0, [["bord", cas[0], true], [0.8, cas[0], false]], true)
		check(_voir("Tenue avant le tremplin, %s" % cas[0], o) == cas[1], "%s tenue avant le saut" % cas[0])
	var w: Dictionary = await _jouer(Rampe.new(14.0, 1.7), 13.0, [["avant", "W", true], [0.8, "W", false]], true)
	check(_voir("W tenu depuis l'élan", w) == "Frontflip" and w.chutes.is_empty(), "W tenu depuis l'élan : frontflip")
	_course = true
	w = await _jouer(Rampe.new(14.0, 1.7), 13.0, [["avant", "W", true]], true)
	_voir("W tenu en course", w)
	check(w.flip < 0.2 and w.chutes.is_empty(), "W tenu en course : pas de frontflip")
	w = await _jouer(Rampe.new(14.0, 1.7), 13.0, [["avant", "W", true], [0.05, "W", false], [0.12, "W", true], [0.85, "W", false]], true)
	check(_voir("W repressé en course", w) == "Frontflip", "W pressé en l'air, en course : frontflip")
	_course = false
	w = await _jouer(Rampe.new(14.0, 1.7), 13.0, [["avant", "W", true], ["avant", "E", true], ["bord", "E", false], [0.8, "W", false]], true)
	check(_voir("W tenu et Espace", w) == "Frontflip", "W tenu + Espace : frontflip")
	w = await _jouer(Rampe.new(14.0, 1.7), 13.0, [["avant", "W", true], [0.05, "W", false], [0.12, "W", true], [0.85, "W", false]], true)
	check(_voir("W repressé en l'air", w) == "Frontflip", "W pressé en l'air : frontflip")


## Touches tenues du bord jusqu'au sol, du petit au moyen tremplin : jamais de chute. Trop court, la vrille reste à plat.
func _petits() -> void:
	for touches: String in ["S", "W", "D", "SD", "SA", "WD"]:
		var vus := []
		for haut: float in [0.6, 0.7, 0.8, 0.9, 1.0, 1.1, 1.2]:
			for v: float in [9.0, 11.0, 13.0]:
				var plan := []
				for k in touches:
					plan.append(["bord", k, true])
				var o: Dictionary = await _jouer(Rampe.new(14.0, haut), v, plan, true)
				var nom: String = o.figures[0].nom if not o.figures.is_empty() else "rien"
				vus.append("%.2f %s" % [o.air, nom])
				check(o.chutes.is_empty(), "%s tenus, %.2f s d'air : %s, %s" % [touches, o.air, nom, o.chutes])
				if o.air < 0.69:
					var attendu := "Saut" if touches in ["S", "W"] else "180"
					check(nom == attendu, "%s tenus, %.2f s d'air : %s au lieu de %s" % [touches, o.air, nom, attendu])
		print("Petits tremplins, %s tenus : %s" % [touches, ", ".join(vus)])


## Salto lancé à temps puis relâché en plein vol : il se finit seul, ou revient debout. Jamais de chute.
func _relaches() -> void:
	for cas: Array in [[1.0, 9.0], [1.7, 14.0], [2.7, 15.5]]:
		var vide: Dictionary = await _jouer(Rampe.new(14.0, cas[0]), cas[1], [], true)
		for touches: String in ["S", "W", "SD", "WA"]:
			var vus := []
			for debut: Variant in ["bord", 0.05]:
				for part: float in [0.4, 0.6, 0.8]:
					var plan := []
					for k in touches:
						plan.append([debut, k, true])
						plan.append([part * vide.air, k, false])
					var o: Dictionary = await _jouer(Rampe.new(14.0, cas[0]), cas[1], plan, true)
					var nom: String = o.figures[0].nom if not o.figures.is_empty() else "rien"
					vus.append("%d %% %s" % [part * 100.0, nom])
					check(o.chutes.is_empty(), "%s relâchés à %d %% de %.2f s (%s) : %s, %s" % [touches, part * 100.0, vide.air, debut, nom, o.chutes])
			print("Relâchés, %.2f s d'air, %s : %s" % [vide.air, touches, ", ".join(vus)])


func _bosses() -> void:
	for touche: String in ["S", "W", "D"]:
		for h: float in [0.25, 0.5]:
			var o: Dictionary = await _jouer(Rampe.new(14.0, 0.0, h), 13.0, [["bosse", touche, true]], false, 3.0)
			print("Bosse %.2f m, %s tenue : %.2f s en l'air, salto %.2f, vrille %.2f" % [h, touche, o.air, o.flip, o.vrille])
			check(o.flip < 0.1 and o.vrille < 0.3 and o.chutes.is_empty(), "petite bosse sans figure (%s, %.2f)" % [touche, h])
	var plat: Dictionary = await _jouer(Rampe.new(0.0, 0.0), 0.0, [["avant", "E", true], ["avant", "E", false]], false, 3.0)
	for f: Dictionary in plat.figures:
		check(f.points == 0, "sauter sur place ne rapporte rien")


func _receptions() -> void:
	# Salto lancé trop tard sur un petit saut : raté.
	var o: Dictionary = await _jouer(Rampe.new(14.0, 1.7), 13.0, [[0.38, "S", true]], true)
	_voir("Backflip lancé tard et tenu", o)
	var trop: Dictionary = await _jouer(Rampe.new(14.0, 2.6), 15.0, [[0.05, "S", true]], true)
	_voir("S tenue jusqu'au sol, gros saut", trop)
	var rate: Dictionary = await _jouer(Rampe.new(14.0, 1.7), 13.0, [[0.82, "S", true]], true)
	_voir("Salto lancé trop tard", rate)
	check(not rate.chutes.is_empty() and not rate.figures[-1].reussie and rate.figures[-1].points == 0, "réception ratée : chute, zéro point")


func _arriere() -> void:
	var o: Dictionary = await _jouer(Rampe.new(14.0, 1.7), 13.0, [[0.05, "D", true], [0.40, "D", false]], true)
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


## Des relâchers au hasard : tolérant, mais on peut rater.
func _hasard() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var ok := 0
	var n := 30
	var pire := 0.0
	for i in n:
		var quoi: Array = [["S"], ["W"], ["D"], ["S", "D"], ["S", "A"], ["W", "A"]][i % 6]
		var plan := []
		for t: String in quoi:
			var debut := rng.randf_range(0.02, 0.25)
			plan.append([debut, t, true])
			plan.append([debut + rng.randf_range(0.25, 1.0), t, false])
		var o: Dictionary = await _jouer(Rampe.new(14.0, 1.7), rng.randf_range(12.0, 15.0), plan, true)
		ok += int(o.chutes.is_empty())
		pire = maxf(pire, o.vif)
		if not o.chutes.is_empty():
			_voir("  raté %s %s" % ["+".join(quoi), plan], o)
	print("Au hasard : %d réceptions réussies sur %d, rotation max %.1f rad/s" % [ok, n, pire])
	check(ok >= n * 0.6, "tolérant : %d sur %d" % [ok, n])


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
