class_name Buggy
extends Node3D
## Le buggy de Michel : châssis tubulaire et gros pneus à neige. Il suit sa boucle, les quatre roues sur la neige,
## ralentit dans les courbes et s'arrête devant ceux qui sont sur son chemin. Avant vers -z.

const ALLURE := 6.5           ## m/s
const RAYON := 0.43
const ROUES: Array[Vector2] = [Vector2(-0.82, -1.08), Vector2(0.82, -1.08), Vector2(-0.82, 1.08), Vector2(0.82, 1.08)]
const SIEGE := Vector3(-0.37, 0.86, 0.34)
const VOLANT := Vector3(-0.37, 1.14, -0.16)
const TUBE := Color("2b2f36")
const GOMME := Color("23262b")

var gerants: Gerants
var boucle := PackedVector2Array()
var place := 0.0              ## m parcourus sur la boucle
var sommet := 0.0             ## place du point le plus haut
var halte := 2.5              ## s d'arrêt restantes devant la terrasse
var vite := 0.0
var braque := 0.0
var _longueurs := PackedFloat32Array([0.0])
var _roues: Array[Node3D] = []
var _corps := Node3D.new()
var _dur: Solids.Solid
var _pneus: Array[Pnj] = []
var _son := AudioStreamPlayer3D.new()
var _phare := SpotLight3D.new()


func _ready() -> void:
	for i in boucle.size():
		_longueurs.append(_longueurs[i] + boucle[i].distance_to(boucle[(i + 1) % boucle.size()]))
	var haut := -INF
	for i in boucle.size():
		var h := gerants.station.height_at(boucle[i].x, boucle[i].y)
		if h > haut:
			haut = h
			sommet = _longueurs[i]
	add_child(_corps)
	_corps.add_child(MeshKit.instance(_carrosserie()))
	var pneu := _pneu()
	for r in ROUES:
		var pivot := Node3D.new()
		pivot.position = Vector3(r.x, RAYON, r.y)
		pivot.add_child(MeshKit.instance(pneu))
		add_child(pivot)
		_roues.append(pivot)
	for i in 2:                    # les pneus marquent la neige comme deux planches étroites
		var p := Pnj.new()
		p.s.board = true
		_pneus.append(p)
	var bruit: AudioStreamOggVorbis = load("res://audio/moteur_bas_1.ogg").duplicate()
	bruit.loop = true
	_son.stream = bruit
	_son.bus = "Effets"
	_son.unit_size = 5.0
	_son.max_distance = 110.0
	_son.volume_db = -11.0
	add_child(_son)
	_phare.position = Vector3(0, 0.95, -1.8)
	_phare.rotation.x = -0.12
	_phare.spot_range = 45.0
	_phare.spot_angle = 36.0
	_phare.light_energy = 6.0
	_phare.light_color = Color(1.0, 0.95, 0.86)
	add_child(_phare)
	_poser(1.0)


func _point(d: float) -> Vector2:
	d = fposmod(d, _longueurs[-1])
	var i := clampi(_longueurs.bsearch(d, false) - 1, 0, boucle.size() - 1)
	var t := (d - _longueurs[i]) / maxf(_longueurs[i + 1] - _longueurs[i], 0.01)
	return boucle[i].lerp(boucle[(i + 1) % boucle.size()], t)


## Point à plat, `recul` mètres derrière lui, dans ses traces.
func derriere(recul: float) -> Vector3:
	var p := _point(place - recul - 1.0)
	return Vector3(p.x, 0.0, p.y)


func avancer(dt: float, gens: Array[Vector3]) -> void:
	if not _son.playing:
		_son.play()
	halte = maxf(halte - dt, 0.0)
	var f := (_point(place + 1.6) - _point(place - 1.6)).normalized()
	var loin := (_point(place + 6.0) - _point(place + 3.0)).normalized()
	var tourne := f.angle_to(loin)
	var but := 0.0 if halte > 0.0 else minf(ALLURE, sqrt(2.6 / maxf(absf(tourne) / 4.5, 0.02)))
	for g in gens:                 # il voit venir : jamais assez vite pour toucher quelqu'un sur ses traces
		for m in range(1, 15):
			if absf(g.y - position.y) < 5.0 and _point(place + m).distance_to(Vector2(g.x, g.z)) < 2.2:
				but = minf(but, sqrt(maxf(m - 3.0, 0.0) * 5.0))
				break
	vite = move_toward(vite, but, (7.0 if but < vite else 2.2) * dt)
	place += vite * dt
	if place >= _longueurs[-1]:
		place -= _longueurs[-1]
		halte = Gerants.HALTE
	braque = lerpf(braque, clampf(tourne * 1.1, -0.5, 0.5), 1.0 - exp(-6.0 * dt))
	_poser(dt)
	_son.pitch_scale = 0.72 + 0.07 * vite
	_phare.visible = gerants.foule.monde.sky.is_night()


## Les quatre roues sur la neige : elles donnent l'assiette, chacune garde un peu de débattement.
func _poser(dt: float) -> void:
	var foule := gerants.foule
	var p := _point(place)
	var f := (_point(place + 1.1) - _point(place - 1.1)).normalized()
	var d := Vector2(-f.y, f.x)
	var sols := PackedFloat32Array()
	for r in ROUES:
		var q := p + d * r.x - f * r.y
		sols.append(foule.sol(q.x, q.y))
	var av := (sols[0] + sols[1]) * 0.5
	var ar := (sols[2] + sols[3]) * 0.5
	var avant := Vector3(f.x * 2.16, av - ar, f.y * 2.16).normalized()
	var droite := Vector3(d.x * 1.64, (sols[1] + sols[3] - sols[0] - sols[2]) * 0.5, d.y * 1.64).normalized()
	var haut := droite.cross(avant).normalized()
	var b := Basis(avant.cross(haut), haut, -avant).orthonormalized()
	var mou := 1.0 if dt >= 1.0 else 1.0 - exp(-14.0 * dt)
	basis = Basis(basis.get_rotation_quaternion().slerp(b.get_rotation_quaternion(), mou))
	position = Vector3(p.x, lerpf(position.y, (av + ar) * 0.5 - 0.03, mou), p.y)
	for i in 4:
		var q := transform * Vector3(ROUES[i].x, 0, ROUES[i].y)
		_roues[i].position.y = RAYON + clampf(foule.sol(q.x, q.z) - 0.03 - q.y, -0.16, 0.16)
		_roues[i].rotation.y = -braque if i < 2 else 0.0
		if dt < 1.0:
			(_roues[i].get_child(0) as Node3D).rotate_x(-vite * dt / RAYON)
			if i > 1:
				var pneu := _pneus[i - 2]
				pneu.s.pos = q
				pneu.s.view_yaw = atan2(-f.x, -f.y)
				pneu.v = vite
				foule.sillons.marquer(pneu, q.distance_to(foule._joueur), foule.monde.snow.total, 0.05)
	_corps.position.y = sin(Time.get_ticks_msec() * 0.045) * 0.004
	if gerants.solids:
		if _dur:
			gerants.solids.retire(_dur)
		_dur = gerants.solids.add_box(p.x, p.y, 3.3, 1.95, atan2(f.y, f.x), position.y - 0.4, position.y + 1.75, "Le buggy de Michel")


func dormir() -> void:
	_son.stop()
	if _dur:
		gerants.solids.retire(_dur)
		_dur = null
	for p in _pneus:
		gerants.foule.sillons.lacher(p)


static func _pneu() -> ArrayMesh:
	var kit := MeshKit.new()
	kit.cone(Vector3(0, -0.15, 0), RAYON - 0.05, RAYON - 0.05, 0.30, 14, GOMME)
	kit.cone(Vector3(0, -0.165, 0), 0.21, 0.21, 0.33, 8, Palette.PAPER)
	kit.cone(Vector3(0, -0.18, 0), 0.07, 0.07, 0.36, 6, Palette.STEEL)
	for i in 14:                   # crampons
		var a := TAU * i / 14.0
		kit.box(Transform3D(Basis(Vector3.UP, a), Vector3(sin(a), 0, cos(a)) * (RAYON - 0.04)), Vector3(0.09, 0.30, 0.09), GOMME.darkened(0.3))
	var st := SurfaceTool.new()    # axe couché le long de x
	st.append_from(kit.mesh(true), 0, Transform3D(Basis(Vector3.BACK, PI / 2), Vector3.ZERO))
	return st.commit()


static func _carrosserie() -> ArrayMesh:
	var kit := MeshKit.new()
	var peinture := Palette.VERMILION
	var cuir := Color("3a3336")
	kit.at(Vector3(0, 0.52, 0.05), Vector3(1.12, 0.16, 2.5), TUBE)
	kit.box(Transform3D(Basis(Vector3.RIGHT, -0.16), Vector3(0, 0.78, -1.18)), Vector3(1.0, 0.30, 0.92), peinture)
	kit.at(Vector3(0, 0.60, -1.68), Vector3(0.86, 0.20, 0.14), TUBE)
	for k: float in [-1.0, 1.0]:
		kit.at(Vector3(k * 0.60, 0.66, 0.08), Vector3(0.10, 0.22, 1.35), peinture)
		kit.at(Vector3(k * 0.33, 0.80, -1.68), Vector3(0.20, 0.15, 0.08), Color("fff3cf"))
		kit.at(Vector3(k * 0.42, 0.80, 1.44), Vector3(0.18, 0.09, 0.05), Color("b3202a"))
		kit.at(Vector3(k * 0.37, 0.68, 0.36), Vector3(0.50, 0.14, 0.52), cuir)
		kit.box(Transform3D(Basis(Vector3.RIGHT, 0.20), Vector3(k * 0.37, 1.05, 0.68)), Vector3(0.48, 0.70, 0.12), cuir)
		for r in 2:                # bras de suspension et ailes
			var z := ROUES[r * 2].y
			kit.box(MeshKit.between(Vector3(k * 0.42, 0.55, z * 0.92), Vector3(k * 0.70, RAYON, z), 0.08), Vector3.ONE, Palette.STEEL)
			kit.at(Vector3(k * 0.57, 0.82, z), Vector3(0.06, 0.46, 0.62), peinture)
			var arche := [Vector2(-0.64, 0.86), Vector2(-0.34, 1.07), Vector2(0.34, 1.07), Vector2(0.64, 0.86)]
			for i in 3:
				var a: Vector2 = arche[i]
				var b: Vector2 = arche[i + 1]
				kit.box(Transform3D(Basis(Vector3.RIGHT, atan2(a.y - b.y, b.x - a.x)), Vector3(k * 0.80, (a.y + b.y) * 0.5, z + (a.x + b.x) * 0.5)),
						Vector3(0.52, 0.05, a.distance_to(b) + 0.03), peinture)
		var toit := Vector3(k * 0.50, 1.86, -0.18)
		var fond := Vector3(k * 0.50, 1.84, 0.86)
		for barre: Array in [[Vector3(k * 0.58, 0.72, -0.72), toit], [toit, fond], [fond, Vector3(k * 0.56, 0.70, 1.38)],
				[Vector3(k * 0.60, 1.12, -0.56), Vector3(k * 0.56, 1.12, 1.12)]]:
			kit.box(MeshKit.between(barre[0], barre[1], 0.065), Vector3.ONE, TUBE)
	for q: Vector3 in [Vector3(0, 1.86, -0.18), Vector3(0, 1.84, 0.86)]:
		kit.at(q, Vector3(1.06, 0.065, 0.065), TUBE)
	kit.at(Vector3(0, 1.91, 0.34), Vector3(1.04, 0.05, 1.02), peinture)
	kit.at(Vector3(0, 0.86, 1.16), Vector3(0.94, 0.38, 0.52), TUBE)
	kit.at(Vector3(0, 1.09, 1.14), Vector3(0.72, 0.08, 0.40), Palette.WOOD_NEW)
	var axe := Basis(Vector3.RIGHT, 1.05)
	for i in 8:                    # volant
		var a := axe * Vector3(cos(TAU * i / 8.0), 0, sin(TAU * i / 8.0)) * 0.18
		var b := axe * Vector3(cos(TAU * (i + 1) / 8.0), 0, sin(TAU * (i + 1) / 8.0)) * 0.18
		kit.box(MeshKit.between(VOLANT + a, VOLANT + b, 0.035), Vector3.ONE, GOMME)
	kit.box(MeshKit.between(VOLANT, VOLANT + Vector3(0, -0.22, -0.34), 0.045), Vector3.ONE, TUBE)
	return kit.mesh(true)
