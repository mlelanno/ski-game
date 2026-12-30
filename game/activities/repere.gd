class_name Repere
extends Node3D
## Le repère que le joueur pose sur le plan : une colonne douce dans la montagne, gardée dans la sauvegarde.

const TALL := 240.0
const REACHED := 18.0         ## mètres : le repère est atteint

var _column := MeshInstance3D.new()
var _mat := ShaderMaterial.new()
var _shown := Vector2.INF


func _init() -> void:
	var m := CylinderMesh.new()
	m.top_radius = 1.0
	m.bottom_radius = 1.0
	m.height = TALL
	m.radial_segments = 20
	m.rings = 1
	m.cap_top = false
	m.cap_bottom = false
	_mat.shader = load("res://shaders/repere.gdshader")
	_mat.set_shader_parameter("teinte", Palette.VERMILION)
	_column.mesh = m
	_column.material_override = _mat
	_column.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_column.position.y = TALL * 0.5 - 2.0
	add_child(_column)
	visible = false


## Place du repère d'une station (x, z), Vector2.INF s'il n'y en a pas.
static func at(station: String) -> Vector2:
	var d := Save.items(station, "repere")
	return Vector2(float(d.x), float(d.z)) if d.has("x") and d.has("z") else Vector2.INF


static func put(station: String, p: Vector2) -> void:
	var d := Save.items(station, "repere")
	d["x"] = roundf(p.x)
	d["z"] = roundf(p.y)
	Save.store()


static func clear(station: String) -> void:
	Save.items(station, "repere").clear()
	Save.store()


## Suit le joueur ; vrai au moment où le repère est atteint (il s'enlève alors).
func follow(station: StationData, p: Vector3) -> bool:
	var here := at(station.id)
	visible = here != Vector2.INF
	if not visible:
		_shown = here
		return false
	if here != _shown:
		_shown = here
		position = station.ground(here.x, here.y)
	var d := here.distance_to(Vector2(p.x, p.z))
	if d < REACHED:
		clear(station.id)
		visible = false
		return true
	var wide := clampf(d * 0.0045, 0.9, 14.0)       # reste lisible de loin
	_column.scale = Vector3(wide, clampf(d / 900.0, 0.5, 4.0), wide)
	_column.position.y = TALL * 0.5 * _column.scale.y - 2.0
	_mat.set_shader_parameter("force", smoothstep(REACHED, 90.0, d))
	return false
