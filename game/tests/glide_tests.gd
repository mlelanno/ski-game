extends Node
## Promesses de la glisse : godot --headless --path game res://tests/glide_tests.tscn [-- station,station…]
## D'abord sur des pentes parfaites, puis une longue descente libre sur chaque station.
## Quitte avec le code 1 au moindre échec.

const SNOWS := {   # profondeur, dureté, humidité
	"plume": [0.45, 0.05, 0.0], "damée": [0.0, 0.52, 0.0], "glace": [0.0, 0.97, 0.0], "lourde": [0.40, 0.14, 1.0],
}


## Pente parfaite, vers +z ; `bump` ajoute des bosses.
class Slope extends StationData:
	var tan_ := 0.0
	var bump := 0.0

	func _init(deg: float, bumps := 0.0) -> void:
		tan_ = tan(deg_to_rad(deg))
		bump = bumps
		half = Vector2.ONE * 60000.0

	func height_at(_x: float, z: float) -> float:
		return -z * tan_ + bump * sin(z * TAU / 9.0)

	func piste_distance(_x: float, _z: float) -> float:
		return 20.0

	func trees_near(_x: float, _z: float) -> Array:
		return []


## Un gros obstacle rond en travers de la pente.
class Blocked extends Slope:
	func trees_near(_x: float, _z: float) -> Array:
		return [Vector3(0.0, 22.0, 10.0)]


class Fixed extends SnowField:
	var marks := 0

	func _init(kind: String) -> void:
		_out.depth = SNOWS[kind][0]
		_out.hardness = SNOWS[kind][1]
		_out.wet = SNOWS[kind][2]
		_out.piste = kind in ["damée", "glace"]

	func sample(_x: float, _z: float) -> Sample:
		return _out

	func relief_at(_x: float, _z: float) -> float:
		return 0.0

	func rock_at(_x: float, _z: float) -> float:
		return 0.0

	func carve(_p: Vector3, _r: Vector3, _e: float, _s: float, _b: bool, _l := 0.0) -> void:
		marks += 1


var failed := 0
var passed := 0
var _keep: Array[Node] = []


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  ÉCHEC : ", what)


func _ready() -> void:
	Save.persistent = false
	_terminal()
	_stops()
	_turns()
	_frames()
	_uphill()
	_obstacle()
	_bumps()
	_falls()
	_wind()
	_water()
	var a := OS.get_cmdline_user_args()
	var ids := StationData.list_ids()
	if not a.is_empty():
		ids.assign(Array(a[0].split(",")) if a[0] != "aucune" else [])
	for id in ids:
		await _station(id)
	for n in _keep:
		n.free()
	print("%d vérifications réussies, %d échecs" % [passed, failed])
	await get_tree().process_frame
	get_tree().quit(1 if failed else 0)


func _on(deg: float, kind: String, speed := 0.0, bumps := 0.0) -> Skier:
	var s := Skier.new()
	var f := Fixed.new(kind)
	_keep.append(f)
	s.setup(Slope.new(deg, bumps), f)
	s.place(0, 0, Vector3.BACK)
	s.vel = Vector3(0, -sin(deg_to_rad(deg)), cos(deg_to_rad(deg))) * speed
	return s


func _run(s: Skier, c: Skier.Controls, seconds: float, fps := 120) -> void:
	for i in roundi(seconds * fps):
		s.step(1.0 / fps, c)


func _terminal() -> void:
	print("Vitesse atteinte en tout droit après 60 s (km/h), debout / en recherche de vitesse")
	var got := {}
	for kind: String in SNOWS:
		var line := "  %-8s" % kind
		for deg: int in [8, 12, 18, 25, 32]:
			var v: Array[float] = []
			for tuck: float in [0.0, 1.0]:
				var s := _on(deg, kind, 3.0)
				var c := Skier.Controls.new()
				c.tuck = tuck
				_run(s, c, 60.0, 60)
				v.append(s.speed() * 3.6)
			got[[kind, deg]] = v
			line += "  %d° %3.0f/%3.0f" % [deg, v[0], v[1]]
		print(line)
	check(got[["damée", 12]][0] > 45.0 and got[["damée", 12]][0] < 75.0, "bleue tranquille, debout : %.0f km/h" % got[["damée", 12]][0])
	check(got[["damée", 25]][0] > 75.0 and got[["damée", 25]][0] < 110.0, "noire engagée, debout : %.0f km/h" % got[["damée", 25]][0])
	check(got[["damée", 25]][1] > 110.0 and got[["damée", 25]][1] < 150.0, "schuss sur noire : %.0f km/h" % got[["damée", 25]][1])
	check(got[["damée", 32]][1] < 170.0, "schuss dans le très raide : %.0f km/h" % got[["damée", 32]][1])
	for deg: int in [8, 12, 18, 25, 32]:
		check(got[["glace", deg]][0] > got[["damée", deg]][0] and got[["damée", deg]][0] > got[["plume", deg]][0]
			and got[["plume", deg]][0] > got[["lourde", deg]][0], "à %d° : glace > damée > plume > lourde" % deg)


func _stops() -> void:
	print("Arrêt depuis 70 km/h (m)")
	for kind: String in SNOWS:
		var line := "  %-8s" % kind
		for deg: int in [12, 25, 33]:
			var s := _on(deg, kind, 19.5)
			var c := Skier.Controls.new()
			c.brake = 1.0
			_run(s, c, 25.0)
			line += "  %d° %s" % [deg, "%.0f" % s.distance if s.speed() < 0.5 else "non (%.0f km/h)" % (s.speed() * 3.6)]
			if kind != "glace" or deg <= 25:
				check(s.speed() < 0.5, "arrêt possible à %d° sur %s" % [deg, kind])
			if kind == "damée" and deg == 25:
				check(s.distance < 60.0, "arrêt court sur noire damée : %.0f m" % s.distance)
		print(line)
	var still := _on(5.0, "damée")
	_run(still, Skier.Controls.new(), 5.0)
	check(still.speed() < 0.1, "on tient debout sur un replat")
	var flat := _on(0.0, "damée")
	var push := Skier.Controls.new()
	push.tuck = 1.0
	_run(flat, push, 6.0)
	check(flat.speed() > 2.5 and flat.speed() < 9.5, "on avance en patineur sur le plat : %.1f m/s" % flat.speed())


func _turns() -> void:
	print("Virage à carre pleine puis dosée (55 %), à 12° : rayon moyen, vitesse gardée, dérapage")
	var keep := {}
	for kind: String in SNOWS:
		var line := "  %-8s" % kind
		for steer: float in [1.0, 0.55]:
			var s := _on(12.0, kind, 14.0)
			var c := Skier.Controls.new()
			c.steer = steer
			var slip := 0.0
			var turned := 0.0
			for i in 180:
				var h := atan2(s.vel.x, s.vel.z)
				s.step(1.0 / 120.0, c)
				slip = maxf(slip, s.slip)
				turned += absf(wrapf(atan2(s.vel.x, s.vel.z) - h, -PI, PI))
			keep[[kind, steer]] = [s.distance / maxf(turned, 0.01), s.speed(), slip]
			line += "   R %3.0f m, %2.0f km/h, %.1f m/s" % [keep[[kind, steer]][0], s.speed() * 3.6, slip]
		print(line)
	check(keep[["glace", 1.0]][0] > keep[["damée", 1.0]][0] * 1.4, "la glace élargit le virage")
	check(keep[["glace", 1.0]][2] > keep[["damée", 0.55]][2] * 2.0, "la glace fait décrocher")
	check(keep[["damée", 0.55]][2] < 1.6, "une carre dosée ne dérape presque pas sur le damé")
	check(keep[["damée", 0.55]][1] > keep[["damée", 1.0]][1], "doser sa carre garde la vitesse")
	for kind: String in SNOWS:
		check(keep[[kind, 1.0]][0] < 80.0, "on tourne sur toute neige : %s" % kind)


## Départ face à la montée : on s'en sort lentement, sans grimper une falaise.
func _uphill() -> void:
	for deg: float in [6.0, 27.0, 40.0]:
		var s := _on(deg, "damée", 0.0)
		s.yaw += PI
		var c := Skier.Controls.new()
		c.tuck = 1.0
		var from := s.pos.y
		for i in 600:
			s.step(1.0 / 60.0, c)
		print("Montée à la poussée, %d° : %.1f m de dénivelé en 10 s" % [deg, s.pos.y - from])
		check((s.pos.y - from > 2.0) if deg < 30.0 else (s.pos.y - from < 1.0), "montée à la poussée à %d°" % deg)
		check(deg > 30.0 or s.speed() < 5.5, "on ne file pas en montée")


## Arrêté face à un obstacle, sans tourner : on le longe et on repart.
func _obstacle() -> void:
	for deg: float in [10.0, 27.0]:
		var s := _on(deg, "damée", 0.0)
		s.setup(Blocked.new(deg), s.snow)
		s.place(0.0, 10.5, Vector3.BACK)
		var c := Skier.Controls.new()
		var t := 0.0
		while t < 40.0 and s.pos.z < 40.0:
			var off := wrapf(s.yaw - atan2(s.pos.x, s.pos.z - 60.0), -PI, PI)
			c.steer = clampf(off * 2.2, -1.0, 1.0)
			s.step(1.0 / 60.0, c)
			t += 1.0 / 60.0
		print("Obstacle de 20 m contourné sur %d° : %.0f s" % [deg, t])
		check(s.pos.z >= 40.0, "obstacle contourné sur %d°" % deg)
		s.place(0.0, 10.5, Vector3.BACK)
		c.steer = 0.0
		c.brake = 1.0
		for i in 300:
			s.step(1.0 / 60.0, c)
		check(s.speed() < 0.3, "freiné contre un obstacle, on reste arrêté sur %d°" % deg)


## Entrées identiques dans le temps : la trajectoire ne dépend pas du nombre d'images.
func _frames() -> void:
	var ends: Array[Vector3] = []
	for fps: int in [30, 60, 144, 240]:
		var s := _on(20.0, "damée", 6.0, 0.12)
		var c := Skier.Controls.new()
		for i in fps * 12:
			var t := int(float(i) / fps * 5.0 + 1e-6)   # les gestes changent tous les 1/5 s
			c.steer = [1.0, 0.4, 0.0, -0.7, -1.0, -0.3][t % 6]
			c.tuck = float(t % 9 == 0)
			s.step(1.0 / fps, c)
		ends.append(s.pos)
		var dug: int = (s.snow as Fixed).marks
		check(dug > s.distance / 0.3 * 0.7 and dug <= s.distance / 0.3 + 1.0, "une seule trace tous les 30 cm : %d pour %.0f m" % [dug, s.distance])
	for i in range(1, 4):
		check(ends[0].distance_to(ends[i]) < 0.6, "même trajectoire à 30 et %d images/s : écart %.3f m" % [[30, 60, 144, 240][i], ends[0].distance_to(ends[i])])
	print("Écart de trajectoire après 12 s, 30 contre 144 images/s : %.3f m" % ends[0].distance_to(ends[2]))
	for fps: int in [30, 240]:   # un relâché bref n'est jamais perdu entre deux pas
		var s := _on(10.0, "damée", 10.0)
		var c := Skier.Controls.new()
		c.jump_released = true
		var seen := [0]
		s.jumped.connect(func() -> void: seen[0] += 1)
		_run(s, c, 0.2, fps)
		check(seen[0] == 1, "le saut part à %d images/s" % fps)


func _bumps() -> void:
	var slow := _on(14.0, "damée", 5.0, 0.25)
	var fast := _on(14.0, "damée", 22.0, 0.45)
	var c := Skier.Controls.new()
	c.brake = 0.35
	var air := [0.0, 0.0]
	var low := 9.0
	var high := 0.0
	for i in 480:
		slow.step(1.0 / 120.0, c)
		fast.step(1.0 / 120.0, Skier.Controls.new())
		air[0] += float(slow.airborne) / 120.0
		air[1] += float(fast.airborne) / 120.0
		low = minf(low, slow.load_)
		high = maxf(high, slow.load_)
	print("Bosses : appui de %.2f à %.2f g à basse vitesse, %.1f s en l'air à basse vitesse, %.1f s à haute vitesse" % [low, high, air[0], air[1]])
	check(air[0] < 0.1, "les jambes absorbent les bosses à basse vitesse")
	check(air[1] > 0.4, "les bosses font décoller à haute vitesse")
	check(low < 0.85 and high > 1.25, "on sent l'allègement et la compression")


func _drop(height: float, deg: float, kind: String, turned: float) -> Array:
	var s := _on(deg, kind)
	var why := []
	s.crashed.connect(func(r: String) -> void: why.append(r))
	s.airborne = true
	s.pos.y += height
	s.vel = Vector3(0, 0, 12)
	s.yaw += turned
	_run(s, Skier.Controls.new(), 1.8)
	return [s, why]


func _falls() -> void:
	check((_drop(1.5, 0.0, "damée", 0.0)[1] as Array).is_empty(), "petit saut à plat : debout")
	check((_drop(9.0, 0.0, "damée", 0.0)[1] as Array).is_empty(), "neuf mètres à plat, bien droit : debout")
	check(not (_drop(9.0, 0.0, "damée", 1.13)[1] as Array).is_empty(), "neuf mètres à plat, de travers : chute")
	check((_drop(4.0, 30.0, "damée", 0.0)[1] as Array).is_empty(), "quatre mètres dans la pente : debout")
	check(not (_drop(3.0, 20.0, "damée", PI * 0.5)[1] as Array).is_empty(), "réception de travers : chute")
	check((_drop(3.0, 20.0, "damée", PI)[1] as Array).is_empty(), "réception en arrière : ça passe")
	for deg: int in [15, 33]:
		var s := _on(deg, "damée", 22.0)
		s._crash("essai")
		var t := 0.0
		while s.fall_timer > 0.0 and t < 9.0:
			s.step(1.0 / 60.0, Skier.Controls.new())
			t += 1.0 / 60.0
		print("Chute à 80 km/h sur %d° : debout après %.1f s et %.0f m" % [deg, t, s.distance])
		check(t < 5.0, "on se relève vite à %d° : %.1f s" % [deg, t])


func _wind() -> void:
	var speeds := []
	for w: float in [-15.0, 0.0, 15.0]:
		var s := _on(12.0, "damée", 10.0)
		s.wind = Vector3(0, 0, w) * Tuning.WIND_FEEL
		_run(s, Skier.Controls.new(), 40.0)
		speeds.append(s.speed() * 3.6)
	print("Vent de face, nul, de dos (54 km/h) sur 12° : %.0f, %.0f, %.0f km/h" % speeds)
	check(speeds[0] < speeds[1] - 12.0 and speeds[2] > speeds[1] + 8.0, "le vent se sent")
	var side := _on(12.0, "damée", 15.0)
	side.wind = Vector3(18, 0, 0) * Tuning.WIND_FEEL
	_run(side, Skier.Controls.new(), 4.0)
	check(side.pos.x > 0.2 and side.pos.x < 40.0, "le vent de travers pousse sans emporter : %.1f m" % side.pos.x)


class Lake extends RefCounted:
	var kind := 1
	var height := -0.4
	var thickness := 0.08
	var flow := Vector2.ZERO
	var touches := 0

	func surface_at(_x: float, z: float) -> Object:
		return self if z > 10.0 and z < 60.0 else null

	func touch(_p: Vector3, _v: Vector3, _w: float) -> void:
		touches += 1


func _on_lake(kind: int, speed: float, depth := 0.4) -> Array:
	var s := _on(0.0, "damée", speed)
	var lake := Lake.new()
	lake.kind = kind
	lake.height = depth
	s.water = lake
	var saved := [0]
	s.rescued.connect(func() -> void: saved[0] += 1)
	return [s, lake, saved]


func _water() -> void:
	var c := Skier.Controls.new()
	c.steer = 1.0
	var ice := _on_lake(1, 14.0, 0.0)
	_run(ice[0], Skier.Controls.new(), 1.0)
	var h: float = ice[0].yaw
	_run(ice[0], c, 1.5)
	var course := atan2(-ice[0].vel.x, -ice[0].vel.z)
	check(absf(wrapf(course - h, -PI, PI)) < 0.5 and ice[0].slip > 2.0, "lac gelé : les skis tournent, la course à peine")
	check(ice[1].touches > 20, "la glace est prévenue du passage")
	var skim := _on_lake(3, 16.0)
	_run(skim[0], Skier.Controls.new(), 4.0)
	check(skim[2][0] == 1 and skim[0].pos.z < 10.0, "eau libre, même lancé : on y tombe, puis retour sur la berge (%.0f m)" % skim[0].pos.z)
	var slow := _on_lake(3, 5.5, 2.0)
	_run(slow[0], Skier.Controls.new(), 8.0)
	check(slow[2][0] == 1 and slow[0].pos.z < 10.0, "eau profonde à petite vitesse : retour sur la berge")
	var quick := _on_lake(2, 15.0, 0.0)
	_run(quick[0], Skier.Controls.new(), 4.0)
	check(quick[0].pos.z > 45.0 and quick[2][0] == 0, "glace mince : ça passe en vitesse")
	var stay := _on_lake(2, 6.0, 0.0)
	_run(stay[0], Skier.Controls.new(), 2.5)
	c.steer = 0.0
	c.brake = 1.0
	_run(stay[0], c, 4.0)
	check(stay[2][0] == 1, "glace mince : elle cède si l'on s'arrête")


## Pur glissement géométrique, sans le skieur : 15° vers le mur sur 8 m, repoussé par les volumes durs.
## Vrai si un volume se présente assez de face pour faire tomber (perron, tas de bois, angle d'une aile) : le choc n'est plus rasant.
func _barre(s: Skier, start: Vector3, dir: Vector3, along: Vector3, reste: float) -> bool:
	var q := start
	while (q - start).dot(along) < minf(reste, 8.0):
		q += dir * 0.1
		for again in 3:
			q.y = s.ground(q.x, q.z)
			var h := s.solids.touch(q, Skier.RADIUS, Skier.HEIGHT)
			if h == null:
				break
			if h.normal.dot(dir) * 12.0 < -Tuning.HIT_FALL:
				return true
			q += h.push + h.normal * 0.02
	return false


## Vrai si un skieur tient en `p`, une fois repoussé par les volumes : entre deux tas de bois serrés, personne n'entre.
func _tient(s: Skier, p: Vector3) -> bool:
	for again in 6:
		p.y = s.ground(p.x, p.z)
		var h := s.solids.touch(p, Skier.RADIUS, Skier.HEIGHT)
		if h == null:
			return true
		p += h.push + h.normal * 0.02
	return false


## Face à de vrais bâtiments proches des pistes : on repart toujours, un choc rasant glisse, un choc
## frontal rapide fait tomber.
func _walls(w: World, s: Skier) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var tried := 0
	var pushed := 0
	var steered := 0
	var libres := 0            # façades sans rien en travers : les seules où le choc reste rasant
	var graze := 0
	var kept := 0
	var faces := 0             # façades sans objet loin devant : le choc de face est bien celui du mur
	var front := 0
	var fell := [0]
	var cause := [""]
	var count := func(why: String) -> void:
		fell[0] += 1
		cause[0] = why
	s.crashed.connect(count)
	var c := Skier.Controls.new()
	var homes := []            # chaque façade, une seule fois
	for b: Array in w.station.doc.buildings:
		homes.append_array([[b, 1.0], [b, -1.0]])
	var etroits := 0
	var stops := 0             # gares de remontée : bâties par LiftSystem, essayées par _gares
	for i in 3000:
		if tried >= 40 or homes.is_empty():
			break
		var pick: Array = homes.pop_at(rng.randi() % homes.size())
		var b: Array = pick[0]
		if w.village.push_out(Vector3(b[0], 0, b[1]), 0.0) == Vector3.ZERO:
			stops += 1
			continue
		if w.station.piste_distance(b[0], b[1]) < -20.0:
			continue
		var out := Vector3(-sin(float(b[4])), 0, cos(float(b[4]))) * float(pick[1])
		var wall := Vector3(b[0], 0, b[1]) + out * (float(b[3]) * 0.5 + Skier.RADIUS)
		var along := Vector3(-out.z, 0, out.x)
		var clear := w.station.normal_at(wall.x, wall.z).y > 0.93 and (s.water == null or int(s.water.surface_at(wall.x, wall.z).kind) == 0)
		for k in range(-8, 9):    # rien d'autre autour : ni voisin, ni arbre
			for far: float in [0.1, 3.0, 6.0, 9.0]:
				var q := wall + along * k + out * far
				clear = clear and w.village.push_out(q, Skier.RADIUS) == Vector3.ZERO or (clear and absf(k) > float(b[2]) * 0.5)
				clear = clear and w.lifts.push_out(q, Skier.RADIUS) == Vector3.ZERO
				for t: Vector3 in w.station.trees_near(q.x, q.z):
					clear = clear and Vector2(q.x - t.x, q.z - t.y).length() > t.z + 0.8
		if not clear:
			continue
		var close := wall + out * 0.1
		if not _tient(s, close):
			etroits += 1
			print("  recoin écarté (%.1f, %.1f)" % [close.x, close.z])
			continue
		tried += 1
		for turn: float in [0.0, 1.0]:
			s.place(close.x, close.z, -out)
			c.steer = turn
			c.tuck = 1.0
			var from := s.pos
			var gone := 0.0
			for f in 60 * (15 if turn == 0.0 else 12):
				if s.forward().dot(out) > 0.3:    # dos au mur : on file droit, sinon on tournerait en rond
					c.steer = 0.0
				s.step(1.0 / 60.0, c)
				gone = maxf(gone, s.pos.distance_to(from))
			if turn == 0.0:
				pushed += int(gone > 3.0)
			else:
				steered += int(gone > 3.0)
			if gone <= 3.0:
				print("  retenu au mur (%.1f, %.1f), virage %.0f : %.1f m parcourus, %.1f m/s, face au mur %.2f, pente %.2f, eau %d, au mur %s" % [close.x, close.z, turn, gone, s.speed(), -s.forward().dot(out),
						s.normal.y, int(s.water.surface_at(s.pos.x, s.pos.z).kind) if s.water else 0, w.village.push_out(s.pos, Skier.RADIUS + 0.3)])
		c.tuck = 0.0
		c.steer = 0.0
		# Rasant : 12 m/s à 15° du mur ; frontal : la même vitesse, de face.
		for angle: float in [15.0, 90.0]:
			var dir := along * cos(deg_to_rad(angle)) - out * sin(deg_to_rad(angle))
			var start := wall + out * (0.5 if angle < 20.0 else 4.0) - along * (minf(float(b[2]) * 0.4, 6.0) if angle < 20.0 else 0.0)
			if angle > 20.0:
				var devant := false        # un tonneau ou un panneau arrête avant le mur
				for pas in 16:
					var q := start - out * pas * 0.1
					devant = devant or s.solids.touch(w.station.ground(q.x, q.z), Skier.RADIUS, Skier.HEIGHT) != null
				if devant:
					continue
				faces += 1
			s.place(start.x, start.z, dir)
			s.vel = dir * 12.0
			fell[0] = 0
			if angle < 20.0:
				if _barre(s, s.pos, dir, along, float(b[2]) * 0.5 - (start - wall).dot(along)):
					continue
				libres += 1
			for f in 40:
				if angle < 20.0 and (s.pos - wall).dot(along) > float(b[2]) * 0.5:
					break                  # bout de la façade : la maison d'après serait un autre choc
				s.step(1.0 / 60.0, c)
			if angle < 20.0:
				graze += int(fell[0] == 0)
				kept += int(s.speed() > 7.0)
				if fell[0] > 0 or s.speed() <= 7.0:
					print("  rasant au mur (%.1f, %.1f) : %.1f m/s, chute « %s » à %.1f m du départ, pente le long %.2f" % [start.x, start.z, s.speed(), cause[0] if fell[0] else "", s.pos.distance_to(w.station.ground(start.x, start.z)), s.normal.dot(along)])
			else:
				front += int(fell[0] > 0)
				if fell[0] == 0:
					print("  debout après un choc de face (%.1f, %.1f) : %.1f m/s, à %.1f m du départ, %.1f m du mur, mètres en l'air %.1f" % [start.x, start.z, s.speed(), s.pos.distance_to(w.station.ground(start.x, start.z)), (s.pos - wall).dot(out), s.pos.y - s.ground(s.pos.x, s.pos.z)])
	s.crashed.disconnect(count)
	print("%s : %d murs (%d façades de gare et %d recoins trop étroits écartés), repart en poussant %d, en tournant %d ; rasant sur %d façades dégagées : sans chute %d, vitesse gardée %d ; frontal avec chute %d sur %d" % [w.station.id, tried, stops, etroits, pushed, steered, libres, graze, kept, front, faces])
	var tout := homes.is_empty()      # petite station : toutes ses façades ont été vues
	check(tried >= 5 or tout, "%s : assez de murs essayés (%d)" % [w.station.id, tried])
	check(pushed == tried and steered == tried, w.station.id + " : on repart toujours d'un mur")
	check((libres >= 5 or tout) and graze == libres and kept >= libres * 0.9, w.station.id + " : un choc rasant glisse le long du mur")
	check(front == faces and (faces >= 5 or tout), w.station.id + " : un choc frontal rapide fait tomber")


## Gares fermées : on n'y entre pas, on en repart, et l'on peut toujours embarquer et arriver.
func _gares(w: World, s: Skier) -> void:
	var c := Skier.Controls.new()
	var volumes := []
	for l: Array in w.lifts._cases.values():
		volumes.append_array(l)
	var entres := 0
	var retenus := 0
	for b: Array in volumes:
		var o := Vector3(b[0], 0, b[1])
		for k in 4:
			var d := Vector3(cos(float(b[4]) + k * PI / 2), 0, sin(float(b[4]) + k * PI / 2))
			var p := o + d * (float(b[2 + k % 2]) * 0.5 + 3.0)
			if w.village.push_out(p, 0.6) != Vector3.ZERO or w.lifts.push_out(p, 0.6) != Vector3.ZERO:
				continue
			s.place(p.x, p.z, -d)
			s.vel = -d * 8.0
			c.tuck = 1.0
			var pose := s.solids.touch(s.pos, 0.0, Skier.HEIGHT) != null      # départ déjà pris dans une dalle : rien à prouver
			for f in 60:
				s.step(1.0 / 60.0, c)
			# les volumes durs ont un bas et un haut : debout sur un seuil ou sur la neige qui l'enterre, on n'est pas dedans
			if not pose and s.solids.touch(s.pos, 0.0, Skier.HEIGHT) != null:
				entres += 1
				print("  entré dans la gare (%.0f, %.0f), côté %d : %.1v" % [p.x, p.z, k, s.pos])
			s.place(p.x - d.x * 2.3, p.z - d.z * 2.3, -d)
			var de := s.pos
			var loin := 0.0
			for f in 60 * 15:
				s.step(1.0 / 60.0, c)
				loin = maxf(loin, s.pos.distance_to(de))
			if loin <= 3.0 and s.normal.y < 0.75:     # gare accrochée à la paroi : on en part en tournant, ou l'on est ramené en lieu sûr
				var morts := [0]
				var compte := func(_r: String) -> void: morts[0] += 1
				s.died.connect(compte)
				c.steer = 1.0
				s.place(de.x, de.z, -d)
				for f in 60 * 15:
					s.step(1.0 / 60.0, c)
					loin = maxf(loin, s.pos.distance_to(de) if morts[0] == 0 else 99.0)
				c.steer = 0.0
				s.died.disconnect(compte)
			if loin <= 3.0:
				retenus += 1
				print("  retenu à la gare (%.0f, %.0f), côté %d : %.1f m, pente %.2f" % [p.x, p.z, k, loin, s.normal.y])
	var fermees := PackedStringArray()
	for l: Lift in w.lifts.lifts:
		for bout in (2 if l.kind in ["telecabine", "telepherique", "funiculaire"] else 1):
			var q := l.bottom if bout == 0 else l.top
			var libre := false
			var avant := false     # la même chose sans les murs des gares
			var voisin := ""
			for r: float in [2.0, 5.0, 8.0, 11.0, 14.0, 16.0]:
				for k in 16:
					var m := q + Vector3(cos(k * TAU / 16), 0, sin(k * TAU / 16)) * r
					var autre := l.pts[1] if bout == 0 else l.pts[-2]
					var pres := w.lifts.nearest_station(m, autre - q)   # tourné vers son câble
					if pres.is_empty() or w.village.push_out(m, 0.6) != Vector3.ZERO:
						continue
					if pres.lift != l:
						voisin = pres.lift.title()
						continue
					avant = true
					libre = libre or w.lifts.push_out(m, 0.6) == Vector3.ZERO
			if not libre:
				fermees.append("%s (%s, sans les murs %s, voisine %s)" % [l.title(), "bas" if bout == 0 else "haut", avant, voisin])
	print("%s : %d gares et cabanes pleines, %d laissées ouvertes à une piste" % [w.station.id, volumes.size(), w.lifts.traversees])
	check(entres == 0, "%s : on n'entre dans aucune gare (%d)" % [w.station.id, entres])
	check(retenus == 0, "%s : on repart de toutes les gares (%d)" % [w.station.id, retenus])
	check(fermees.is_empty(), "%s : embarquement possible partout : %s" % [w.station.id, ", ".join(fermees)])


## Trois minutes de descente libre et brouillonne : rien ne casse, jamais sous la neige.
func _station(id: String) -> void:
	var w := World.build(id)
	add_child(w)
	var s := Skier.new()
	s.setup(w.station, w.snow, w.sky)
	s.village = w.village
	s.lifts = w.lifts
	s.props = w.props
	s.water = w.get("water")
	s.solids = w.solids
	_walls(w, s)
	_gares(w, s)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var fine := true
	var under := 0.0
	var hung := 0.0
	var falls := [0]
	var top := 0.0
	var far := 0.0
	s.crashed.connect(func(_r: String) -> void: falls[0] += 1)
	var c := Skier.Controls.new()
	var began := Time.get_ticks_usec()
	var ticks := 0
	for go in 6:
		var run: Dictionary = w.activities.runs[rng.randi() % w.activities.runs.size()]
		var p: Vector2 = run.points[0]
		var n := w.station.normal_at(p.x, p.y, 8.0)
		s.place(p.x, p.y, Vector3(n.x, 0, n.z) if go % 2 == 0 else Vector3(rng.randf() - 0.5, 0, rng.randf() - 0.5))
		var fps: int = [30, 60, 144][go % 3]
		for i in fps * 30:
			if go % 2 == 0:   # tout schuss dans la ligne de pente
				var down := w.station.normal_at(s.pos.x, s.pos.z, 6.0)
				c.steer = clampf(wrapf(s.yaw - atan2(-down.x, -down.z), -PI, PI) * 2.0, -1.0, 1.0)
				c.tuck = 1.0
				c.jump_released = i % (fps * 4) == 0
			elif i % (fps / 2) == 0:
				c.steer = [0.0, 0.0, 1.0, -1.0, 0.5, -0.5][rng.randi() % 6]
				c.tuck = 1.0 if rng.randf() < 0.6 else 0.0
				c.brake = 1.0 if rng.randf() < 0.12 else 0.0
				c.jump_released = rng.randf() < 0.1
			s.step(1.0 / fps, c)
			ticks += 1
			fine = fine and s.pos.is_finite() and s.vel.is_finite() and is_finite(s.yaw) and is_finite(s.leg) and is_finite(s.sink)
			under = maxf(under, s.ground(s.pos.x, s.pos.z) - s.pos.y)
			hung = maxf(hung, s.air_time if s.airborne else 0.0)
			top = maxf(top, s.speed())
		far += s.distance
		s.distance = 0.0
	var us := float(Time.get_ticks_usec() - began) / (180.0 / Tuning.STEP)
	print("%s : 180 s libres, %.1f km, pointe %.0f km/h, saut le plus long %.1f s, %d chutes, %.0f µs par pas" % [id, far / 1000.0, top * 3.6, hung, falls[0], us])
	check(fine, id + " : aucune valeur non finie")
	check(under < 0.01, "%s : jamais sous le terrain (%.3f m)" % [id, under])
	check(top < 56.0, "%s : pointe crédible (%.0f km/h)" % [id, top * 3.6])
	w.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
