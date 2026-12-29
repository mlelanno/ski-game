extends Node
## Sons : effets ponctuels, boucles pilotées par la glisse, musique douce.

const LOOPS := ["wind", "snow", "carve", "lift", "music"]
const SHOTS := ["chime", "secret", "click", "hover", "gate", "miss", "jump", "land", "crash", "photo"]

var _loops := {}
var _shots := {}
var _pool: Array[AudioStreamPlayer] = []
var _goal := {"wind": 0.0, "snow": 0.0, "carve": 0.0, "lift": 0.0, "music": 0.0}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n: String in LOOPS:
		var s: AudioStreamOggVorbis = load("res://audio/%s.ogg" % n)
		s.loop = true
		var p := AudioStreamPlayer.new()
		p.stream = s
		p.volume_linear = 0.0
		add_child(p)
		p.play()
		_loops[n] = p
	for n: String in SHOTS:
		_shots[n] = load("res://audio/%s.ogg" % n)
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)


func play(sound: String, volume := 1.0, pitch := 1.0) -> void:
	for p in _pool:
		if not p.playing:
			p.stream = _shots[sound]
			p.volume_linear = volume * float(Save.settings.volume)
			p.pitch_scale = pitch
			p.play()
			return


func glide(speed: float, slip: float, on_snow: bool, riding: bool, storm: float) -> void:
	var v := clampf(speed / 28.0, 0.0, 1.0)
	_goal.wind = 0.10 + v * v * 0.55 + storm * 0.25
	_goal.snow = clampf(speed / 12.0, 0.0, 1.0) * 0.34 if on_snow else 0.0
	_goal.carve = clampf(slip / 5.0, 0.0, 1.0) * 0.5 if on_snow else 0.0
	_goal.lift = 0.35 if riding else 0.0
	(_loops.wind as AudioStreamPlayer).pitch_scale = 0.85 + v * 0.45
	(_loops.snow as AudioStreamPlayer).pitch_scale = 0.8 + v * 0.4


func quiet() -> void:
	_goal = {"wind": 0.08, "snow": 0.0, "carve": 0.0, "lift": 0.0, "music": 0.0}


func _process(delta: float) -> void:
	for n: String in LOOPS:
		var p: AudioStreamPlayer = _loops[n]
		var goal: float = _goal[n] * float(Save.settings.volume)
		if n == "music":
			goal = float(Save.settings.music) * 0.55 * float(Save.settings.volume)
		p.volume_linear = move_toward(p.volume_linear, goal, delta * (0.3 if n == "music" else 1.8))
