extends Node
## Descente automatique filmée en planche contact, pour juger l'animation et la caméra.
## godot --fixed-fps 60 --path game res://tests/sequence.tscn -- <station> <dossier> <scène,scène…> [vue 0-2] [grand]
## Scènes : virages, poudre, freinage, saut, chute, schuss, tempete, planche, glace, village, lac, mince, torrent.

const COLS := 4
const ROWS := 3

var main: Main
var _c: Skier.Controls
var _spec := {}


class Snow extends SnowField:
	var real: SnowField
	var over: Array

	func sample(x: float, z: float) -> Sample:
		var s := real.sample(x, z)
		s.depth = over[0]
		s.hardness = over[1]
		s.wet = over[2]
		return s

	func relief_at(x: float, z: float) -> float:
		return real.call("relief_at", x, z) if real.has_method("relief_at") else 0.0

	func carve(p: Vector3, r: Vector3, e: float, s: float, b: bool, _l := 0.0) -> void:
		real.carve(p, r, e, s, b)


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	Save.persistent = false
	Save.progress = {"derniere": a[0]}
	seed(3)
	main = load("res://main.tscn").instantiate()
	main.scripted = true
	add_child(main)
	main.set_process_unhandled_input(false)   # la souris du poste ne doit pas tourner la caméra
	while not main.loaded():
		await get_tree().process_frame
	_c = main.controls
	main.world.sky.auto_weather = false
	main.start()
	main.hud.visible = false
	for n in a[2].split(","):
		await _film(n, a[0], a[1], int(a[3]) if a.size() > 3 else 1, a.size() > 4 and a[4] == "grand")
	get_tree().quit()


func _film(n: String, id: String, out: String, view: int, big: bool) -> void:
	var w := main.world
	w.sky.hour = 10.5
	w.sky.set_weather(1 if n == "tempete" else 0, true)
	main.set_gear("snowboard" if n == "planche" else "ski", Save.settings.outfit)
	main.cam.preset = view
	_steepest(0.30 if n in ["freinage", "schuss", "chute"] else 0.22, n == "poudre")
	if n == "village":
		_street()
	if n in ["lac", "mince", "torrent"] and not _shore(n):
		print(n, " : introuvable ici")
		return
	if n in ["poudre", "glace", "lourde"]:
		var field := Snow.new()
		field.real = w.snow
		field.over = {"poudre": [0.5, 0.05, 0.0], "glace": [0.0, 0.97, 0.0], "lourde": [0.4, 0.14, 1.0]}[n]
		main.skier.snow = field
	else:
		main.skier.snow = w.snow
	main.skier.vel = main.skier.forward() * 9.0
	var cell := Vector2i(1600, 900) if big else Vector2i(640, 360)
	var sheet := Image.create(cell.x * (2 if big else COLS), cell.y * (1 if big else ROWS), false, Image.FORMAT_RGB8)
	var shots := 2 if big else COLS * ROWS
	var every := 40 if big else 9
	var warm: int = {"schuss": 400, "tempete": 900, "village": 60, "lac": 60, "mince": 20, "torrent": 66}.get(n, 130)
	var shot := 0
	var f := 0
	var peak := -200.0
	while shot < shots:
		_drive(n, f, f - warm)
		await get_tree().process_frame
		peak = maxf(peak, AudioServer.get_bus_peak_volume_left_db(0, 0))
		if f >= warm and (f - warm) % every == 0:
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.resize(cell.x, cell.y, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, cell), Vector2i(shot % (2 if big else COLS), shot / COLS) * cell)
			shot += 1
		f += 1
	if main.skier.snow != w.snow:
		main.skier.snow.free()
		main.skier.snow = w.snow
	sheet.save_jpg("%s/seq_%s_%s.jpg" % [out, id, n], 0.9)
	print("%s : %.0f km/h, %d ips, son au plus fort %.1f dB" % [n, main.skier.speed() * 3.6, Engine.get_frames_per_second(), peak])


func _drive(n: String, f: int, g: int) -> void:
	var t := f / 60.0
	_c.steer = clampf(_follow() * 0.5 + sin(t * 2.4) * 0.95, -1.0, 1.0)
	_c.tuck = 0.0
	_c.brake = 0.0
	_c.jump_held = false
	match n:
		"schuss":
			_c.steer = _follow() * 0.5
			_c.tuck = 1.0
		"freinage":
			_c.steer = _follow() * 0.5
			_c.brake = float(g > 5)
		"saut":
			_c.steer = _follow() * 0.4
			_c.jump_held = g > -25 and g < 8
			_c.jump_released = g == 8
		"chute":
			if g == 4:
				main.skier._crash("Essai")
		"torrent", "mince":
			_c.steer = 0.0
		"lac":
			_c.steer = sin(t * 1.6) * 0.9
		"village":
			_c.steer = sin(t * 1.3) * 0.7
			_c.tuck = 0.6


func _follow() -> float:
	var n := main.world.activities.nearest_run_point(main.skier.pos)
	var pts: Array = n.run.points
	var goal: Vector2 = pts[mini(pts.find(n.pos) + 2, pts.size() - 1)]
	var to := goal - Vector2(main.skier.pos.x, main.skier.pos.z)
	return clampf(wrapf(main.skier.yaw - atan2(-to.x, -to.y), -PI, PI) * 2.0, -1.0, 1.0)


## Se place en haut d'un passage de la pente voulue, sur une piste ou juste à côté.
func _steepest(slope: float, off: bool) -> void:
	var data := main.world.station
	var best := Vector3.ZERO
	var dir := Vector3.FORWARD
	var gap := 1e9
	for run: Dictionary in main.world.activities.runs:
		var pts: Array = run.points
		for i in range(1, pts.size() - 6, 3):
			var a := _flat(pts[i])
			var b := _flat(pts[i + 5])
			var d := b - a
			if d.length() < 20.0:
				continue
			var s := (data.height_at(a.x, a.y) - data.height_at(b.x, b.y)) / d.length()
			if absf(s - slope) < gap:
				gap = absf(s - slope)
				dir = Vector3(d.x, 0, d.y).normalized()
				best = Vector3(a.x, 0, a.y)
	if off:
		best += dir.cross(Vector3.UP) * 32.0
	main.place(best, dir)


## Se place entre deux maisons, face à la rue la plus dégagée.
func _street() -> void:
	var w := main.world
	var homes: Array = w.station.doc.buildings
	for i in 400:
		var b: Array = homes[randi() % homes.size()]
		var p := Vector3(float(b[0]) + randf_range(-16, 16), 0, float(b[1]) + randf_range(-16, 16))
		if w.village.push_out(p, 3.0) != Vector3.ZERO or w.village.push_out(p, 9.0) == Vector3.ZERO:
			continue
		var n := w.station.normal_at(p.x, p.z)
		var d := Vector3(n.x, 0, n.z).normalized()
		if n.y < 0.995 and w.village.push_out(p + d * 12.0, 2.0) == Vector3.ZERO and w.village.push_out(p + d * 25.0, 2.0) == Vector3.ZERO:
			main.place(p, d)
			return


## Se place à portée d'eau : lancé sur la glace, vers la glace mince ou face à un torrent.
func _shore(n: String) -> bool:
	var water: Object = main.world.get("water")
	if water == null:
		return false
	var want: int = {"lac": 1, "mince": 2, "torrent": 3}[n]
	for o: Object in water.get("reaches" if n == "torrent" else "lakes"):
		var r: Rect2 = o.get("rect") if "rect" in o else Rect2(o.get("center"), Vector2.ZERO)
		for i in 300:
			var p := r.position + Vector2(randf(), randf()) * r.size
			if "axis" in o:
				var axis: PackedVector2Array = o.get("axis")
				p = axis[randi() % axis.size()]
			if int(water.call("surface_at", p.x, p.y).get("kind")) != want:
				continue
			if not main.world.station.inside(p.x, p.y, 400.0):
				continue
			var slope := main.world.station.normal_at(p.x, p.y)
			var d := Vector2(slope.x, slope.z).normalized() if n == "torrent" else (r.get_center() - p).normalized()
			if n == "mince":
				d = -d
			for turn in 8:
				var q := p - d * 14.0
				if int(water.call("surface_at", q.x, q.y).get("kind")) == (0 if n == "torrent" else 1):
					main.place(Vector3(q.x, 0, q.y), Vector3(d.x, 0, d.y))
					return true
				d = d.rotated(PI / 4.0)
	return false


static func _flat(p: Variant) -> Vector2:
	return p if p is Vector2 else Vector2(p[0], p[1])
