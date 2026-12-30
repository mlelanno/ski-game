class_name ContactShade
extends Decal
## Ombre de contact douce sous un ski ou une planche : la lumière du ciel n'y passe pas, même à l'ombre.

const LAYER := 1 << 18      ## seule la neige la reçoit
static var _soft: GradientTexture2D


func _init(length: float, width: float) -> void:
	if _soft == null:
		_soft = GradientTexture2D.new()
		_soft.width = 32
		_soft.height = 128
		_soft.fill = GradientTexture2D.FILL_SQUARE
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		_soft.gradient = Gradient.new()
		_soft.gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		_soft.gradient.colors = PackedColorArray([Color(0.13, 0.17, 0.30, 1.0), Color(0.13, 0.17, 0.30, 0.8), Color(0.13, 0.17, 0.30, 0.0)])
	texture_albedo = _soft
	albedo_mix = 0.6
	size = Vector3(width, 0.7, length)
	position.y = -0.05
	upper_fade = 1.5
	lower_fade = 1.5
	cull_mask = LAYER
	distance_fade_enabled = true
	distance_fade_begin = 40.0
	distance_fade_length = 15.0