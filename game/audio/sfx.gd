extends Node
## Sons du jeu : de vrais enregistrements libres, montés par pipeline/audio.py (auteurs dans
## docs/credits/v3_son.md). Chaque boucle existe en deux prises de durées différentes qui se
## croisent sans cesse ; chaque bruit bref est tiré parmi ses variantes, jamais deux fois la même.
## Bus : Glisse et Ambiance passent par un filtre qui se ferme quand il neige.

## Niveau maximal de chaque couche. C'est ici qu'on refait le mixage à l'oreille.
const LEVEL := {
	"glisse_damee": 1.05, "glisse_poudre": 0.95, "glisse_glace": 0.90, "glisse_lourde": 1.00,
	"carre": 1.00, "derapage": 1.05, "eau_glisse": 1.10,
	"vent_doux": 0.75, "vent": 0.95, "vent_fort": 1.15,
	"foret": 0.70, "sommet": 0.65, "remontee": 0.70, "torrent": 0.90,
	"moteur_bas": 0.85, "moteur_haut": 0.90, "voile": 0.80,
}
const AMBIENT := ["vent_doux", "vent", "vent_fort", "foret", "sommet", "remontee", "torrent"]
const GLIDES := ["glisse_damee", "glisse_poudre", "glisse_glace", "glisse_lourde", "eau_glisse"]
## Nom demandé par le jeu -> fichier, nombre de variantes, niveau.
const SHOTS := {
	"chime": ["chime", 1, 0.9], "secret": ["secret", 1, 1.0], "click": ["click", 4, 0.8],
	"hover": ["hover", 3, 0.8], "gate": ["gate", 3, 0.8], "miss": ["miss", 2, 0.9], "photo": ["photo", 3, 1.0],
	"jump": ["saut", 4, 0.8], "land": ["reception", 6, 1.0], "land_soft": ["reception_douce", 5, 1.0],
	"crash": ["chute", 4, 1.0], "tree": ["arbre", 5, 1.0], "wall": ["roche", 4, 1.0], "metal": ["metal", 5, 0.5],
	"pole": ["baton", 6, 0.6], "step": ["pas", 8, 0.8], "ice": ["glace", 6, 0.9], "water": ["eau", 6, 0.9],
	"bird": ["mesange", 5, 0.6], "woodpecker": ["pic", 3, 0.5], "raven": ["corbeau", 3, 0.6], "pylon": ["pylone", 5, 0.6],
	"voile_claque": ["voile_claque", 4, 0.9],
	"clameur": ["clameur", 3, 1.0], "cloches": ["cloches", 3, 0.7], "bip": ["bip", 1, 0.7], "bip_long": ["bip_long", 1, 0.8],
	"portillon": ["portillon", 3, 1.0], "souffle_effort": ["souffle_effort", 3, 0.8],
}
const MUSIC := ["musique_1", "musique_2"]
const CLEAR := 20000.0         ## filtre ouvert (Hz)
const MUFFLED := 3200.0        ## filtre en pleine tempête de neige
const SLOW := 6500.0           ## filtre de la glisse au pas : la neige chuinte à peine
const HUSH := 0.45             ## part de l'ambiance étouffée quand il neige
const TORRENT_FAR := 90.0      ## portée d'une eau vive (m)

var _loops := {}               ## couche -> ses deux lecteurs
var _goal := {}
var _gain := {}
var _pitch := {}
var _shots := {}
var _last := {}                ## couche brève -> dernière variante jouée
var _pool: Array[AudioStreamPlayer] = []
var _music: AudioStreamPlayer
var _tune := -1
var _rest := 4.0               ## silence avant le prochain morceau (s)
var _filters: Array[AudioEffectLowPassFilter] = []
var _mute := false             ## pas de carte son : tests et serveur
var _clock := 0.0
var _snowing := 0.0
var _pace := 0.0               ## vitesse de glisse, 0..1, pour la clarté du son
var _woods := 0.0
var _stream := 0.0
var _look := 0.0
var _side := 0.0
var _beat := 0.0
var _bird_in := 12.0
var _soft := false
var _water: Object
var _ride_from := Vector3.INF
var _pylon_in := 60.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_mute = DisplayServer.get_name() == "headless"
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -1.0
	AudioServer.add_bus_effect(0, limiter)
	for bus: String in ["Glisse", "Ambiance", "Effets", "Musique"]:
		var i := AudioServer.bus_count
		AudioServer.add_bus(i)
		AudioServer.set_bus_name(i, bus)
		if bus in ["Glisse", "Ambiance"]:
			var f := AudioEffectLowPassFilter.new()
			f.cutoff_hz = CLEAR
			f.resonance = 0.4
			AudioServer.add_bus_effect(i, f)
			_filters.append(f)
	for n: String in LEVEL:
		var pair: Array[AudioStreamPlayer] = []
		for k in 2:
			var s: AudioStreamOggVorbis = _sound("%s_%d" % [n, k + 1])
			s.loop = true
			pair.append(_player(s, "Ambiance" if n in AMBIENT else "Glisse"))
		_loops[n] = pair
		_goal[n] = 0.0
		_gain[n] = 0.0
		_pitch[n] = 1.0
	_music = _player(null, "Musique")
	for n: String in SHOTS:
		var list: Array[AudioStream] = []
		for k: int in SHOTS[n][1]:
			list.append(_sound("%s_%d" % [SHOTS[n][0], k + 1]))
		_shots[n] = list
		_last[n] = -1
	for i in 16:
		_pool.append(_player(null, "Effets"))


func _sound(file: String) -> AudioStreamOggVorbis:
	return load("res://audio/%s.ogg" % file)


func _player(stream: AudioStream, bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = bus
	p.volume_linear = 0.0
	add_child(p)
	return p


func _exit_tree() -> void:
	for pair: Array in _loops.values() + [_pool, [_music]]:
		for p: AudioStreamPlayer in pair:
			p.stop()


## Joue un bruit bref. Variante, hauteur et force changent à chaque fois.
func play(sound: String, volume := 1.0, pitch := 1.0) -> void:
	if sound == "land" and _soft:
		sound = "land_soft"
	var i := _draw(sound)
	if _mute:
		return
	for p in _pool:
		if not p.playing:
			var several: bool = _shots[sound].size() > 1
			p.stream = _shots[sound][i]
			p.volume_linear = volume * float(SHOTS[sound][2]) * (randf_range(0.84, 1.12) if several else 1.0)
			p.pitch_scale = pitch * (randf_range(0.94, 1.06) if several else 1.0)
			p.play()
			return


## Tire une variante différente de la précédente.
func _draw(sound: String) -> int:
	var n: int = _shots[sound].size()
	var i := 0
	if n > 1:
		i = randi() % n if _last[sound] < 0 else (int(_last[sound]) + 1 + randi() % (n - 1)) % n
	_last[sound] = i
	return i


## Suit la glisse, à chaque image.
func follow(s: Skier, world: Node, delta: float) -> void:
	_listen(world.get("water"))
	_ride_from = Vector3.INF
	_goal.remontee = 0.0
	_snowing = world.sky.snowfall()
	var v := s.speed()
	_pace = clampf(v / 14.0, 0.0, 1.0)
	var press := clampf(0.45 + 0.55 * s.load_, 0.2, 1.5)
	var wet_feet := s.water_kind == Skier.Wet.OPEN
	var on_snow := 0.0 if s.airborne or wet_feet or (s.mode == Skier.Mode.MARCHE and s.fall_timer <= 0.0) else 1.0
	var run := pow(smoothstep(0.2, 16.0, v), 0.55) * press * on_snow * (1.0 if s.fall_timer <= 0.0 else 0.5)
	# Mélange des neiges : quatre parts dont la somme des énergies fait 1.
	var ice := smoothstep(0.66, 0.95, s.hardness)
	var heavy := smoothstep(0.30, 0.75, s.wet) * (1.0 - ice)
	var fluff := s.softness() * (1.0 - heavy) * (1.0 - ice)
	_soft = s.softness() > 0.4
	_goal.glisse_glace = run * sqrt(ice)
	_goal.glisse_lourde = run * sqrt(heavy)
	_goal.glisse_poudre = run * sqrt(fluff) * 0.62
	_goal.glisse_damee = run * sqrt(maxf(1.0 - ice - heavy - fluff, 0.0)) * 0.8
	var skid := clampf(s.slip / 6.0, 0.0, 1.0) * on_snow
	_goal.derapage = pow(skid, 0.8) * smoothstep(0.5, 5.0, v) * press * (1.0 - 0.75 * fluff) * (0.75 + 0.35 * ice)
	_goal.carre = absf(s.edge) * smoothstep(4.0, 16.0, v) * press * on_snow * (1.0 - skid) * (1.0 - 0.85 * fluff)
	_goal.eau_glisse = smoothstep(0.5, 9.0, v) if wet_feet and not s.airborne else 0.0
	# Une vraie prise supporte mal d'être transposée : la vitesse joue surtout sur la clarté.
	for n: String in GLIDES:
		_pitch[n] = 0.90 + 0.22 * clampf(v / 32.0, 0.0, 1.0)
	_pitch.carre = 0.92 + 0.18 * clampf(v / 26.0, 0.0, 1.0)
	_pitch.derapage = 0.92 + 0.14 * skid
	_air(s.wind - s.vel, s.wind, s.pos, world, delta)
	for n: String in ["moteur_bas", "moteur_haut", "voile"]:
		_goal[n] = 0.0
	if s.engin:
		s.engin.sons(s)
	else:
		_feet(s, v)


## Remontée : l'air passe, les galets roulent, un pylône claque de temps en temps.
func ride(speed: float, at: Vector3, standing: bool, inside: bool, world: Node, delta: float) -> void:
	for n: String in LEVEL:
		_goal[n] = 0.0
	_snowing = world.sky.snowfall()
	_pace = 0.3
	_goal.glisse_damee = 0.35 if standing else 0.0
	_pitch.glisse_damee = 0.92
	var wind: Vector3 = world.sky.wind_at(at)
	_air(wind + Vector3(speed, 0, 0), wind, at, world, delta)
	_goal.remontee = 0.45 if standing else 1.0
	if inside:
		for n: String in ["vent_doux", "vent", "vent_fort", "foret", "sommet", "torrent"]:
			_goal[n] *= 0.35
	if _ride_from == Vector3.INF:
		play("metal", 0.7)
		_pylon_in = randf_range(30.0, 70.0)
	else:
		_pylon_in -= at.distance_to(_ride_from)
		if _pylon_in < 0.0:
			_pylon_in = randf_range(70.0, 140.0)
			play("pylon", 0.5 if inside or standing else 0.9)
	_ride_from = at


func quiet() -> void:
	for n: String in LEVEL:
		_goal[n] = 0.0
	_goal.vent_doux = 0.45
	_snowing = 0.0
	_ride_from = Vector3.INF


## Vent ressenti (trois forces fondues l'une dans l'autre), forêt, sommet et eau vive.
func _air(felt: Vector3, wind: Vector3, at: Vector3, world: Node, delta: float) -> void:
	var a := felt.length()
	var blow := 1.0 + 0.35 * (float(world.sky.gust()) - 0.4)
	_goal.vent_doux = (0.14 + 0.86 * smoothstep(0.0, 12.0, a)) * (1.0 - 0.7 * smoothstep(12.0, 26.0, a))
	_goal.vent = smoothstep(5.0, 21.0, a) * (1.0 - 0.4 * smoothstep(26.0, 44.0, a)) * blow
	_goal.vent_fort = pow(smoothstep(11.0, 40.0, a), 0.9) * blow
	for n: String in ["vent_doux", "vent", "vent_fort"]:
		_pitch[n] = 0.94 + 0.16 * clampf(a / 40.0, 0.0, 1.0)
	_look -= delta
	if _look < 0.0:
		_look = 0.35
		_woods = lerpf(_woods, smoothstep(2.0, 22.0, world.station.trees_near(at.x, at.z).size()), 0.25)
		_stream = lerpf(_stream, _torrent_near(world.get("water"), Vector2(at.x, at.z)), 0.3)
	var calm := 1.0 - HUSH * _snowing
	_goal.foret = _woods * (0.5 + 0.5 * smoothstep(0.0, 9.0, wind.length())) * calm
	_goal.sommet = (1.0 - _woods) * (0.35 + 0.65 * smoothstep(2.0, 14.0, wind.length())) * calm
	_goal.torrent = _stream * calm
	_bird_in -= delta
	if _bird_in < 0.0:
		_bird_in = randf_range(9.0, 34.0)
		if _snowing < 0.05 and a < 14.0 and absf(world.sky.hour - 12.5) < 4.5:
			if _woods > 0.4:
				play("bird" if randf() < 0.75 else "woodpecker", randf_range(0.4, 1.0))
			elif randf() < 0.3:
				play("raven", randf_range(0.3, 0.9))


## Proximité de l'eau vive la plus proche, 0..1.
func _torrent_near(water: Water, at: Vector2) -> float:
	if water == null:
		return 0.0
	var best := TORRENT_FAR
	var loud := 1.0
	for r in water.reaches:
		if at.distance_to(r.center) - r.radius > best:
			continue
		for i in range(0, r.axis.size(), 6):
			var d := at.distance_to(r.axis[i])
			if d < best:
				best = d
				loud = clampf(0.45 + r.width * 0.08, 0.5, 1.0)
	return pow(1.0 - best / TORRENT_FAR, 2.0) * loud


## Planté de bâton au changement d'appui et à chaque poussée ; un pas par ski en montée.
func _feet(s: Skier, v: float) -> void:
	var before := _beat
	_beat = s.push_phase
	if s.airborne or s.fall_timer > 0.0:
		return
	var stepped := int(before * 2.0) != int(s.push_phase * 2.0)
	if s.mode != Skier.Mode.GLISSE:
		if v > 0.15 and stepped:
			play("step", 0.8 + 0.2 * s.hardness + (0.06 * v if s.mode == Skier.Mode.MARCHE else 0.0), lerpf(1.04, 0.90, s.softness()))
		return
	if s.pushing > 0.5 and stepped and (not s.board or s.push_phase < 0.5):      # le pied qui se pose
		play("step", 0.45, 0.92)
	if s.board:
		return
	if absf(s.edge) > 0.25:
		if signf(s.edge) != _side and _side != 0.0 and v > 3.0 and v < 19.0:
			play("pole", 0.8)
		_side = signf(s.edge)
	if s.pushing > 0.5 and s.push_phase < before:
		play("pole", 1.0, 0.95)


func _listen(water: Object) -> void:
	if water == _water:
		return
	_water = water
	if water and water.has_signal("touched"):
		water.connect("touched", _on_water)


func _on_water(kind: int, strength: float, _pos: Vector3) -> void:
	if kind == Skier.Wet.OPEN:
		if strength > 0.55 or _goal.eau_glisse < 0.3:   # la boucle suffit tant qu'on effleure
			play("water", clampf(strength, 0.15, 1.0))
	else:
		play("ice", clampf(0.25 + strength, 0.3, 1.0), lerpf(1.1, 0.85, strength))


func _process(delta: float) -> void:
	if _mute:
		return
	_clock += delta
	AudioServer.set_bus_volume_linear(0, float(Save.settings.volume))
	var k := 1.0 - exp(-7.0 * delta)
	var i := 0
	for n: String in LEVEL:
		i += 1
		_gain[n] = lerpf(_gain[n], minf(_goal[n], 1.3) * float(LEVEL[n]), k)
		# Les deux prises se passent le relais à puissance constante, à un rythme propre à la couche.
		var turn := PI * 0.25 * (1.0 + sin(_clock * (0.19 + i * 0.013) + i * 2.1))
		var drift := 1.0 + 0.012 * sin(_clock * (0.11 + i * 0.017) + i)
		for j in 2:
			var p: AudioStreamPlayer = _loops[n][j]
			p.pitch_scale = lerpf(p.pitch_scale, float(_pitch[n]) * drift, k)
			p.volume_linear = float(_gain[n]) * (cos(turn) if j == 0 else sin(turn))
			if _gain[n] > 0.002 and not p.playing:
				p.play(randf() * p.stream.get_length())
			elif p.playing and _gain[n] < 0.001:
				p.stop()
	_play_music(delta)
	var snow_cut := CLEAR * pow(MUFFLED / CLEAR, _snowing)
	var cuts := [minf(snow_cut, SLOW * pow(CLEAR / SLOW, _pace)), snow_cut]
	for j in 2:
		_filters[j].cutoff_hz = lerpf(_filters[j].cutoff_hz, cuts[j], minf(delta * 3.0, 1.0))


## Des morceaux entiers, séparés par un vrai silence.
func _play_music(delta: float) -> void:
	var wanted := float(Save.settings.music) * 0.9
	_music.volume_linear = move_toward(_music.volume_linear, wanted, delta * (0.15 if wanted > 0.0 else 0.4))
	if _music.playing:
		if _music.volume_linear <= 0.0:
			_music.stop()
			_rest = 0.0          # coupée par le réglage : elle revient dès qu'on la remet
		return
	if wanted <= 0.0:
		return
	_rest -= delta
	if _rest < 0.0:
		_rest = randf_range(45.0, 120.0)
		_tune = (_tune + 1) % MUSIC.size()
		_music.stream = _sound(MUSIC[_tune])
		_music.play()
