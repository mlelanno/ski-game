extends Node
## Son : godot --headless --path game res://tests/v3_son.tscn
## Rendu à écouter et à mesurer (fenêtre, sans --headless) :
##   godot --path game --fixed-fps 30 --write-movie D:/…/rendu.avi res://tests/v3_son.tscn -- rendu [situations]
## Chaque situation dure SPAN secondes et part de la vraie physique de glisse.
## Quitte avec le code 1 au moindre échec.

const SPAN := 60.0
const SNOWS := {   # profondeur, dureté, humidité
	"poudreuse": [0.45, 0.05, 0.0], "damée": [0.0, 0.52, 0.0], "glace": [0.0, 0.97, 0.0], "lourde": [0.40, 0.14, 1.0],
}
## Nom -> neige, pente (degrés), braquage, recherche de vitesse, vent (m/s), arbres, frein,
## vitesse tenue (m/s, à 20 % près).
const SCENES := {
	"damee_lente": ["damée", 7.0, 0.35, 0.0, 1.0, 0, 0.0, 5.0],
	"damee_rapide": ["damée", 17.0, 0.45, 0.6, 2.0, 0, 0.0, 20.0],
	"poudreuse_lente": ["poudreuse", 14.0, 0.4, 0.0, 1.0, 14, 0.0, 7.0],
	"poudreuse_rapide": ["poudreuse", 27.0, 0.4, 0.6, 2.0, 0, 0.0, 17.0],
	"glace": ["glace", 14.0, 0.5, 0.0, 2.0, 0, 0.0, 14.0],
	"lourde": ["lourde", 18.0, 0.45, 0.3, 1.0, 0, 0.0, 10.0],
	"derapages": ["damée", 18.0, 0.8, 0.0, 1.0, 0, 1.0, 12.0],
	"vent_fort": ["damée", 0.0, 0.0, 0.0, 19.0, 0, 0.0, 0.0],
	"foret": ["damée", 0.0, 0.0, 0.0, 4.0, 24, 0.0, 0.0],
	"torrent": ["damée", 0.0, 0.0, 0.0, 1.0, 6, 0.0, 0.0],
	"telesiege": ["damée", 0.0, 0.0, 0.0, 3.0, 0, 0.0, 0.0],
	"bruits_brefs": ["damée", 0.0, 0.0, 0.0, 0.5, 0, 0.0, 0.0],
	"musique": ["damée", 0.0, 0.0, 0.0, 0.5, 0, 0.0, 0.0],
}


class Slope extends StationData:
	var tan_ := 0.0
	var near: Array = []

	func _init(deg: float, count := 0) -> void:
		tan_ = tan(deg_to_rad(deg))
		half = Vector2.ONE * 60000.0
		for i in count:
			near.append(Vector3(9000.0, 9000.0, 0.3))

	func height_at(_x: float, z: float) -> float:
		return -z * tan_

	func piste_distance(_x: float, _z: float) -> float:
		return 20.0

	func trees_near(_x: float, _z: float) -> Array:
		return near


class Fixed extends SnowField:
	func _init(kind: String) -> void:
		_out.depth = SNOWS[kind][0]
		_out.hardness = SNOWS[kind][1]
		_out.wet = SNOWS[kind][2]
		_out.piste = kind in ["damée", "glace"]

	func sample(_x: float, _z: float) -> Sample:
		return _out

	func relief_at(_x: float, _z: float) -> float:
		return 0.0

	func carve(_p: Vector3, _r: Vector3, _e: float, _s: float, _b: bool, _l := 0.0) -> void:
		pass


class Air extends RefCounted:
	var blow := Vector3.ZERO
	var hour := 11.0
	var falling := 0.0
	var time := 0.0

	func wind_at(_p: Vector3) -> Vector3:
		return blow

	func gust() -> float:
		return clampf(0.5 + 0.35 * sin(time * 0.53) + 0.25 * sin(time * 1.31 + 1.7), 0.0, 1.0)

	func snowfall() -> float:
		return falling


class Place extends Node:
	var sky := Air.new()
	var station: Slope
	var water: Water


var failed := 0
var passed := 0
var _place := Place.new()
var _snow: Fixed
var _skier: Skier
var _t := 0.0
var _names: Array = SCENES.keys()
var _now := -1
var _shot := 0


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  ÉCHEC : ", what)


func _ready() -> void:
	Save.persistent = false
	Save.settings.music = 0.0
	add_child(_place)
	if "rendu" in OS.get_cmdline_user_args():
		Sfx._mute = false
		var asked := _names.filter(func(n: String) -> bool: return n in OS.get_cmdline_user_args())
		if asked:
			_names = asked
		return
	set_process(false)
	_files()
	_draws()
	_mix()
	_places()
	_leave()
	print("%d vérifications réussies, %d échecs" % [passed, failed])
	await get_tree().process_frame
	get_tree().quit(1 if failed else 0)


func _leave() -> void:
	if _snow:
		_snow.free()
		_snow = null
	if _place.water:
		var fx := _place.water.fx   # jamais installé ici : ses nœuds n'ont pas de parent
		for o: Node in [fx._cut_root, fx._cut, fx]:
			o.free()
		_place.water.free()
		_place.water = null


## Installe une situation, le skieur lancé dans la pente.
func _set_scene(n: String) -> void:
	_leave()
	var d: Array = SCENES[n]
	_place.station = Slope.new(d[1], d[5])
	_place.sky.blow = Vector3(d[4], 0, 0)
	_snow = Fixed.new(d[0])
	_skier = Skier.new()
	_skier.setup(_place.station, _snow)
	_skier.place(0, 0, Vector3.BACK)
	_skier.vel = Vector3.BACK * float(d[7])
	if n == "torrent":
		var r := WaterReach.new()
		r.axis = PackedVector2Array([Vector2(8, -20), Vector2(9, 0), Vector2(8, 20)])
		r.width = 4.0
		r.bound()
		_place.water = Water.new()
		_place.water.reaches.append(r)


## Une image de la situation : la vraie physique, puis le mélange.
func _step(n: String, t: float, delta: float) -> void:
	var d: Array = SCENES[n]
	_place.sky.time = t
	if n == "telesiege":
		Sfx.ride(5.0, Vector3(0, 20, t * 5.0), false, false, _place, delta)
		return
	if d[1] > 0.0:
		var c := Skier.Controls.new()
		c.steer = d[2] * signf(sin(t * TAU / 5.0)) * smoothstep(0.0, 0.4, absf(sin(t * TAU / 5.0)))
		c.tuck = d[3]
		c.brake = d[6] if fposmod(t, 6.0) > 4.0 else 0.0
		for i in 4:
			_skier.step(delta / 4.0, c)
		# La pente et le braquage viennent de la physique ; seule l'allure est tenue.
		var aim: float = d[7] * (1.0 + 0.2 * sin(t * 0.11))
		_skier.vel *= 1.0 + clampf(aim / maxf(_skier.speed(), 1.0) - 1.0, -0.8, 0.8) * minf(delta * 2.0, 1.0)
	_skier.wind = _place.sky.blow
	Sfx.follow(_skier, _place, delta)


func _files() -> void:
	for n: String in Sfx.LEVEL:
		var lengths: Array[float] = []
		for p: AudioStreamPlayer in Sfx._loops[n]:
			lengths.append(p.stream.get_length())
			check(p.stream.get_length() >= 15.0, "%s : boucle de 15 s au moins (%.1f)" % [n, p.stream.get_length()])
			check((p.stream as AudioStreamOggVorbis).loop, "%s : boucle active" % n)
		check(lengths.size() == 2 and Sfx._loops[n][0].stream != Sfx._loops[n][1].stream, "%s : deux prises" % n)
	for n: String in Sfx.SHOTS:
		for s: AudioStream in Sfx._shots[n]:
			check(s != null and s.get_length() > 0.04 and s.get_length() < 3.0, "%s : bruit bref lisible" % n)
	for n: String in Sfx.MUSIC:
		check(Sfx._sound(n).get_length() > 120.0, "%s : morceau entier" % n)


func _draws() -> void:
	for n: String in Sfx.SHOTS:
		var seen := {}
		var twice := 0
		var before := -1
		for i in 400:
			var k: int = Sfx._draw(n)
			seen[k] = true
			twice += int(k == before)
			before = k
		var count: int = Sfx._shots[n].size()
		check(seen.size() == count, "%s : toutes les variantes sortent" % n)
		check(count == 1 or twice == 0, "%s : jamais deux fois la même" % n)


func _follow_still(kind: String, v: float, slip := 0.0, edge := 0.0) -> void:
	_leave()
	_place.station = Slope.new(10.0)
	_place.sky.blow = Vector3.ZERO
	_skier = Skier.new()
	_skier.depth = SNOWS[kind][0]
	_skier.hardness = SNOWS[kind][1]
	_skier.wet = SNOWS[kind][2]
	_skier.vel = Vector3(0, 0, v)
	_skier.slip = slip
	_skier.edge = edge
	Sfx.follow(_skier, _place, 0.016)


func _mix() -> void:
	var own := {"poudreuse": "glisse_poudre", "damée": "glisse_damee", "glace": "glisse_glace", "lourde": "glisse_lourde"}
	for kind: String in SNOWS:
		var last := -1.0
		var wind := -1.0
		for v: float in [0.0, 2.0, 5.0, 9.0, 14.0, 20.0, 28.0, 36.0]:
			_follow_still(kind, v)
			var g: Dictionary = Sfx._goal
			check(g[own[kind]] >= last, "%s : la glisse monte avec la vitesse (%d m/s)" % [kind, v])
			last = g[own[kind]]
			var air := Vector3(g.vent_doux, g.vent, g.vent_fort).length()
			check(air >= wind - 0.02, "vent : monte avec la vitesse (%d m/s)" % v)
			wind = air
			for n: String in g:
				check(is_finite(g[n]) and g[n] >= 0.0 and g[n] <= 1.6, "%s : niveau borné" % n)
		for other: String in Sfx.GLIDES:
			if other != own[kind]:
				check(Sfx._goal[other] < 0.35 * Sfx._goal[own[kind]], "%s : %s en retrait" % [kind, other])
		_follow_still(kind, 0.0)
		check(Sfx._goal[own[kind]] < 0.02, "%s : silence à l'arrêt" % kind)
	_follow_still("glace", 12.0, 5.0)
	var hard: float = Sfx._goal.derapage
	_follow_still("poudreuse", 12.0, 5.0)
	check(Sfx._goal.derapage < 0.45 * hard, "dérapage feutré en poudreuse, crissant sur la glace")
	_follow_still("damée", 14.0, 0.0, 0.9)
	check(Sfx._goal.carre > 0.5, "carre audible en virage")
	_skier.airborne = true
	Sfx.follow(_skier, _place, 0.016)
	for n: String in Sfx.GLIDES + ["carre", "derapage"]:
		check(Sfx._goal[n] == 0.0, "%s : muet en l'air" % n)


func _places() -> void:
	_set_scene("torrent")
	for i in 200:
		Sfx.follow(_skier, _place, 0.1)
	check(Sfx._goal.torrent > 0.3, "eau vive audible à 8 m")
	_skier.pos.x = 400.0
	for i in 200:
		Sfx.follow(_skier, _place, 0.1)
	check(Sfx._goal.torrent < 0.02, "eau vive muette à 400 m")
	_set_scene("foret")
	for i in 200:
		Sfx.follow(_skier, _place, 0.1)
	check(Sfx._goal.foret > 4.0 * Sfx._goal.sommet, "forêt sous les arbres")
	_skier.mode = Skier.Mode.PEAUX
	_skier.vel = Vector3(0, 0, 1.0)
	Sfx._last.step = -1
	Sfx.follow(_skier, _place, 0.1)
	_skier.push_phase = 0.6
	Sfx.follow(_skier, _place, 0.1)
	check(Sfx._last.step >= 0, "pas en montée")
	Sfx.ride(5.0, Vector3.ZERO, false, true, _place, 0.016)
	var inside: float = Sfx._goal.vent
	Sfx.ride(5.0, Vector3.ZERO, false, false, _place, 0.016)
	check(Sfx._goal.remontee > 0.9 and inside <= Sfx._goal.vent, "remontée audible, vent étouffé en cabine")
	Sfx.quiet()
	check(Sfx._goal.remontee == 0.0, "silence des machines au menu")


func _process(delta: float) -> void:
	var i := int(_t / SPAN)
	if i >= _names.size():
		set_process(false)
		_leave()
		Sfx.set_process(false)
		Sfx._exit_tree()
		await get_tree().create_timer(0.5).timeout
		get_tree().quit()
		return
	var n: String = _names[i]
	var t := _t - i * SPAN
	if i != _now:
		_now = i
		_shot = 0
		print("SCENE %s %.3f" % [n, _t])
		_set_scene(n)
		Save.settings.music = 0.5 if n == "musique" else 0.0
	_t += delta
	_step(n, t, delta)
	if n == "bruits_brefs" and t > _shot * 1.4 + 1.0:
		var all: Array = Sfx.SHOTS.keys()
		print("BREF %s %.3f" % [all[(_shot / 2) % all.size()], _t])
		Sfx.play(all[(_shot / 2) % all.size()])
		_shot += 1
	if int(_t) != int(_t - delta) and int(_t) % 10 == 6:
		print("  %s %.1f m/s dérapage %.1f carre %.2f" % [n, _skier.speed(), _skier.slip, _skier.edge])
