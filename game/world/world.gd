class_name World
extends Node3D
## Assemble une station complète. Construit dans un fil séparé, puis ajouté à la scène.

var station: StationData
var terrain := Terrain.new()
var forest := Forest.new()
var lifts := LiftSystem.new()
var village := Village.new()
var props := Props.new()
var parc := Parc.new()
var tracks := Tracks.new()
var snow := SnowField.new()
var sky := SkyCycle.new()
var activities := Activities.new()
var water := Water.new()
var foule := Foule.new()
var trafic := Trafic.new()
var eclairage := Eclairage.new()
var solids := Solids.new()     ## tout ce qui est dur ; chaque système y inscrit ses objets
var _time := 0.0


static func build(id: String) -> World:
	var data := StationData.load_station(id)
	if data == null:
		return null
	Parc.damer(data)
	var w := World.new()
	w.station = data
	for n: Object in [w.terrain, w.forest, w.lifts, w.village, w.props, w.activities, w.water, w.foule, w.trafic, w.eclairage, w.parc]:
		if "solids" in n:         # à déclarer dans la classe : var solids: Solids
			n.set("solids", w.solids)
	w.terrain.setup(data)
	w.forest.setup(data, w.terrain.height_tex)
	w.lifts.setup(data)
	w.village.setup(data)
	w.parc.setup(data)
	w.props.parc = w.parc
	w.props.setup(data)
	w.village.add_solids(w.props.engins)
	w.tracks.setup(data)
	w.sky.setup(data)
	w.snow.setup(data, w.sky)
	w.snow.attach(w.terrain, w.tracks)
	w.activities.sky = w.sky
	w.activities.legendes.foule = w.foule
	w.activities.setup(data, w.props)
	w.water.setup(data, w.sky, w.snow, w.terrain)
	w.foule.monde = w
	w.trafic.monde = w
	w.eclairage.monde = w
	w.trafic.setup(data)
	w.foule.setup(data)
	w.eclairage.setup(data)
	for n: Node in [w.terrain, w.forest, w.lifts, w.village, w.props, w.tracks, w.sky, w.snow, w.activities, w.water, w.trafic, w.foule, w.eclairage, w.parc]:
		w.add_child(n)
	w.set_quality(Save.settings.quality)
	w.activities.objets.setup(data)          # en dernier : les rochers viennent d'être inscrits
	w.trafic.preparer(w.spawn())             # tous les murs sont posés
	return w


## La station et son sous-bois se tiennent l'un l'autre : sans cette coupure, chaque station quittée
## resterait en mémoire jusqu'à la fermeture du jeu.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and station:
		station.undergrowth = null


func set_quality(q: int) -> void:
	terrain.set_quality(q)
	terrain.material.set_shader_parameter("tree_far", forest.set_quality(q))
	sky.set_quality(q)
	water.set_quality(q)
	tracks.set_quality(q)
	apply_graphics(Graphics.values())


## Réglages détaillés : chaque système qui sait en faire quelque chose les reçoit.
func apply_graphics(g: Dictionary) -> void:
	for n in get_children():
		if n.has_method("apply_graphics"):
			n.call("apply_graphics", g)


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
	trafic.advance(delta, focus)
	foule.advance(delta, focus)
	eclairage.advance(delta, focus, sky)
	terrain.set_light(sky.light_dir)


func update_view(cam: Camera3D) -> void:
	terrain.update_view(cam)
	forest.update_view(cam.global_position)
	water.update_view(cam)
