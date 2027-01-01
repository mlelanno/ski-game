class_name Avalanche
extends Node3D
## Risque du jour, plaque, coulée, dépôt, skieur emporté. Rien ne tourne et rien n'est affiché au repos.
## Sources des seuils : docs/credits/v31_avalanche.md. Le risque est une estimation du jeu, pas un bulletin.

signal annonce(titre: String, texte: String, couleur: Color)
signal enseveli
signal finie(depot: Array[Vector2], enseveli: bool)

const NOMS := [            # contexte : risque
	"", "Faible", "Limité", "Marqué", "Fort", "Très fort",
]
const COULEURS := [Color.WHITE, Color("ccff66"), Color("ffff00"), Color("ff9900"), Color("ff0000"), Color("7a0000")]
const VERSANTS := ["nord", "nord-est", "est", "sud-est", "sud", "sud-ouest", "ouest", "nord-ouest"]
const NEIGE := preload("res://shaders/avalanche_neige.gdshader")
const PLAQUE := preload("res://shaders/avalanche_plaque.gdshader")
const NUAGE := preload("res://shaders/avalanche_nuage.gdshader")
const POUDRE := preload("res://textures/nuage.webp")
const G := 9.81
const CASE := 4.5              ## côté moyen d'un morceau de plaque (m)
const RANGS := [8.0, 7.0, 6.0, 5.0, 4.4, 4.0, 3.6, 3.3, 3.0, 2.8]   ## morceaux de plus en plus petits vers le bas (m)
const TRANCHE := 2000          ## préparation : microsecondes par image au plus
const ROCHER := 0.755           ## plus raide, le rocher affleure dans le jeu : pas de plaque
const FISSURE := 20.0          ## propagation de la rupture (m/s)
const MU := 0.30               ## frottement sec d'une petite avalanche (modèle de Voellmy)
const XI := 1500.0             ## frottement turbulent (m/s²)
const XI_FORET := 400.0
const BLOCS := 7               ## blocs par paquet de neige
const VOILES := 2              ## voiles de poudre par paquet
const CHANCE := [0.0, 0.0, 0.003, 0.015, 0.05, 0.10]   ## réglage de jeu : par tranche de 10 m en pente exposée
const REPOS := 240.0           ## secondes entre deux déclenchements
const ENSEVELI := 0.47         ## part d'ensevelis sans sac gonflé, puis avec (étude citée)
const ENSEVELI_SAC := 0.20

var station: StationData
var sky: SkyCycle
var snow: SnowField
var hasard := RandomNumberGenerator.new()
var active := false
var emporte := false
var sac := false               ## ballons gonflés
var depot: Array[Vector2] = [] ## paquets arrêtés
var chemin := 0.0              ## distance parcourue avec le skieur
var tirage := -1.0             ## les tests imposent le sort du skieur

# Un paquet de neige par case de la plaque.
var _p := PackedVector2Array()
var _v := PackedVector2Array()
var _n := PackedVector3Array()
var _y := PackedFloat32Array()
var _relief := PackedFloat32Array()
var _attente := PackedFloat32Array()
var _fait := PackedFloat32Array()    ## chemin parcouru
var _etat := PackedByteArray()       ## 0 attend, 1 coule, 2 arrêté
var _decalage := PackedVector3Array()   ## blocs : écart au paquet en x et z, taille en y
var _vp := PackedVector3Array()      ## voiles : position, vitesse, (âge, force, hasard)
var _vv := PackedVector3Array()
var _ve := PackedVector3Array()
var _blocs: MultiMeshInstance3D
var _plaques: MeshInstance3D
var _etats: ImageTexture       ## lu par les plaques : position et chemin, puis normale
var _voiles: MultiMeshInstance3D
var _cassure: MeshInstance3D
var _tas: MeshInstance3D
var _mottes: MultiMeshInstance3D
var _ballons: Node3D
var _epais := {}               ## Vector2i(2 m) -> épaisseur du dépôt
var _trou := {}                ## épaisseurs avant la pelle
var _e := 0.5                  ## épaisseur de la plaque (m)
var _t := 0.0
var _prepare := false          ## le dépôt se construit, réparti sur quelques images
var _depose := -1.0
var _pris := 0.0
var _dehors := false
var _enseveli := false
var _relache := false          ## une coulée ne reprend pas deux fois le même skieur
var _gronde := 0.0
var _calme := 0.0
var _avis := 0.0
var _avant := Vector3.INF
var _sac_reste := 0.0
var _image := 0
var _pret := false             ## la plaque est découpée, elle peut partir
var _tour := 0                 ## une préparation périmée s'arrête d'elle-même
var _debut := 0
var _pelletee := 0
var tranche := 0               ## la plus longue tranche de préparation (µs), pour les tests


func setup(data: StationData, cycle: SkyCycle) -> void:
	station = data
	sky = cycle
	hasard.randomize()


# ---------------------------------------------------------------- le risque

## Indice continu pour une pente de normale `n` à la hauteur `y` ; la partie entière donne le degré.
func indice(n: Vector3, y: float) -> float:
	if snow == null:
		return 1.0
	var froid := sky.temperature_at(y)
	var defavorable := 0.5 * smoothstep(6.0, 13.0, sky.mean_wind().length()) + 0.5 * smoothstep(-4.0, -10.0, froid)
	var critique := lerpf(0.40, 0.15, defavorable)          # quantité critique de neige fraîche : 30-50 cm à 10-20 cm
	var fraiche := snow.loose * 0.5 + maxf(Vector2(n.x, n.z).dot(snow.drift), 0.0)
	var redoux := smoothstep(0.0, 5.0, froid) * (0.6 + clampf(snow.melt.dot(n), 0.0, 1.0))
	return clampf(1.2 + 1.8 * fraiche / critique + 1.2 * redoux, 1.0, 5.4)


func degre(n: Vector3, y: float) -> int:
	return clampi(floori(indice(n, y)), 1, 5)


## {degre, versants} : le versant le plus exposé donne le degré du jour, sur une pente de 38 degrés.
func du_jour() -> Dictionary:
	var y := station.height_at(float(station.doc.spawn[0]), float(station.doc.spawn[1])) + 300.0
	var haut := 1
	var tous: Array[int] = []
	for i in 8:
		var a := i * PI / 4.0            # 0 = nord (-z), puis vers l'est (+x)
		tous.append(degre(Vector3(sin(a) * 0.616, 0.788, -cos(a) * 0.616), y))
		haut = maxi(haut, tous[i])
	var ou: Array[String] = []
	for i in 8:
		if tous[i] == haut:
			ou.append(VERSANTS[i])
	return {"degre": haut, "versants": ou}


## Pente réelle en degrés : le relief du jeu peut être un peu relevé.
func pente(n: Vector3) -> float:
	return rad_to_deg(atan(Vector2(n.x, n.z).length() / maxf(n.y, 0.05) / float(station.doc.get("exaggeration", 1.0))))


static func versant(n: Vector3) -> String:
	return VERSANTS[posmod(roundi(atan2(n.x, -n.z) / (PI / 4.0)), 8)]


## Neige qui peut partir : hors piste, sans forêt, ni lac, ni bâtiment.
func libre(q: Vector2, marge := 12.0) -> bool:
	if not station.inside(q.x, q.y, 40.0) or station.piste_distance(q.x, q.y) > -marge:
		return false
	return station.forest_at(q.x, q.y) < 0.35 and not station.is_water(q.x, q.y) and not _bati(q)


func _bati(q: Vector2) -> bool:
	return snow != null and float(snow._masks(q.x, q.y).built) > 0.2


## La coulée de cette pente resterait-elle loin des pistes et des maisons ?
func descente_sure(q: Vector2) -> bool:
	var v := 1.0
	for i in 200:
		var n := station.normal_at(q.x, q.y, 6.0)
		var d := Vector2(n.x, n.z)
		v += (G * n.y * (d.length() - MU * n.y) - G * v * v / XI) * 5.0 / maxf(v, 2.0)
		if v < 1.0:
			return i > 5
		d = d.normalized()
		q += d * 5.0
		var c := Vector2(-d.y, d.x)
		for w: float in [-32.0, -16.0, 0.0, 16.0, 32.0]:
			var r := q + c * w
			if not station.inside(r.x, r.y, 60.0) or station.piste_distance(r.x, r.y) > -6.0 or _bati(r):
				return false
	return true


# ---------------------------------------------------------------- à chaque image

func update(delta: float, s: Skier, monte: bool) -> void:
	if snow == null:
		snow = s.snow as SnowField
		if snow == null:
			return
		snow.depot = epaisseur
	_calme = maxf(_calme - delta, 0.0)
	_avis = maxf(_avis - delta, 0.0)
	if active:
		_avance(delta, s, monte)
	elif not monte:
		_surveille(s)
	if sac:
		_porte(delta, s)


func _surveille(s: Skier) -> void:
	if _avant == Vector3.INF or _avant.distance_squared_to(s.pos) > 1600.0:
		_avant = s.pos
		return
	if _avant.distance_squared_to(s.pos) < 100.0:
		return
	_avant = s.pos
	if not bool(Save.settings.get("avalanches", true)) or s.airborne or s.fall_timer > 0.0 or s.death_time >= 0.0:
		return
	var q := Vector2(s.pos.x, s.pos.z)
	if not libre(q, 8.0):
		return
	var n := station.normal_at(q.x, q.y, 8.0)
	var raide := pente(n)
	if raide < 30.0 or raide > 50.0 or n.y < ROCHER:
		return
	var d := degre(n, s.pos.y)
	if d >= 3 and _avis <= 0.0:
		_avis = 180.0
		annonce.emit(Langue.t("Pente à %d°, versant %s", [roundi(raide), Langue.t(versant(n))]), Langue.t("Risque %d, %s. Estimation du jeu.", [d, Langue.bas(NOMS[d], "risque")]), UiKit.ACCENT)
	var part := float(CHANCE[d]) * (1.0 if raide <= 45.0 else 0.5)
	if _calme <= 0.0 and hasard.randf() < part and libre(q) and descente_sure(q):
		declenche(q, d)


# ---------------------------------------------------------------- départ

## Plaque autour de `q`, cassure en amont. Faux si la pente ne s'y prête pas.
func declenche(q: Vector2, d := 3) -> bool:
	var n := station.normal_at(q.x, q.y, 12.0)
	var bas := Vector2(n.x, n.z).normalized()
	var cote := Vector2(-bas.y, bas.x)
	if not libre(q) or bas.length() < 0.5:
		return false
	_nettoie()
	_e = [0.4, 0.4, 0.4, 0.5, 0.7, 0.9][d]
	var large: int = [0, 9, 9, 11, 13, 15][d]
	var largeur := large * CASE
	var phase := hasard.randf() * TAU
	var o := q + cote * hasard.randf_range(-9.0, 9.0)
	var germes := PackedVector2Array()      # (travers, aval) ; ceux qui ne partent pas bornent les autres
	var rang := PackedInt32Array()
	var tailles := PackedFloat32Array()
	var loin := 0.0
	for j in RANGS.size() + 1:
		var h: float = RANGS[mini(j, RANGS.size() - 1)]
		var u := -largeur * 0.5 + h * hasard.randf_range(0.1, 0.7)
		while u < largeur * 0.5:
			var g := Vector2(u, lisiere(u, largeur, phase) + loin + h * hasard.randf_range(0.2, 0.85))
			u += h * hasard.randf_range(0.65, 1.65)
			var c := o + cote * g.x + bas * g.y
			var m := station.normal_at(c.x, c.y, 4.0)
			germes.append(g)
			tailles.append(h)
			if j == RANGS.size() or m.y < ROCHER or pente(m) < 25.0 or not libre(c):
				rang.append(-1)
				continue
			rang.append(_p.size())
			_p.append(c)
			_n.append(m)
			_y.append(station.height_at(c.x, c.y))
			_attente.append(0.5 + c.distance_to(q) / FISSURE + maxf(7.0 - j, 0.0) * 0.05)
		loin += h
	var dessous := 0
	for c in _p:
		dessous += int(c.distance_to(q) < 8.0)
	if _p.size() < germes.size() * 0.55 or dessous < 3:          # une plaque d'un seul tenant, sous les skis
		_nettoie()
		return false
	_relief.resize(_p.size())
	_v.resize(_p.size())
	_fait.resize(_p.size())
	_etat.resize(_p.size())
	_v.fill(Vector2.ZERO)
	_fait.fill(0.0)
	_etat.fill(0)
	active = true
	_monte([germes, rang, tailles, cote, bas, largeur, phase, hasard.randi()], o)
	_t = 0.0
	_calme = REPOS
	_dehors = false
	_relache = false
	Sfx.play("ice", 1.0, 0.45)
	Sfx.play("wall", 0.8, 0.5)
	return true


static func _matiere(monte := 1.0, grain := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = NEIGE
	m.set_shader_parameter("monte", monte)
	m.set_shader_parameter("grain", grain)
	return m


## Une image de pause dès que la tranche est consommée.
func _suite() -> void:
	tranche = maxi(tranche, Time.get_ticks_usec() - _debut)
	await get_tree().process_frame
	_debut = Time.get_ticks_usec()


func _plein_temps() -> bool:
	return Time.get_ticks_usec() - _debut > TRANCHE


## Ligne de cassure sinueuse : aval (négatif, en amont du skieur) pour une position en travers.
static func lisiere(u: float, largeur: float, phase: float) -> float:
	var h := 15.0 + 3.0 * sin(u * 0.13 + phase) + 1.6 * sin(u * 0.37 + phase * 2.1) + 0.7 * sin(u * 0.95 + phase * 3.7)
	return 10.0 * pow(absf(2.0 * u / largeur), 3.0) - h


static func _flanc(w: float, largeur: float, phase: float) -> float:
	return largeur * 0.5 + 1.1 * sin(w * 0.33 + phase) + 0.5 * sin(w * 0.9 + phase * 2.0)


## Garde le côté de la droite passant par m où (p - m).d est négatif.
static func _coupe(poly: PackedVector2Array, m: Vector2, d: Vector2) -> PackedVector2Array:
	var r := PackedVector2Array()
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var x := (a - m).dot(d)
		var y := (b - m).dot(d)
		if x <= 0.0:
			r.append(a)
		if (x < 0.0 and y > 0.0) or (x > 0.0 and y < 0.0):
			r.append(a.lerp(b, x / (x - y)))
	return r


static func _aire(poly: PackedVector2Array) -> float:
	var s := 0.0
	for i in poly.size():
		s += poly[i].cross(poly[(i + 1) % poly.size()])
	return s * 0.5


## Découpe la plaque hors du fil principal : un morceau par germe, lui-même fêlé en éclats.
## Du jeu, seul le relief est lu. CUSTOM0 : centre de l'éclat, hasard, numéro du morceau ; UV.x : écart du relief au plan.
static func _decoupe(germes: PackedVector2Array, rang: PackedInt32Array, tailles: PackedFloat32Array, cote: Vector2, bas: Vector2, largeur: float, phase: float, graine: int, sol: Callable) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = graine
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var cs := PackedColorArray()
	var ds := PackedFloat32Array()
	var us := PackedVector2Array()
	for i in germes.size():
		if rang[i] < 0:
			continue
		var g := germes[i]
		var h := tailles[i]
		var cadre := h * 1.3
		var poly := PackedVector2Array([g + Vector2(-cadre, -cadre), g + Vector2(cadre, -cadre), g + Vector2(cadre, cadre), g + Vector2(-cadre, cadre)])
		for j in germes.size():
			if j != i and germes[j].distance_squared_to(g) < 8.0 * cadre * cadre:
				poly = _coupe(poly, (g + germes[j]) * 0.5, germes[j] - g)
		if poly.size() < 3:
			continue
		var eclats := PackedVector2Array()
		for k in clampi(roundi(absf(_aire(poly)) / 6.0), 1, 7):
			eclats.append(g + Vector2.from_angle(r.randf() * TAU) * h * 0.5 * sqrt(r.randf()))
		for k in eclats.size():
			var part := poly
			for l in eclats.size():
				if l != k:
					part = _coupe(part, (eclats[k] + eclats[l]) * 0.5, eclats[l] - eclats[k])
			if part.size() < 3:
				continue
			# Bords cassés : la même ondulation pour deux voisins, donc aucun trou avant la rupture.
			var tour := PackedVector2Array()
			for a in part.size():
				var p := part[a]
				var q := part[(a + 1) % part.size()]
				var pas := maxi(ceili(p.distance_to(q) / 1.1), 1)
				for f in pas:
					var x := p.lerp(q, float(f) / pas)
					x += Vector2(sin(x.y * 9.7 + x.x * 6.1) + sin(x.y * 2.9), sin(x.x * 11.3 - x.y * 5.3) + sin(x.x * 2.3)) * 0.17
					x.y = maxf(x.y, lisiere(x.x, largeur, phase))
					var bord := _flanc(x.y, largeur, phase)
					x.x = clampf(x.x, -bord, bord)
					tour.append(cote * (x.x - g.x) + bas * (x.y - g.y))
			if _aire(tour) < 0.0:
				tour.reverse()
			var o := Vector2.ZERO
			for x in tour:
				o += x / tour.size()
			var sort := r.randf()
			var ecarts := PackedVector2Array()
			for x in tour:
				ecarts.append(Vector2(sol.call(x, rang[i]), 0))
			var milieu := Vector2(sol.call(o, rang[i]), 0)
			for a in tour.size():
				var y := ecarts[a]
				var z := ecarts[(a + 1) % tour.size()]
				us.append_array(PackedVector2Array([milieu, y, z, y, z, z, y, z, y]))
				var p := tour[a]
				var q := tour[(a + 1) % tour.size()]
				var face := Vector3(q.y - p.y, 0, p.x - q.x).normalized()
				for s: Vector3 in [Vector3(o.x, 1, o.y), Vector3(p.x, 1, p.y), Vector3(q.x, 1, q.y), Vector3(p.x, 0, p.y), Vector3(q.x, 0, q.y), Vector3(q.x, 1, q.y), Vector3(p.x, 0, p.y), Vector3(q.x, 1, q.y), Vector3(p.x, 1, p.y)]:
					vs.append(s)
				for s in 9:
					ns.append(Vector3.UP if s < 3 else face)
					cs.append(Color(0.965, 0.96, 0.965) if s < 3 else Color(0.80, 0.86, 0.95))
					ds.append(o.x)
					ds.append(o.y)
					ds.append(sort)
					ds.append(rang[i])
	var t := []
	t.resize(Mesh.ARRAY_MAX)
	t[Mesh.ARRAY_VERTEX] = vs
	t[Mesh.ARRAY_NORMAL] = ns
	t[Mesh.ARRAY_COLOR] = cs
	t[Mesh.ARRAY_CUSTOM0] = ds
	t[Mesh.ARRAY_TEX_UV] = us
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, t, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return mesh


## Prépare la coulée sur quelques images ; le découpage se fait à côté.
func _monte(plan: Array, o: Vector2) -> void:
	var tour := _tour
	var rendu := []
	var p := _p.duplicate()
	var y := _y.duplicate()
	var n := _n.duplicate()
	plan.append(func(d: Vector2, i: int) -> float:
		return station.height_at(p[i].x + d.x, p[i].y + d.y) - y[i] + (n[i].x * d.x + n[i].z * d.y) / n[i].y)
	var tache := WorkerThreadPool.add_task(func() -> void: rendu.append(_decoupe.callv(plan)))
	_debut = Time.get_ticks_usec()
	await _suite()
	if tour == _tour:
		await _paroi(o, plan[3], plan[4], plan[5], plan[6])
	for i in _p.size():
		if _plein_temps():
			await _suite()
		if tour != _tour:
			break
		_relief[i] = snow.relief_at(_p[i].x, _p[i].y)
	await _suite()
	if tour == _tour:
		_seme(3.6, 0.65)
		await _suite()
	if tour == _tour:
		_monte_voiles()
	while not WorkerThreadPool.is_task_completed(tache):
		await _suite()
	WorkerThreadPool.wait_for_task_completion(tache)
	await _suite()
	if tour != _tour:
		return
	var mat := ShaderMaterial.new()
	mat.shader = PLAQUE
	mat.set_shader_parameter("e", _e)
	_etats = null
	_plaques = MeshKit.instance(rendu[0], mat)
	_plaques.custom_aabb = AABB(_sol(_p[0]) - Vector3.ONE * 900.0, Vector3.ONE * 1800.0)
	_dessine_plaques()
	add_child(_plaques)
	_pret = true
	await _suite()


## Marche nette de la cassure : elle court en haut, puis descend sur les flancs en s'amincissant.
func _paroi(o: Vector2, cote: Vector2, bas: Vector2, largeur: float, phase: float) -> void:
	var tour := _tour
	var bouts: Array[Vector3] = []       # travers, aval, hauteur
	var bord := lisiere(largeur * 0.5, largeur, phase)
	for k in range(20, 0, -1):
		bouts.append(Vector3(-_flanc(bord + k * 1.2, largeur, phase), bord + k * 1.2, 1.0 - k / 20.5))
	var nb := ceili(largeur / 1.2)
	for k in nb + 1:
		var u := largeur * (float(k) / nb - 0.5)
		bouts.append(Vector3(u, lisiere(u, largeur, phase), 1.0 + 0.1 * sin(u * 1.7 + phase)))
	for k in range(1, 21):
		bouts.append(Vector3(_flanc(bord + k * 1.2, largeur, phase), bord + k * 1.2, 1.0 - k / 20.5))
	var ligne: Array[Vector3] = []       # x, z, hauteur
	for b in bouts:
		var f := o + cote * b.x + bas * b.y
		var m := station.normal_at(f.x + bas.x * 2.0, f.y + bas.y * 2.0, 4.0)
		ligne.append(Vector3(f.x, f.y, _e * b.z if m.y >= ROCHER and pente(m) >= 23.0 else 0.0))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var centre := o + bas * 8.0
	for i in ligne.size() - 1:
		if _plein_temps():
			await _suite()
			if tour != _tour:
				return
		if ligne[i].z + ligne[i + 1].z <= 0.0:
			continue
		var pied: Array[Vector3] = []
		var loin: Array[Vector3] = []
		for p: Vector3 in [ligne[i], ligne[i + 1]]:
			var q := Vector2(p.x, p.y)
			pied.append(_sol(q) - Vector3(0, 0.08, 0))
			loin.append(_sol(q + (q - centre).normalized() * 5.0) - Vector3(0, 0.12, 0))
		var face := (pied[1] - pied[0]).cross(Vector3.UP).normalized()
		if face.dot(Vector3(centre.x, pied[0].y, centre.y) - pied[0]) < 0.0:
			face = -face
		var dessus := station.normal_at(pied[0].x, pied[0].z, 3.0)
		# [bout, haut ?, 0 = paroi, 1 = lèvre, 2 = raccord avec la neige en place]
		for t: Array in [[0, 0, 0], [1, 0, 0], [1, 1, 0], [0, 0, 0], [1, 1, 0], [0, 1, 0], [0, 1, 1], [1, 1, 1], [1, 0, 2], [0, 1, 1], [1, 0, 2], [0, 0, 2]]:
			st.set_normal(face if t[2] == 0 else dessus)
			st.set_color(Color(0.80, 0.86, 0.95) if t[2] == 0 else Color(0.965, 0.96, 0.965))
			st.set_uv(Vector2(0, ligne[i + int(t[0])].z * float(t[1])))
			st.add_vertex(loin[t[0]] if t[2] == 2 else pied[t[0]])
	_cassure = MeshKit.instance(st.commit(), _matiere(0.0))
	add_child(_cassure)


func _sol(q: Vector2) -> Vector3:
	return Vector3(q.x, station.height_at(q.x, q.y) + (snow.relief_at(q.x, q.y) if snow else 0.0), q.y)


## Morceau de neige dure : un caillou à vingt faces, tout de travers.
static func _motte(graine: int) -> ArrayMesh:
	var r := RandomNumberGenerator.new()
	r.seed = graine
	var k := MeshKit.new()
	var p: Array[Vector3] = [Vector3(0, 0.5, 0)]
	for i in 10:
		var a := i * TAU / 10.0
		p.append(Vector3(cos(a) * 0.447, 0.224 if i % 2 == 0 else -0.224, sin(a) * 0.447))
	p.append(Vector3(0, -0.5, 0))
	for i in 12:
		p[i] = (p[i] * r.randf_range(0.8, 1.05) * (0.8 if i in [0, 11] else 1.0) + Vector3(r.randf_range(-0.07, 0.07), 0, r.randf_range(-0.07, 0.07))) * Vector3(1.15, 0.85, 0.95)
	var blanc := Color(0.96, 0.955, 0.965)
	for i in 10:
		k.tri_out(p[1 + i], p[1 + (i + 1) % 10], p[1 + (i + 2) % 10], Vector3.ZERO, blanc)
		if i % 2 == 0:
			k.tri_out(p[0], p[1 + i], p[1 + (i + 2) % 10], Vector3.ZERO, blanc)
		else:
			k.tri_out(p[11], p[1 + i], p[1 + (i + 2) % 10], Vector3.ZERO, blanc)
	return k.mesh()

func _multi(mesh: Mesh, combien: int, mat: Material, voiles := false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = voiles
	mm.mesh = mesh
	mm.instance_count = combien
	var ici := _sol(_p[0])
	for i in combien:
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), ici))
		if voiles:
			mm.set_instance_custom_data(i, Color(0, 0, 1, 0))
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = mat
	n.custom_aabb = AABB(ici - Vector3.ONE * 900.0, Vector3.ONE * 1800.0)
	if voiles:
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	return n


func _monte_voiles() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	var mat := ShaderMaterial.new()
	mat.shader = NUAGE
	mat.set_shader_parameter("nuage", POUDRE)
	var k := _p.size() * VOILES
	_voiles = _multi(quad, k, mat, true)
	_vp.resize(k)
	_vv.resize(k)
	_ve.resize(k)
	for j in k:
		_ve[j] = Vector3(hasard.randf(), 0.0, hasard.randf())


## Blocs : beaucoup de petits, quelques gros.
func _seme(large: float, gros: float) -> void:
	_blocs = _multi(_motte(8), _p.size() * BLOCS, _matiere())
	_decalage.resize(_p.size() * BLOCS)
	for i in _decalage.size():
		var g := hasard.randf()
		_decalage[i] = Vector3(hasard.randf_range(-large, large), 0.22 + gros * pow(g, 4.0), hasard.randf_range(-large, large))


# ---------------------------------------------------------------- coulée

func _avance(delta: float, s: Skier, monte: bool) -> void:
	if not _pret:
		return
	_t += delta
	_image += 1
	(_cassure.material_override as ShaderMaterial).set_shader_parameter("monte", smoothstep(0.1, 0.9, _t))
	var vivants := 0
	var rapide := 0.0
	for i in _p.size():
		if _etat[i] == 2:
			continue
		vivants += 1
		if _etat[i] == 0:
			_attente[i] -= delta
			if _attente[i] > 0.0:
				continue
			_etat[i] = 1
			_v[i] = Vector2(_n[i].x, _n[i].z) * 1.5
		var q := _p[i]
		if (i + _image) % 2 == 0:
			_n[i] = station.normal_at(q.x, q.y, 3.0)
		if (i + _image) % 6 == 0:
			_relief[i] = snow.relief_at(q.x, q.y) if snow else 0.0
		var n := _n[i]
		var v := _v[i]
		var vite := v.length()
		var bois := station.forest_at(q.x, q.y) > 0.35
		var frein := (MU + (i % 7) * 0.012 + (0.05 if bois else 0.0)) * G * n.y
		frein += G * vite * vite / ((XI_FORET if bois else XI) * maxf(_e * 1.6, 0.6))
		if station.piste_distance(q.x, q.y) > -5.0 or station.is_water(q.x, q.y):
			frein += 9.0                 # jamais sur une piste ouverte
		v = (v + Vector2(n.x, n.z) * n.y * G * delta).move_toward(Vector2.ZERO, frein * delta)
		q += v * delta
		_v[i] = v
		_p[i] = q
		_fait[i] += vite * delta
		_y[i] = station.height_at(q.x, q.y)
		rapide = maxf(rapide, vite)
		if v.length() < 0.35 or _t > 70.0 or not station.inside(q.x, q.y, 20.0):
			_etat[i] = 2
			_v[i] = Vector2.ZERO
			depot.append(q)
	_souffle(delta)
	_bruit(delta, s, rapide)
	if not monte:
		_skieur(delta, s)
	if _depose < 0.0:
		if not _prepare:
			_dessine()
		if vivants == 0 and not _prepare:
			_prepare = true
			_monticule(true)
	else:
		_depose += delta
		(_tas.material_override as ShaderMaterial).set_shader_parameter("monte", smoothstep(0.0, 1.6, _depose))
		_mottes.position.y = smoothstep(0.0, 1.6, _depose) - 1.0
		(_plaques.material_override as ShaderMaterial).set_shader_parameter("efface", smoothstep(0.0, 2.5, _depose))
		if _depose > 3.2:
			_finit(s)


## Deux lignes d'image : la carte graphique incline, brise et réduit elle-même chaque éclat.
func _dessine_plaques() -> void:
	var k := _p.size()
	var f := PackedFloat32Array()
	f.resize(k * 8)
	for i in k:
		var j := i * 4
		f[j] = _p[i].x
		f[j + 1] = _y[i] + _relief[i]
		f[j + 2] = _p[i].y
		f[j + 3] = _fait[i]
		j += k * 4
		f[j] = _n[i].x
		f[j + 1] = _n[i].y
		f[j + 2] = _n[i].z
	var image := Image.create_from_data(k, 2, false, Image.FORMAT_RGBAF, f.to_byte_array())
	if _etats:
		_etats.update(image)
		return
	_etats = ImageTexture.create_from_image(image)
	(_plaques.material_override as ShaderMaterial).set_shader_parameter("etats", _etats)


func _dessine() -> void:
	_dessine_plaques()
	var mm := _blocs.multimesh
	for i in _p.size():
		var fait := _fait[i]
		var parait := smoothstep(3.0, 14.0, fait)
		if parait <= 0.0 or (_etat[i] == 2 and i % 8 != _image % 8):
			continue
		var n := _n[i] / maxf(_n[i].y, 0.3)
		var sol := _y[i] + _relief[i]
		var saute := clampf(_v[i].length() / 14.0, 0.0, 1.0) * 0.55
		for j in range(i * BLOCS, (i + 1) * BLOCS):
			var d := _decalage[j]
			var x := d.x * (0.8 + 0.5 * parait)
			var z := d.z * (0.8 + 0.7 * parait)
			var y := sol - n.x * x - n.z * z + absf(sin(fait * 0.25 + j)) * saute - d.y * 0.15
			var axe := Vector3(sin(j * 1.7), 0.35, cos(j * 2.9)).normalized()
			mm.set_instance_transform(j, Transform3D(Basis(axe, fait * 0.28 / maxf(d.y, 0.4) + j).scaled(Vector3.ONE * d.y * parait), Vector3(_p[i].x + x, y, _p[i].y + z)))


## Voiles de poudre : ils naissent sur les paquets rapides, ralentissent dans l'air et retombent en s'effaçant.
func _souffle(delta: float) -> void:
	var mm := _voiles.multimesh
	var vent := sky.mean_wind()
	for j in _ve.size():
		var e := _ve[j]
		e.x += delta / 3.2
		if e.x >= 1.0:
			var i := j / VOILES
			var force := 0.75 * smoothstep(3.0, 12.0, _v[i].length())
			if force > 0.0:
				e = Vector3(0.0, force, hasard.randf())
				_vp[j] = Vector3(_p[i].x + hasard.randf_range(-2, 2), _y[i] + 1.2, _p[i].y + hasard.randf_range(-2, 2))
				_vv[j] = Vector3(_v[i].x, 0.0, _v[i].y) * 0.55
			else:
				if e.y > 0.0:
					mm.set_instance_custom_data(j, Color(0, 0, 1, 0))
				e = Vector3(0.9 + hasard.randf() * 0.1, 0.0, e.z)      # on regarde de nouveau bientôt
		_ve[j] = e
		if e.y <= 0.0:
			continue
		_vv[j] = _vv[j].lerp(Vector3(vent.x * 0.4, 0.8, vent.y * 0.4), 1.0 - exp(-0.9 * delta))
		var at := _vp[j] + _vv[j] * delta
		at.y = maxf(at.y, station.height_at(at.x, at.z) + 0.6)
		_vp[j] = at
		mm.set_instance_transform(j, Transform3D(Basis.from_scale(Vector3.ONE * (2.0 + 6.0 * sqrt(e.x))), at))
		mm.set_instance_custom_data(j, Color(e.y, e.z, e.x, fposmod(e.z * 7.3, 1.0)))


func _bruit(delta: float, s: Skier, rapide: float) -> void:
	_gronde -= delta
	if _gronde > 0.0 or rapide < 3.0:
		return
	_gronde = 0.32
	var pres := 1e9
	for i in range(0, _p.size(), 4):
		pres = minf(pres, _p[i].distance_to(Vector2(s.pos.x, s.pos.z)))
	Sfx.play("land_soft", clampf(rapide / 16.0, 0.2, 1.0) * clampf(1.0 - pres / 260.0, 0.0, 1.0), 0.42)


# ---------------------------------------------------------------- le skieur

static func a_le_sac() -> bool:
	return str(Wardrobe.look().get("sac", "")) == "mammut_pro_35"


## Le sac peut servir : coulée proche, ballons encore pliés.
func sac_pret(s: Skier) -> bool:
	return active and not sac and _depose < 0.0 and not _prepare and a_le_sac() and int(_pres(s, 45.0)[1]) > 0


## [vitesse moyenne, nombre de paquets] en mouvement à moins de `r` mètres.
func _pres(s: Skier, r: float) -> Array:
	var q := Vector2(s.pos.x, s.pos.z)
	var somme := Vector2.ZERO
	var k := 0
	for i in _p.size():
		if _etat[i] == 1 and _p[i].distance_squared_to(q) < r * r:
			somme += _v[i]
			k += 1
	return [somme / maxi(k, 1), k]


func gonfle(s: Skier) -> void:
	if not sac_pret(s):
		return
	sac = true
	_sac_reste = 25.0
	Sfx.play("voile_claque", 1.0, 0.8)
	var k := MeshKit.new()
	for x: float in [-0.27, 0.27]:
		k.blob(Vector3(x, 1.62, 0.36), Vector3(0.27, 0.36, 0.20), Color("ef6a22").srgb_to_linear(), Color("f58a4a").srgb_to_linear())
	k.blob(Vector3(0, 1.80, 0.38), Vector3(0.36, 0.20, 0.17), Color("ef6a22").srgb_to_linear(), Color("f58a4a").srgb_to_linear())
	_ballons = MeshKit.instance(k.mesh())
	_ballons.scale = Vector3.ONE * 0.1
	add_child(_ballons)
	create_tween().tween_property(_ballons, "scale", Vector3.ONE, 0.35).set_ease(Tween.EASE_OUT)


func _porte(delta: float, s: Skier) -> void:
	_sac_reste -= delta
	var couche := 1.0 if s.fall_timer > Tuning.RISE_TIME else 0.0
	var b := Basis(Vector3.UP, s.view_yaw)
	_ballons.position = s.view_pos - s.normal * s.dip() + b * Vector3(0, -0.95 * couche, 0.35 * couche)
	_ballons.quaternion = b.get_rotation_quaternion()
	if _sac_reste <= 0.0:
		_ballons.queue_free()
		sac = false


func _skieur(delta: float, s: Skier) -> void:
	if InputMap.has_action("airbag") and Input.is_action_just_pressed("airbag"):
		gonfle(s)
	if _relache or s.death_time >= 0.0 or (s.airborne and s.pos.y > station.height_at(s.pos.x, s.pos.z) + 2.5):
		return
	if emporte:
		var autour := _pres(s, 5.5)
		if int(autour[1]) == 0:
			autour = _pres(s, 14.0)
		var flot: Vector2 = autour[0]
		if flot.length() > 1.0:
			var plan := Vector2(s.vel.x, s.vel.z).lerp(flot * 0.96, 1.0 - exp(-4.0 * delta))
			chemin += plan.length() * delta
			_pousse(s, plan)
			s.fall_timer = Tuning.RISE_TIME + 0.4
			s.fall_age = minf(s.fall_age, 3.0)
		elif s.speed() < 2.0:
			_lache(s)
		return
	var pres := _pres(s, 5.5)
	var k: int = pres[1]
	if k == 0:
		_dehors = _dehors or _pris > 0.3
		_pris = maxf(_pris - delta, 0.0)
		return
	var v: Vector2 = pres[0]
	var plan := Vector2(s.vel.x, s.vel.z)
	var dense := clampf(k / 3.0, 0.3, 1.0)
	_pris += delta * dense * (0.6 + v.distance_to(plan) / 22.0)
	_pousse(s, plan.lerp(v, 1.0 - exp(-0.7 * dense * delta)))
	if _pris > 1.6:
		if s.engin:
			s._crash("Une avalanche")
		emporte = true
		chemin = 0.0
		s.fall_timer = Tuning.FALL_TIME
		s.fall_age = 0.0
		s.fall_side = 1.0 if hasard.randf() < 0.5 else -1.0
		Sfx.play("crash", 0.9, 0.7)


func _pousse(s: Skier, plan: Vector2) -> void:
	var n := s.normal
	s.vel = Vector3(plan.x, s.vel.y if s.airborne else -(plan.x * n.x + plan.y * n.z) / maxf(n.y, 0.3), plan.y)


## La neige s'arrête : en surface on se relève, enseveli on attend les secours (Secours s'en charge).
func _lache(s: Skier) -> void:
	emporte = false
	_relache = true
	s.vel = Vector3.ZERO
	var sort := hasard.randf() if tirage < 0.0 else tirage
	if chemin > 20.0 and sort < (ENSEVELI_SAC if sac else ENSEVELI):
		_enseveli = true
		s.fall_timer = Tuning.RISE_TIME + 0.1
		enseveli.emit()
	else:
		s.fall_timer = Tuning.RISE_TIME
		if chemin < 5.0:
			return
		annonce.emit("Resté en surface", Langue.t("Emporté sur %d m. Le sac airbag t'a porté." if sac else "Emporté sur %d m.", roundi(chemin)), UiKit.TEAL)


# ---------------------------------------------------------------- dépôt

## Épaisseur ajoutée au sol, lue par SnowField : on marche sur le dépôt.
func epaisseur(x: float, z: float) -> float:
	if _epais.is_empty():
		return 0.0
	var c := Vector2i(floori(x / 2.0), floori(z / 2.0))
	var fx := x / 2.0 - c.x
	var fz := z / 2.0 - c.y
	var h := lerpf(lerpf(_epais.get(c, 0.0), _epais.get(c + Vector2i(1, 0), 0.0), fx), lerpf(_epais.get(c + Vector2i(0, 1), 0.0), _epais.get(c + Vector2i(1, 1), 0.0), fx), fz)
	return h * smoothstep(0.0, 1.6, _depose) if _depose >= 0.0 else h


## Volume des paquets arrêtés, étalé autour d'eux ; plus d'un mètre là où ils s'entassent.
func _monticule(doux := false) -> void:
	var tour := _tour
	if doux:
		_debut = Time.get_ticks_usec()
		await _suite()
	_epais = {}
	var brut := {}
	for q in depot:
		if doux and _plein_temps():
			await _suite()
			if tour != _tour:
				return
		var c := Vector2i((q / 2.0).round())
		for i in range(-4, 5):
			for j in range(-4, 5):
				var g := c + Vector2i(i, j)
				brut[g] = float(brut.get(g, 0.0)) + _e * CASE * CASE / 39.0 * exp(-(Vector2(g) * 2.0 - q).length_squared() / 12.5)
	var plein := {}
	for g: Vector2i in brut:
		if doux and _plein_temps():
			await _suite()
			if tour != _tour:
				return
		var h: float = brut[g]
		h = 1.6 * h / (h + 0.7) * (1.0 + 0.45 * (hash(g) % 1000 / 500.0 - 1.0))
		if h > 0.05:
			plein[g] = h
	# Les gros blocs dépassent du tas, les petits s'y noient.
	var mm := _blocs.multimesh
	for i in mm.instance_count:
		if doux and _plein_temps():
			await _suite()
			if tour != _tour:
				return
		var xf := mm.get_instance_transform(i)
		var g := Vector2i((Vector2(xf.origin.x, xf.origin.z) / 2.0).round())
		var gros := _decalage[i].y
		xf.origin.y = _sol(Vector2(xf.origin.x, xf.origin.z)).y + (float(plein.get(g, 0.0)) if gros > 0.40 else 0.0) - gros * 0.2
		mm.set_instance_transform(i, xf)
	var neuf := await _maille(plein, doux)
	if neuf == null:
		return
	await _seme_mottes(plein, doux)           # avant le dépôt : le sol nu sert de base
	if tour != _tour:
		neuf.free()
		return
	_epais = plein
	_tas = neuf
	add_child(_tas)
	_mottes.show()
	if doux:
		_mottes.position.y = -1.0
		_depose = 0.0
		_prepare = false


## Petites mottes à la surface du dépôt, posées une fois pour toutes.
func _seme_mottes(plein: Dictionary, doux: bool) -> void:
	var tour := _tour
	var combien := 0
	for g: Vector2i in plein:
		combien += 3 if float(plein[g]) > 0.3 else 1
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _motte(21)
	mm.instance_count = combien
	var i := 0
	for g: Vector2i in plein:
		if doux and _plein_temps():
			await _suite()
			if tour != _tour:
				return
		var h: float = plein[g]
		for k in 3 if h > 0.3 else 1:
			var q := Vector2(g) * 2.0 + Vector2(hasard.randf_range(-1, 1), hasard.randf_range(-1, 1))
			var t := hasard.randf_range(0.14, 0.5)
			var o := Vector3(q.x, _sol(q).y + h * 0.94, q.y)
			mm.set_instance_transform(i, Transform3D(Basis(Vector3(hasard.randf() - 0.5, 0.3, hasard.randf() - 0.5).normalized(), hasard.randf() * TAU).scaled(Vector3.ONE * t), o))
			i += 1
	_mottes = MultiMeshInstance3D.new()
	_mottes.multimesh = mm
	_mottes.material_override = _matiere()
	_mottes.visibility_range_end = 220.0
	_mottes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mottes.hide()
	add_child(_mottes)


func _maille(plein: Dictionary, doux := false) -> MeshInstance3D:
	var tour := _tour
	var bords := {}
	for g: Vector2i in plein:
		if doux and _plein_temps():
			await _suite()
			if tour != _tour:
				return null
		for i in range(-1, 2):
			for j in range(-1, 2):
				if not plein.has(g + Vector2i(i, j)):
					bords[g + Vector2i(i, j)] = 0.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rang := {}
	for lot: Dictionary in [plein, bords]:
		for g: Vector2i in lot:
			var sol := _sol(Vector2(g) * 2.0)
			sol.y -= epaisseur(sol.x, sol.z)          # le sol nu sert de base
			var h: float = lot[g]
			var creux := 0.12 if h > 0.0 else 0.3
			var dx := float(plein.get(g + Vector2i(1, 0), 0.0)) - float(plein.get(g - Vector2i(1, 0), 0.0))
			var dz := float(plein.get(g + Vector2i(0, 1), 0.0)) - float(plein.get(g - Vector2i(0, 1), 0.0))
			var n := station.normal_at(sol.x, sol.z, 2.0)
			st.set_normal((n / maxf(n.y, 0.2) - Vector3(dx, 0, dz) / 4.0).normalized())
			st.set_color(Color(0.965, 0.955, 0.955))
			st.set_uv(Vector2(minf(h / 0.4, 1.0), h + 0.12 if h > 0.0 else 0.0))
			st.add_vertex(sol - Vector3(0, creux, 0))
			rang[g] = rang.size()
			if doux and _plein_temps():
				await _suite()
				if tour != _tour:
					return null
	for g: Vector2i in rang:
		if doux and _plein_temps():
			await _suite()
			if tour != _tour:
				return null
		var a := g + Vector2i(1, 0)
		var b := g + Vector2i(0, 1)
		var c := g + Vector2i(1, 1)
		if rang.has(a) and rang.has(b) and rang.has(c):
			for i: Vector2i in [g, a, c, g, c, b]:
				st.add_index(rang[i])
	if doux:
		await _suite()
	var tas := MeshKit.instance(st.commit(), _matiere(0.0, 1.0))
	if doux:
		await _suite()
	if tour != _tour:
		tas.free()
		return null
	return tas


## Trou de pelle en q : part de 0 à 1, neige rejetée vers l'aval.
func creuse(q: Vector2, rayon: float, part: float) -> void:
	if _trou.is_empty():
		_trou = _epais.duplicate()
	var n := station.normal_at(q.x, q.y, 4.0)
	var aval := q + Vector2(n.x, n.z).normalized() * (rayon + 1.6)
	var plein := _trou.duplicate()
	for g: Vector2i in plein:
		var p := Vector2(g) * 2.0
		plein[g] *= 1.0 - part * (1.0 - smoothstep(rayon * 0.45, rayon, p.distance_to(q)))
		plein[g] += 0.45 * part * exp(-p.distance_squared_to(aval) / 3.0)
	_pelletee += 1
	var moi := _pelletee
	_debut = Time.get_ticks_usec()
	var neuf := await _maille(plein, true)
	if neuf == null:
		return
	if moi != _pelletee:
		neuf.free()
		return
	_tas.queue_free()
	_tas = neuf
	add_child(_tas)
	(_tas.material_override as ShaderMaterial).set_shader_parameter("monte", 1.0)
	_epais = plein
	for mm: MultiMesh in [_blocs.multimesh, _mottes.multimesh]:
		for i in mm.instance_count:
			var xf := mm.get_instance_transform(i)
			if Vector2(xf.origin.x, xf.origin.z).distance_to(q) < rayon * 0.8:
				xf.basis = Basis.from_scale(Vector3.ONE * 0.001)
				mm.set_instance_transform(i, xf)


## Dépôt ancien, sans coulée : terrain d'exercice.
## `doux` : préparé sur quelques images, quand on s'en approche de loin.
func depose(points: Array[Vector2], e := 0.45, doux := false) -> void:
	_nettoie()
	var tour := _tour
	_debut = Time.get_ticks_usec()
	_e = e
	for q in points:
		depot.append(q)
		_p.append(q)
	_seme(4.0, 0.8)
	for i in _decalage.size():
		if doux and _plein_temps():
			await _suite()
			if tour != _tour:
				return
		var o := _sol(_p[i / BLOCS] + Vector2(_decalage[i].x, _decalage[i].z)) - Vector3(0, _decalage[i].y * 0.2, 0)
		var axe := Vector3(sin(i * 1.7), 0.35, cos(i * 2.9)).normalized()
		_blocs.multimesh.set_instance_transform(i, Transform3D(Basis(axe, float(i)).scaled(Vector3.ONE * _decalage[i].y), o))
	await _monticule(doux)
	if tour != _tour:
		return
	_depose = -1.0
	_mottes.position.y = 0.0
	(_tas.material_override as ShaderMaterial).set_shader_parameter("monte", 1.0)


func _finit(s: Skier) -> void:
	if emporte:
		_lache(s)
	active = false
	_depose = -1.0
	_voiles.queue_free()
	_plaques.queue_free()
	if _dehors and chemin <= 0.0:
		annonce.emit("Sorti de la coulée", "Le dépôt est resté plus bas.", UiKit.TEAL)
	finie.emit(depot, _enseveli)
	_enseveli = false
	chemin = 0.0
	_pris = 0.0


func _nettoie() -> void:
	_tour += 1
	_pret = false
	for n: Variant in [_blocs, _plaques, _voiles, _cassure, _tas, _mottes]:
		if is_instance_valid(n):
			(n as Node).queue_free()
	_tas = null                    # Secours y lit que la neige du parc est prête
	_epais = {}
	_trou = {}
	depot = []
	_p.clear()
	_v.clear()
	_n.clear()
	_y.clear()
	_relief.clear()
	_attente.clear()
	_fait.clear()
	_etat.clear()
	_pris = 0.0
	chemin = 0.0
	_depose = -1.0
	_prepare = false
	emporte = false
	active = false
