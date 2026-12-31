extends Node
## Promesses de la caméra : godot --headless --path game res://tests/camera_tests.tscn -- station,station…
## Elle ne traverse ni mur, ni pylône, ni tronc, ni neige, et reste calme. Code 1 au moindre échec.

var failed := 0
var passed := 0


func check(ok: bool, what: String) -> void:
	passed += int(ok)
	if not ok:
		failed += 1
		print("  ÉCHEC : ", what)


func _ready() -> void:
	Save.persistent = false
	for id in OS.get_cmdline_user_args()[0].split(","):
		_station(id)
	print("Caméra : %d réussis, %d échecs" % [passed, failed])
	get_tree().quit(1 if failed else 0)


func _station(id: String) -> void:
	var w := World.build(id)
	add_child(w)
	var s := Skier.new()
	s.setup(w.station, w.snow, w.sky)
	s.village = w.village
	s.lifts = w.lifts
	s.props = w.props
	s.solids = w.solids
	var cam := ChaseCamera.new()
	add_child(cam)
	cam.setup(w.station)
	cam.village = w.village
	cam.lifts = w.lifts
	cam.solids = w.solids
	cam.skier = s
	seed(11)
	var walls := 0
	var culprits := {}
	var trunks := 0
	var under := 0
	var hidden := 0
	var frames := 0
	var jolts := 0
	var cost := 0
	var starts := _starts(w)
	for start: Vector3 in starts:
		s.place(start.x, start.z, Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU))
		for i in 6:
			var push := w.village.push_out(s.pos, 1.5)
			s.place(s.pos.x + push.x, s.pos.z + push.z)
		if w.village.push_out(s.pos, 0.4) != Vector3.ZERO or w.lifts.blocks(s.pos, 0.4) or w.solids.blocks(s.pos + Vector3.UP, 0.5):
			continue
		cam.preset = randi() % 3
		cam.snap(s.pos, s.yaw)
		var c := Skier.Controls.new()
		var last := cam.global_basis
		var swing := 0.0
		for f in 420:
			c.steer = sin(f * 0.02 + start.x) * 0.9
			c.tuck = 0.8
			s.step(1.0 / 60.0, c)
			var t0 := Time.get_ticks_usec()
			cam.follow(s.view_pos, s.view_yaw, s.speed(), 1.0 / 60.0)
			cost += Time.get_ticks_usec() - t0
			frames += 1
			var p := cam.global_position
			var under_roof := w.lifts.blocks(s.view_pos + Vector3(0, 1.45, 0), 0.4)
			if w.village.blocks(p, 0.12) or (w.lifts.blocks(p, 0.12) and not under_roof):
				walls += 1
				var who := "maison" if w.village.blocks(p, 0.12) else "gare"
				culprits[who] = int(culprits.get(who, 0)) + 1
			elif not w.solids.blocks(s.view_pos + Vector3(0, 1.45, 0), 0.4):
				# Un siège qui passe est ignoré par la caméra, exprès : s'en écarter la ferait sursauter.
				for o in w.solids.near(p.x, p.z, 0.12):
					if o.label != ChaseCamera.SEAT and o.top > p.y - 0.12 and o.bottom < p.y + 0.12 and Solids._overlap(o, Vector2(p.x, p.z), 0.12) != null:
						walls += 1
						culprits[o.label] = int(culprits.get(o.label, 0)) + 1
						break
			for t: Vector3 in w.station.trees_near(p.x, p.z):
				if Vector2(p.x - t.x, p.z - t.y).length() < t.z + 0.1 and p.y < w.station.height_at(t.x, t.y) + 14.0:
					trunks += 1
			if p.y < w.station.height_at(p.x, p.z) + 0.3:
				under += 1
			var to := (s.view_pos + Vector3.UP - p).normalized()
			if to.dot(-cam.global_basis.z) < cos(deg_to_rad(cam.fov * 0.8)):
				hidden += 1
			var now := last.get_rotation_quaternion().angle_to(cam.global_basis.get_rotation_quaternion()) * 60.0
			if absf(now - swing) > 2.5 and f > 2:
				jolts += 1
			swing = now
			last = cam.global_basis
	print("%s : %d images, %.0f µs par image, murs %d, troncs %d, sous la neige %d, skieur hors champ %d, à-coups %d" % [id, frames, float(cost) / frames, walls, trunks, under, hidden, jolts])
	check(walls == 0, "%s : caméra dans un mur %s" % [id, culprits])
	check(trunks == 0, id + " : caméra dans un tronc")
	check(under == 0, id + " : caméra sous la neige")
	check(hidden < frames * 0.005, id + " : skieur hors champ")
	check(jolts < frames * 0.004, id + " : caméra saccadée")
	# Même vue à 30 et 144 images/s.
	var ends: Array[Vector3] = []
	for fps: float in [30.0, 144.0]:
		s.place(w.spawn().x, w.spawn().z, w.spawn_heading())
		cam.preset = 1
		cam.snap(s.pos, s.yaw)
		var c := Skier.Controls.new()
		c.steer = 0.4
		for f in int(6 * fps):
			s.step(1.0 / fps, c)
			cam.follow(s.view_pos, s.view_yaw, s.speed(), 1.0 / fps)
		ends.append(cam.global_position - s.view_pos)
	print("  écart de caméra 30 / 144 images/s : %.2f m" % ends[0].distance_to(ends[1]))
	check(ends[0].distance_to(ends[1]) < 0.5, id + " : la caméra dépend du nombre d'images par seconde")
	# En l'air, le corps fait deux tours : la caméra suit la trajectoire et recule un peu.
	s.place(w.spawn().x, w.spawn().z, w.spawn_heading())
	s.airborne = true
	s.vel = s.forward() * 15.0
	cam.preset = 1
	cam.snap(s.pos + Vector3.UP * 30.0, s.yaw)
	var cap := cam.global_rotation.y
	var loin := cam.global_position.distance_to(s.pos + Vector3.UP * 30.0)
	var pire := 0.0
	var corps := s.yaw
	for f in 90:
		s.air_time = f / 60.0
		s.pos += s.vel / 60.0
		corps += TAU * 2.0 / 90.0
		cam.follow(s.pos + Vector3.UP * 30.0, corps, s.speed(), 1.0 / 60.0)
		pire = maxf(pire, absf(wrapf(cam.global_rotation.y - cap, -PI, PI)))
	var recul := cam.global_position.distance_to(s.pos + Vector3.UP * 30.0) - loin
	print("  deux tours en l'air : caméra tournée de %.1f° au plus, recul %.1f m" % [rad_to_deg(pire), recul])
	check(pire < deg_to_rad(5.0), id + " : la caméra tourne avec le corps en l'air")
	check(recul > 0.8 and recul < 5.0, id + " : recul en l'air")
	cam.free()
	remove_child(w)
	w.free()


## Vingt départs entre les maisons, six le long des pistes, quatre près des remontées.
func _starts(w: World) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in 20:
		var homes: Array = w.station.doc.buildings
		var b: Array = homes[randi() % homes.size()]
		out.append(Vector3(b[0] + randf_range(-14, 14), 0, b[1] + randf_range(-14, 14)))
	for i in 6:
		var r: Dictionary = w.activities.runs[randi() % w.activities.runs.size()]
		var p: Vector2 = r.points[randi() % r.points.size()]
		out.append(Vector3(p.x, 0, p.y))
	for i in 4:
		var l: Lift = w.lifts.lifts[randi() % w.lifts.lifts.size()]
		out.append(l.top + Vector3(12, 0, 12))
	return out
