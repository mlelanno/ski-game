class_name World
extends Node3D
## Assemble une station complète. Construit dans un fil séparé, puis ajouté à la scène.

var station: StationData
var terrain := Terrain.new()
var forest := Forest.new()
var lifts := LiftSystem.new()
var village := Village.new()
var props := Props.new()
var tracks := Tracks.new()
var snow := SnowField.new()
var sky := SkyCycle.new()
var activities := Activities.new()
var water := Water.new()
var _time := 0.0


static func build(id: String) -> World:
	var data := StationData.load_station(id)
	if data == null:
		return null
	var w := World.new()
	w.station = data
	w.terrain.setup(data)
	w.forest.setup(data, w.terrain.height_tex)
	w.lifts.setup(data)
	w.village.setup(data)
	w.props.setup(data)
	w.village.add_solids(w.props.solids)
	w.tracks.setup(data)
	w.sky.setup(data)
	w.snow.setup(data, w.sky)
	w.snow.attach(w.terrain, w.tracks)
	w.activities.setup(data, w.props)
	w.water.setup(data, w.sky, w.snow, w.terrain)
	for n: Node in [w.terrain, w.forest, w.lifts, w.village, w.props, w.tracks, w.sky, w.snow, w.activities, w.water]:
		w.add_child(n)
	w.set_quality(Save.settings.quality)
	return w


func set_quality(q: int) -> void:
	terrain.set_quality(q)
	terrain.material.set_shader_parameter("tree_far", forest.set_quality(q))
	sky.set_quality(q)
	water.set_quality(q)
	tracks.set_quality(q)


func spawn() -> Vector3:
	return station.ground(station.doc.spawn[0], station.doc.spawn[1])


func spawn_heading() -> Vector3:
	var a: float = station.doc.spawn[2]
	return Vector3(cos(a), 0, sin(a))


## `focus` : point autour duquel le monde s'anime (le joueur, ou la caméra du menu).
func advance(delta: float, focus: Vector3, ridden: Lift = null) -> void:
	_time += delta
	lifts.advance(delta, focus, ridden)
	props.animate(delta, focus, _time)
	sky.advance(delta, focus)
	snow.advance(delta, focus)
	water.advance(delta, focus)
	terrain.set_light(sky.light_dir)


func update_view(cam: Camera3D) -> void:
	terrain.update_view(cam)
	forest.update_view(cam.global_position)
	water.update_view(cam)
