class_name Silhouettes
extends RefCounted
## Les gens vus d'un peu loin : le modèle allégé du skieur, cuit en maillages à trois poses clés.
## Le shader glisse d'une pose à l'autre (de -1 à +1) ; toute une foule tient ainsi en quelques appels de dessin.

enum { SKI, SURF, CHASSE, DEBOUT, DEBOUT_SURF, POUSSE, ASSIS, ASSIS_SURF, TIRE, MARCHE, ARRET, NOMBRE }

const CORPS := ["VesteSobre", "PantalonSobre", "Gants", "Tete", "TourDeCou"]
const SKIEUR := ["CasqueLisse", "Masque"]
const LEGER := ["VesteSobre", "PantalonSobre", "CasqueLisse", "Bonnet", "Tete", "ChaussuresPiste", "ChaussuresSouple"]

static var _pres: Array[ArrayMesh] = []
static var _loin: Array[ArrayMesh] = []
static var _lock := Mutex.new()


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


## Met le modèle dans la pose `t` d'une allure.
static func _tenir(m: SkierModel, genre: int, t: float) -> void:
	m.board = genre in [SURF, DEBOUT_SURF, ASSIS_SURF]
	for v: String in ["_lean", "_tuck", "_skid", "_plow", "_air", "_push", "_leg", "_look", "_counter", "_wild", "_lie", "_roll", "_seat", "_tow", "_idle", "_plant", "_fast", "_time"]:
		m.set(v, 0.0)
	m._plumb = Vector3.UP
	m._still = 0.0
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
			phase = 0.25 * t
		ASSIS, ASSIS_SURF:
			m._seat = 1.0
			m._look = t * 0.7
		TIRE:
			m._tow = 1.0
			m._look = t * 0.4
			m._lean = t * 0.06
	if genre in [MARCHE, ARRET]:
		_marcher(m, t if genre == MARCHE else t * 0.05)
	else:
		m._solve(phase, false, 1.0)


## Pas de marche : une jambe devant, l'autre derrière, les bras à l'opposé.
static func _marcher(m: SkierModel, t: float) -> void:
	var j := m._j
	var mid := Vector3(0, (j.hanche_g as Vector3).y, 0)
	var hip := Vector3(0, 0.885 - 0.035 * absf(t), 0)
	var pelvis := SkierModel._turned(hip, Basis.from_euler(Vector3(-0.04, t * 0.12, 0)), mid)
	var dos := Basis.from_euler(Vector3(-0.07, -t * 0.14, 0))
	var waist := SkierModel._turned(pelvis * (j.taille as Vector3), dos, j.taille)
	var chest := SkierModel._turned(waist * (j.buste as Vector3), dos, j.buste)
	var neck := SkierModel._turned(chest * (j.cou as Vector3), Basis.IDENTITY, j.cou)
	m._put("bassin", pelvis)
	m._put("taille", waist)
	m._put("buste", chest)
	m._put("cou", neck)
	m._put("tete", SkierModel._turned(neck * (j.tete as Vector3), Basis.IDENTITY, j.tete))
	var l1: float = (j.hanche_g as Vector3).distance_to(j.genou_g)
	var l2: float = (j.genou_g as Vector3).distance_to(j.pied_g)
	var upper: float = (j.epaule_g as Vector3).distance_to(j.coude_g)
	var fore: float = (j.coude_g as Vector3).distance_to(j.main_g)
	for i in 2:
		var s := "_g" if i == 0 else "_d"
		var k := -1.0 if i == 0 else 1.0
		var pas := t * k                       # > 0 : cette jambe est devant
		var rest: Vector3 = j["pied" + s]
		var talon := Basis(Vector3.RIGHT, 0.18 * maxf(pas, 0.0) - 0.45 * maxf(-pas, 0.0))
		var ankle := Vector3(k * 0.085, rest.y - 0.021 + 0.07 * maxf(-pas, 0.0) + 0.02 * maxf(pas, 0.0), -0.33 * pas)
		var h := pelvis * (j["hanche" + s] as Vector3)
		var knee := SkierModel._joint(h, ankle, l1, l2, Vector3(k * 0.05, 0.1, -1.0))
		m._put("hanche" + s, SkierModel._aim(h, knee, Vector3.FORWARD) * SkierModel._aim(j["hanche" + s], j["genou" + s], Vector3.FORWARD).affine_inverse())
		m._put("genou" + s, SkierModel._aim(knee, ankle, Vector3.FORWARD) * SkierModel._aim(j["genou" + s], j["pied" + s], Vector3.FORWARD).affine_inverse())
		m._put("pied" + s, SkierModel._turned(ankle, talon, rest))
		var bend := Vector3(k * 0.3, -0.2, 0.9)
		var sh := chest * (j["epaule" + s] as Vector3)
		var hand := sh + Vector3(k * 0.07, -(upper + fore) * 0.93, 0.02 + 0.24 * pas)
		var elbow := SkierModel._joint(sh, hand, upper, fore, bend)
		m._put("epaule" + s, SkierModel._aim(sh, elbow, bend) * SkierModel._aim(j["epaule" + s], j["coude" + s], bend).affine_inverse())
		m._put("coude" + s, SkierModel._aim(elbow, hand, bend) * SkierModel._aim(j["coude" + s], j["main" + s], bend).affine_inverse())
		m._put("main" + s, SkierModel._aim(hand, hand * 2.0 - elbow, bend) * SkierModel._aim(j["main" + s], (j["main" + s] as Vector3) * 2.0 - (j["coude" + s] as Vector3), bend).affine_inverse())
	m._skeleton.transform = Transform3D.IDENTITY


## Toutes les pièces d'une allure dans leur pose : [nom, sommets, normales, tableaux de repos].
static func _relever(m: SkierModel, genre: int) -> Array:
	var pieton := genre in [MARCHE, ARRET]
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
				r = Vector3(r.x * 0.86, 1.60 + (r.y - 1.60) * 0.90, 0.01 + (r.z - 0.01) * 0.86)
			for w in par:
				var f := poids[i * par + w]
				if f > 0.004:
					var x := os[bones[i * par + w]]
					p += (x * r) * f
					d += (x.basis * q[i]) * f
			v2.append(p)
			q2.append(d.normalized())
		out.append(["Bonnet" if bonnet else nom, v2, q2, a])
	if pieton:
		return out
	var objets: Array = [m._plank, m._fixes[2]] if surf else m._skis + [m._fixes[0], m._fixes[1]]
	if not surf and genre != ASSIS:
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
