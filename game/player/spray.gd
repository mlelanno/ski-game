class_name Spray
extends GPUParticles3D
## Neige projetée par les carres : dosée selon le dérapage et la vitesse.

var _pm := ParticleProcessMaterial.new()


func _init() -> void:
	amount = 260
	lifetime = 0.75
	local_coords = false
	_pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_pm.emission_box_extents = Vector3(0.28, 0.02, 0.6)
	_pm.spread = 32.0
	_pm.gravity = Vector3(0, -7.0, 0)
	_pm.damping_min = 1.0
	_pm.damping_max = 3.0
	_pm.scale_min = 0.5
	_pm.scale_max = 1.6
	var fade := Curve.new()
	fade.add_point(Vector2(0, 0.7))
	fade.add_point(Vector2(0.3, 1.0))
	fade.add_point(Vector2(1, 0.0))
	var tex := CurveTexture.new()
	tex.curve = fade
	_pm.scale_curve = tex
	process_material = _pm
	var ball := SphereMesh.new()
	ball.radius = 0.075
	ball.height = 0.15
	ball.radial_segments = 5
	ball.rings = 2
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.albedo_color = Color(0.97, 0.98, 1.0)
	mat.roughness = 1.0
	ball.material = mat
	draw_pass_1 = ball
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visibility_aabb = AABB(Vector3(-15, -10, -15), Vector3(30, 20, 30))
	emitting = false


func drive(s: Skier, active: bool) -> void:
	var v := s.speed()
	var power := clampf((s.slip - 0.7) / 5.0, 0.0, 1.0)
	if not s.on_piste:
		power = maxf(power, clampf((v - 4.0) / 16.0, 0.0, 0.7))
	emitting = active and not s.airborne and v > 1.5 and power > 0.04
	amount_ratio = clampf(power, 0.05, 1.0)
	position = s.pos + Vector3(0, 0.06, 0)
	var out := s.forward().cross(Vector3.UP) * -signf(s.turn)  # vers l'extérieur du virage
	_pm.direction = (out + Vector3(0, 0.75, 0) + s.vel.normalized() * 0.4).normalized()
	_pm.initial_velocity_min = 1.2 + v * 0.08
	_pm.initial_velocity_max = 2.6 + v * 0.22
