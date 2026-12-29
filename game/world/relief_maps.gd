class_name ReliefMaps
extends Node
## Formes du relief (creux, crêtes, ciel visible) et ombre portée des montagnes,
## calculées par la carte graphique : une fois au chargement, puis quand le soleil a tourné.

const SIZE := 1024
const SUN_STEP := 0.9999      ## cosinus : nouvelle ombre tous les 0,8 degré

var forms: SubViewport
var shade: SubViewport
var ready_frames := 0
var _last := Vector3.ZERO


func setup(data: StationData, height_tex: Texture2D) -> void:
	forms = _view(data, height_tex, 0)
	shade = _view(data, height_tex, 1)


func _view(data: StationData, height_tex: Texture2D, pass_: int) -> SubViewport:
	var v := SubViewport.new()
	v.size = Vector2i(SIZE, SIZE)
	v.disable_3d = true
	v.render_target_update_mode = SubViewport.UPDATE_ONCE
	var rect := ColorRect.new()
	rect.size = Vector2(SIZE, SIZE)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/relief_maps.gdshader")
	m.set_shader_parameter("height_lin", height_tex)
	m.set_shader_parameter("half_size", data.half)
	m.set_shader_parameter("cell", data.cell)
	m.set_shader_parameter("pass_", pass_)
	rect.material = m
	v.add_child(rect)
	add_child(v)
	return v


func update_light(to_light: Vector3) -> void:
	ready_frames += 1
	if _last.dot(to_light) > SUN_STEP:
		return
	_last = to_light
	((shade.get_child(0) as ColorRect).material as ShaderMaterial).set_shader_parameter("to_light", to_light)
	shade.render_target_update_mode = SubViewport.UPDATE_ONCE
