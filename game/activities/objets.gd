class_name Objets
extends Node3D
## Les objets rares d'une station : répliques posées dans la neige, à trouver. Fiches dans data/secrets.json.
## `modele(nom)` fabrique chaque objet ; la collection s'en sert aussi pour ses vitrines.

const FICHIER := "res://data/secrets.json"
const PRISE := 4.0            ## mètres
const PORTEE := 420.0
const BOIS := Palette.WOOD_NEW
const VIEUX := Palette.WOOD_OLD
const FER := Palette.STEEL
const NOIR := Color("23222a")
const BRONZE := Color("8f6a35")
const OR := Color("d9a636")
const CHANVRE := Color("c2a878")
const TOILE := Palette.PAPER
const VERRE := Color("26364f")

static var _fiches: Array = []

var solids: Solids
var poses: Array[Dictionary] = []       ## {fiche, noeud}
var _station: StationData


static func fiches() -> Array:
	if _fiches.is_empty():
		_fiches = JSON.parse_string(FileAccess.get_file_as_string(FICHIER))
	return _fiches


static func de(station: String) -> Array:
	return fiches().filter(func(f: Dictionary) -> bool: return f.station == station)


static func trouves(station: String) -> int:
	return de(station).filter(func(f: Dictionary) -> bool: return Save.done("partout", "objets", f.id)).size()


func setup(data: StationData) -> void:
	_station = data
	for f: Dictionary in de(data.id):
		var p := place(data, solids, Vector2(f.x, f.z))
		var n := modele(f.modele)
		var bas := data.footprint(p.x, p.y, 1.0, 0.8).x
		n.position = Vector3(p.x, bas - 0.04, p.y)
		var pente := data.normal_at(p.x, p.y, 4.0)         # la face vers l'aval : on la voit en arrivant d'en bas
		n.rotation.y = atan2(-pente.x, -pente.z) if Vector2(pente.x, pente.z).length() > 0.03 else 0.6
		for g: GeometryInstance3D in n.find_children("*", "GeometryInstance3D", true, false):
			g.visibility_range_end = PORTEE
		n.add_child(_eclat())
		add_child(n)
		poses.append({"fiche": f, "noeud": n})


## Le bon endroit le plus proche : ni piste, ni mur, ni arbre, ni eau, ni pente raide autour.
static func place(data: StationData, murs: Solids, ici: Vector2) -> Vector2:
	for large: float in [4.5, 2.2]:             # à découvert d'abord ; en forêt serrée, entre les troncs
		for raide: float in [0.93, 0.86, 0.78]:
			for k in range(4, 420):
				var q := ici + Vector2.from_angle(k * 2.4) * (3.0 + sqrt(k) * 5.0)
				if convient(data, murs, q, raide, large):
					return q
	return ici


static func convient(data: StationData, murs: Solids, q: Vector2, raide := 0.78, large := 2.2) -> bool:
	if not data.inside(q.x, q.y, 80.0) or data.piste_distance(q.x, q.y) > -5.0:
		return false
	if murs and not murs.near(q.x, q.y, 3.0).is_empty():
		return false
	for a: Vector3 in data.solids_near(q.x, q.y):
		if Vector2(a.x, a.y).distance_to(q) < a.z + large:
			return false
	for i in 9:
		var r := q + (Vector2.ZERO if i == 0 else Vector2.from_angle(i * PI / 4.0) * 5.0)
		if data.is_water(r.x, r.y) or data.normal_at(r.x, r.y).y < raide:
			return false
	return data.undergrowth == null or data.undergrowth.bare(q, large)


## L'objet ramassé à portée de main, ou {}.
func cherche(p: Vector3) -> Dictionary:
	for o in poses:
		if (o.noeud as Node3D).position.distance_squared_to(p) < PRISE * PRISE and Save.complete("partout", "objets", o.fiche.id):
			var n: Node3D = o.noeud
			var tw := n.create_tween()
			tw.tween_property(n, "scale", Vector3.ONE * 1.12, 0.18).set_ease(Tween.EASE_OUT)
			tw.tween_property(n, "scale", Vector3.ONE, 0.3)
			n.get_node("eclat").queue_free()
			return o.fiche
	return {}


## Reflet discret, qui aide l'œil à moins d'une centaine de mètres.
func _eclat() -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(1.5, 1.5)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/eclat.gdshader")
	var n := MeshKit.instance(q, m)
	n.name = "eclat"
	n.position.y = 1.7
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.visibility_range_end = 110.0
	return n


# ---------------------------------------------------------------- modèles (la face vers -Z)

static func modele(nom: String) -> Node3D:
	var m := MeshKit.new()
	var n := Node3D.new()
	match nom:
		"skis_bois": _skis(m)
		"cloche": _cloche(m)
		"medailles": _medailles(m)
		"corde": _corde(m)
		"roue": _roue(m)
		"pancarte":
			_poteau(m, 1.55)
			m.at(Vector3(0, 1.35, -0.07), Vector3(1.5, 0.46, 0.05), BOIS)
			for y: float in [1.2, 1.35, 1.5]:
				m.at(Vector3(0, y, -0.1), Vector3(1.5, 0.012, 0.01), VIEUX)
			_texte(n, "CORBET'S\nCOULOIR", Vector3(0, 1.35, -0.108), 0.17, Palette.INK)
		"banjo": _banjo(m)
		"cabine_rouge": _cabine(m, Palette.VERMILION)
		"cabine_bleue": _cabine(m, Color("2f6fa8"))
		"affiche":
			_affiche(m)
			_texte(n, "1909", Vector3(0, 0.72, -0.075), 0.24, Palette.VERMILION)
		"aile": _aile(m)
		"baton": _baton(m)
		"siege": _siege(m)
		"traineau": _traineau(m)
		"dossard":
			_dossard(m)
			_texte(n, "1983", Vector3(0, 1.12, -0.085), 0.25, Palette.INK)
	n.add_child(MeshKit.instance(m.mesh()))
	return n


static func _texte(n: Node3D, contenu: String, ou: Vector3, haut: float, encre: Color) -> void:
	var l := Label3D.new()
	Texte3D.regler(l, {
		text = contenu, font = UiKit.font(900), font_size = 96, outline_size = 0, pixel_size = haut / 96.0,
		line_spacing = -20.0, modulate = encre, shaded = true, double_sided = false,
	})
	l.position = ou
	l.rotation.y = PI
	n.add_child(l)


static func _tige(m: MeshKit, a: Vector3, b: Vector3, e: float, c: Color) -> void:
	var d := b - a
	var z := d.normalized()
	var x := (Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT).cross(z).normalized()
	m.box(Transform3D(Basis(x, z.cross(x), z), (a + b) * 0.5), Vector3(e, e, d.length()), c)


## Anneau ou disque debout (axe Z) : r0 = 0 pour un disque plein.
static func _anneau(m: MeshKit, c: Vector3, r0: float, r1: float, ep: float, cotes: int, teinte: Color) -> void:
	var f := Vector3(0, 0, ep * 0.5)
	for i in cotes:
		var a := Vector3(cos(TAU * i / cotes), sin(TAU * i / cotes), 0)
		var b := Vector3(cos(TAU * (i + 1) / cotes), sin(TAU * (i + 1) / cotes), 0)
		var mid := c + (a + b) * (r0 + r1) * 0.25
		m.quad_out(c + a * r1 - f, c + b * r1 - f, c + b * r1 + f, c + a * r1 + f, mid, teinte)
		if r0 > 0.0:
			m.quad_out(c + a * r0 - f, c + b * r0 - f, c + b * r0 + f, c + a * r0 + f, mid, teinte.darkened(0.25))
			m.quad_out(c + a * r0 - f, c + b * r0 - f, c + b * r1 - f, c + a * r1 - f, mid, teinte)
			m.quad_out(c + a * r0 + f, c + b * r0 + f, c + b * r1 + f, c + a * r1 + f, mid, teinte)
		else:
			m.tri_out(c - f, c + a * r1 - f, c + b * r1 - f, mid, teinte)
			m.tri_out(c + f, c + a * r1 + f, c + b * r1 + f, mid, teinte)


static func _poteau(m: MeshKit, haut: float) -> void:
	m.cone(Vector3(0, -0.5, 0), 0.055, 0.045, haut + 0.5, 8, VIEUX, BOIS)


static func _skis(m: MeshKit) -> void:
	for s: float in [-1.0, 1.0]:
		var x := s * 0.16
		var pied := Vector3(x, -0.35, 0.0)
		var pts: Array[Vector3] = [pied, Vector3(x, 0.9, 0.05), Vector3(x, 1.65, 0.1), Vector3(x, 1.85, 0.06), Vector3(x, 1.98, -0.04), Vector3(x, 2.05, -0.17)]
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var z := (b - a).normalized()
			var large := 0.085 if i < 4 else 0.05
			m.box(Transform3D(Basis(Vector3.RIGHT, z.cross(Vector3.RIGHT), z), (a + b) * 0.5), Vector3(large, 0.022, (b - a).length() + 0.012), BOIS)
		m.at(Vector3(x, 0.95, 0.03), Vector3(0.07, 0.3, 0.02), FER)
		m.at(Vector3(x, 0.86, 0.0), Vector3(0.11, 0.05, 0.05), VIEUX)
		m.at(Vector3(x, 1.06, 0.0), Vector3(0.11, 0.035, 0.05), VIEUX)
		var haut := Vector3(s * 0.52, 1.28, 0.02)
		_tige(m, Vector3(-s * 0.34, -0.3, 0.13), haut, 0.022, Palette.LARCH)
		_tige(m, haut, haut + Vector3(s * 0.08, 0.12, 0.0), 0.036, VIEUX)
		_anneau(m, Vector3(-s * 0.26, -0.02, 0.13) + Vector3(0, 0.1, 0), 0.05, 0.07, 0.015, 12, VIEUX)


static func _cloche(m: MeshKit) -> void:
	for s: float in [-1.0, 1.0]:
		m.at(Vector3(s * 0.62, 0.65, 0), Vector3(0.12, 2.1, 0.12), VIEUX)
		_tige(m, Vector3(s * 0.62, 1.2, 0), Vector3(s * 0.28, 1.62, 0), 0.07, VIEUX)
	m.at(Vector3(0, 1.72, 0), Vector3(1.6, 0.14, 0.15), VIEUX)
	var profil: Array[Vector2] = [Vector2(0.4, 0.55), Vector2(0.4, 0.6), Vector2(0.335, 0.72), Vector2(0.285, 0.9), Vector2(0.255, 1.12), Vector2(0.215, 1.27), Vector2(0.12, 1.34)]
	for i in profil.size() - 1:
		m.cone(Vector3(0, profil[i].y, 0), profil[i].x, profil[i + 1].x, profil[i + 1].y - profil[i].y, 20, BRONZE.darkened(0.12) if i in [0, 2] else BRONZE, BRONZE)
	m.cone(Vector3(0, 0.77, 0), 0.325, 0.32, 0.025, 20, OR)
	m.cone(Vector3(0, 1.34, 0), 0.05, 0.05, 0.32, 8, FER)
	m.blob(Vector3(0, 0.54, 0), Vector3(0.07, 0.08, 0.07), NOIR)


static func _medailles(m: MeshKit) -> void:
	_poteau(m, 1.2)
	m.at(Vector3(0, 1.2, -0.07), Vector3(1.05, 0.66, 0.05), VIEUX)
	m.at(Vector3(0, 1.2, -0.095), Vector3(0.97, 0.58, 0.01), Color("27406b"))
	for i in 3:
		var x := (i - 1) * 0.31
		for s: float in [-1.0, 1.0]:
			_tige(m, Vector3(x + s * 0.06, 1.46, -0.108), Vector3(x, 1.2, -0.108), 0.024, [Palette.VERMILION, TOILE, Color("3f7fc4")][i])
		_anneau(m, Vector3(x, 1.1, -0.115), 0.0, 0.105, 0.022, 24, OR)
		_anneau(m, Vector3(x, 1.1, -0.128), 0.076, 0.09, 0.008, 24, OR.darkened(0.3))
		m.at(Vector3(x, 1.1, -0.13), Vector3(0.05, 0.05, 0.008), OR.lightened(0.25))


static func _corde(m: MeshKit) -> void:
	_poteau(m, 1.5)
	_tige(m, Vector3(-0.3, 1.4, 0), Vector3(0.3, 1.4, 0), 0.06, VIEUX)
	var avant := Vector3.INF
	for i in 121:                       # quatre tours suspendus à la traverse
		var a := TAU * i / 30.0
		var p := Vector3(sin(a) * (0.24 + 0.015 * sin(i * 0.7)), 1.02 + cos(a) * 0.42, -0.07 - i * 0.0006 - 0.02 * sin(a * 0.5))
		if avant.is_finite():
			_tige(m, avant, p, 0.026, CHANVRE if i % 2 else CHANVRE.darkened(0.14))
		avant = p
	for i in 6:
		_tige(m, Vector3(-0.05 + i * 0.02, 1.38, -0.15), Vector3(-0.05 + i * 0.02, 1.1, -0.15), 0.028, CHANVRE.darkened(0.08 * (i % 2)))
	avant = Vector3(0.24, 1.0, -0.13)
	for i in 9:
		var p := Vector3(0.24 + 0.03 * sin(i * 0.8) + i * 0.008, 0.95 - i * 0.075, -0.13)
		_tige(m, avant, p, 0.026, CHANVRE if i % 2 else CHANVRE.darkened(0.14))
		avant = p
	for i in 7:                         # le bout rompu
		_tige(m, avant, avant + Vector3((i - 3) * 0.022, -0.1 - 0.02 * (i % 3), 0.012 * (i % 2)), 0.007, CHANVRE.lightened(0.15))


static func _roue(m: MeshKit) -> void:
	var c := Vector3(0, 0.88, 0)
	_anneau(m, c, 0.4, 0.52, 0.11, 36, FER)
	_anneau(m, c, 0.05, 0.13, 0.18, 18, FER.darkened(0.2))
	for i in 24:
		var a := TAU * i / 24.0
		m.box(Transform3D(Basis(Vector3.BACK, a), c + Vector3(cos(a), sin(a), 0) * 0.555), Vector3(0.1, 0.065, 0.1), FER.lightened(0.12))
	for i in 6:
		var a := TAU * i / 6.0
		_tige(m, c + Vector3(cos(a), sin(a), 0) * 0.1, c + Vector3(cos(a), sin(a), 0) * 0.43, 0.06, FER.darkened(0.1))
	for z: float in [-0.13, 0.13]:
		for s: float in [-1.0, 1.0]:
			_tige(m, Vector3(s * 0.5, -0.1, z), Vector3(0, 0.88, z), 0.07, VIEUX)
	_tige(m, Vector3(0, 0.88, -0.2), Vector3(0, 0.88, 0.2), 0.07, NOIR)
	m.at(Vector3(0, 0.12, 0), Vector3(1.7, 0.08, 0.06), NOIR)       # un bout de crémaillère
	for i in 13:
		m.at(Vector3(-0.78 + i * 0.13, 0.19, 0), Vector3(0.06, 0.07, 0.06), FER.darkened(0.15))


static func _banjo(m: MeshKit) -> void:
	for s: float in [-1.0, 1.0]:
		_tige(m, Vector3(s * 0.32, -0.2, -0.05), Vector3(0, 1.0, 0.2), 0.045, VIEUX)
	_tige(m, Vector3(0, -0.2, 0.55), Vector3(0, 1.0, 0.2), 0.045, VIEUX)
	_tige(m, Vector3(-0.26, 0.3, 0.02), Vector3(0.26, 0.3, 0.02), 0.04, VIEUX)
	var c := Vector3(0, 0.56, -0.05)
	_anneau(m, c, 0.0, 0.215, 0.07, 28, Color("7a4426"))
	_anneau(m, c - Vector3(0, 0, 0.03), 0.0, 0.2, 0.03, 28, TOILE)
	_anneau(m, c - Vector3(0, 0, 0.032), 0.2, 0.225, 0.045, 28, Color("c7ccd2"))
	m.at(Vector3(0, 1.08, -0.07), Vector3(0.05, 0.68, 0.035), Color("5a3220"))
	for i in 12:
		m.at(Vector3(0, 0.82 + i * 0.047, -0.09), Vector3(0.05, 0.006, 0.006), Color("c7ccd2"))
	m.at(Vector3(0, 1.5, -0.06), Vector3(0.085, 0.19, 0.03), Color("5a3220"))
	for y: float in [1.45, 1.54]:
		for s: float in [-1.0, 1.0]:
			m.at(Vector3(s * 0.06, y, -0.05), Vector3(0.04, 0.018, 0.018), Color("c7ccd2"))
	for i in 4:
		_tige(m, Vector3(-0.015 + i * 0.01, 0.5, -0.105), Vector3(-0.015 + i * 0.01, 1.42, -0.098), 0.0035, Color("dfe3e8"))
	m.at(Vector3(0, 0.49, -0.1), Vector3(0.09, 0.018, 0.02), BOIS)


static func _cabine(m: MeshKit, teinte: Color) -> void:
	for s: float in [-1.0, 1.0]:
		m.at(Vector3(s * 0.72, 0.75, 0), Vector3(0.09, 2.4, 0.09), VIEUX)
	_tige(m, Vector3(-0.9, 1.9, 0), Vector3(0.9, 1.9, 0), 0.05, NOIR)
	m.at(Vector3(0, 1.93, 0), Vector3(0.34, 0.05, 0.06), FER)
	for s: float in [-1.0, 1.0]:
		_anneau(m, Vector3(s * 0.12, 1.955, 0), 0.0, 0.045, 0.05, 12, NOIR)
	_tige(m, Vector3(0, 1.93, 0), Vector3(0, 1.36, 0), 0.05, FER)
	m.at(Vector3(0, 1.33, 0), Vector3(1.0, 0.07, 0.62), teinte.darkened(0.25))
	m.at(Vector3(0, 0.86, 0), Vector3(1.04, 0.34, 0.66), teinte)
	m.at(Vector3(0, 0.67, 0), Vector3(0.98, 0.05, 0.6), NOIR)
	m.at(Vector3(0, 1.17, 0), Vector3(0.98, 0.26, 0.6), VERRE)
	for x: float in [-0.51, -0.17, 0.17, 0.51]:
		for z: float in [-0.32, 0.32]:
			m.at(Vector3(x, 1.17, z), Vector3(0.035, 0.27, 0.03), teinte)
	m.at(Vector3(0, 0.98, -0.335), Vector3(1.05, 0.03, 0.012), TOILE)
	m.at(Vector3(0, 0.98, 0.335), Vector3(1.05, 0.03, 0.012), TOILE)
	m.at(Vector3(0, 0.85, -0.336), Vector3(0.012, 0.3, 0.01), teinte.darkened(0.4))


static func _affiche(m: MeshKit) -> void:
	for s: float in [-1.0, 1.0]:
		m.at(Vector3(s * 0.54, 0.65, 0), Vector3(0.08, 2.0, 0.08), VIEUX)
	m.at(Vector3(0, 1.08, -0.03), Vector3(1.0, 1.3, 0.04), BOIS)
	m.at(Vector3(0, 1.72, -0.03), Vector3(1.24, 0.07, 0.16), VIEUX)
	m.at(Vector3(0, 1.08, -0.054), Vector3(0.88, 1.18, 0.008), Color("efe2c4"))
	m.at(Vector3(0, 1.26, -0.06), Vector3(0.78, 0.74, 0.004), Color("8fb4c9"))
	var z := -0.064
	for t: Array in [[-0.39, 0.9, 0.05, 1.5, 0.3, Color("5e7fa8")], [-0.12, 0.9, 0.39, 1.38, 0.3, Color("466692")]]:
		var a := Vector3(t[0], t[1], z)
		var b := Vector3((float(t[0]) + float(t[2])) * 0.5, t[3], z)
		var c := Vector3(t[2], t[1], z)
		m.tri_out(a, b, c, Vector3(0, 1, 0), t[5])
		m.tri_out(b.lerp(a, 0.34) - Vector3(0, 0, 0.002), b - Vector3(0, 0, 0.002), b.lerp(c, 0.34) - Vector3(0, 0, 0.002), Vector3(0, 1, 0), TOILE)
		z -= 0.004
	m.quad_out(Vector3(-0.39, 0.9, z), Vector3(0.39, 0.9, z), Vector3(0.39, 0.92, z), Vector3(-0.39, 1.08, z), Vector3(0, 1, 0), TOILE)
	z -= 0.004                          # le skieur : quelques traits de pinceau
	_tige(m, Vector3(-0.2, 0.985, z), Vector3(0.22, 0.925, z), 0.012, NOIR)
	_tige(m, Vector3(0.0, 0.97, z), Vector3(0.06, 1.06, z), 0.03, NOIR)
	_tige(m, Vector3(0.06, 1.06, z), Vector3(0.0, 1.16, z), 0.045, Palette.VERMILION)
	_tige(m, Vector3(0.0, 1.14, z), Vector3(0.12, 1.08, z), 0.022, Palette.VERMILION)
	_tige(m, Vector3(0.12, 1.09, z), Vector3(-0.16, 1.0, z), 0.009, VIEUX)
	_anneau(m, Vector3(0.0, 1.21, z), 0.0, 0.03, 0.01, 12, Color("c98f6a"))


static func _aile(m: MeshKit) -> void:
	for x: float in [-0.85, 0.75]:
		for s: float in [-1.0, 1.0]:
			_tige(m, Vector3(x + s * 0.2, -0.2, 0.42), Vector3(x, 0.95, 0.12), 0.06, VIEUX)
		_tige(m, Vector3(x, -0.1, -0.35), Vector3(x, 0.95, 0.12), 0.06, VIEUX)
	var vert := Color("4d5f4c")
	# Plan debout, incliné vers l'arrière : corde de 0,95 m à l'emplanture, 0,5 m au bout arrondi.
	var b := Basis(Vector3.RIGHT, 0.55)
	var o := Vector3(0, 0.28, -0.22)
	var pas := [[-1.35, 0.0, 0.95], [-0.7, 0.02, 0.88], [0.0, 0.05, 0.8], [0.7, 0.08, 0.7], [1.15, 0.12, 0.6], [1.4, 0.24, 0.44], [1.5, 0.35, 0.34]]
	for i in pas.size() - 1:
		var p: Array = pas[i]
		var q: Array = pas[i + 1]
		var c: Array[Vector3] = []
		for e: Array in [p, q]:
			var ep := 0.055 * (float(e[2]) - float(e[1])) + 0.008
			for v: Vector3 in [Vector3(e[0], e[1], 0), Vector3(e[0], lerpf(e[1], e[2], 0.65), -ep), Vector3(e[0], e[2], 0), Vector3(e[0], lerpf(e[1], e[2], 0.65), ep)]:
				c.append(o + b * v)
		var mid := (c[0] + c[2] + c[4] + c[6]) * 0.25
		var t := vert if i % 2 else vert.lightened(0.04)
		m.quad_out(c[0], c[4], c[5], c[1], mid, t)
		m.quad_out(c[1], c[5], c[6], c[2], mid, t.lightened(0.05))
		m.quad_out(c[0], c[4], c[7], c[3], mid, Color("9aa39b"))
		m.quad_out(c[3], c[7], c[6], c[2], mid, Color("9aa39b"))
		if i == 0:
			m.quad_out(c[0], c[1], c[2], c[3], mid, Color("9aa39b"))
	for i in 5:                         # la peau déchirée, à l'emplanture
		var y := 0.1 + i * 0.17
		m.box(Transform3D(b * Basis(Vector3.BACK, 0.3 * (i % 3 - 1)), o + b * Vector3(-1.38 - 0.03 * (i % 2), y, -0.01)), Vector3(0.13, 0.05, 0.012), Color("aab2ad"))
	var rond := MeshKit.new()
	_anneau(rond, Vector3.ZERO, 0.0, 0.23, 0.012, 28, Color("b3322a"))
	var xf := Transform3D(b * Basis(Vector3.RIGHT, -0.05), o + b * Vector3(0.5, 0.36, -0.052))
	for i in range(0, rond.verts.size(), 3):
		m.tri_out(xf * rond.verts[i], xf * rond.verts[i + 1], xf * rond.verts[i + 2], xf.origin, rond.cols[i])


static func _baton(m: MeshKit) -> void:
	var bambou := Color("c9a856")
	var a := Vector3(-0.1, -0.35, 0.0)
	var b := Vector3(0.14, 1.95, 0.1)
	_tige(m, a, b, 0.036, bambou)
	for i in 8:
		var p := a.lerp(b, 0.2 + i * 0.105)
		_tige(m, p, p + (b - a).normalized() * 0.018, 0.047, bambou.darkened(0.25))
	_tige(m, b, b + (b - a).normalized() * 0.05, 0.05, VIEUX)
	# Un sac de toile posé au pied, pour que le bâton se remarque.
	m.blob(Vector3(0.34, 0.16, 0.02), Vector3(0.22, 0.24, 0.17), Color("7d7a58"))
	m.at(Vector3(0.34, 0.32, -0.02), Vector3(0.3, 0.05, 0.26), Color("66634a"))
	for s: float in [-1.0, 1.0]:
		m.at(Vector3(0.34 + s * 0.08, 0.2, -0.17), Vector3(0.03, 0.26, 0.02), VIEUX)


static func _siege(m: MeshKit) -> void:
	for s: float in [-1.0, 1.0]:
		m.at(Vector3(s * 0.66, 0.85, 0.1), Vector3(0.1, 2.6, 0.1), VIEUX)
	m.at(Vector3(0, 2.1, 0.1), Vector3(1.56, 0.11, 0.11), VIEUX)
	_tige(m, Vector3(-0.24, 2.05, 0.1), Vector3(-0.24, 0.98, 0.22), 0.045, FER)
	_tige(m, Vector3(-0.24, 0.98, 0.22), Vector3(-0.24, 0.55, 0.16), 0.045, FER)
	for x: float in [-0.24, 0.24]:
		_tige(m, Vector3(x, 0.55, 0.16), Vector3(x, 0.53, -0.28), 0.04, FER)
		_tige(m, Vector3(x, 0.55, 0.16), Vector3(x, 0.98, 0.22), 0.04, FER)
	for i in 4:
		m.at(Vector3(0, 0.585, 0.1 - i * 0.115), Vector3(0.54, 0.028, 0.095), BOIS)
	for i in 3:
		m.at(Vector3(0, 0.7 + i * 0.12, 0.15 + i * 0.016), Vector3(0.54, 0.095, 0.028), BOIS)


static func _traineau(m: MeshKit) -> void:
	for z: float in [-0.27, 0.27]:
		var pts: Array[Vector3] = [Vector3(-1.05, 0.04, z), Vector3(0.75, 0.04, z), Vector3(0.98, 0.12, z), Vector3(1.12, 0.3, z), Vector3(1.1, 0.46, z)]
		for i in pts.size() - 1:
			_tige(m, pts[i], pts[i + 1], 0.04, BOIS)
		for x: float in [-0.75, -0.25, 0.25, 0.7]:
			_tige(m, Vector3(x, 0.05, z), Vector3(x, 0.3, z * 0.92), 0.035, VIEUX)
		_tige(m, Vector3(-0.95, 0.3, z * 0.92), Vector3(1.1, 0.34, z * 0.92), 0.035, BOIS)
		_tige(m, Vector3(-0.8, 0.05, z), Vector3(-1.05, 1.0, z * 0.8), 0.036, BOIS)
		_tige(m, Vector3(-0.92, 0.55, z * 0.86), Vector3(0.7, 0.36, z * 0.92), 0.026, BOIS)
	for i in 13:
		m.at(Vector3(-0.85 + i * 0.14, 0.325, 0), Vector3(0.075, 0.02, 0.52), BOIS.lightened(0.06 * (i % 2)))
	_tige(m, Vector3(-1.05, 1.0, -0.25), Vector3(-1.05, 1.0, 0.25), 0.045, VIEUX)
	_tige(m, Vector3(1.11, 0.46, -0.29), Vector3(1.11, 0.46, 0.29), 0.04, BOIS)
	m.at(Vector3(-0.35, 0.47, 0), Vector3(0.5, 0.26, 0.4), Color("7d7a58"))
	m.at(Vector3(0.22, 0.43, 0), Vector3(0.42, 0.18, 0.38), VIEUX)
	for x: float in [-0.5, -0.2, 0.22]:
		m.at(Vector3(x, 0.47, 0), Vector3(0.022, 0.29, 0.43), CHANVRE)


static func _dossard(m: MeshKit) -> void:
	_poteau(m, 1.5)
	_tige(m, Vector3(-0.32, 1.44, -0.03), Vector3(0.32, 1.44, -0.03), 0.04, BOIS)
	m.at(Vector3(0, 1.13, -0.065), Vector3(0.54, 0.62, 0.025), TOILE)
	for s: float in [-1.0, 1.0]:
		_tige(m, Vector3(s * 0.2, 1.42, -0.065), Vector3(s * 0.23, 1.48, -0.02), 0.06, TOILE)
	m.at(Vector3(0, 1.37, -0.08), Vector3(0.545, 0.07, 0.012), Palette.VERMILION)
	m.at(Vector3(0, 0.88, -0.08), Vector3(0.545, 0.07, 0.012), Color("2f6fa8"))
