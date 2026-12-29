class_name SkyCycle
extends Node3D
## Heure du jour et météo : une seule table de couleurs pilote ciel, brume et lumière.

enum Weather { CLAIR, NEIGE, BROUILLARD }
const WEATHER_NAMES := ["Grand beau", "Neige", "Brouillard"]
const DAY_SECONDS := 1500.0   ## durée d'un cycle de 24 h à vitesse 1 (la nuit passe plus vite)

# hauteur du soleil (0 = horizon) -> zénith, horizon, soleil, ambiance, énergies
const KEYS := [
	[-0.35, Color("141c3f"), Color("2c3a68"), Color("8fa4e0"), Color("5b6db0"), 0.22, 0.42],
	[-0.08, Color("2b3a72"), Color("d08f9a"), Color("ff9d7a"), Color("8588bd"), 0.18, 0.55],
	[0.06, Color("5a7fc0"), Color("ffc49a"), Color("ffa060"), Color("a49ae0"), 1.55, 0.50],
	[0.24, Color("3f8be0"), Color("f3dfd0"), Color("ffcb88"), Color("9db6f0"), 1.22, 0.46],
	[0.55, Color("2f86e6"), Color("cfe4f5"), Color("ffe9c4"), Color("9dbdf4"), 1.06, 0.46],
]

var hour := 10.0
var speed := 1.0            ## 0 = heure figée
var weather := Weather.CLAIR
var auto_weather := true
var max_elevation := 32.0

var env := Environment.new()
var _sky_mat := ShaderMaterial.new()
var _sun := DirectionalLight3D.new()
var _mix := Vector2.ZERO     ## (neige, brouillard) lissés
var _timer := 260.0
var _flakes := GPUParticles3D.new()
var _apply_timer := 0.0


func setup(data: StationData) -> void:
	max_elevation = data.doc.season_sun_deg
	_sky_mat.shader = load("res://shaders/sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.15
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.28
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_sun.directional_shadow_max_distance = 320.0
	_sun.directional_shadow_blend_splits = true
	_sun.shadow_blur = 1.4
	_sun.shadow_bias = 0.08
	_sun.shadow_normal_bias = 2.6
	_sun.light_angular_distance = 0.6
	add_child(_sun)
	_make_flakes()
	set_quality(Save.settings.quality)
	apply()


func set_quality(q: int) -> void:
	env.ssao_enabled = q >= 2
	env.ssao_radius = 1.6
	env.ssao_intensity = 1.2
	_sun.directional_shadow_max_distance = [120.0, 220.0, 320.0, 450.0][q]
	_sun.shadow_enabled = true
	_flakes.amount_ratio = [0.35, 0.6, 1.0, 1.0][q]


func _make_flakes() -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(38, 16, 38)
	pm.direction = Vector3(0.3, -1, 0.1)
	pm.spread = 14.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 4.0
	pm.gravity = Vector3(0.2, -0.3, 0.1)
	pm.scale_min = 0.6
	pm.scale_max = 1.5
	var dot := QuadMesh.new()
	dot.size = Vector2.ONE * 0.085
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(1, 1, 1, 0.9)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = _round_dot()
	dot.material = mat
	_flakes.process_material = pm
	_flakes.draw_pass_1 = dot
	_flakes.amount = 3600
	_flakes.lifetime = 7.0
	_flakes.preprocess = 5.0
	_flakes.visibility_aabb = AABB(Vector3(-60, -60, -60), Vector3(120, 120, 120))
	_flakes.emitting = false
	add_child(_flakes)


static func _round_dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 32
	t.height = 32
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	return t


## Hauteur du soleil, de -1 à 1 ; lever vers 7 h 30, coucher vers 17 h 30.
func sun_height() -> float:
	return sin(PI * (hour - 7.3) / 10.4) if hour > 5.0 and hour < 20.0 else -0.6


func sun_direction() -> Vector3:
	var el := deg_to_rad(max_elevation) * sun_height()
	var az := PI * (hour - 7.3) / 10.4  # est -> sud -> ouest
	return Vector3(cos(az) * cos(el), sin(el), sin(az) * cos(el) * 0.9 + 0.05).normalized()


func is_night() -> bool:
	return sun_height() < -0.05


func set_weather(w: int, instant := false) -> void:
	weather = w as Weather
	if instant:
		_mix = Vector2(float(w == Weather.NEIGE), float(w == Weather.BROUILLARD))
		apply()


func advance(delta: float, focus: Vector3) -> void:
	var rate := 24.0 / DAY_SECONDS * speed * (3.0 if is_night() else 1.0)
	hour = fposmod(hour + delta * rate, 24.0)
	if auto_weather:
		_timer -= delta
		if _timer < 0.0:
			_timer = randf_range(180.0, 320.0)
			weather = [Weather.CLAIR, Weather.CLAIR, Weather.NEIGE, Weather.BROUILLARD].pick_random() if weather == Weather.CLAIR else Weather.CLAIR
	var goal := Vector2(float(weather == Weather.NEIGE), float(weather == Weather.BROUILLARD))
	_mix = _mix.move_toward(goal, delta * 0.12)
	_flakes.emitting = _mix.x > 0.15
	_flakes.global_position = focus + Vector3(0, 9, 0)
	_apply_timer -= delta
	if _apply_timer <= 0.0:  # dix fois par seconde suffisent
		_apply_timer = 0.1
		apply()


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
	var amb := (a[4] as Color).lerp(b[4], t)
	var sun_e := lerpf(a[5], b[5], t)
	var amb_e := lerpf(a[6], b[6], t)
	var night := smoothstep(0.02, -0.2, h)
	var cover := clampf(_mix.x * 0.85 + _mix.y * 0.9, 0.0, 1.0)
	var grey := Color(0.80, 0.86, 0.92) * lerpf(1.0, 0.35, night)
	zenith = zenith.lerp(grey, cover * 0.8)
	horizon = horizon.lerp(grey, cover * 0.7)
	var dir := sun_direction()
	_sky_mat.set_shader_parameter("zenith", zenith)
	_sky_mat.set_shader_parameter("horizon", horizon)
	_sky_mat.set_shader_parameter("sun_col", sun)
	_sky_mat.set_shader_parameter("sun_dir", dir)
	_sky_mat.set_shader_parameter("night", night)
	_sky_mat.set_shader_parameter("overcast", cover)
	var light_dir := dir if h > -0.02 else Vector3(-dir.x, 0.55, -dir.z).normalized()  # lune
	if light_dir.y < 0.09:
		light_dir = Vector3(light_dir.x, 0.09, light_dir.z).normalized()
	_sun.look_at_from_position(Vector3.ZERO, -light_dir, Vector3.UP)
	_sun.light_color = sun
	_sun.light_energy = sun_e * lerpf(1.0, 0.35, cover)
	env.ambient_light_color = amb
	env.ambient_light_energy = amb_e * lerpf(1.0, 1.35, cover)
	env.fog_light_color = horizon
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.12 * (1.0 - cover)
	env.fog_density = 0.000024 + _mix.x * 0.0011 + _mix.y * 0.0042
	env.fog_aerial_perspective = 0.0
	env.fog_sky_affect = cover * 0.85
	RenderingServer.global_shader_parameter_set("night_glow", clampf(night + cover * 0.25, 0.0, 1.0))


func snowfall() -> float:
	return _mix.x


func clock() -> String:
	return "%02d:%02d" % [int(hour), int(fposmod(hour, 1.0) * 60.0)]


func label() -> String:
	return WEATHER_NAMES[weather]
