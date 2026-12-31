class_name SkyCycle
extends Node3D
## Heure du jour et météo. Une table de couleurs et une table de temps pilotent le ciel, la brume,
## la lumière, le vent, les flocons et les variables communes des shaders.

enum Weather { CLAIR, NEIGE, BROUILLARD, VOILE, TEMPETE, MER_DE_NUAGES, VENT }
const WEATHER_NAMES := ["Grand beau", "Neige", "Brouillard", "Voile", "Tempête", "Mer de nuages", "Vent fort"]
const DAY_SECONDS := 1500.0   ## durée d'un cycle de 24 h à vitesse 1 (la nuit passe plus vite)
## Le soleil avance par petits pas : chaque mouvement redessine toute la carte d'ombre et fait trembler ses bords.
const SUN_STEP := 0.05        ## degrés : cinq petits pas par seconde, grille d'ombre tenue en place (GrilleOmbre)
const LOWEST_LIGHT := 0.18    ## le soleil éclaire au moins de ce biais : ombres longues, jamais infinies

enum { COVER, SNOW, HAZE, WIND, GUST, SEA, WARMTH, VEIL }
## couverture 0..1, neige (cm/h), brume (1/m), vent (m/s), rafales 0..1, mer de nuages 0..1, écart de °C, voile bas 0..1
const WEATHER := {
	Weather.CLAIR: [0.06, 0.0, 0.000026, 2.5, 0.15, 0.0, 0.0, 0.0],
	Weather.NEIGE: [0.86, 2.2, 0.0011, 4.0, 0.25, 0.0, -2.0, 0.25],
	Weather.BROUILLARD: [0.74, 0.0, 0.0085, 1.6, 0.05, 0.0, 1.0, 0.6],
	Weather.VOILE: [0.66, 0.0, 0.00016, 4.5, 0.20, 0.0, 1.0, 0.0],
	Weather.TEMPETE: [1.0, 7.0, 0.0085, 15.0, 0.85, 0.0, -4.0, 1.0],
	Weather.MER_DE_NUAGES: [0.10, 0.0, 0.000028, 1.5, 0.10, 1.0, 2.0, 0.0],
	Weather.VENT: [0.20, 0.0, 0.000060, 13.0, 0.70, 0.0, -3.0, 0.35],
}

## Climat de départ : température à mi-hauteur (°C), neige meuble (m), transport, croûte, glaçage,
## cap du vent dominant (degrés, 0 = vers l'est, 90 = vers le sud), temps probables.
const CLIMATES := {
	"zermatt": {"temp": -11.0, "loose": 0.26, "drift": 0.16, "crust": 0.35, "glaze": 0.30, "wind": 35.0, "odds": [5, 2, 1, 2, 1, 2, 2]},
	"tignes_val_disere": {"temp": -9.0, "loose": 0.32, "drift": 0.13, "crust": 0.25, "glaze": 0.20, "wind": 40.0, "odds": [5, 3, 1, 2, 1, 1, 2]},
	"jackson_hole": {"temp": -10.0, "loose": 0.42, "drift": 0.10, "crust": 0.10, "glaze": 0.10, "wind": 20.0, "odds": [4, 4, 1, 2, 1, 1, 1]},
	"niseko": {"temp": -9.0, "loose": 0.72, "drift": 0.08, "crust": 0.0, "glaze": 0.0, "wind": 60.0, "odds": [2, 6, 1, 2, 2, 0, 1]},
	"poiana_brasov": {"temp": -5.0, "loose": 0.24, "drift": 0.05, "crust": 0.35, "glaze": 0.35, "wind": 45.0, "odds": [4, 2, 2, 2, 1, 1, 1]},
	"markstein": {"temp": -4.0, "loose": 0.26, "drift": 0.14, "crust": 0.25, "glaze": 0.20, "wind": 15.0, "odds": [3, 2, 2, 2, 1, 2, 2]},
	"chamonix": {"temp": -7.0, "loose": 0.34, "drift": 0.10, "crust": 0.22, "glaze": 0.18, "wind": 35.0, "odds": [4, 3, 1, 2, 1, 1, 1]},
	"val_thorens": {"temp": -10.0, "loose": 0.34, "drift": 0.16, "crust": 0.28, "glaze": 0.22, "wind": 40.0, "odds": [4, 3, 1, 2, 1, 2, 2]},
	"alpe_dhuez": {"temp": -7.0, "loose": 0.30, "drift": 0.11, "crust": 0.30, "glaze": 0.24, "wind": 35.0, "odds": [5, 3, 1, 2, 1, 1, 1]},
	"la_bresse": {"temp": -3.0, "loose": 0.27, "drift": 0.13, "crust": 0.26, "glaze": 0.24, "wind": 15.0, "odds": [3, 3, 2, 2, 1, 2, 2]},
	"kitzbuehel": {"temp": -4.0, "loose": 0.28, "drift": 0.06, "crust": 0.28, "glaze": 0.26, "wind": 20.0, "odds": [4, 3, 2, 2, 1, 1, 1]},
	"val_gardena": {"temp": -7.0, "loose": 0.24, "drift": 0.08, "crust": 0.34, "glaze": 0.32, "wind": 30.0, "odds": [6, 2, 1, 2, 1, 1, 1]},
	"wengen": {"temp": -6.0, "loose": 0.32, "drift": 0.09, "crust": 0.26, "glaze": 0.20, "wind": 35.0, "odds": [4, 3, 2, 2, 1, 1, 1]},
	"grand_tourmalet": {"temp": -4.0, "loose": 0.28, "drift": 0.12, "crust": 0.32, "glaze": 0.26, "wind": 35.0, "odds": [4, 3, 2, 2, 1, 2, 1]},
	"are": {"temp": -9.0, "loose": 0.32, "drift": 0.20, "crust": 0.24, "glaze": 0.28, "wind": 20.0, "odds": [3, 3, 2, 3, 1, 3, 2]},
	"hemsedal": {"temp": -9.0, "loose": 0.34, "drift": 0.16, "crust": 0.22, "glaze": 0.22, "wind": 20.0, "odds": [4, 3, 1, 3, 1, 2, 1]},
	"glencoe": {"temp": -1.0, "loose": 0.18, "drift": 0.24, "crust": 0.40, "glaze": 0.40, "wind": 45.0, "odds": [2, 2, 3, 3, 1, 3, 2]},
	"sierra_nevada": {"temp": -3.0, "loose": 0.22, "drift": 0.14, "crust": 0.40, "glaze": 0.32, "wind": 50.0, "odds": [7, 1, 1, 2, 1, 2, 1]},
	"gudauri": {"temp": -6.0, "loose": 0.40, "drift": 0.13, "crust": 0.20, "glaze": 0.16, "wind": 35.0, "odds": [4, 4, 1, 2, 1, 2, 1]},
	"afriski": {"temp": -2.0, "loose": 0.14, "drift": 0.14, "crust": 0.36, "glaze": 0.36, "wind": 40.0, "odds": [7, 1, 1, 2, 1, 2, 1]},
	"jasna": {"temp": -6.0, "loose": 0.26, "drift": 0.16, "crust": 0.30, "glaze": 0.28, "wind": 25.0, "odds": [3, 3, 2, 2, 1, 2, 2]},
	"whistler": {"temp": -4.0, "loose": 0.46, "drift": 0.09, "crust": 0.14, "glaze": 0.14, "wind": 40.0, "odds": [2, 5, 2, 3, 2, 1, 1]},
	"tremblant": {"temp": -11.0, "loose": 0.24, "drift": 0.09, "crust": 0.32, "glaze": 0.42, "wind": 20.0, "odds": [4, 3, 1, 3, 1, 1, 1]},
	"aspen": {"temp": -7.0, "loose": 0.44, "drift": 0.06, "crust": 0.10, "glaze": 0.08, "wind": 20.0, "odds": [6, 3, 1, 2, 1, 1, 1]},
	"valle_nevado": {"temp": -4.0, "loose": 0.28, "drift": 0.12, "crust": 0.30, "glaze": 0.18, "wind": 50.0, "odds": [7, 2, 1, 1, 1, 1, 1]},
	"cerro_catedral": {"temp": -2.0, "loose": 0.30, "drift": 0.16, "crust": 0.28, "glaze": 0.26, "wind": 40.0, "odds": [3, 3, 2, 3, 1, 2, 1]},
	"hakuba": {"temp": -5.0, "loose": 0.54, "drift": 0.08, "crust": 0.10, "glaze": 0.08, "wind": 50.0, "odds": [3, 5, 1, 2, 2, 0, 1]},
	"yongpyong": {"temp": -8.0, "loose": 0.16, "drift": 0.08, "crust": 0.30, "glaze": 0.40, "wind": 20.0, "odds": [6, 1, 1, 2, 1, 1, 1]},
	"shymbulak": {"temp": -7.0, "loose": 0.34, "drift": 0.05, "crust": 0.18, "glaze": 0.16, "wind": 20.0, "odds": [5, 3, 1, 2, 1, 1, 1]},
	"cardrona": {"temp": -3.0, "loose": 0.26, "drift": 0.17, "crust": 0.30, "glaze": 0.26, "wind": 30.0, "odds": [5, 2, 1, 2, 1, 2, 1]},
	"thredbo": {"temp": -1.0, "loose": 0.20, "drift": 0.14, "crust": 0.36, "glaze": 0.38, "wind": 40.0, "odds": [4, 2, 2, 3, 1, 2, 1]},
}
const DEFAULT_CLIMATE := {"temp": -8.0, "loose": 0.3, "drift": 0.1, "crust": 0.2, "glaze": 0.2, "wind": 30.0, "odds": [4, 2, 1, 2, 1, 1, 1]}

# hauteur du soleil (0 = horizon, 1 = midi) -> zénith, horizon, soleil, ombre, énergie de l'astre.
# Presque nulle à -0.04, où la lune prend le relais : la lumière change de côté sans éclair.
const KEYS := [
	[-0.45, Color("0d1535"), Color("26356a"), Color("a9bcf2"), Color("4b62b4"), 0.12],
	[-0.10, Color("243766"), Color("9c86a0"), Color("d9a8a4"), Color("5f76c4"), 0.05],
	[-0.04, Color("33507f"), Color("d3a596"), Color("ffa27c"), Color("667dca"), 0.03],
	[0.02, Color("44699f"), Color("f3bf9a"), Color("ff9a60"), Color("6c84d0"), 0.55],
	[0.10, Color("4377b6"), Color("f8d0ac"), Color("ffb47c"), Color("768dd5"), 1.45],
	[0.20, Color("4381cb"), Color("ffdcb6"), Color("ffcd96"), Color("7f95da"), 2.10],
	[0.55, Color("2b74cc"), Color("cfe2f3"), Color("fff0d0"), Color("8ea6e2"), 2.60],
	[1.00, Color("2068c4"), Color("d3e6f5"), Color("fff4dc"), Color("90a9e4"), 2.70],
]

var hour := 10.0
var speed := 1.0            ## 0 = heure figée
var weather := Weather.CLAIR
var auto_weather := true
var reel: Array = []       ## temps réel (core/meteo_reelle.gd), au format de WEATHER ; vide = temps du jeu
var max_elevation := 32.0
var _cote := 1.0                 ## 1 : soleil de midi au sud ; -1 dans l'hémisphère sud, où il passe au nord
var climate: Dictionary = DEFAULT_CLIMATE
var wind_axis := Vector2.RIGHT   ## cap du vent dominant de la station
var fresh_cm := 0.0              ## neige tombée depuis le début de la partie (cm)
var temperature := -8.0          ## °C à l'endroit du joueur
var light_dir := Vector3.UP      ## vers l'astre qui éclaire (soleil ou lune)

var env := Environment.new()
var station: StationData
var _station_colors: Dictionary
var _sky_mat := ShaderMaterial.new()
var _sun := DirectionalLight3D.new()
var _sun_shown := Vector3.ZERO
var sun_step := SUN_STEP
var _atlas := 4096
var exposure := 0.95
var shadow_softness := 1.3       ## flou du bord d'ombre, en points de la carte d'ombre
var _volumetric := 0
var _blur := preload("res://world/motion_blur.gd").new()
var _sain := preload("res://world/pixels_sains.gd").new()
var _lens := Compositor.new()    ## posé sur la caméra du joueur seulement, pas sur un miroir d'eau
var _fade_left := 0.0            ## fondu demandé par un menu : secondes restantes
var _fade_time := 1.0
var _fade_hour := 0.0            ## heure de départ
var _fade_span := 0.0            ## heures à parcourir, par le plus court chemin
var _fade_from := PackedFloat32Array()
var _fog := ShaderMaterial.new()
var _fog_node: MeshInstance3D
var _flakes: SnowAir
var _now := PackedFloat32Array(WEATHER[Weather.CLAIR])
var _timer := 260.0
var _time := 0.0
var _apply_timer := 0.0
var _mid := 0.0                  ## altitude de jeu de référence de la température
var _cover_snow := 0.55
var _dof := CameraAttributesPractical.new()


func setup(data: StationData) -> void:
	station = data
	max_elevation = data.doc.season_sun_deg
	_cote = -1.0 if float(data.doc.get("lat", 45.0)) < 0.0 else 1.0
	climate = CLIMATES.get(data.id, DEFAULT_CLIMATE)
	_station_colors = Palette.station(data.id)
	wind_axis = Vector2.from_angle(deg_to_rad(float(climate.wind)))
	var b := data.block_bounds
	var low := 1e9
	var high := -1e9
	for i in range(0, b.size(), 2):
		low = minf(low, b[i])
		high = maxf(high, b[i + 1])
	_mid = (low + high) * 0.5
	_cover_snow = clampf(0.35 + float(climate.loose) * 0.7, 0.3, 0.95)
	_sky_mat.shader = load("res://shaders/sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	# Couleurs et nuages changent sans cesse : le mode par étapes recommencerait sans finir, et l'ambiance sauterait.
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.75   # un quart de gris clair : ombres bleutées, pas bleues
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 4.0
	env.fog_enabled = false      # remplacé par la brume en couches (brume.gdshader)
	env.glow_enabled = true
	env.glow_intensity = 0.25
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.6
	env.adjustment_enabled = true
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	world_env.camera_attributes = _dof
	add_child(world_env)
	_dof.dof_blur_far_distance = 2500.0
	_dof.dof_blur_far_transition = 9000.0
	_dof.dof_blur_amount = 0.012
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_sun.directional_shadow_blend_splits = true
	# Au-dessus de 0, Godot prend un filtre à pénombre variable : trame visible, et bord en escalier au contact.
	_sun.light_angular_distance = 0.0
	_sun.shadow_enabled = true
	_sun.shadow_bias = 0.025
	_sun.shadow_normal_bias = 0.8
	_sun.directional_shadow_fade_start = 0.75
	add_child(_sun)
	_fog_node = _fog_quad()
	add_child(_fog_node)
	_fog.set_shader_parameter("low_y", low)
	_fog.set_shader_parameter("thickness", (high - low) * 0.16 + 60.0)
	_fog.set_shader_parameter("sea_y", low + (high - low) * 0.42)
	_flakes = SnowAir.new()
	_flakes.setup(data, wind_axis)
	add_child(_flakes)
	var effects: Array[CompositorEffect] = [_sain, _blur]
	_lens.compositor_effects = effects
	set_quality(Save.settings.quality)
	apply()


## La brume est un voile plein écran : elle s'applique de la même façon à tous les objets.
func _fog_quad() -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	_fog.shader = load("res://shaders/brume.gdshader")
	_fog.render_priority = -100
	var n := MeshInstance3D.new()
	n.mesh = quad
	n.material_override = _fog
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	return n


func set_quality(q: int) -> void:
	update_blur()
	_flakes.set_quality(q)


func apply_graphics(g: Dictionary) -> void:
	_flakes.apply_graphics(g)
	var s := clampi(int(g.shadows), 0, 3)
	_atlas = [2048, 4096, 4096, 8192][s]
	RenderingServer.directional_shadow_atlas_set_size(_atlas, true)
	RenderingServer.directional_soft_shadow_filter_set_quality([2, 3, 4, 5][s])
	# Découpage en mètres et non en parts : le premier plan reste aussi fin quand la portée augmente.
	var reach := maxf(float(g.shadow_distance), 80.0)
	_sun.directional_shadow_max_distance = reach
	_sun.directional_shadow_split_1 = minf(14.0 / reach, 0.15)
	_sun.directional_shadow_split_2 = minf(75.0 / reach, 0.40)
	_sun.directional_shadow_split_3 = minf(210.0 / reach, 0.70)

	var ao := clampi(int(g.ambient_occlusion), 0, 3)
	env.ssao_enabled = ao > 0     # impose une passe de profondeur complète
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.4
	env.ssao_light_affect = 0.12   # un peu d'ombre de contact même au soleil
	RenderingServer.environment_set_ssao_quality(
		[RenderingServer.ENV_SSAO_QUALITY_LOW, RenderingServer.ENV_SSAO_QUALITY_LOW, RenderingServer.ENV_SSAO_QUALITY_MEDIUM, RenderingServer.ENV_SSAO_QUALITY_HIGH][ao],
		ao < 3, 0.5, 2, 60.0, 220.0)

	var mirror := clampi(int(g.reflections), 0, 2)
	env.ssr_enabled = mirror > 0
	env.ssr_max_steps = 32 if mirror == 1 else 56
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0

	_volumetric = clampi(int(g.volumetric), 0, 2)
	env.volumetric_fog_enabled = _volumetric > 0
	env.volumetric_fog_length = 160.0
	env.volumetric_fog_detail_spread = 2.2
	env.volumetric_fog_anisotropy = 0.72
	env.volumetric_fog_ambient_inject = 0.0
	env.volumetric_fog_sky_affect = 0.0
	RenderingServer.environment_set_volumetric_fog_volume_size(64 if _volumetric < 2 else 112, 64)
	RenderingServer.environment_set_volumetric_fog_filter_active(true)

	_blur.strength = clampf(float(g.motion_blur), 0.0, 1.0)
	_blur.enabled = _blur.strength > 0.0

	env.glow_enabled = bool(g.bloom)
	env.adjustment_brightness = clampf(float(g.brightness), 0.5, 1.6)
	env.adjustment_contrast = 1.03
	env.adjustment_saturation = 1.06
	apply()


## Léger flou du lointain, au choix du joueur.
func update_blur() -> void:
	_dof.dof_blur_far_enabled = bool(Save.settings.get("depth_of_field", false))


## Hauteur du soleil, de -1 à 1 ; lever vers 7 h 20, coucher vers 17 h 40.
func sun_height() -> float:
	return sin(PI * (hour - 7.3) / 10.4) if hour > 5.0 and hour < 20.0 else -0.6


func sun_direction() -> Vector3:
	var el := deg_to_rad(max_elevation) * sun_height()
	# Est -> sud -> ouest le jour, puis retour par le nord : la lune, à l'opposé, ne saute pas à minuit.
	var az := PI * (hour - 7.3) / 10.4 if hour > 7.3 and hour < 17.7 else PI + PI * fposmod(hour - 17.7, 24.0) / 13.6
	return Vector3(cos(az) * cos(el), sin(el), (sin(az) * cos(el) * 0.9 + 0.05) * _cote).normalized()


func is_night() -> bool:
	return sun_height() < -0.05


func set_weather(w: int, instant := false) -> void:
	weather = w as Weather
	if instant:
		_now = PackedFloat32Array(WEATHER[weather])
		apply()


## Passe à une heure et à un temps en `seconds` secondes, depuis ce qui est affiché. `to_hour` < 0 : heure gardée.
## `to_weather` : -1 = temps changeant, 0 à 6 = ce temps-là. Avance même quand le jeu est en pause.
func fade_to(to_hour: float, to_weather: int, seconds := 6.0) -> void:
	auto_weather = to_weather < 0
	if auto_weather:
		_timer = randf_range(60.0, 180.0)
	else:
		weather = to_weather as Weather
	_fade_hour = hour
	_fade_span = 0.0 if to_hour < 0.0 else wrapf(to_hour - hour, -12.0, 12.0)
	_fade_from = _now.duplicate()
	_fade_time = maxf(seconds, 0.001)
	_fade_left = _fade_time
	if seconds <= 0.0:
		_fade_step(1.0)


## Heure visée par le fondu en cours, ou heure affichée.
func target_hour() -> float:
	return fposmod(_fade_hour + _fade_span, 24.0) if _fade_left > 0.0 else hour


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam and cam.compositor == null:
		cam.compositor = _lens
	if _fade_left > 0.0:
		_fade_step(delta)


func _fade_step(delta: float) -> void:
	_fade_left = maxf(_fade_left - delta, 0.0)
	var k := smoothstep(0.0, 1.0, 1.0 - _fade_left / _fade_time)
	hour = fposmod(_fade_hour + _fade_span * k, 24.0)
	var goal: Array = reel if reel else WEATHER[weather]
	for i in _now.size():
		_now[i] = _blend(i, _fade_from[i], goal[i], k)
	apply()
	var world := get_parent() as World
	if world:
		world.terrain.set_light(light_dir)


## La brume va du simple au centuple : elle monte en proportion, sinon les sommets s'effacent d'un coup.
func _blend(i: int, from: float, to: float, k: float) -> float:
	return from * pow(to / from, k) if i == HAZE else lerpf(from, to, k)


# ---------------------------------------------------------------- lecture par les autres systèmes

## Heures de jeu écoulées par seconde réelle ; la neige vit même quand l'heure est figée.
func hours_per_second() -> float:
	return 24.0 / DAY_SECONDS * maxf(speed, 1.0)


func snow_rate() -> float:      ## cm de neige par heure de jeu
	return _now[SNOW]


func snowfall() -> float:       ## neige qui tombe, 0..1 (tempête = 1)
	return clampf(_now[SNOW] / 5.0, 0.0, 1.0)


func clearness() -> float:      ## 1 = plein soleil, 0 = ciel bouché
	return clampf(1.0 - _now[COVER] * 1.05, 0.0, 1.0)


## Portée du regard en mètres, dans l'air où se trouve le joueur.
func visibility() -> float:
	return clampf(3.0 / maxf(_now[HAZE], 0.00003), 40.0, 40000.0)


## Vent moyen en altitude, (x, z) en m/s ; il tourne doucement autour du vent dominant.
func mean_wind() -> Vector2:
	return wind_axis.rotated(sin(_time * 0.011) * 0.35) * _now[WIND]


## Rafale du moment, 0..1.
func gust() -> float:
	var g := sin(_time * 0.53) * 0.5 + sin(_time * 1.31 + 1.7) * 0.3 + sin(_time * 2.9) * 0.2
	return clampf(0.5 + g * 0.75, 0.0, 1.0) * _now[GUST]


## Vent local en m/s : plus fort sur les crêtes et en altitude, faible en creux, sous le vent et en forêt.
func wind_at(pos: Vector3) -> Vector3:
	var w := mean_wind()
	if station == null:
		return Vector3(w.x, 0, w.y)
	var n := station.normal_at(pos.x, pos.z, 40.0)
	var y := station.height_at(pos.x, pos.z)
	var around := (station.height_at(pos.x + 70.0, pos.z) + station.height_at(pos.x - 70.0, pos.z)
		+ station.height_at(pos.x, pos.z + 70.0) + station.height_at(pos.x, pos.z - 70.0)) * 0.25
	var ridge := clampf((y - around) / 14.0, -0.6, 1.0)
	var lee := clampf(Vector2(n.x, n.z).dot(w.normalized()), -0.5, 0.5)  # pente qui descend sous le vent
	var wood := station._surface_byte(pos.x, pos.z, 1) / 255.0
	var k := (0.85 + ridge * 0.6 - lee * 0.7 + clampf((y - _mid) / 2500.0, -0.3, 0.4)) * (1.0 - wood * 0.7)
	var calm := smoothstep(30.0, 3.0, pos.y - y) * 0.15   # frottement au ras du sol
	k = maxf(k - calm, 0.1) * (1.0 + gust() * 0.8)
	return Vector3(w.x * k, 0.0, w.y * k)


## Température de l'air à une altitude de jeu : -6,5 °C par 1000 m, minimum en fin de nuit.
func temperature_at(y: float) -> float:
	var meters := (y - _mid) / float(station.doc.exaggeration) if station else 0.0
	return float(climate.temp) + _now[WARMTH] - meters * 0.0065 + 3.5 * sin((hour - 9.0) / 24.0 * TAU)


# ---------------------------------------------------------------- évolution

func advance(delta: float, focus: Vector3) -> void:
	_time += delta
	_blur.feet = focus
	var rate := 24.0 / DAY_SECONDS * speed * (3.0 if is_night() else 1.0)
	if _fade_left <= 0.0:
		hour = fposmod(hour + delta * rate, 24.0)
	if auto_weather:
		_timer -= delta
		if _timer < 0.0:
			_timer = randf_range(170.0, 330.0)
			weather = _pick()
	# Une perturbation met une demi-minute à s'installer ; le vent la précède.
	var goal: Array = reel if reel else WEATHER[weather]
	if _fade_left <= 0.0:
		for i in _now.size():
			_now[i] = _blend(i, _now[i], goal[i], 1.0 - exp(-delta / (7.0 if i in [WIND, GUST] else 13.0)))
	var h := delta * hours_per_second()
	fresh_cm += snow_rate() * h
	temperature = temperature_at(focus.y)
	# Neige posée sur les arbres et les toits : elle s'accumule, puis le vent et le doux la font tomber.
	_cover_snow += snow_rate() * h * 0.05
	_cover_snow -= h * (0.03 * maxf(_now[WIND] - 7.0, 0.0) * 0.12 + 0.05 * smoothstep(-2.0, 4.0, temperature) * clearness())
	_cover_snow = clampf(_cover_snow, 0.25, 1.0)
	_flakes.advance(delta, wind_at(focus), snowfall(), _now[WIND], gust())
	_apply_timer -= delta
	if _apply_timer <= 0.0:  # vingt fois par seconde suffisent
		_apply_timer = 0.05
		apply()


func _pick() -> Weather:
	var odds: Array = climate.odds
	var sum := 0
	for o: int in odds:
		sum += o
	var r := randi() % sum
	for i in odds.size():
		r -= int(odds[i])
		if r < 0:
			return i as Weather
	return Weather.CLAIR


func apply() -> void:
	var h := sun_height()
	var i := 0
	while i < KEYS.size() - 2 and h > float(KEYS[i + 1][0]):
		i += 1
	var a: Array = KEYS[i]
	var b: Array = KEYS[i + 1]
	var t := clampf(inverse_lerp(a[0], b[0], h), 0.0, 1.0)
	var zenith := (a[1] as Color).lerp(b[1], t)
	var horizon := (a[2] as Color).lerp(b[2], t)
	var sun := (a[3] as Color).lerp(b[3], t)
	var shade := (a[4] as Color).lerp(b[4], t)
	var sun_e := lerpf(a[5], b[5], t)
	var day := smoothstep(0.05, 0.45, h)
	var night := smoothstep(0.04, -0.42, h)   # du coucher à la nuit noire : une heure et demie de jeu
	# Lumière propre à la station ; le matin tire vers le rose, le soir vers l'orange.
	sun = sun.lerp(sun * (_station_colors.sun as Color).lerp(Color("fff1e6"), 0.6) * 1.06, day * 0.3)
	shade = shade.lerp(_station_colors.shade, day * 0.55).lerp(Palette.SNOW_SHADE, 0.4 * (1.0 - night))   # cobalt, jamais lilas
	horizon = horizon.lerp(_station_colors.haze, day * 0.26)
	if hour < 12.0:
		var dawn := smoothstep(0.35, 0.0, absf(h - 0.03))
		sun = sun.lerp(Color("ffb0a0"), dawn * 0.18)
		horizon = horizon.lerp(Color("f3b9b4"), dawn * 0.25)
	var cover := _now[COVER]
	var thick := smoothstep(0.35, 0.95, cover)
	var grey := Color("c3cfe0") if night < 0.01 else Color("c3cfe0").lerp(Color("2a3558"), night)
	grey = grey.lerp(horizon, 0.25)
	zenith = zenith.lerp(grey.darkened(0.12), thick * 0.9)
	horizon = horizon.lerp(grey, thick * 0.85)
	sun = sun.lerp(Color("eef0f6"), thick * 0.6)
	shade = shade.lerp(Color("a9b7d8").lerp(Color("4b62b4"), night), thick * 0.55)
	zenith = zenith * lerpf(1.0, 1.35, day)
	horizon = horizon * lerpf(1.0, 1.12, day)
	var dir := sun_direction()
	light_dir = dir if h > -0.04 else Vector3(-dir.x, 0.62, -dir.z).normalized()  # lune
	if light_dir.y < LOWEST_LIGHT:
		var flat := Vector2(light_dir.x, light_dir.z).normalized() * sqrt(1.0 - LOWEST_LIGHT * LOWEST_LIGHT)
		light_dir = Vector3(flat.x, LOWEST_LIGHT, flat.y)
	if _sun_shown.distance_to(light_dir) >= deg_to_rad(sun_step):
		_sun_shown = light_dir
		_sun.basis = GrilleOmbre.tourner(_sun.basis, light_dir, get_viewport().get_camera_3d() if is_inside_tree() else null, _sun, _atlas)
	_sun.light_color = sun
	_sun.light_energy = sun_e * lerpf(1.0, 0.24, thick)
	# Le passage du soleil à la lune change la lumière de côté : elle s'éteint avant, se rallume après.
	_sun.light_energy *= smoothstep(0.0, 0.03, absf(h + 0.04))
	# Éclairement d'un sol plat (soleil + ciel). La neige en renvoie l'essentiel ; l'exposition s'y adapte à moitié,
	# comme un œil : midi n'éblouit pas, la nuit reste sombre mais lisible.
	var dome := zenith.srgb_to_linear() * 0.55 + horizon.srgb_to_linear() * 0.45
	var grey_light := dome.get_luminance()
	env.ambient_light_color = Color(grey_light, grey_light, grey_light).linear_to_srgb()
	env.ambient_light_energy = lerpf(1.0, 1.7, night)   # sapins et rochers lisibles hors de la lune
	var direct := sun.srgb_to_linear() * (_sun.light_energy * light_dir.y)
	var ground := (dome + direct) * 0.55
	_sky_mat.set_shader_parameter("ground", Vector3(ground.r, ground.g, ground.b))
	env.tonemap_exposure = exposure * lerpf(1.0, 0.6, night) / sqrt(maxf((dome + direct).get_luminance(), 0.02))
	if _volumetric > 0:   # brume qui prend le soleil : rayons sous les arbres, plus nets quand l'astre est bas
		env.volumetric_fog_density = lerpf(0.0010, 0.0008, day) + minf(_now[HAZE] * 0.5, 0.004)
		env.volumetric_fog_albedo = sun.lerp(Color.WHITE, 0.6)   # sinon le lointain jaunit sous un ciel bleu
		# L'énergie éclaire les rayons sans épaissir l'air : le lointain garde sa clarté.
		_sun.light_volumetric_fog_energy = lerpf(0.8, 0.5, smoothstep(0.12, 0.60, light_dir.y))
	# Brouillard et neige dispersent la lumière : il n'y reste presque pas d'ombre portée.
	var diffuse := maxf(thick * 0.75, smoothstep(0.0004, 0.004, _now[HAZE]))
	_sun.shadow_opacity = lerpf(1.0, 0.15, diffuse)
	_sun.shadow_blur = lerpf(shadow_softness, 4.0, diffuse)

	_sky_mat.set_shader_parameter("zenith", zenith)
	_sky_mat.set_shader_parameter("horizon", horizon)
	_sky_mat.set_shader_parameter("sun_col", sun)
	_sky_mat.set_shader_parameter("shade_col", shade)
	_sky_mat.set_shader_parameter("sun_dir", dir)
	_sky_mat.set_shader_parameter("night", night)
	_sky_mat.set_shader_parameter("overcast", cover)
	_sky_mat.set_shader_parameter("drift", mean_wind().normalized())

	_fog.set_shader_parameter("haze", _now[HAZE])
	_fog.set_shader_parameter("sea", _now[SEA])
	_fog.set_shader_parameter("veil", _now[VEIL])
	_fog.set_shader_parameter("far_col", horizon)
	_fog.set_shader_parameter("mid_col", shade.lerp(horizon, lerpf(0.42, 0.9, thick)))
	_fog.set_shader_parameter("sun_col", sun)
	_fog.set_shader_parameter("shade_col", shade)
	_fog.set_shader_parameter("sun_dir", dir)
	_fog.set_shader_parameter("glow", (1.0 - thick) * (1.0 - night))
	_fog.set_shader_parameter("dark", night)
	# Les flocons n'ont pas d'éclairage propre : la nuit, ils prennent la clarté de la neige au sol.
	var flake := ((dome + direct) * 0.9).linear_to_srgb()
	flake.a = 1.0
	_flakes.tint(sun.lerp(shade, 0.35).lerp(Color.WHITE, 0.45).lerp(flake, night), shade.lerp(Color.WHITE, 0.3).lerp(flake, night))

	var w := mean_wind()
	RenderingServer.global_shader_parameter_set("brume", Vector4(_now[HAZE], _fog.get_shader_parameter("low_y"), _fog.get_shader_parameter("thickness"), _now[SEA]))
	RenderingServer.global_shader_parameter_set("brume_mer", _fog.get_shader_parameter("sea_y"))
	RenderingServer.global_shader_parameter_set("wind", Vector3(w.x, w.y, gust()))
	RenderingServer.global_shader_parameter_set("snow_cover", _cover_snow)
	RenderingServer.global_shader_parameter_set("snow_air", snowfall())
	RenderingServer.global_shader_parameter_set("night_glow", clampf(night + thick * 0.3, 0.0, 1.0))


func clock() -> String:
	return "%02d:%02d" % [int(hour), int(fposmod(hour, 1.0) * 60.0)]


func label() -> String:
	return WEATHER_NAMES[weather]
