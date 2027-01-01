extends "res://tests/ui_check.gd"
## Le départ des épreuves : poussée, synchronisation, rivaux, et planche vue de côté.
## godot --fixed-fps 60 --path game res://tests/v4_depart.tscn -- <station> <genre> [image.png]

const INSTANTS := [-1.6, -0.25, 0.10, 0.22, 0.34, 0.50, 0.75, 1.1, 1.5, 2.0, 2.6, 3.4]

var _cote := false
var _fixe: Array = []


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	process_priority = 100
	Save.persistent = false
	Save.settings = Save.DEFAULTS.duplicate(true)
	Save.settings.presentation_tele = false
	Save.progress = {"derniere": a[0]}
	GameInput.install()
	seed(3)
	get_window().size = Vector2i(1280, 720)
	main = load("res://main.tscn").instantiate()
	main.scripted = true
	add_child(main)
	await wait(0.1)
	while not main.loaded():
		await get_tree().process_frame
	main.world.sky.auto_weather = false
	main.start()
	await wait(1.0)
	main.world.sky.hour = 10.5
	main.world.sky.set_weather(0, true)
	var co := main.courses
	co.arreter()
	var fil := Thread.new()              # comme au chargement : calculs à part, puis pose
	fil.start(co.calculer)
	while fil.is_alive():
		await get_tree().process_frame
	fil.wait_to_finish()
	co.dresser()
	check(co.liste().size() >= 3, "programme calculé dans un fil : %d épreuves" % co.liste().size())
	await _essais(a)
	print("DÉPART %s %s : %d échec(s)" % [a[0], a[1], bad])
	get_tree().quit(1 if bad else 0)


func _essais(a: PackedStringArray) -> void:
	var e := _trouver(a[1])
	check(not e.is_empty(), "%s : une épreuve de %s" % [a[0], a[1]])
	if e.is_empty():
		return
	if a.size() > 2:
		await _planche(e, a[2])
	else:
		await _mesurer(e)


func _trouver(genre: String) -> Dictionary:
	var co := main.courses
	for j in 10:
		co.composer(co.jour() + j)
		for q in co.liste():
			if q.genre == genre:
				co._jour = co.jour()
				return q
	return {}


func _process(_d: float) -> void:
	if _fixe:
		main.cam.look_at_from_position(_fixe[0], _fixe[1])
	if not _cote:
		return
	var p := main.skier.view_pos
	var f := Vector3(main.courses._cap)
	var r := f.cross(Vector3.UP)
	var plusieurs: bool = main.courses.epreuve.get("genre", "") in Depart.GRILLE
	var o := p - r * (4.0 if not plusieurs else 3.2) + f * (0.6 if not plusieurs else 4.2) + Vector3(0, 1.1 if not plusieurs else 2.6, 0)
	o.y = maxf(o.y, main.world.station.height_at(o.x, o.z) + 0.9)
	main.cam.look_at_from_position(o, p + f * 0.5 + Vector3(0, 0.75, 0))


## Attend l'instant `t` par rapport au signal.
func _jusqua(t: float) -> void:
	var co := main.courses
	while co.phase != Courses.Phase.LIBRE and (maxf(co.depuis, co.temps) if co.phase == Courses.Phase.COURSE else -co.compte) < t:
		await get_tree().process_frame


## Joue un départ : `appui` : moment où la touche s'enfonce, INF pour jamais. Rend les vitesses à 0,5, 1 et 2 s.
func _partir(e: Dictionary, appui: float) -> Array:
	main.controls.tuck = 0.0
	main.courses.lancer(e)
	await get_tree().process_frame
	var o := main.skier.pos
	var vites := []
	for t: float in [-0.5, 0.5, 1.0, 2.0, 3.0]:
		if appui < t and main.controls.tuck == 0.0:
			await _jusqua(appui)
			main.controls.tuck = 1.0
		await _jusqua(t)
		vites.append(main.skier.speed())
	vites.append(main.skier.pos.distance_to(o))
	return vites


func _mesurer(e: Dictionary) -> void:
	var co := main.courses
	var une: bool = e.genre in Depart.PORTILLON
	var d := {}
	for q: Array in [["tenue", -2.5, Depart.BON], ["trop tôt", -0.4, Depart.RATE], ["parfait", 0.05 if une else 0.16, Depart.PARFAIT],
			["bon", 0.24 if une else 0.36, Depart.BON], ["tardif", 0.7, Depart.TARDIF]]:
		var v: Array = await _partir(e, q[1])
		d[q[0]] = v[5]
		print("      %s : %s, %.1f m en 3 s, « %s », chrono %.2f" % [q[0], ", ".join(v.slice(0, 5).map(func(x: float) -> String: return "%.1f" % x)), v[5], co.mot, co.temps])
		check(v[0] == 0.0 and v[3] >= 5.0 and co.qualite == q[2], "%s : %.1f m/s à 2 s" % [q[0], v[3]])
		check(co.temps < co.depuis - 0.1 if une else absf(co.temps - co.depuis) < 0.05, "chrono lancé %s" % ("au portillon" if une else "au signal"))
	check(d.parfait > d.bon and d.bon > d.tardif and d.parfait > d.tenue and d.parfait > d["trop tôt"], "le timing se sent")
	check(d.parfait - d.tardif < 9.0, "sans décider seul : %.1f m entre parfait et tardif" % (d.parfait - d.tardif))
	main.controls.tuck = 0.0
	co.lancer(e)
	await _jusqua(5.0)
	check(co.qualite == Depart.TARDIF and main.skier.speed() > 4.0, "sans appui, il part quand même : %.1f m/s à 5 s" % main.skier.speed())
	if co.rivaux:
		main.controls.tuck = 0.0
		co.lancer(e)
		await _jusqua(-0.1)
		var bouge := false
		for r in co.rivaux:
			bouge = bouge or r.pnj.v > 0.3
		check(not bouge, "les rivaux attendent le signal")
		await _jusqua(0.6)
		var l := co.rivaux.map(func(r: Dictionary) -> float: return snappedf(r.pnj.v, 0.1))
		check(l.min() > 0.8, "rivaux à 0,6 s : %s" % str(l))
		await _jusqua(2.0)
		l = co.rivaux.map(func(r: Dictionary) -> float: return snappedf(r.pnj.v, 0.1))
		check(l.min() > 4.5, "rivaux à 2 s : %s" % str(l))
	co.arreter()
	await wait(0.3)
	check(main.cam.pres == 0.0 and main.model.depart < 0.0, "pose et caméra rendues")


func _planche(e: Dictionary, nom: String) -> void:
	for cote: bool in [true, false]:
		main.controls.tuck = 0.0
		main.courses.lancer(e)
		_cote = cote
		main.hud.visible = not cote
		var planche := Image.create_empty(4 * 640, 3 * 360, false, Image.FORMAT_RGB8)
		for i in INSTANTS.size():
			if INSTANTS[i] > 0.05:
				main.controls.tuck = 1.0
			await _jusqua(INSTANTS[i])
			await RenderingServer.frame_post_draw
			var im := get_viewport().get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			im.resize(640, 360, Image.INTERPOLATE_LANCZOS)
			planche.blit_rect(im, Rect2i(0, 0, 640, 360), Vector2i(i % 4 * 640, i / 4 * 360))
		planche.save_png(nom.get_basename() + ("_cote" if cote else "_joueur") + ".png")
		main.courses.arreter()
		await wait(1.2)
