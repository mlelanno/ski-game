class_name Spray
extends Node3D
## Neige projetée par les skis : mottes et nuage de poudre, selon la neige,
## la carre et la vitesse. Aussi : éclats de glace, gouttes d'eau, chocs de réception et de chute.

const SNOW := Color(0.99, 0.975, 0.95)   ## ivoire, comme la neige au soleil

var _blocks: GPUParticles3D        ## blocs arrachés par la carre
var _powder: GPUParticles3D        ## nuage
var _hit_blocks: GPUParticles3D    ## bouffée unique : réception, chute
var _hit_powder: GPUParticles3D
var _side := 1.0
var _share := 1.0                  ## part des particules gardée par les réglages
var _last := Vector3.ZERO


func _init() -> void:
	_blocks = _emitter(900, 0.95, _chunk(), "res://shaders/gerbe_bloc.gdshader")
	_powder = _emitter(420, 0.95, QuadMesh.new(), "res://shaders/gerbe_poudre.gdshader")
	_hit_blocks = _emitter(170, 1.3, _chunk(), "res://shaders/gerbe_bloc.gdshader")
	_hit_powder = _emitter(130, 1.7, QuadMesh.new(), "res://shaders/gerbe_poudre.gdshader")
	for e in [_hit_blocks, _hit_powder]:
		e.one_shot = true
		e.explosiveness = 0.93
	for e in [_powder, _hit_powder]:
		_tune(e, {"settle": 0.0, "grow": 2.6, "weight": 1.6, "drag": 2.8})
		(e.draw_pass_1 as QuadMesh).size = Vector2.ONE * 2.0
		(e.material_override as ShaderMaterial).set_shader_parameter("nuage", load("res://textures/nuage.webp"))


## `particles` des réglages, 0..3.
func apply_graphics(g: Dictionary) -> void:
	_share = [0.3, 0.6, 1.0, 1.0][clampi(int(g.particles), 0, 3)]


func _emitter(count: int, life: float, mesh: Mesh, shader: String) -> GPUParticles3D:
	var e := GPUParticles3D.new()
	e.amount = count
	e.lifetime = life
	e.local_coords = false
	e.fixed_fps = 0
	e.interpolate = false
	var flight := ShaderMaterial.new()
	flight.shader = load("res://shaders/gerbe_vol.gdshader")
	e.process_material = flight
	var look := ShaderMaterial.new()
	look.shader = load(shader)
	e.draw_pass_1 = mesh
	e.material_override = look
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	e.visibility_aabb = AABB(Vector3(-30, -20, -30), Vector3(60, 40, 60))
	e.emitting = false
	add_child(e)
	return e


## Motte de neige : une boule cabossée de 1 m, ombrage arrondi.
func _chunk() -> ArrayMesh:
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 0.85
	ball.radial_segments = 7
	ball.rings = 3
	var arrays := ball.get_mesh_arrays()
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in v.size():
		var p := v[i]
		v[i] = p * (1.0 + 0.22 * sin(p.x * 9.0 + 1.0) + 0.18 * sin(p.y * 11.0 + p.z * 7.0))
	arrays[Mesh.ARRAY_VERTEX] = v
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func _tune(e: GPUParticles3D, values: Dictionary) -> void:
	for k: String in values:
		(e.process_material as ShaderMaterial).set_shader_parameter(k, values[k])


func stop() -> void:
	_blocks.emitting = false
	_powder.emitting = false


## Réglages communs aux deux gerbes : d'où elles partent et vers où.
func _place(e: GPUParticles3D, s: Skier, along: Vector3, out: Vector3, travel: Vector3, wind: Vector3) -> void:
	e.position = s.view_pos
	_tune(e, {"seat": s.view_pos + s.normal * 0.02 - s.forward() * (2.2 if s.engin and not s.engin is Parapente else 0.0), "up": s.normal, "along": along, "out_dir": out, "travel": travel, "air": wind})


func drive(s: Skier, active: bool) -> void:
	var travel := s.view_pos - _last
	if travel.length() > 6.0:
		travel = Vector3.ZERO
	_last = s.view_pos
	var v := s.speed()
	if not active or s.airborne or v < 1.2 or (s.mode == Skier.Mode.MARCHE and s.fall_timer <= 0.0):
		stop()
		return
	if absf(s.edge) > 0.12:
		_side = -signf(s.edge)            # la neige part vers l'extérieur du virage
	var falling := s.fall_timer > 0.3
	var soft := s.softness()
	var ice := smoothstep(0.68, 0.95, s.hardness)
	var wet := s.wet * (1.0 - ice)
	var along := s.forward()
	if s.braking > 0.3 and v > 4.0:      # en travers : la gerbe part vers l'avant
		along = along.rotated(Vector3.UP, 1.1 * _side)
	var out := along.cross(s.normal).normalized() * _side
	# Force de l'arrachement : dérapage d'abord, carre et vitesse ensuite.
	var scrape := clampf((s.slip - 0.35) / 4.5, 0.0, 1.0)
	var cut := clampf(absf(s.edge) * (v - 3.0) / 18.0, 0.0, 1.0) * clampf(s.load_, 0.3, 1.8)
	var plough := soft * clampf((v - 2.0) / 11.0, 0.0, 1.0)
	if falling:
		scrape = clampf(v / 5.0, 0.0, 1.0)
		plough = maxf(plough, 0.6 * scrape)
	var tint := SNOW
	var size := Vector2(0.006, 0.050).lerp(Vector2(0.012, 0.085), wet).lerp(Vector2(0.004, 0.026), ice)
	var blocks := clampf(scrape * 0.85 + cut * 0.65 + plough * 0.55, 0.0, 1.0) * (1.0 - 0.45 * ice)
	var cloud := clampf(plough * 0.55 + (scrape * 0.45 + cut * 0.35) * (1.0 - wet * 0.8) * (1.0 - ice * 0.75), 0.0, 1.0)
	var both := clampf(soft * 0.9 + float(falling) - cut * 0.4, 0.0, 1.0)
	var push := scrape * (1.6 + v * 0.20) + cut * v * 0.16
	var rise := (0.5 + 0.09 * v) * (0.5 + 0.5 * scrape + 0.5 * cut) + soft * 0.09 * v
	if s.water_kind == Skier.Wet.OPEN:
		tint = Color("bfe3ea")
		size = Vector2(0.012, 0.055)
		blocks = clampf(v / 6.0, 0.2, 1.0)
		cloud = 0.35 * blocks
		both = 1.0
		push = 1.5 + v * 0.22
		rise = 1.4 + v * 0.14
	elif s.water_kind != Skier.Wet.NONE:
		tint = Color("cfe6f2")
		cloud *= 0.3                     # la glace d'un lac éclate, elle ne poudre pas
	if s.engin and not s.engin is Parapente:
		# Vu de derrière, un nuage haut et dense cacherait le pilote.
		cloud *= 0.5
		rise *= 0.35
	blocks *= 1.0 - 0.7 * s.rock         # la roche nue ne poudre pas
	cloud *= 1.0 - 0.9 * s.rock
	_blocks.emitting = blocks > 0.03
	_blocks.amount_ratio = blocks * _share
	_powder.emitting = cloud > 0.05
	_powder.amount_ratio = cloud * _share
	_place(_blocks, s, along, out, travel, s.wind)
	_place(_powder, s, along, out, travel, s.wind)
	# Le nuage naît aux talons : les jambes restent lisibles.
	_tune(_powder, {"seat": s.view_pos + s.normal * 0.02 - s.forward() * (2.2 if s.engin and not s.engin is Parapente else 0.0) - s.forward() * 0.65 * (1.0 - s.braking)})
	_tune(_blocks, {"both": both, "size": size, "carry": s.vel * (0.42 + 0.35 * s.braking), "drag": 0.9 + soft,
		"throw_out": Vector2(0.3 + push * 0.25, 0.8 + push), "throw_up": Vector2(0.3, 0.8 + rise * 1.5), "bounce": 0.12 + 0.4 * ice,
		"half_len": 0.85 if not falling else 0.5, "width": 0.22 if not falling else 0.5})
	_tune(_powder, {"both": both, "size": Vector2(0.05, 0.13 + 0.10 * soft + 0.06 * cut), "carry": s.vel * (0.42 + 0.10 * soft + 0.35 * s.braking),
		"throw_out": Vector2(0.2 + soft * 0.9, 0.5 + soft * 0.8 + push * 0.8), "throw_up": Vector2(0.2, 0.4 + rise * 0.8), "half_len": 0.4, "width": 0.25 + 0.12 * soft})
	(_blocks.material_override as ShaderMaterial).set_shader_parameter("tint", tint)
	(_powder.material_override as ShaderMaterial).set_shader_parameter("tint", tint.lerp(Color.WHITE, 0.6))
	(_powder.material_override as ShaderMaterial).set_shader_parameter("density", (0.16 + 0.08 * soft) * (0.45 if s.engin and not s.engin is Parapente else 1.0))


## Gerbe d'un coup : réception, chute, choc. `power` 0..1.
func burst(s: Skier, power: float) -> void:
	if power < 0.05 or maxf(s.rock, s._rock_here()) > 0.5:      # la roche nue ne poudre pas
		return
	var soft := s.softness()
	var wet_floor := s.water_kind == Skier.Wet.OPEN
	for e in [_hit_blocks, _hit_powder]:
		_place(e, s, s.forward(), s.forward().cross(s.normal).normalized(), Vector3.ZERO, s.wind)
	var tint := Color("bfe3ea") if wet_floor else SNOW
	_tune(_hit_blocks, {"both": 1.0, "size": Vector2(0.02, 0.09), "carry": s.vel * 0.45, "throw_out": Vector2(0.6, 2.0 + 3.0 * power),
		"throw_up": Vector2(0.6, 1.6 + 3.2 * power), "half_len": 0.9, "width": 0.4, "spread": 0.8})
	_tune(_hit_powder, {"both": 1.0, "size": Vector2(0.09, 0.20 + 0.15 * soft), "carry": s.vel * 0.4, "throw_out": Vector2(0.5, 1.4 + 2.2 * power),
		"throw_up": Vector2(0.3, 0.9 + 1.6 * power), "half_len": 0.9, "width": 0.4})
	(_hit_blocks.material_override as ShaderMaterial).set_shader_parameter("tint", tint)
	_hit_blocks.amount_ratio = clampf(0.25 + power, 0.0, 1.0) * _share
	_hit_powder.amount_ratio = clampf(0.3 + power * 0.7 + soft * 0.4, 0.0, 1.0) * _share
	_hit_blocks.restart()
	_hit_powder.restart()
