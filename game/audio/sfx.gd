extends Node
## Sons du jeu, tous synthétisés par pipeline/audio.py. Les boucles suivent la neige, la
## vitesse, la carre, le vent et le lieu ; les bruits brefs sont tirés parmi des variantes.
## Bus : Glisse et Ambiance passent par un filtre qui se ferme quand il neige.

## Niveau maximal de chaque boucle. C'est ici qu'on refait le mixage à l'oreille.
const LEVEL := {
	"glisse_damee": 0.42, "glisse_poudre": 0.50, "glisse_glace": 0.55, "glisse_lourde": 0.46,
	"carre": 0.44, "derapage": 0.60, "eau_glisse": 0.50,
	"vent": 0.62, "sifflement": 0.40, "foret": 0.30, "sommet": 0.34, "remontee": 0.22,
}
const AMBIENT := ["vent", "sifflement", "foret", "sommet", "remontee"]
## Nom demandé par le jeu -> variantes et niveau.
const SHOTS := {
	"chime": [["chime"], 1.0], "secret": [["secret"], 1.0], "click": [["click"], 1.0],
	"hover": [["hover"], 1.0], "gate": [["gate"], 1.0], "miss": [["miss"], 1.0], "photo": [["photo"], 1.0],
	"jump": [["saut_1", "saut_2"], 0.8], "land": [["reception_1", "reception_2", "reception_3"], 0.9],
	"land_soft": [["reception_douce_1", "reception_douce_2", "reception_douce_3"], 1.0],
	"crash": [["chute_1", "chute_2", "chute_3"], 0.8], "tree": [["arbre_1", "arbre_2"], 0.9],
	"pole": [["baton_1", "baton_2", "baton_3"], 0.22], "ice": [["glace_1", "glace_2", "glace_3"], 0.75],
	"water": [["eau_1", "eau_2", "eau_3"], 0.8], "bird": [["oiseau_1", "oiseau_2"], 0.45],
}
const CLEAR := 20000.0         ## filtre ouvert (Hz)
const MUFFLED := 3200.0        ## filtre en pleine tempête de neige
const HUSH := 0.45             ## part de l'ambiance étouffée quand il neige

var _loops := {}
var _goal := {}
var _pitch := {}
var _shots := {}
var _pool: Array[AudioStreamPlayer] = []
var _music: AudioStreamPlayer
var _filters: Array[AudioEffectLowPassFilter] = []
var _mute := false             ## pas de carte son : tests et serveur
var _clock := 0.0
var _snowing := 0.0
var _woods := 0.0
var _side := 0.0
var _beat := 0.0
var _bird_in := 12.0
var _soft := false
var _water: Object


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
		_loops[n] = _player(n, "Ambiance" if n in AMBIENT else "Glisse")
		_goal[n] = 0.0
		_pitch[n] = 1.0
	_music = _player("music", "Musique")
	for n: String in SHOTS:
		var list: Array[AudioStream] = []
		for f: String in SHOTS[n][0]:
			list.append(load("res://audio/%s.ogg" % f))
		_shots[n] = list
	for i in 12:
		var p := AudioStreamPlayer.new()
		p.bus = "Effets"
		add_child(p)
		_pool.append(p)


func _player(file: String, bus: String) -> AudioStreamPlayer:
	var s: AudioStreamOggVorbis = load("res://audio/%s.ogg" % file)
	s.loop = true
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.bus = bus
	p.volume_linear = 0.0
	add_child(p)
	return p


func _exit_tree() -> void:
	for p: AudioStreamPlayer in _pool + _loops.values() + [_music]:
		p.stop()


## Joue un bruit bref. La hauteur varie un peu : jamais deux fois le même.
func play(sound: String, volume := 1.0, pitch := 1.0) -> void:
	if _mute:
		return
	if sound == "land" and _soft:
		sound = "land_soft"
	var list: Array = _shots[sound]
	for p in _pool:
		if not p.playing:
			p.stream = list.pick_random()
			p.volume_linear = volume * float(SHOTS[sound][1])
			p.pitch_scale = pitch * (randf_range(0.94, 1.06) if list.size() > 1 else 1.0)
			p.play()
			return


## Suit la glisse, à chaque image.
func follow(s: Skier, world: Node, delta: float) -> void:
	_listen(world.get("water"))
	_snowing = world.sky.snowfall()
	var v := s.speed()
	var press := clampf(0.45 + 0.55 * s.load_, 0.2, 1.5)
	var wet_feet := s.water_kind == Skier.Wet.OPEN
	var on_snow := 0.0 if s.airborne or wet_feet else 1.0
	var run := smoothstep(0.3, 13.0, v) * press * on_snow * (1.0 if s.fall_timer <= 0.0 else 0.5)
	# Mélange des neiges : quatre parts dont la somme fait 1.
	var ice := smoothstep(0.66, 0.95, s.hardness)
	var heavy := smoothstep(0.30, 0.75, s.wet) * (1.0 - ice)
	var fluff := s.softness() * (1.0 - heavy) * (1.0 - ice)
	_soft = s.softness() > 0.4
	_goal.glisse_glace = run * ice
	_goal.glisse_lourde = run * heavy
	_goal.glisse_poudre = run * fluff
	_goal.glisse_damee = run * maxf(1.0 - ice - heavy - fluff, 0.0)
	var skid := clampf(s.slip / 6.0, 0.0, 1.0) * on_snow
	_goal.derapage = pow(skid, 0.8) * smoothstep(0.5, 5.0, v) * press * (1.0 - 0.6 * fluff)
	_goal.carre = absf(s.edge) * smoothstep(4.0, 16.0, v) * press * on_snow * (1.0 - skid) * (1.0 - 0.7 * fluff)
	_goal.eau_glisse = smoothstep(0.5, 9.0, v) if wet_feet and not s.airborne else 0.0
	var tone := 0.80 + 0.42 * clampf(v / 32.0, 0.0, 1.0)
	for n: String in ["glisse_damee", "glisse_poudre", "glisse_glace", "glisse_lourde", "eau_glisse"]:
		_pitch[n] = tone
	_pitch.carre = 0.82 + 0.35 * clampf(v / 26.0, 0.0, 1.0)
	_pitch.derapage = 0.85 + 0.3 * skid
	_air(s.wind - s.vel, s.wind, s.pos, world, delta)
	_poles(s, v)


## Remontée : l'air passe, le câble ronronne.
func ride(speed: float, at: Vector3, standing: bool, inside: bool, world: Node, delta: float) -> void:
	for n: String in LEVEL:
		_goal[n] = 0.0
	_snowing = world.sky.snowfall()
	_goal.glisse_damee = 0.35 if standing else 0.0
	_pitch.glisse_damee = 0.85
	var wind: Vector3 = world.sky.wind_at(at) if world.sky.has_method("wind_at") else Vector3.ZERO
	_air(wind + Vector3(speed, 0, 0), wind, at, world, delta)
	_goal.remontee = 1.0
	if inside:
		for n: String in ["vent", "sifflement", "foret", "sommet"]:
			_goal[n] *= 0.35


func quiet() -> void:
	for n: String in LEVEL:
		_goal[n] = 0.0
	_goal.vent = 0.12
	_snowing = 0.0


## Vent ressenti, forêt et sommet.
func _air(felt: Vector3, wind: Vector3, at: Vector3, world: Node, delta: float) -> void:
	var a := felt.length()
	_goal.vent = 0.06 + 0.94 * pow(clampf(a / 36.0, 0.0, 1.0), 1.5)
	_pitch.vent = 0.85 + 0.5 * clampf(a / 40.0, 0.0, 1.0)
	_goal.sifflement = smoothstep(15.0, 38.0, a) * 0.8 + smoothstep(9.0, 22.0, wind.length()) * 0.5
	_pitch.sifflement = 0.85 + 0.35 * clampf(a / 38.0, 0.0, 1.0)
	var trees := smoothstep(2.0, 22.0, world.station.trees_near(at.x, at.z).size()) if Engine.get_process_frames() % 20 == 0 else -1.0
	if trees >= 0.0:
		_woods = lerpf(_woods, trees, 0.25)
	var calm := 1.0 - HUSH * _snowing
	_goal.foret = _woods * (0.5 + 0.5 * smoothstep(0.0, 9.0, wind.length())) * calm
	_goal.sommet = (1.0 - _woods) * (0.45 + 0.55 * smoothstep(2.0, 14.0, wind.length())) * calm
	_bird_in -= delta
	if _bird_in < 0.0:
		_bird_in = randf_range(9.0, 34.0)
		if _woods > 0.4 and _snowing < 0.05 and a < 14.0 and absf(world.sky.hour - 12.5) < 4.5:
			play("bird", randf_range(0.4, 1.0))


## Planté de bâton au changement d'appui, et à chaque poussée sur le plat.
func _poles(s: Skier, v: float) -> void:
	if s.airborne or s.board or s.fall_timer > 0.0:
		return
	if absf(s.edge) > 0.25:
		if signf(s.edge) != _side and _side != 0.0 and v > 3.0 and v < 19.0:
			play("pole", 0.8)
		_side = signf(s.edge)
	if s.pushing > 0.5 and s.push_phase < _beat:
		play("pole", 1.0, 0.9)
	_beat = s.push_phase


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
		play("ice", clampf(0.25 + strength, 0.3, 1.0), lerpf(1.15, 0.8, strength))


func _process(delta: float) -> void:
	if _mute:
		return
	_clock += delta
	AudioServer.set_bus_volume_linear(0, float(Save.settings.volume))
	var k := 1.0 - exp(-7.0 * delta)
	var i := 0
	for n: String in LEVEL:
		i += 1
		var p: AudioStreamPlayer = _loops[n]
		# La hauteur dérive lentement : la boucle ne retombe jamais sur ses pas.
		var drift := 1.0 + 0.025 * sin(_clock * (0.11 + i * 0.017) + i * 2.1)
		p.pitch_scale = lerpf(p.pitch_scale, float(_pitch[n]) * drift, k)
		p.volume_linear = lerpf(p.volume_linear, minf(_goal[n], 1.3) * float(LEVEL[n]), k)
		if p.volume_linear > 0.002 and not p.playing:
			p.play(randf() * p.stream.get_length())
		elif p.playing and p.volume_linear < 0.001:
			p.stop()
	var music := float(Save.settings.music) * 0.5
	_music.volume_linear = move_toward(_music.volume_linear, music, delta * 0.15)
	if _music.volume_linear > 0.0 and not _music.playing:
		_music.play()
	elif _music.volume_linear <= 0.0 and _music.playing:
		_music.stop()
	for f in _filters:
		f.cutoff_hz = lerpf(f.cutoff_hz, CLEAR * pow(MUFFLED / CLEAR, _snowing), minf(delta * 0.8, 1.0))
