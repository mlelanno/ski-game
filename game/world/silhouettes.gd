class_name Silhouettes
extends RefCounted
## Les gens vus d'un peu loin : le modèle allégé du skieur, cuit en maillages à trois poses clés.
## Le shader glisse d'une pose à l'autre (de -1 à +1) ; toute une foule tient ainsi en quelques appels de dessin.

enum { SKI, SURF, CHASSE, DEBOUT, DEBOUT_SURF, POUSSE, ASSIS, ASSIS_SURF, TIRE, ASSEOIR,
	MARCHE, MARCHE_2, MARCHE_3, MARCHE_4, ARRET, PORTE, PORTE_2, PORTE_3, PORTE_4, ARRET_PORTE, NOMBRE }

const CORPS := ["VesteSobre", "PantalonSobre", "Gants", "Tete", "TourDeCou"]
const SKIEUR := ["CasqueLisse", "Masque"]
const LEGER := ["VesteSobre", "PantalonSobre", "CasqueLisse", "Bonnet", "Tete", "ChaussuresPiste", "ChaussuresSouple"]

static var _pres: Array[ArrayMesh] = []
static var _loin: Array[ArrayMesh] = []
static var _lock := Mutex.new()
static var _tache := -1


## Lance la cuisson à part, dès le début du chargement : elle prend trois secondes la première fois.
## Sauf sur le fil principal : la cuisson lit des maillages, ce qui attend sa réponse, et lui attendrait le verrou.
static func preparer() -> void:
	if _pres.is_empty() and _tache < 0 and OS.get_thread_caller_id() != OS.get_main_thread_id():
		_tache = WorkerThreadPool.add_task(maillage.bind(0), false, "silhouettes")


## Maillage d'une allure ; `leger` : sans mains, bâtons ni masque, pour le lointain et les ombres.
static func maillage(genre: int, leger := false) -> ArrayMesh:
	_lock.lock()
	if _pres.is_empty():
		_cuire()
	_lock.unlock()
	return _loin[genre] if leger else _pres[genre]


## Trois couleurs et un geste dans les quatre nombres d'une instance.
static func teintes(veste: Color, pantalon: Color, casque: Color, ski: Color) -> Vector3:
	return Vector3(_rvb(veste), _rvb(pantalon), _court(casque) * 4096.0 + _court(ski))


static func _rvb(c: Color) -> float:
	return float(c.r8 << 16 | c.g8 << 8 | c.b8)


static func _court(c: Color) -> float:
	return float((c.r8 >> 4) << 8 | (c.g8 >> 4) << 4 | (c.b8 >> 4))


static func _cuire() -> void:
	var m := SkierModel.new(true)
	m.wear({})
	for genre in NOMBRE:
		var cles := []
		for t: float in [0.0, -1.0, 1.0]:
			_tenir(m, genre, t)
			cles.append(_relever(m, genre))
		_pres.append(_assembler(cles, false))
		_loin.append(_assembler(cles, true))
	m.free()


## Allure d'un piéton pour une phase de pas de 0 à 1 : quatre maillages se partagent huit poses clés du cycle.
static func marche(phase: float, porte: bool) -> Vector2:
	var q := fposmod(phase, 1.0) * 4.0
	return Vector2((PORTE if porte else MARCHE) + mini(int(q), 3), fposmod(q, 1.0) * 2.0 - 1.0)


## Pieds d'un patineur ou d'un marcheur à une phase donnée du cycle, le corps ramené à l'origine.
static func _pieds(quoi: Gait.Kind, v: float, phase: float) -> Gait:
	var g := Gait.new()
	var avant := 0.0
	for i in 600:
		g.advance(1.0 / 120.0, Vector3(0, 0, -v * i / 120.0), 0.0, v, Vector3.UP, quoi)
		if i > 260 and (v < 0.1 or fposmod(g.phase - phase, 1.0) < fposmod(avant - phase, 1.0)):
			break
		avant = g.phase
	for i in 2:
		g.feet[i].at -= g.place
		g.tips[i] -= g.place
	g.place = Vector3.ZERO
	return g


## Met le modèle dans la pose `t` d'une allure.
static func _tenir(m: SkierModel, genre: int, t: float) -> void:
	m.board = genre in [SURF, DEBOUT_SURF, ASSIS_SURF]
	for v: String in ["_lean", "_tuck", "_skid", "_plow", "_air", "_push", "_leg", "_look", "_counter", "_wild", "_lie", "_roll", "_seat", "_tow", "_idle", "_plant", "_fast", "_time", "_skate", "_walk", "_pace"]:
		m.set(v, 0.0)
	m._plumb = Vector3.UP
	m._still = 0.0
	m._gait = Gait.new()
	var phase := 0.0
	match genre:
		SKI, SURF:
			m._lean = t * 0.72
			m._tuck = 0.12
			m._look = -t * 0.35
			m._counter = t * 0.24
			m._leg = -0.03
		CHASSE:
			m._plow = 1.0
			m._lean = t * 0.24
			m._look = -t * 0.3
		DEBOUT, DEBOUT_SURF:
			m._idle = 1.0
			m._look = t * 0.8
			m._counter = t * 0.1
		POUSSE:
			m._push = 1.0
			m._skate = 1.0
			m._fast = 0.08
			phase = 0.25 * t
			m._gait = _pieds(Gait.Kind.SKATE, 3.0, phase)
		ASSIS, ASSIS_SURF:
			m._seat = 1.0
			m._look = t * 0.7
		TIRE:
			m._tow = 1.0
			m._look = t * 0.4
			m._lean = t * 0.06
		ASSEOIR:                        # debout, accroupi, assis
			m._idle = clampf(-t, 0.0, 1.0)
			m._seat = clampf(t, 0.0, 1.0)
			m._leg = -0.34 * (1.0 - absf(t))
			m._tuck = 0.25 * (1.0 - absf(t))
	m.droit = genre >= MARCHE
	if genre >= MARCHE:
		m._walk = 1.0
		m.porte = genre >= PORTE
		if genre in [ARRET, ARRET_PORTE]:
			m._look = t * 0.7
			m._gait = _pieds(Gait.Kind.WALK, 0.0, 0.0)
		else:
			m._pace = 1.3
			phase = ((genre - (PORTE if m.porte else MARCHE)) + 0.5 + 0.5 * t) * 0.25
			m._gait = _pieds(Gait.Kind.WALK, 1.3, phase)
	m._solve(phase, false, 1.0)


## Toutes les pièces d'une allure dans leur pose : [nom, sommets, normales, tableaux de repos].
static func _relever(m: SkierModel, genre: int) -> Array:
	var pieton := genre >= MARCHE
	var surf := genre in [SURF, DEBOUT_SURF, ASSIS_SURF]
	var out := []
	for nom: String in CORPS + (["CasqueLisse"] if pieton else SKIEUR) + (["ChaussuresSouple"] if surf or pieton else ["ChaussuresPiste"]):
		var n: MeshInstance3D = m._parts[nom]
		var os: Array[Transform3D] = []
		for b in n.skin.get_bind_count():
			var i := n.skin.get_bind_bone(b)
			if i < 0:
				i = m._skeleton.find_bone(n.skin.get_bind_name(b))
			os.append(m._skeleton.transform * m._skeleton.get_bone_pose(i) * n.skin.get_bind_pose(b))
		var a := n.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var q: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var poids: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var par := bones.size() / v.size()
		var v2 := PackedVector3Array()
		var q2 := PackedVector3Array()
		var bonnet := pieton and nom == "CasqueLisse"
		for i in v.size():
			var p := Vector3.ZERO
			var d := Vector3.ZERO
			var r := v[i]
			if bonnet:                          # un bonnet : le casque, plus près du crâne
				r = _crane(r)
			for w in par:
				var f := poids[i * par + w]
				if f > 0.004:
					var x := os[bones[i * par + w]]
					p += (x * r) * f
					d += (x.basis * q[i]) * f
			v2.append(p)
			q2.append(d.normalized())
		out.append(["Bonnet" if bonnet else nom, v2, q2, a])
	if pieton and genre < PORTE:
		return out
	var objets: Array = [m._plank, m._fixes[2]] if surf else m._skis + [m._fixes[0], m._fixes[1]]
	if not surf:
		objets += m._poles
	for n: MeshInstance3D in objets:
		if n.mesh == null:
			continue
		var xf := n.transform if n.get_parent() == m._root else (n.get_parent() as Node3D).transform * n.transform
		var a := n.mesh.surface_get_arrays(0)
		var q2 := PackedVector3Array()
		for d: Vector3 in a[Mesh.ARRAY_NORMAL]:
			q2.append((xf.basis * d).normalized())
		out.append(["Ski" if n in m._skis or n == m._plank else "Accessoire", xf * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array), q2, a])
	return out


static func _assembler(cles: Array, leger: bool) -> ArrayMesh:
	var v := PackedVector3Array()
	var q := PackedVector3Array()
	var c := PackedColorArray()
	var un := PackedFloat32Array()
	var deux := PackedFloat32Array()
	var idx := PackedInt32Array()
	for k: int in cles[0].size():
		var piece: Array = cles[0][k]
		if leger and piece[0] != "Ski" and piece[0] not in LEGER:
			continue
		var a: Array = piece[3]
		var base := v.size()
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var uv2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
		var teinte: PackedColorArray = a[Mesh.ARRAY_COLOR]
		v.append_array(piece[1])
		q.append_array(piece[2])
		for i in uv.size():
			var slot := int(uv[i].x * 32.0)
			if piece[0] == "Bonnet":
				slot = 24
			c.append(Color((slot + 0.5) / 32.0, clampf(teinte[i].g, 0.0, 1.0), clampf(uv2[i].y * 0.5, 0.0, 1.0), clampf(uv[i].y, 0.0, 1.0)))
			_cle(un, cles[1][k][1][i], cles[1][k][2][i])
			_cle(deux, cles[2][k][1][i], cles[2][k][2][i])
		var tri: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for i in range(0, tri.size(), 3):
			if piece[0] == "PantalonSobre" and uv2[tri[i]].y > 1.02:     # caché sous la veste
				continue
			for n in 3:
				idx.append(base + tri[i + n])
	var t := []
	t.resize(Mesh.ARRAY_MAX)
	t[Mesh.ARRAY_VERTEX] = v
	t[Mesh.ARRAY_NORMAL] = q
	t[Mesh.ARRAY_COLOR] = c
	t[Mesh.ARRAY_CUSTOM0] = un
	t[Mesh.ARRAY_CUSTOM1] = deux
	t[Mesh.ARRAY_INDEX] = idx
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, t, [], {},
		Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT | Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	return out


## Position et normale d'une pose clé ; la normale tient dans le quatrième nombre.
static func _cle(out: PackedFloat32Array, p: Vector3, n: Vector3) -> void:
	var o := n.octahedron_encode()
	out.append(p.x)
	out.append(p.y)
	out.append(p.z)
	out.append(floorf(o.x * 4095.0) * 4096.0 + floorf(o.y * 4095.0))


static func _crane(r: Vector3) -> Vector3:
	return Vector3(r.x * 0.86, 1.60 + (r.y - 1.60) * 0.90, 0.01 + (r.z - 0.01) * 0.86)


static var _bonnet: Mesh

## Le casque lisse resserré en bonnet de laine, pour les piétons animés.
static func bonnet(casque: Mesh) -> Mesh:
	if _bonnet == null:
		var a := casque.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		for i in v.size():
			v[i] = _crane(v[i])
			uv[i].x = 14.5 / 32.0
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_TEX_UV] = uv
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, casque.surface_get_format(0) & ~Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		_bonnet = m
	return _bonnet
