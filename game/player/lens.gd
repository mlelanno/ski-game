class_name Lens
extends CanvasLayer
## Neige et givre sur l'objectif, sous l'interface. Force générale : Tuning.LENS (0 = jamais).

var _mat := ShaderMaterial.new()
var _view := ColorRect.new()
var _flakes := 0.0
var _frost := 0.0


func _init() -> void:
	layer = 0
	_mat.shader = load("res://shaders/objectif.gdshader")
	_mat.set_shader_parameter("brush", load("res://textures/pinceau.png"))
	_view.material = _mat
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.visible = false
	add_child(_view)


## `wind` : air ressenti par la caméra (vent moins vitesse), m/s.
func drive(cam: Camera3D, snowfall: float, wind: Vector3, delta: float) -> void:
	var local := cam.global_basis.inverse() * wind
	var facing := smoothstep(2.0, 22.0, local.z)      # l'air vient vers l'objectif
	var goal := snowfall * (0.25 + 0.75 * facing)
	_flakes = lerpf(goal, _flakes, exp(-0.8 * delta))
	_frost = move_toward(_frost, snowfall * (0.35 + 0.65 * facing), delta * (0.05 if snowfall > 0.05 else 0.12))
	_view.visible = visible and maxf(_flakes, _frost) * Tuning.LENS > 0.01
	_mat.set_shader_parameter("flakes", _flakes * Tuning.LENS)
	_mat.set_shader_parameter("frost", _frost * Tuning.LENS)
	_mat.set_shader_parameter("drift", Vector2(local.x, -local.y).limit_length(12.0) / 12.0)
