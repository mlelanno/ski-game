class_name RunProfile
extends Control
## Coupe d'une piste : la vraie forme de la descente, avec ses altitudes de départ et d'arrivée.

var _alt := PackedFloat32Array()
var _color := UiKit.SNOW


func _init(tall := 104.0) -> void:
	custom_minimum_size = Vector2(0, tall)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func put(data: PlanData, line: PackedVector3Array, difficulty: String) -> void:
	_alt = data.profile(line)
	if _alt[0] < _alt[-1]:
		_alt.reverse()
	_color = UiKit.run_color(difficulty)
	queue_redraw()


func _draw() -> void:
	if _alt.size() < 2:
		return
	var hi := -1e9
	var lo := 1e9
	for a in _alt:
		hi = maxf(hi, a)
		lo = minf(lo, a)
	var area := Rect2(0, 30, size.x, size.y - 32)
	var top := PackedVector2Array()
	for i in _alt.size():
		top.append(Vector2(area.position.x + area.size.x * i / (_alt.size() - 1), area.end.y - 4.0 - (area.size.y - 8.0) * (_alt[i] - lo) / maxf(hi - lo, 1.0)))
	var body := top.duplicate()
	body.append(area.end)
	body.append(Vector2(area.position.x, area.end.y))
	draw_colored_polygon(body, Color(UiKit.SNOW, 0.14))
	draw_polyline(top, UiKit.SNOW, 6.0, true)
	draw_polyline(top, _color, 3.6, true)
	var f := UiKit.font(600)
	draw_string(f, Vector2(0, 20), UiKit.metres(_alt[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_SMALL, UiKit.SNOW_SOFT)
	draw_string(f, Vector2(0, 20), UiKit.metres(_alt[-1]), HORIZONTAL_ALIGNMENT_RIGHT, size.x, UiKit.T_SMALL, UiKit.SNOW_SOFT)
