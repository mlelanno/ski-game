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


# ---------------------------------------------------------------- modèle

## Facette aux normales lissées, tournée vers le côté de ses normales.
static func _lisse(kit: MeshKit, p: Array[Vector3], n: Array[Vector3], teinte: Color) -> void:
	var tri := [0, 1, 2] if (p[2] - p[0]).cross(p[1] - p[0]).dot(n[0] + n[1] + n[2]) > 0.0 else [0, 2, 1]
	for i: int in tri:
		kit.verts.append(p[i])
		kit.norms.append(n[i].normalized())
		kit.cols.append(teinte)


## Peau tendue sur des rangs de points, normales comprises.
static func _peau(kit: MeshKit, rangs: Array, normales: Array, teinte: Color) -> void:
	for i in rangs.size() - 1:
		for j in (rangs[i] as PackedVector3Array).size() - 1:
			var p: Array[Vector3] = [rangs[i][j], rangs[i + 1][j], rangs[i + 1][j + 1], rangs[i][j + 1]]
			var n: Array[Vector3] = [normales[i][j], normales[i + 1][j], normales[i + 1][j + 1], normales[i][j + 1]]
			_lisse(kit, [p[0], p[1], p[2]], [n[0], n[1], n[2]], teinte)
			_lisse(kit, [p[0], p[2], p[3]], [n[0], n[2], n[3]], teinte)


## Tube rond le long d'un chemin, dont les coudes sont cintrés sur `coude` mètres.
static func _tube(kit: MeshKit, points: Array[Vector3], rayon: float, teinte: Color, coude := 0.0, cotes := 7) -> void:
	var chemin: Array[Vector3] = [points[0]]
	for i in range(1, points.size() - 1):
		if coude <= 0.0:
			chemin.append(points[i])
			continue
		var a := points[i].move_toward(points[i - 1], minf(coude, points[i].distance_to(points[i - 1]) * 0.45))
		var b := points[i].move_toward(points[i + 1], minf(coude, points[i].distance_to(points[i + 1]) * 0.45))
		for k in 5:
			chemin.append(a.lerp(points[i], k / 4.0).lerp(points[i].lerp(b, k / 4.0), k / 4.0))
	chemin.append(points[-1])
	var rangs := []
	var normales := []
	var x := Vector3.ZERO
	for i in chemin.size():
		var d := (chemin[mini(i + 1, chemin.size() - 1)] - chemin[maxi(i - 1, 0)]).normalized()
		x = (x - d * x.dot(d)).normalized() if x != Vector3.ZERO else d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		var rang := PackedVector3Array()
		var sens := PackedVector3Array()
		for j in cotes + 1:
			var n := x.rotated(d, TAU * j / cotes)
			sens.append(n)
			rang.append(chemin[i] + n * rayon)
		rangs.append(rang)
		normales.append(sens)
	_peau(kit, rangs, normales, teinte)


## Pièce tournée autour de l'axe y de `xf` ; `profil` : (rayon, hauteur), du bas vers le haut.
static func _tournee(kit: MeshKit, xf: Transform3D, profil: Array[Vector2], n: int, teinte: Color) -> void:
	for k in profil.size() - 1:
		var pente := (profil[k + 1] - profil[k]).normalized()
		var rangs := [PackedVector3Array(), PackedVector3Array()]
		var normales := [PackedVector3Array(), PackedVector3Array()]
		for i in 2:
			for j in n + 1:
				var u := Vector3(cos(TAU * j / n), 0, sin(TAU * j / n))
				rangs[i].append(xf * (u * profil[k + i].x + Vector3.UP * profil[k + i].y))
				normales[i].append(xf.basis * (u * pente.y - Vector3.UP * pente.x))
		_peau(kit, rangs, normales, teinte)


## Volume aux angles arrondis, tendu le long de z ; `coupes` : [z, milieu y, demi-largeur, demi-hauteur].
static func _galbe(kit: MeshKit, xf: Transform3D, coupes: Array, teinte: Color) -> void:
	const N := 20
	var rangs := []
	for c: Array in coupes:
		var rang := PackedVector3Array()
		for j in N + 1:
			var a := TAU * j / N
			rang.append(Vector3(signf(cos(a)) * pow(absf(cos(a)), 0.45) * c[2], c[1] + signf(sin(a)) * pow(absf(sin(a)), 0.45) * c[3], c[0]))
		rangs.append(rang)
	var normales := []
	for i in rangs.size():
		var sens := PackedVector3Array()
		for j in N + 1:
			var au_tour: Vector3 = rangs[i][(j + 1) % N] - rangs[i][(j + N - 1) % N]
			var au_long: Vector3 = rangs[mini(i + 1, rangs.size() - 1)][j] - rangs[maxi(i - 1, 0)][j]
			sens.append(xf.basis * au_tour.cross(au_long))
		normales.append(sens)
	for bout: int in [0, rangs.size() - 1]:
		var fond := (xf.basis * Vector3(0, 0, -1.0 if bout == 0 else 1.0)).normalized()
		var milieu := Vector3(0, coupes[bout][1], coupes[bout][0])
		for j in N:
			_lisse(kit, [xf * milieu, xf * (rangs[bout][j] as Vector3), xf * (rangs[bout][j + 1] as Vector3)], [fond, fond, fond], teinte)
	for i in rangs.size():
		rangs[i] = xf * (rangs[i] as PackedVector3Array)
	_peau(kit, rangs, normales, teinte)


## Aile ronde autour d'une roue : bord extérieur roulé vers le bas, dessous sombre.
static func _aile(kit: MeshKit, cote: float, z: float) -> void:
	const COUPE: Array[Vector2] = [Vector2(0.50, 0.55), Vector2(0.56, 0.585), Vector2(0.70, 0.60), Vector2(0.88, 0.595), Vector2(0.96, 0.57), Vector2(0.99, 0.52)]
	for face in 2:
		var rangs := []
		var normales := []
		for i in 15:
			var a := lerpf(0.50, PI - 0.50, i / 14.0)
			var u := Vector3(0, sin(a), cos(a))
			var rang := PackedVector3Array()
			var sens := PackedVector3Array()
			for j in COUPE.size():
				var t := COUPE[mini(j + 1, COUPE.size() - 1)] - COUPE[maxi(j - 1, 0)]
				rang.append(Vector3(cote * COUPE[j].x, 0.47, z) + u * (COUPE[j].y - 0.022 * face))
				sens.append((Vector3(-cote * t.y, 0, 0) + u * t.x) * (1.0 - 2.0 * face))
			rangs.append(rang)
			normales.append(sens)
		_peau(kit, rangs, normales, TUBE if face else Palette.VERMILION)


static func _pneu() -> ArrayMesh:
	var kit := MeshKit.new()
	var alu := Palette.STEEL.lerp(Palette.PAPER, 0.55)
	var fond := Palette.STEEL.darkened(0.45)
	_tournee(kit, Transform3D.IDENTITY, [Vector2(0.24, -0.15), Vector2(0.33, -0.165), Vector2(0.385, -0.14), Vector2(0.405, -0.08), Vector2(0.405, 0.08),
			Vector2(0.385, 0.14), Vector2(0.33, 0.165), Vector2(0.24, 0.15)], 24, GOMME)
	for i in 18:                   # crampons en chevrons, décalés d'un flanc à l'autre
		for s: float in [-1.0, 1.0]:
			var a := TAU * (i + s * 0.25) / 18.0
			kit.box(Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.BACK, s * 0.32), Vector3(sin(a), 0, cos(a)) * (RAYON - 0.025) + Vector3(0, s * 0.082, 0)),
					Vector3(0.075, 0.135, 0.05), GOMME.darkened(0.25))
	for s: float in [-1.0, 1.0]:   # jante à cinq branches, des deux côtés
		var xf := Transform3D(Basis(Vector3.RIGHT, 0.0 if s > 0.0 else PI), Vector3.ZERO)
		_tournee(kit, xf, [Vector2(0.262, 0.135), Vector2(0.262, 0.158), Vector2(0.235, 0.158), Vector2(0.215, 0.08)], 24, alu)
		_tournee(kit, xf, [Vector2(0.218, 0.08), Vector2(0.001, 0.08)], 16, fond)
		_tournee(kit, xf, [Vector2(0.066, 0.08), Vector2(0.066, 0.15), Vector2(0.050, 0.165), Vector2(0.001, 0.165)], 10, alu)
		for i in 5:
			var a := TAU * i / 5.0
			var u := Vector3(cos(a), 0, sin(a))
			kit.box(xf * Transform3D(Basis(u, Vector3.UP, u.cross(Vector3.UP)) * Basis(Vector3.BACK, 0.10), u * 0.145 + Vector3(0, 0.122, 0)), Vector3(0.19, 0.035, 0.062), alu)
			_tournee(kit, xf.translated_local(u.rotated(Vector3.UP, PI / 5.0) * 0.040), [Vector2(0.009, 0.160), Vector2(0.009, 0.174), Vector2(0.001, 0.174)], 5, fond)
	var st := SurfaceTool.new()    # axe couché le long de x
	st.append_from(kit.mesh(true), 0, Transform3D(Basis(Vector3.BACK, PI / 2), Vector3.ZERO))
	return st.commit()


static func _carrosserie() -> ArrayMesh:
	var kit := MeshKit.new()
	var peinture := Palette.VERMILION
	var cuir := Color("3a3336")
	var alu := Palette.STEEL.lerp(Palette.PAPER, 0.55)
	var droit := Transform3D.IDENTITY
	kit.at(Vector3(0, 0.50, 0.05), Vector3(1.04, 0.12, 2.5), TUBE)
	# capot plongeant et tableau de bord
	_galbe(kit, droit, [[-1.70, 0.735, 0.40, 0.135], [-1.66, 0.745, 0.43, 0.165], [-1.40, 0.775, 0.455, 0.20], [-1.05, 0.80, 0.48, 0.235],
			[-0.72, 0.82, 0.505, 0.26], [-0.62, 0.82, 0.50, 0.25]], peinture)
	_galbe(kit, droit, [[-0.64, 0.86, 0.49, 0.23], [-0.50, 0.90, 0.47, 0.18], [-0.44, 0.90, 0.44, 0.14]], TUBE)
	# calandre : fond sombre, cadre et lames claires
	_galbe(kit, droit, [[-1.722, 0.735, 0.165, 0.098], [-1.69, 0.735, 0.165, 0.098]], TUBE)
	for i in 5:
		kit.at(Vector3((i - 2) * 0.058, 0.735, -1.728), Vector3(0.018, 0.155, 0.022), alu)
	_tube(kit, [Vector3(0, 0.836, -1.722), Vector3(0.17, 0.836, -1.722), Vector3(0.17, 0.634, -1.722), Vector3(-0.17, 0.634, -1.722),
			Vector3(-0.17, 0.836, -1.722), Vector3(0, 0.836, -1.722)], 0.013, alu, 0.05, 5)
	# arceau de pare-chocs et sabot
	_tube(kit, [Vector3(-0.40, 0.52, -1.35), Vector3(-0.44, 0.55, -1.86), Vector3(0.44, 0.55, -1.86), Vector3(0.40, 0.52, -1.35)], 0.032, TUBE, 0.16)
	_tube(kit, [Vector3(-0.24, 0.55, -1.86), Vector3(-0.22, 0.70, -1.84), Vector3(0.22, 0.70, -1.84), Vector3(0.24, 0.55, -1.86)], 0.022, TUBE, 0.07)
	kit.box(Transform3D(Basis(Vector3.RIGHT, 0.5), Vector3(0, 0.50, -1.62)), Vector3(0.62, 0.02, 0.36), alu)
	for k: float in [-1.0, 1.0]:
		var phare := Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(k * 0.292, 0.775, -1.63))
		_tournee(kit, phare, [Vector2(0.085, 0.0), Vector2(0.108, 0.05), Vector2(0.112, 0.105), Vector2(0.092, 0.118)], 18, Palette.STEEL)
		_tournee(kit, phare, [Vector2(0.093, 0.110), Vector2(0.070, 0.128), Vector2(0.036, 0.139), Vector2(0.001, 0.142)], 18, Color("fff3cf"))
		var feu := Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(k * 0.36, 0.80, 1.38))
		_tournee(kit, feu, [Vector2(0.060, 0.0), Vector2(0.060, 0.05), Vector2(0.001, 0.062)], 12, Color("b3202a"))
		# bas de caisse
		_galbe(kit, droit.translated(Vector3(k * 0.55, 0, 0)), [[-0.66, 0.66, 0.055, 0.12], [-0.50, 0.65, 0.075, 0.13], [0.45, 0.65, 0.075, 0.13], [0.62, 0.67, 0.055, 0.12]], peinture)
		# baquet : assise, puis dossier et appui-tête
		_galbe(kit, droit.translated(Vector3(k * 0.37, 0, 0)), [[0.08, 0.68, 0.22, 0.06], [0.14, 0.69, 0.245, 0.08], [0.56, 0.68, 0.24, 0.075], [0.62, 0.68, 0.22, 0.06]], cuir)
		var dos := Transform3D(Basis(Vector3.RIGHT, -PI / 2 + 0.20), Vector3(k * 0.37, 0.72, 0.62))
		_galbe(kit, dos, [[0.0, 0.0, 0.23, 0.05], [0.08, 0.0, 0.245, 0.07], [0.52, 0.0, 0.225, 0.065], [0.62, 0.0, 0.17, 0.055], [0.66, 0.0, 0.13, 0.05],
				[0.82, 0.0, 0.12, 0.045], [0.86, 0.0, 0.09, 0.03]], cuir)
		for r in 2:
			var z := ROUES[r * 2].y
			_aile(kit, k, z)
			for d: float in [-0.17, 0.17]:      # triangle de suspension
				_tube(kit, [Vector3(k * 0.40, 0.52, z * 0.93 + d), Vector3(k * 0.72, RAYON - 0.04, z)], 0.024, Palette.STEEL)
			_amortisseur(kit, Vector3(k * 0.44, 0.94, z * (0.93 if r == 0 else 0.86)), Vector3(k * 0.64, 0.46, z))
		# arceau : un seul tube cintré par côté, du plancher au plancher
		_tube(kit, [Vector3(k * 0.54, 0.62, -0.74), Vector3(k * 0.50, 1.12, -0.58), Vector3(k * 0.46, 1.86, -0.18), Vector3(k * 0.46, 1.85, 0.84),
				Vector3(k * 0.50, 0.66, 1.34)], 0.034, TUBE, 0.17)
		_tube(kit, [Vector3(k * 0.51, 1.06, -0.60), Vector3(k * 0.60, 0.98, -0.20), Vector3(k * 0.60, 0.98, 0.62), Vector3(k * 0.49, 1.10, 1.14)], 0.026, TUBE, 0.12)
		_tube(kit, [Vector3(k * 0.46, 1.70, 0.88), Vector3(-k * 0.47, 1.10, 1.14)], 0.022, TUBE)
	for q: Vector3 in [Vector3(0.46, 1.85, -0.12), Vector3(0.46, 1.845, 0.78), Vector3(0.505, 1.10, -0.585), Vector3(0.485, 1.10, 1.15)]:
		_tube(kit, [Vector3(-q.x, q.y, q.z), q], 0.030, TUBE)
	_galbe(kit, droit, [[-0.20, 1.895, 0.44, 0.014], [-0.10, 1.905, 0.48, 0.024], [0.74, 1.905, 0.48, 0.024], [0.84, 1.895, 0.44, 0.014]], peinture)
	# moteur, échappement et caisse de bois
	_galbe(kit, droit, [[0.86, 0.80, 0.40, 0.18], [0.94, 0.82, 0.44, 0.22], [1.32, 0.80, 0.44, 0.20], [1.40, 0.78, 0.40, 0.16]], TUBE)
	_tube(kit, [Vector3(0.18, 0.72, 1.36), Vector3(0.18, 0.72, 1.52), Vector3(0.18, 0.92, 1.56)], 0.034, alu, 0.08)
	for i in 3:
		kit.at(Vector3(0, 1.06 + i * 0.075, 1.12), Vector3(0.66, 0.062, 0.40), Palette.WOOD_NEW.darkened(0.08 * (i % 2)))
	# volant à trois branches
	var axe := Basis(Vector3.RIGHT, 1.05)
	var cercle: Array[Vector3] = []
	for i in 17:
		cercle.append(VOLANT + axe * Vector3(cos(TAU * i / 16.0), 0, sin(TAU * i / 16.0)) * 0.18)
	_tube(kit, cercle, 0.017, GOMME, 0.0, 6)
	for a: float in [0.5, 2.64, 4.71]:
		_tube(kit, [VOLANT, VOLANT + axe * Vector3(cos(a), 0, sin(a)) * 0.175], 0.012, alu, 0.0, 5)
	_tube(kit, [VOLANT, VOLANT + Vector3(0, -0.20, -0.32)], 0.024, TUBE)
	return kit.mesh(true)


## Combiné ressort et tige, du châssis au moyeu.
static func _amortisseur(kit: MeshKit, haut: Vector3, bas: Vector3) -> void:
	_tube(kit, [haut, bas], 0.018, Palette.PAPER, 0.0, 6)
	_tube(kit, [haut, haut.lerp(bas, 0.45)], 0.030, TUBE, 0.0, 7)
	var d := (bas - haut).normalized()
	var x := d.cross(Vector3.BACK).normalized()
	var spires: Array[Vector3] = []
	for i in 37:
		spires.append(haut.lerp(bas, 0.12 + 0.72 * i / 36.0) + x.rotated(d, TAU * i / 8.0) * 0.046)
	_tube(kit, spires, 0.0095, Palette.YELLOW, 0.0, 4)
