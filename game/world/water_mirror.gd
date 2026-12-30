class_name WaterMirror
extends SubViewport
## Reflet planaire du lac le plus proche à l'écran : caméra miroir en demi-résolution, sans l'eau elle-même.
## Le relief, vu par-dessous, ne montre pas ses faces arrière ; le plan proche écarte le reste sous l'eau.

const LAYER := 1 << 18               ## couche des surfaces d'eau, absentes du reflet
const REACH := 700.0                 ## au-delà, le reflet du relief suffit

var enabled := false
var lake: WaterLake                  ## lac reflété, sinon null
var _water: Water
var _cam := Camera3D.new()
var _env: Environment
var _clock := 0.0


func setup(water: Water) -> void:
	_water = water
	use_hdr_2d = true
	msaa_3d = Viewport.MSAA_DISABLED
	mesh_lod_threshold = 4.0
	positional_shadow_atlas_size = 0
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	_cam.cull_mask = 0xFFFFF & ~LAYER
	add_child(_cam)
	_cam.current = true


func _process(delta: float) -> void:
	var cam := _water.get_viewport().get_camera_3d()
	var next := _pick(cam) if enabled and cam else null
	if next != lake:
		if lake:
			lake.material.set_shader_parameter("plane_on", 0.0)
		lake = next
		if lake:
			lake.material.set_shader_parameter("plane_tex", get_texture())
			lake.material.set_shader_parameter("plane_on", 1.0)
	render_target_update_mode = SubViewport.UPDATE_ALWAYS if lake else SubViewport.UPDATE_DISABLED
	if lake == null:
		return
	var full := Vector2i(_water.get_viewport().get_visible_rect().size)
	if size != full / 2:
		size = (full / 2).maxi(2)
	_clock -= delta
	if _clock <= 0.0:
		_clock = 0.5
		_copy_sky(cam)
	var t := cam.global_transform
	var above := t.origin.y - lake.level
	t.origin.y -= above * 2.0
	# Image du repère par le plan ; Y est retourné pour rester direct, l'image se lit donc tête en bas.
	var flip := Vector3(1, -1, 1)
	t.basis = Basis(t.basis.x * flip, -(t.basis.y * flip), t.basis.z * flip)
	_cam.global_transform = t
	_cam.fov = cam.fov
	_cam.keep_aspect = cam.keep_aspect
	_cam.near = clampf(above * 0.5, 0.1, 40.0)
	_cam.far = cam.far


func _pick(cam: Camera3D) -> WaterLake:
	var best: WaterLake = null
	var near := REACH
	var p := Vector2(cam.global_position.x, cam.global_position.z)
	for l in _water.lakes:
		var d := p.distance_to(p.clamp(l.rect.position, l.rect.end))
		var above := cam.global_position.y - l.level
		if d < near and above > 0.1 and above < 250.0 and _seen(cam, l):
			near = d
			best = l
	return best


func _seen(cam: Camera3D, l: WaterLake) -> bool:
	var box := AABB(Vector3(l.rect.position.x, l.level - 0.5, l.rect.position.y), Vector3(l.rect.size.x, 1.0, l.rect.size.y))
	for plane in cam.get_frustum():
		if plane.is_point_over(box.get_support(-plane.normal)):
			return false
	return true


## Même ciel et même lumière que l'image principale, sans ses effets d'écran.
func _copy_sky(cam: Camera3D) -> void:
	var from := cam.environment if cam.environment else cam.get_world_3d().environment
	if from == null:
		return
	if _env == null:
		_env = from.duplicate()
		_cam.environment = _env
		_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		_env.tonemap_exposure = 1.0
		for key: String in ["ssao_enabled", "ssil_enabled", "ssr_enabled", "sdfgi_enabled", "glow_enabled", "volumetric_fog_enabled", "adjustment_enabled"]:
			_env.set(key, false)
	for key: String in ["background_energy_multiplier", "ambient_light_color", "ambient_light_energy", "ambient_light_sky_contribution",
			"fog_enabled", "fog_light_color", "fog_light_energy", "fog_density", "fog_sky_affect", "fog_aerial_perspective", "fog_height", "fog_height_density", "fog_sun_scatter"]:
		_env.set(key, from.get(key))
