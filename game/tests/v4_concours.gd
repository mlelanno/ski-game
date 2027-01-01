extends "res://tests/ui_check.gd"
## Concours de figures, joué en entier : godot res://tests/v4_concours.tscn -- <station> [dossier de captures ou -] [big_air | big_air_varie] [niveau 0 à 2]
## Passage 1 : sauts sur place, sur une lèvre (0). Passage 2 : figures. Passage 3 : figure et chute, ou la même figure en big air (un frontflip si « varie », qui doit alors gagner en facile et en normal). Puis le tableau final.

const PAS := 1.0 / 60.0
## Une figure par taille : salto, vrille, durée de la touche (s).
const FIGURES := {"petit": [0.0, 1.0, 1.4], "moyen": [1.0, 0.0, 1.15], "grand": [0.0, 1.0, 2.0]}

var fin := {}
var vues := {}
var big := false
var varie := false
var mesure := {}                 ## envols et retombées déjà contrôlés
var tombe := false                ## chute au dernier passage


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	out = a[1] if a.size() > 1 and a[1] != "-" else ""
	big = a.size() > 2
	varie = big and a[2] == "big_air_varie"
	Save.persistent = false
	Save.settings = Save.DEFAULTS.duplicate(true)
	Save.settings.presentation_tele = false
	if a.size() > 3:
		Save.settings.difficulte_courses = int(a[3])
	Save.progress = {"derniere": a[0]}
	GameInput.install()
	seed(3)
	get_window().size = Vector2i(1600, 900)
	main = load("res://main.tscn").instantiate()
	main.scripted = true
	add_child(main)
	await wait(0.1)
	while not main.loaded():
		await get_tree().process_frame
	main.world.sky.auto_weather = false
	main.start()
	await wait(2.0)
	main.world.sky.hour = 10.5
	main.world.sky.set_weather(0, true)
	await _jouer()
	print("CONCOURS %s : %d échec(s)" % [a[0], bad])
	get_tree().quit(1 if bad else 0)


func _garde(nom: String) -> void:
	if out == "" or vues.has(nom):
		return
	vues[nom] = true
	main.world.update_view(main.cam)
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/concours_%s.png" % [out, nom])


## Une image de jeu à pas fixe, comme main.gd.
func _pas(co: Courses) -> void:
	if not co.retient(PAS):
		main._glide_step(PAS)
		main.cam.follow(main.skier.pos, main.skier.yaw, main.skier.speed(), PAS)
	co.suivre(PAS)


func _jouer() -> void:
	var co := main.courses
	var l: Array = []
	for j in 3:                            # le programme tourne d'un jour à l'autre
		if l.is_empty():
			co.composer(j)
			l = co.liste().filter(func(x: Dictionary) -> bool: return x.genre == "sauts")
	check(l.size() == 1, "le concours est au programme")
	if l.is_empty():
		return
	co.finie.connect(func(r: Dictionary) -> void: fin = r)
	l[0].format = "big_air" if big else "slopestyle"
	co.lancer(l[0])
	main.skier.crashed.connect(func(r: String) -> void: print("  chute : ", r, " en ", main.skier.pos - Vector3(l[0].depart.x, 0, l[0].depart.y)))
	await wait(1.5)
	await _garde("depart")
	main.set_process(false)
	var c: Concours = co.concours
	for n in 3:
		await _passage(co, c, n)
		if n == 0:
			if Courses.niveau() < 2:
				check(c.refaire() and c.phase == Concours.Phase.ATTENTE and c.totaux.is_empty(), "une manche se refait")
				await _passage(co, c, n)
			check(not c.refaire(), "pas une fois de plus")
		tombe = c.chutes > 0
		check(c.phase == Concours.Phase.NOTES, "passage %d noté : %s, total %d, figures %s, chutes %d" % [n + 1, c.notes, c.totaux[-1],
			c.figures.map(func(f: Dictionary) -> String: return "%s (%.1f m, propreté %.2f)" % [f.nom, f.hauteur, f.proprete]), c.chutes])
		var t := 0.0
		while is_instance_valid(c) and c.phase == Concours.Phase.NOTES and t < 8.0:
			_pas(co)
			t += PAS
			if t > 3.0:
				await _garde("notes%d" % (n + 1))
		if n < 2 or (is_instance_valid(c) and c.phase == Concours.Phase.RIVAUX):
			await _rivaux(co, c)
	check(not fin.is_empty(), "le concours se termine")
	if fin.is_empty():
		return
	print("  tableau : ", fin.tableau.map(func(x: Dictionary) -> String: return "%d %s %s %d %s" % [x.place, x.nom, x.pays, x.v, x.passages]), " médaille ", fin.medaille)
	check(c.totaux[0] == 0, "sauter sur place vaut 0")
	check(c.totaux[1] > (35 if big else 45), "de vraies figures sont payées : %d" % c.totaux[1])
	if varie:
		check(not c.repete and int(fin.valeur) == c.totaux[1] + c.totaux[2], "deux figures différentes, comptées en entier : %s" % [c.totaux])
		check((fin.medaille == 3) == (Courses.niveau() < 2), "l'or en facile et en normal, pas au plus dur : niveau %d, médaille %d" % [Courses.niveau(), fin.medaille])
	elif big:
		check(fin.medaille < 3, "répéter la même figure ne suffit pas : médaille %d" % fin.medaille)
		check(c.repete and int(fin.valeur) == c.totaux[1] + c.totaux[2], "deux meilleurs additionnés, figure répétée réduite : %s" % [c.totaux])
	elif tombe:                              # l'aide rattrape parfois le salto tenu trop longtemps
		check(c.totaux[2] > 0 and c.totaux[2] < c.totaux[1] * 0.6, "une chute coûte cher, sans tomber à zéro : %d" % c.totaux[2])
	check(big or int(fin.valeur) == c.totaux.max(), "la meilleure note compte")
	main.set_process(true)
	await wait(1.0)
	await _garde("tableau")


## Les rivaux : le premier passage se regarde, le second se coupe d'une touche.
func _rivaux(co: Courses, c: Concours) -> void:
	print("  provisoire : ", c.classer(mini(c.passage, 3)).map(func(x: Dictionary) -> String: return "%s %s=%d" % [x.nom, x.passages, x.v]))
	var t := 0.0
	var vol := 0
	var avant := false
	while c.phase == Concours.Phase.RIVAUX and t < 25.0:
		if c.passage == 2 and t > 1.0:
			Input.action_press("jump")
			c.suivre(PAS)
			Input.action_release("jump")
			break
		_pas(co)
		t += PAS
		if c.phase == Concours.Phase.RIVAUX:
			if c._skieur.airborne and not avant:
				vol += 1
			if avant and not c._skieur.airborne:
				print("    rival %s : vol prévu %.2f s, note %d, figure %s" % [c._file[c._rival].nom, c._vol, c._note(c._file[c._rival]), Concours.FIGURES[clampi((95 - c._note(c._file[c._rival])) / 8, 0, 3)]])
			avant = c._skieur.airborne
			if avant and c._skieur.air_time > c._vol * 0.5:
				await _garde("rival%d" % c._rival)
			check(c._skieur.fall_timer <= 0.0 or avant, "rival debout") if c._skieur.fall_timer > 0.0 else null
	check(c.phase == (Concours.Phase.ATTENTE if c.passage < 3 else Concours.Phase.FINI), "la suite après %.1f s, %d envols de rivaux, %s" % [t, vol, c._but() if c.passage < 3 else "fin"])


## Faut-il rester groupé pour finir le tour ? Sinon on s'ouvre, l'œil sur la réception.
func _groupe() -> bool:
	var a := main.skier.figure_air
	return absf(a.flip) + a.moment.length() / Tuning.FIG_INERTIE.x * a.reste < TAU


## Un passage. 0 : sauts sur place ; 1 : une figure par tremplin ; 2 : tête en bas à la réception.
func _passage(co: Courses, c: Concours, n: int) -> void:
	var s := main.skier
	var k := main.controls
	var t := 0.0
	var tremplins: Array = [c._saut] if big else main.world.parc.sites()[0].modules.filter(func(x: Dictionary) -> bool: return x.genre == "tremplin")
	var posee := false
	var avant := false
	while c.phase in [Concours.Phase.ATTENTE, Concours.Phase.PASSAGE] and t < 95.0:
		k.jump_held = false
		k.jump_released = false
		k.tuck = 0.0
		k.brake = 0.0
		k.steer = 0.0
		k.grab_a = false
		if c.phase == Concours.Phase.PASSAGE:
			if n == 0:
				if not posee:
					var m: Dictionary = main.world.parc.sites()[0].modules[0]
					var q: Vector2 = m.o + m.cap * (float(m.levre) - 0.3)
					s.place(q.x, q.y, Vector3(m.cap.x, 0.0, m.cap.y))
					check(not main.world.parc.levre(s.pos).is_empty(), "le sauteur est sur la lèvre")
					posee = true
				s.vel = Vector3(0.0, s.vel.y, 0.0)
				k.brake = 1.0
				var i := int(t * 60.0) % 90
				k.jump_held = i < 40
				k.jump_released = i == 40
			else:
				var ou := -99.0             # mètres depuis la lèvre du dernier tremplin abordé
				var m: Dictionary
				for x: Dictionary in tremplins:
					var d := (Vector2(s.pos.x, s.pos.z) - (x.o as Vector2)).dot(x.cap) - float(x.levre)
					if d > -4.0:
						ou = d
						m = x
				k.jump_held = ou > -4.0 and (ou < 0.0 or s.airborne)
				if s.airborne or (ou > -1.5 and ou < 0.0):
					var f: Array = [-1.0 if varie and n == 2 else 1.0, 0.0, (0.8 if m and m.taille == "moyen" else 0.45) if big else 9.0]
					if m and n == 1 and not big:
						f = FIGURES[m.taille]
					var tenue: bool = ou > -1.5 and (ou < 0.0 or s.air_time < f[2])
					k.brake = maxf(f[0], 0.0) * float(tenue)
					k.tuck = maxf(-f[0], 0.0) * float(tenue)
					k.steer = f[1] * float(tenue)
					k.grab_a = ou > 0.0 and s.air_time > 0.25 and s.figure_air.reste > 0.4 and f[2] < 9.0 and _groupe()
					if s.air_time > 0.9 and ou > 0.0 and m.taille == "grand":
						await _garde("passage%d" % (n + 1))
				else:
					k.tuck = 1.0
					var q := Vector2(s.pos.x, s.pos.z) - (c.e.depart as Vector2)
					var vise := atan2(-c.e.cap.x, -c.e.cap.y) + clampf(q.dot(Vector2(-c.e.cap.y, c.e.cap.x)) * 0.06, -0.35, 0.35)
					k.steer = clampf(-wrapf(vise - s.yaw - (PI if s.arriere else 0.0), -PI, PI) * 2.5, -1.0, 1.0)
			if s.airborne != avant and n and big and (s.airborne or c._passe(s) > 0.0) and not mesure.has(n * 2 + int(avant)):
				mesure[n * 2 + int(avant)] = true
				var m: Dictionary = c._saut
				var d := c._passe(s)
				if s.airborne:
					check(d > -1.0 and d < 1.0, "envol à la lèvre (%.1f m), %s" % [d, m.taille])
				else:
					check(d > float(m.genou) - float(m.levre) and d < float(m.long) - float(m.levre),
						"retombée à %.1f m, réception de %.1f à %.1f m" % [d, float(m.genou) - float(m.levre), float(m.long) - float(m.levre)])
			if s.airborne != avant and n:
				print("    %s %.1f m/s, %.2f s ; prévu %.1f m/s, %.2f s" % ["envol" if s.airborne else "pose", s.speed(), s.air_time, tremplins[0].allure, tremplins[0].air])
			avant = s.airborne
		var posees := c.figures.size()
		_pas(co)
		if out and c.phase == Concours.Phase.PASSAGE and c.figures.size() > posees and not vues.has("ecran") and "flip" in c.figures[-1].nom:
			vues.ecran = true                # l'écran du stade, avec le nom de la figure
			for i in 3:
				await get_tree().process_frame
			c.stade._vue.get_texture().get_image().save_png(out + "/concours_ecran.png")
		t += PAS
