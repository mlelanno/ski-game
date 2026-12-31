class_name Fantome
extends Node3D
## Deux silhouettes translucides pendant une épreuve : ton meilleur passage, et un meneur qui tient le rythme
## de la médaille suivante. Un passage pèse quelques kilo-octets : cinq positions par seconde.
## Réglage : Save.settings.fantomes (0 aucun, 1 record, 2 meneur, 3 les deux).

const PAS := 0.2
const CHAMPS := 6                      ## x, y, z, cap, inclinaison, posture (< 0 : en l'air)
const LONG := 3000                     ## dix minutes au plus
const CHOIX := ["Aucun", "Ton record", "Meneur", "Les deux"]
const TEINTES := [Color("7fd4ff"), Color("ffd257")]

static var _memoire := {}              ## parties sans sauvegarde sur disque

var main: Main
var _cle := ""
var _prises := PackedFloat32Array()
var _corps: Array[Dictionary] = []     ## {model, s, c, p, mot}


func _init(m: Main) -> void:
	main = m


static func _fichier(cle: String) -> String:
	return Save.path.get_base_dir().path_join("fantomes/%s.bin" % cle.md5_text())


static func lire(cle: String) -> Dictionary:
	if not Save.persistent:
		return _memoire.get(cle, {})
	var f := FileAccess.open_compressed(_fichier(cle), FileAccess.READ, FileAccess.COMPRESSION_ZSTD) if FileAccess.file_exists(_fichier(cle)) else null
	var d: Variant = f.get_var() if f else null
	return d if d is Dictionary and d.get("p") is PackedFloat32Array else {}


static func ecrire(cle: String, d: Dictionary) -> void:
	if not Save.persistent:
		_memoire[cle] = d
		return
	DirAccess.make_dir_recursive_absolute(_fichier(cle).get_base_dir())
	var f := FileAccess.open_compressed(_fichier(cle), FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f:
		f.store_var(d)


## Prépare les silhouettes de l'épreuve. `cle` : épreuve et niveau ; `meneur` : [texte, passage calculé] ou rien.
func preparer(cle: String, depart: Vector2, meneur: Array) -> void:
	vider()
	_cle = cle
	var choix := int(Save.settings.get("fantomes", 3))
	if choix & 1:
		var d := lire(cle)
		if d and Vector2(d.p[0], d.p[2]).distance_to(depart) < 6.0:      # la piste a pu changer de départ depuis
			_ajouter("Ton record", d.p, TEINTES[0])
	if choix & 2 and not meneur.is_empty():
		_ajouter(meneur[0], meneur[1], TEINTES[1])


func _ajouter(nom: String, p: PackedFloat32Array, teinte: Color) -> void:
	if p.size() < CHAMPS * 3:
		return
	var m := SkierModel.new(true)
	m.wear({})
	var voile: Shader = load("res://shaders/fantome.gdshader")
	for x in m._mats:
		x.shader = voile
		x.set_shader_parameter("teinte", teinte)
	for n in m.find_children("*", "GeometryInstance3D", true, false):
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.sol = main.world.foule.sol
	add_child(m)
	var mot := Label3D.new()
	mot.text = nom
	mot.font = UiKit.font(700)
	mot.font_size = 48
	mot.pixel_size = 0.006
	mot.outline_size = 10
	mot.modulate = teinte
	mot.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	mot.position.y = 2.25
	mot.visibility_range_end = 90.0
	mot.visibility_range_begin = 5.0
	m.add_child(mot)
	_corps.append({"model": m, "s": Skier.new(), "c": Skier.Controls.new(), "p": p})
	_poser(_corps[-1], 0.0, 1.0)


func vider() -> void:
	for f in _corps:
		(f.model as Node3D).queue_free()
	_corps.clear()
	_prises = PackedFloat32Array()


## Chaque image de course : relève le joueur, avance les silhouettes.
func suivre(temps: float, delta: float) -> void:
	var s := main.skier
	while _prises.size() < LONG * CHAMPS and _prises.size() / CHAMPS * PAS <= temps:
		_prises.append_array([s.pos.x, s.pos.y, s.pos.z, s.yaw, s.lean, -1.0 if s.airborne else s.crouch].map(func(x: float) -> float: return snappedf(x, 0.01)))
	for f in _corps:
		_poser(f, temps, delta)


## Le passage qui vient de finir devient le fantôme de l'épreuve.
func garder() -> void:
	if _cle != "" and _prises.size() >= CHAMPS * 10:
		ecrire(_cle, {"p": _prises.duplicate()})


func _poser(f: Dictionary, temps: float, delta: float) -> void:
	var p: PackedFloat32Array = f.p
	var n := p.size() / CHAMPS
	var x := temps / PAS
	var i := mini(int(x), n - 2)
	var m: SkierModel = f.model
	m.visible = x < n + 8                # arrivé, il s'efface
	if not m.visible:
		return
	var k := clampf(x - i, 0.0, 1.0)
	var a := i * CHAMPS
	var b := a + CHAMPS
	var a0 := maxi(i - 1, 0) * CHAMPS
	var b0 := mini(i + 2, n - 1) * CHAMPS
	var s: Skier = f.s
	var ou := Vector3(p[a], p[a + 1], p[a + 2]).cubic_interpolate(Vector3(p[b], p[b + 1], p[b + 2]), Vector3(p[a0], p[a0 + 1], p[a0 + 2]), Vector3(p[b0], p[b0 + 1], p[b0 + 2]), k)
	m.visible = temps > 0.0 and ou.distance_to(main.skier.pos) > 2.5      # jamais collé au joueur
	s.airborne = p[a + 5] < 0.0 and p[b + 5] < 0.0
	s.air_time = s.air_time + delta if s.airborne else 0.0
	if not s.airborne and p[a + 5] >= 0.0:
		ou.y = main.world.foule.sol(ou.x, ou.z)
	s.pos = ou
	s.view_pos = ou
	s.normal = main.world.station.normal_at(ou.x, ou.z)
	s.vel = Vector3(p[b] - p[a], p[b + 1] - p[a + 1], p[b + 2] - p[a + 2]) / PAS if x < n - 1 else Vector3.ZERO
	s.yaw = lerp_angle(p[a + 3], p[b + 3], k)
	s.view_yaw = s.yaw
	s.lean = lerpf(p[a + 4], p[b + 4], k)
	s.edge = clampf(s.lean / 0.75, -1.0, 1.0)
	s.crouch = maxf(lerpf(p[a + 5], p[b + 5], k), 0.0)
	m.pose_from(s, f.c, delta)


## Passage calculé le long de `l` : `v` = vitesses tous les 5 m, étirées pour finir en `but` secondes.
static func calculer(st: StationData, l: PackedVector2Array, v: PackedFloat32Array, total: float, but: float, elan := 0.0) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var long := Sites.longueur(l)
	if v.is_empty() or total <= 0.0:
		return out
	var pas := long / v.size()
	var d := 0.0
	var cap := (l[1] - l[0]).normalized()
	var avant := l[0]
	var allure := total / (but - elan)      # l'élan du départ lui coûte un peu, il le reprend en route
	while d < long and out.size() < LONG * CHAMPS:
		var k := _lisse(l, d)
		var vite := maxf(v[mini(int(d / pas), v.size() - 1)], 1.0) * allure
		var t := out.size() / CHAMPS * PAS
		if t < Depart.DUREE:
			vite = minf(vite, maxf(Depart.vitesse(t + PAS * 0.5), 0.5))
		var vers := (_lisse(l, minf(d + 3.0, long)) - k)
		if vers.length() > 0.1:
			vers = vers.normalized()
		else:
			vers = cap
		var tourne := cap.angle_to(vers) / PAS if out else 0.0
		cap = vers
		out.append_array([k.x, st.height_at(k.x, k.y), k.y, atan2(-cap.x, -cap.y), clampf(atan(vite * tourne / 9.81), -0.85, 0.85), 0.75 if absf(tourne) < 0.15 and vite > 9.0 else 0.25])
		avant = k
		d += vite * PAS
	var retard := out.size() / CHAMPS * PAS - but
	return calculer(st, l, v, total, but, retard) if elan == 0.0 and retard > PAS and retard < but * 0.2 else out


static func _lisse(l: PackedVector2Array, d: float) -> Vector2:
	for i in l.size() - 1:
		var s := l[i].distance_to(l[i + 1])
		if d <= s or i == l.size() - 2:
			return l[i].cubic_interpolate(l[i + 1], l[maxi(i - 1, 0)], l[mini(i + 2, l.size() - 1)], clampf(d / maxf(s, 0.01), 0.0, 1.0))
		d -= s
	return l[-1]
