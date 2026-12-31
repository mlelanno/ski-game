class_name Kastelberg
extends Node3D
## Ferme-auberge du Kastelberg, dessinée d'après photos et vue aérienne : maison de pierre au grand toit dissymétrique,
## véranda, longue étable derrière, terrasse devant. Repère : +z vers la terrasse (sud-est), +x vers le parking,
## y = 0 au niveau de la terrasse. Les façades sud-ouest et nord-ouest, sans photo, restent sobres.

const LIEU := Vector2(2513.9, 2018.2)
const TOUR := 0.789
const LARGE := 8.55           ## demi-largeur de la maison
const LONG := 7.05            ## demi-longueur
const TERRASSE := Rect2(-9.0, 7.05, 17.5, 11.4)
const TOIT: Array[Vector2] = [Vector2(-9.1, 2.45), Vector2(-1.6, 7.35), Vector2(2.8, 4.95), Vector2(9.1, 2.95)]
const TOIT_ETABLE: Array[Vector2] = [Vector2(-6.6, 3.15), Vector2(-1.95, 4.75), Vector2(2.7, 3.15)]
const CHEMINEE := Vector3(0.4, 9.15, -4.4)

const PIERRES: Array[Color] = [Color("8f8779"), Color("a39888"), Color("7b756d"), Color("b1a593"), Color("6c6761"), Color("978a76"), Color("85807a")]
const JOINT := Color("a79d8d")
const TAILLE := Color("a8a094")       ## encadrements
const ROUGE := Color("9c2d34")        ## volets
const BRUN := Color("6a4030")         ## rives et gouttières
const TOLE_AV := Color("70423a")
const TOLE_AR := Color("935f41")
const TOLE_BLEUE := Color("8ea3b2")
const TOLE_GRISE := Color("9da6ab")
const PLANCHE := Color("b86a3b")      ## clôture neuve
const PIN := Color("a8683c")
const GRIS_BOIS := Color("8b8378")
const VITRE := Color(0.20, 0.26, 0.33, 0.4)   ## alpha < 0,5 : allumée la nuit

var station: StationData
var solids: Solids
var plancher := {}            ## dessus de la terrasse, à fouler
var fumee: Vector3
var _k := MeshKit.new()
var _r := RandomNumberGenerator.new()
var _neige := Modeles.neige()


## Vrai pour les emprises d'OpenStreetMap que ce modèle remplace.
static func couvre(id: String, b: Array) -> bool:
	return id == "la_bresse" and Vector2(b[0], b[1]).distance_to(LIEU) < 32.0


func setup(data: StationData, durs: Solids) -> void:
	station = data
	solids = durs
	_r.seed = 66187354
	transform = Transform3D(Basis(Vector3.UP, TOUR), Vector3(LIEU.x, 605.15, LIEU.y))
	_maison()
	_annexe()
	_veranda()
	_etable()
	_dehors()
	var n := MeshKit.instance(_k.mesh(true))
	n.visibility_range_end = 5000.0
	add_child(n)
	fumee = transform * CHEMINEE
	var c := transform * Vector3(TERRASSE.get_center().x, 0, TERRASSE.get_center().y)
	plancher = {"x": c.x, "z": c.z, "angle": -TOUR, "long": TERRASSE.size.x, "large": TERRASSE.size.y, "haut": c.y}


# ------------------------------------------------------------------- outils

func _dur(x0: float, x1: float, z0: float, z1: float, bas: float, haut: float, nom := "L'auberge du Kastelberg") -> void:
	if solids:
		var c := transform * Vector3((x0 + x1) * 0.5, 0, (z0 + z1) * 0.5)
		solids.add_box(c.x, c.z, x1 - x0, z1 - z0, -TOUR, c.y + bas, c.y + haut, nom)


## Sol naturel sous un point du repère.
func _sol(x: float, z: float) -> float:
	var p := transform * Vector3(x, 0, z)
	return station.height_at(p.x, p.z) - transform.origin.y


## Pied d'un mur vu de dehors : x vers la droite, z vers l'extérieur.
static func _face(dehors: Vector3, recul: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP.cross(dehors), Vector3.UP, dehors), dehors * recul)


static func _la(x: float, y: float, z := 0.0) -> Transform3D:
	return Transform3D(Basis(), Vector3(x, y, z))


## Hauteur d'un profil de toit en x.
static func _sous(profil: Array[Vector2], x: float) -> float:
	var i := 0
	while i < profil.size() - 2 and x > profil[i + 1].x:
		i += 1
	return lerpf(profil[i].y, profil[i + 1].y, (x - profil[i].x) / (profil[i + 1].x - profil[i].x))


## Mur en pierres apparentes. `o` : pied du mur ; `haut` donne la hauteur en x ; `trous` : ouvertures.
func _mur(o: Transform3D, x0: float, x1: float, bas: float, haut: Callable, trous: Array[Rect2] = []) -> void:
	var n := maxi(ceili((x1 - x0) / 0.5), 1)
	for i in n:
		var a := lerpf(x0, x1, float(i) / n)
		var b := lerpf(x0, x1, float(i + 1) / n)
		_k.quad(o * Vector3(a, bas, 0), o * Vector3(a, haut.call(a), 0), o * Vector3(b, haut.call(b), 0), o * Vector3(b, bas, 0), JOINT)
	var y := bas
	while y < 7.4:
		var h := _r.randf_range(0.20, 0.35)
		var x := x0
		while x < x1 - 0.05:
			var l := minf(_r.randf_range(0.28, 0.66), x1 - x)
			if x1 - x - l < 0.22:
				l = x1 - x
			_pierre(o, x, x + l, y, y + h, haut, trous)
			x += l
		y += h
	var e := 0.2
	for t in trous:
		var c := t.get_center()
		for b: Array in [[t.position.x - e * 0.5, c.y, e, t.size.y], [t.end.x + e * 0.5, c.y, e, t.size.y],
				[c.x, t.end.y + e * 0.5, t.size.x + e * 2.4, e], [c.x, t.position.y - e * 0.4, t.size.x + e * 2.4, e * 0.8]]:
			_k.box(o * _la(b[0], b[1], 0.06), Vector3(b[2], b[3], 0.16), TAILLE.darkened(_r.randf() * 0.12))


func _pierre(o: Transform3D, x0: float, x1: float, y0: float, y1: float, haut: Callable, trous: Array[Rect2]) -> void:
	for t in trous:
		var g := t.grow(0.17)
		if x0 < g.end.x and x1 > g.position.x and y0 < g.end.y and y1 > g.position.y:      # la pierre s'arrête à l'encadrement
			var a := maxf(x0, g.position.x)
			var b := minf(x1, g.end.x)
			for m: Array in [[x0, g.position.x, y0, y1], [g.end.x, x1, y0, y1], [a, b, y0, g.position.y], [a, b, g.end.y, y1]]:
				if m[1] - m[0] > 0.1 and m[3] - m[2] > 0.1:
					_pierre(o, m[0], m[1], m[2], m[3], haut, trous)
			return
	var j := 0.022
	var p: Array[Vector3] = []
	for c: Vector2 in [Vector2(x0 + j, y0 + j), Vector2(x0 + j, y1 - j), Vector2(x1 - j, y1 - j), Vector2(x1 - j, y0 + j)]:
		c += Vector2(_r.randf_range(-0.012, 0.03) * signf(x1 + x0 - 2.0 * c.x), _r.randf_range(-0.012, 0.03) * signf(y0 + y1 - 2.0 * c.y))
		p.append(Vector3(c.x, minf(c.y, float(haut.call(c.x)) - 0.03), _r.randf_range(0.05, 0.075)))
	if p[1].y - p[0].y < 0.03 or p[2].y - p[3].y < 0.03:
		return
	_k.quad(o * p[0], o * p[1], o * p[2], o * p[3], PIERRES[_r.randi() % PIERRES.size()].lightened(_r.randf() * 0.10))


## Fenêtre blanche à deux vantaux ; volets rouges ouverts, jardinière de sapin et de baies.
func _fenetre(o: Transform3D, t: Rect2, volets := true, jardiniere := true, croix := true) -> void:
	var c := t.get_center()
	var f := o * _la(c.x, c.y)
	_k.box(f, Vector3(t.size.x, t.size.y, 0.03), VITRE)
	var m := 0.07
	var cadre := [[-t.size.x * 0.5 + m * 0.5, 0.0, m, t.size.y], [t.size.x * 0.5 - m * 0.5, 0.0, m, t.size.y],
		[0.0, t.size.y * 0.5 - m * 0.5, t.size.x, m], [0.0, -t.size.y * 0.5 + m * 0.5, t.size.x, m], [0.0, 0.0, m * 1.3, t.size.y]]
	if croix:
		cadre.append([0.0, t.size.y * 0.12, t.size.x, m * 0.7])
	for b: Array in cadre:
		_k.box(f * _la(b[0], b[1], 0.035), Vector3(b[2], b[3], 0.05), Palette.PAPER)
	if volets:
		for s: float in [-1.0, 1.0]:
			_volet(o * _la(c.x + s * (t.size.x * 0.5 + 0.33), c.y), t.size.y + 0.16)
	if jardiniere:
		var j := f * _la(0, -t.size.y * 0.5 - 0.02, 0.27)
		_k.box(j, Vector3(t.size.x * 0.92, 0.17, 0.2), PIN.darkened(0.35))
		for i in 7:
			var q := Vector3((i - 3) * t.size.x * 0.13, 0.14 + _r.randf() * 0.06, _r.randf_range(-0.03, 0.1))
			_k.blob(j * q, Vector3(0.12, 0.11, 0.12), Palette.SPRUCE_LIT.darkened(_r.randf() * 0.2))
			_k.blob(j * (q + Vector3(_r.randf_range(-0.06, 0.06), 0.06, 0.08)), Vector3(0.065, 0.06, 0.065), Color("c8283a"))


func _volet(f: Transform3D, h: float) -> void:
	_k.box(f * _la(0, 0, 0.14), Vector3(0.56, h, 0.05), ROUGE)
	for x: float in [-0.093, 0.093]:
		_k.box(f * _la(x, 0, 0.168), Vector3(0.012, h, 0.006), ROUGE.darkened(0.35))
	for y: float in [-0.32, 0.32]:
		_k.box(f * _la(0, y * h, 0.178), Vector3(0.50, 0.09, 0.03), ROUGE.lightened(0.08))


## Pan de toit de `a` à `b` (x, y), en bandes de tôle le long de z.
func _pan(a: Vector2, b: Vector2, z0: float, z1: float, couleur: Callable, pas := 1.25) -> void:
	var u := (b - a).normalized()
	var ep := Vector2(-u.y, u.x) * 0.2
	var p := func(q: Vector2, z: float) -> Vector3: return Vector3(q.x, q.y, z)
	var dedans: Vector3 = p.call((a + b + ep) * 0.5, (z0 + z1) * 0.5)
	for z: float in [z0, z1]:
		_k.quad_out(p.call(a, z), p.call(b, z), p.call(b + ep, z), p.call(a + ep, z), dedans, BRUN)
	for q: Vector2 in [a, b]:
		_k.quad_out(p.call(q, z0), p.call(q, z1), p.call(q + ep, z1), p.call(q + ep, z0), dedans, BRUN)
	_k.quad_out(p.call(a, z0), p.call(a, z1), p.call(b, z1), p.call(b, z0), dedans, BRUN.darkened(0.3))
	var tour := Basis(Vector3(u.x, u.y, 0), Vector3(-u.y, u.x, 0), Vector3.BACK)
	var n := maxi(roundi((z1 - z0) / pas), 1)
	for i in n:
		var s := lerpf(z0, z1, float(i) / n)
		var e := lerpf(z0, z1, float(i + 1) / n)
		var teinte: Color = couleur.call((s + e) * 0.5)
		_k.quad_out(p.call(a + ep, s), p.call(b + ep, s), p.call(b + ep, e), p.call(a + ep, e), dedans, teinte.lightened(_r.randf() * 0.07))
		if i > 0:
			_k.box(Transform3D(tour, p.call((a + b) * 0.5 + ep * 1.08, s)), Vector3(a.distance_to(b), 0.035, 0.05), teinte.darkened(0.12))


## Neige restée sur un pan : du bas jusqu'à une limite irrégulière, comprise dans `part` de la pente.
func _couche(bas: Vector2, haut: Vector2, z0: float, z1: float, part: Vector2, ep: float) -> void:
	var d := haut - bas
	var h := d.normalized().orthogonal()
	h *= signf(h.y)
	var n := ceili((z1 - z0) / 0.8)
	var rangs := []
	var limite := _r.randf()
	for i in n + 1:
		limite = clampf(limite + _r.randf_range(-0.28, 0.28), 0.0, 1.0)
		var plein := 0.0 if i == 0 or i == n else 1.0
		var t0 := _r.randf_range(0.015, 0.035)
		var t1 := maxf(lerpf(part.x, part.y, limite), t0 + 0.05)
		var rang: Array[Vector3] = []
		for c: Vector2 in [Vector2(t0, 0.0), Vector2(t0 + 0.015, 0.8), Vector2(lerpf(t0, t1, 0.35), 1.0), Vector2(lerpf(t0, t1, 0.8), 0.7), Vector2(t1, 0.0)]:
			var q := bas + d * c.x + h * (0.205 + ep * c.y * plein)
			rang.append(Vector3(q.x, q.y, lerpf(z0, z1, float(i) / n)))
		rangs.append(rang)
	var dessous := Vector3(d.x, d.y, 0) * 0.5 - Vector3(h.x, h.y, 0) * 4.0
	for i in n:
		for j in 4:
			_k.quad_out(rangs[i][j], rangs[i][j + 1], rangs[i + 1][j + 1], rangs[i + 1][j], rangs[i][0] + dessous, _neige)


# ------------------------------------------------------------------- maison

func _maison() -> void:
	var av := _face(Vector3.BACK, LONG)
	var trous: Array[Rect2] = [Rect2(-5.5, 1.0, 1.0, 1.25), Rect2(-3.2, 1.0, 1.0, 1.25), Rect2(-0.5, 1.0, 1.0, 1.25), Rect2(5.55, 0.75, 1.15, 1.55),
		Rect2(-4.25, 3.75, 0.9, 1.05), Rect2(-1.75, 3.75, 0.9, 1.05), Rect2(2.4, 0.05, 1.05, 2.2), Rect2(2.72, 3.35, 0.62, 0.55), Rect2(-1.75, 6.1, 0.3, 0.2)]
	_mur(av, -6.6, LARGE, -1.6, func(x: float) -> float: return _sous(TOIT, x), trous)
	for i in 6:
		_fenetre(av, trous[i])
	_fenetre(av, trous[6], false, false, false)
	_fenetre(av, trous[7], false, false)
	_k.box(av * _la(-1.6, 6.2, 0.02), Vector3(0.3, 0.2, 0.03), Palette.INK)
	_k.box(av * _la(2.92, -0.02, 0.35), Vector3(1.5, 0.12, 0.6), TAILLE)
	_enseigne(av)
	_k.box(av * _la(4.42, 1.5, 0.13), Vector3(1.05, 0.76, 0.1), PIN.darkened(0.2))      # la carte
	for x: float in [4.2, 4.64]:
		_k.box(av * _la(x, 1.5, 0.185), Vector3(0.36, 0.56, 0.02), Palette.PAPER)
		for i in 4:
			_k.box(av * _la(x, 1.68 - i * 0.11, 0.197), Vector3(0.24, 0.022, 0.006), Palette.STEEL)
	# Mur bas du parking : deux fenêtres vers le fond
	var est := _face(Vector3.RIGHT, LARGE)
	trous = [Rect2(1.0, 1.1, 1.15, 1.25), Rect2(4.1, 1.1, 1.15, 1.25)]
	_mur(est, -LONG, LONG, -0.9, func(_x: float) -> float: return 3.05, trous)
	for t in trous:
		_fenetre(est, t, true, false)
	var ar := _face(Vector3.FORWARD, LONG)
	trous = [Rect2(-7.0, 1.2, 0.9, 0.95), Rect2(0.6, 3.75, 0.9, 1.05)]
	_mur(ar, -LARGE, LARGE, -1.0, func(x: float) -> float: return _sous(TOIT, -x), trous)
	for t in trous:
		_fenetre(ar, t, true, false)
	_mur(_face(Vector3.LEFT, LARGE), -LONG, 4.4, -1.6, func(_x: float) -> float: return 2.75)
	# Toit : moitié avant brun-rouge, moitié arrière plus orangée
	for i in 3:
		_pan(TOIT[i], TOIT[i + 1], -LONG - 0.55, LONG + 0.75, func(z: float) -> Color: return TOLE_AV if z > 0.2 else TOLE_AR)
	_k.at(Vector3(TOIT[1].x, TOIT[1].y + 0.2, 0.1), Vector3(0.36, 0.09, LONG * 2.0 + 1.3), BRUN)
	for z: float in [LONG + 0.35, -LONG - 0.3]:      # abouts de pannes sous la rive
		for x: float in [-7.2, -4.4, 0.8, 3.0, 6.0]:
			_k.at(Vector3(x, _sous(TOIT, x) - 0.12, z), Vector3(0.17, 0.2, 0.7), BRUN.darkened(0.15))
	_couche(TOIT[3], TOIT[2], -LONG - 0.45, LONG + 0.65, Vector2(0.55, 0.98), 0.24)
	_couche(TOIT[2], TOIT[1], -LONG - 0.45, -1.2, Vector2(0.10, 0.34), 0.13)
	_couche(TOIT[0], TOIT[1], -LONG - 0.45, LONG + 0.65, Vector2(0.18, 0.46), 0.20)
	_cheminees()
	_dur(-LARGE, LARGE, -LONG, LONG, -3.0, 3.0)
	_dur(-6.2, 4.2, -LONG, LONG, 3.0, 4.6)
	_dur(-4.0, 1.0, -LONG, LONG, 4.6, 6.6)


## Annexe basse contre le mur sud-ouest.
func _annexe() -> void:
	var toit: Array[Vector2] = [Vector2(-13.9, 1.05), Vector2(-9.0, 2.45)]
	_pan(toit[0], toit[1], -4.8, 4.7, func(_z: float) -> Color: return TOLE_AV)
	_couche(toit[0], toit[1], -4.7, 4.6, Vector2(0.55, 0.9), 0.24)
	var trous: Array[Rect2] = [Rect2(-12.0, 0.0, 0.8, 0.8)]
	_mur(_face(Vector3.BACK, 4.4), -13.6, -LARGE, -2.4, func(x: float) -> float: return _sous(toit, x), trous)
	_fenetre(_face(Vector3.BACK, 4.4), trous[0], false, false)
	_mur(_face(Vector3.FORWARD, 4.5), LARGE, 13.6, -2.4, func(x: float) -> float: return _sous(toit, -x))
	_mur(_face(Vector3.LEFT, 13.6), -4.5, 4.4, -2.4, func(_x: float) -> float: return 1.12)
	_dur(-13.6, -LARGE, -4.5, 4.4, -4.0, 1.5)


func _enseigne(av: Transform3D) -> void:
	var o := av * _la(-2.65, 3.03, 0.13)
	_k.box(o, Vector3(1.75, 0.58, 0.07), Palette.WOOD_OLD)
	_k.box(o * Transform3D(Basis(Vector3.BACK, 0.10), Vector3(-0.12, 0.02, 0.01)), Vector3(1.78, 0.46, 0.07), Palette.WOOD_OLD.lightened(0.06))
	var font := UiKit.font(900)
	for l: Array in [["KASTELBERG", 0.10, 0.31], ["FERME AUBERGE", -0.15, 0.17]]:
		var t := Label3D.new()
		var place := font.get_string_size(l[0], HORIZONTAL_ALIGNMENT_CENTER, -1, 64)
		Texte3D.regler(t, {text = l[0], font = font, font_size = 64, outline_size = 0, modulate = Color("f0dcae"), double_sided = false, shaded = true,
			pixel_size = minf(float(l[2]) / place.y * 1.3, 1.55 / place.x), texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC})
		t.transform = o * _la(0, l[1], 0.055)
		t.visibility_range_end = 120.0
		add_child(t)


func _cheminees() -> void:
	# Le gros conduit rouille à chapeau noir, près du faîte : c'est lui qui fume.
	var o := Vector3(CHEMINEE.x, _sous(TOIT, CHEMINEE.x), CHEMINEE.z)
	_k.cone(o - Vector3(0, 0.2, 0), 0.42, 0.37, 2.1, 10, Color("734838"))
	_k.cone(o + Vector3(0, 1.9, 0), 0.40, 0.22, 0.4, 10, Color("5d3a31"))
	_k.cone(o + Vector3(0, 2.3, 0), 0.25, 0.27, 0.4, 10, Color("2b2b30"))
	# Conduit en caisson de tôle, tube inox
	o = Vector3(3.6, _sous(TOIT, 3.6), 2.4)
	_k.at(o + Vector3(0, 0.9, 0), Vector3(0.6, 1.9, 0.6), Color("7f6a60"), Color("5a4a44"))
	_k.at(o + Vector3(0.31, 0.75, 0), Vector3(0.03, 1.2, 0.42), Color("aab4bd"))
	_k.cone(o + Vector3(0, 1.85, 0), 0.11, 0.11, 1.25, 8, Color("c3cad0"))
	_k.cone(o + Vector3(0, 3.1, 0), 0.18, 0.08, 0.22, 8, Color("4b5058"))
	# Hotte de la cuisine à capot blanc
	o = Vector3(3.0, _sous(TOIT, 3.0), -4.3)
	_k.at(o + Vector3(0, 0.6, 0), Vector3(0.95, 1.1, 0.95), Color("6b4636"))
	_k.cone(o + Vector3(0, 1.15, 0), 0.72, 0.50, 0.5, 8, Palette.PAPER)
	for q: Vector2 in [Vector2(1.4, -1.7), Vector2(4.6, -5.6)]:      # fenêtres de toit
		var i := 1 if q.x < TOIT[2].x else 2
		var u := (TOIT[i + 1] - TOIT[i]).normalized()
		var xf := Transform3D(Basis(Vector3(u.x, u.y, 0), Vector3(-u.y, u.x, 0), Vector3.BACK), Vector3(q.x, _sous(TOIT, q.x) + 0.25, q.y))
		_k.box(xf, Vector3(1.15, 0.14, 0.85), Color("3b3f47"))
		_k.box(xf * _la(0, 0.075), Vector3(0.95, 0.02, 0.66), Color(VITRE.lightened(0.15), 0.4))


## Angle vitré sous la descente du toit : poteaux de bois, porte, imposte en biais.
func _veranda() -> void:
	var z := LONG - 0.25
	var g := -8.55
	var d := -6.62
	var m := (g + d) * 0.5
	for c: Vector3 in [Vector3(g, 2.55, z), Vector3(d, 3.85, z), Vector3(g, 2.55, 4.5), Vector3(m - 0.25, 3.15, z)]:
		_k.at(Vector3(c.x, c.y * 0.5 - 0.6, c.z), Vector3(0.2, c.y + 1.2, 0.2), PIN)
	_k.quad(Vector3(g, 0, z), Vector3(g, 2.6, z), Vector3(d, 3.9, z), Vector3(d, 0, z), VITRE)
	_k.quad(Vector3(g, 0, 4.5), Vector3(g, 2.6, 4.5), Vector3(g, 2.6, z), Vector3(g, 0, z), VITRE)
	_k.at(Vector3(m, -0.7, (z + 4.5) * 0.5), Vector3(d - g, 1.4, z - 4.5), TAILLE)
	_k.at(Vector3(m, 2.15, z + 0.02), Vector3(d - g, 0.12, 0.16), PIN)
	for y: float in [0.9, 2.15]:
		_k.at(Vector3(g, y, (z + 4.5) * 0.5), Vector3(0.13, 0.1, z - 4.5), PIN)
	for b: Array in [[-7.57, 1.05, 0.09, 2.1], [-6.78, 1.05, 0.09, 2.1], [-7.15, 0.12, 0.8, 0.24], [-7.15, 0.95, 0.8, 0.07]]:      # porte
		_k.at(Vector3(b[0], b[1], z + 0.05), Vector3(b[2], b[3], 0.07), Color("5a3b2e"))
	_k.quad(Vector3(d, -0.2, z), Vector3(d, 3.9, z), Vector3(d, 3.9, LONG), Vector3(d, -0.2, LONG), JOINT)


# ------------------------------------------------------------------- étable

func _etable() -> void:
	var z0 := -43.0
	var z1 := -7.9
	var m := (z0 + z1) * 0.5
	var crepi := Color("b9b2a4")
	for c: Vector2 in [Vector2(-6.15, -1.0), Vector2(2.25, 1.0)]:      # longs murs crépis, soubassement, petites fenêtres
		_k.at(Vector3(c.x, 0.9, m), Vector3(0.3, 4.7, z1 - z0), crepi)
		_k.at(Vector3(c.x, -0.5, m), Vector3(0.36, 2.6, z1 - z0), PIERRES[2])
		for i in 9:
			var z := z0 + 2.6 + i * 3.8
			if c.y < 0.0 or z < -12.0:
				_k.at(Vector3(c.x + c.y * 0.13, 2.2, z), Vector3(0.08, 0.62, 1.05), Palette.PAPER)
				_k.at(Vector3(c.x + c.y * 0.15, 2.2, z), Vector3(0.08, 0.48, 0.9), VITRE)
	for z: float in [z0, z1]:
		for i in 9:
			var a := lerpf(-6.3, 2.4, i / 9.0)
			var b := lerpf(-6.3, 2.4, (i + 1) / 9.0)
			_k.quad_out(Vector3(a, -1.5, z), Vector3(a, _sous(TOIT_ETABLE, a), z), Vector3(b, _sous(TOIT_ETABLE, b), z), Vector3(b, -1.5, z),
				Vector3(-2, 1, m), PIN.darkened(0.3 + 0.06 * (i % 2)))
	_k.at(Vector3(-0.8, 1.35, z0 - 0.05), Vector3(2.4, 2.5, 0.12), PIN.darkened(0.45))
	_pan(TOIT_ETABLE[0], TOIT_ETABLE[1], z0 - 0.4, z1 - 0.1, func(z: float) -> Color: return Color("8a5145") if z > -13.0 else Color("a8705c"), 1.0)
	_pan(TOIT_ETABLE[1], TOIT_ETABLE[2], z0 - 0.4, z1 - 0.1, func(_z: float) -> Color: return TOLE_BLEUE, 1.0)
	_couche(TOIT_ETABLE[2], TOIT_ETABLE[1], z0 - 0.3, z1 - 3.0, Vector2(0.35, 0.95), 0.24)
	_couche(TOIT_ETABLE[0], TOIT_ETABLE[1], z0 - 0.3, z1 - 0.3, Vector2(0.18, 0.60), 0.20)
	_dur(-6.3, 2.4, z0, z1, -3.0, 3.6)
	# Lien vitré avec la maison, appentis de tôle, abri du bout
	var tole := func(_z: float) -> Color: return TOLE_GRISE
	_k.at(Vector3(1.2, 1.2, -7.6), Vector3(2.6, 3.4, 1.2), crepi)
	_pan(Vector2(0.2, 3.35), Vector2(3.4, 2.75), -10.6, -7.6, func(_z: float) -> Color: return Color("a9c3cf"), 0.9)
	_k.at(Vector3(3.2, 1.0, -9.1), Vector3(0.12, 3.4, 2.8), VITRE)
	_dur(-0.2, 3.3, -10.5, -LONG, -2.0, 3.0)
	_pan(Vector2(-10.4, 1.3), Vector2(-6.4, 2.75), -19.0, -14.0, tole, 0.7)
	_couche(Vector2(-10.4, 1.3), Vector2(-6.4, 2.75), -18.9, -14.1, Vector2(0.4, 0.8), 0.2)
	for z: float in [-18.7, -16.5, -14.3]:
		_k.at(Vector3(-10.1, 0.0, z), Vector3(0.16, 2.7, 0.16), GRIS_BOIS)
	_k.at(Vector3(-8.3, -0.2, -18.8), Vector3(3.7, 3.3, 0.1), GRIS_BOIS.darkened(0.15))
	_dur(-10.4, -6.3, -19.0, -14.0, -3.0, 1.6)
	_k.at(Vector3(-4.8, 0.9, -44.4), Vector3(3.0, 3.2, 2.8), GRIS_BOIS.darkened(0.2))
	_pan(Vector2(-6.6, 2.45), Vector2(-3.0, 2.85), -46.0, -43.1, tole, 0.9)
	_couche(Vector2(-6.6, 2.45), Vector2(-3.0, 2.85), -45.9, -43.4, Vector2(0.85, 0.96), 0.26)
	_dur(-6.3, -3.3, -45.8, -43.0, -3.0, 2.7)


# ------------------------------------------------------------------- dehors

func _dehors() -> void:
	# Terrasse pavée, déneigée, sur son mur de soutènement
	var t := TERRASSE
	var n := Vector2i(14, 9)
	for i in n.x:
		for j in n.y:
			var a := t.position + t.size * Vector2(i, j) / Vector2(n)
			var b := a + t.size / Vector2(n)
			var bord := i == 0 or i == n.x - 1 or j == n.y - 1
			var c := _neige if bord else Color("b9ab9a").lightened(_r.randf() * 0.12).lerp(_neige, 0.55 if _r.randf() < 0.22 else 0.12)
			_k.quad(Vector3(a.x, 0, b.y), Vector3(a.x, 0, a.y), Vector3(b.x, 0, a.y), Vector3(b.x, 0, b.y), c)
	var ras := func(_x: float) -> float: return 0.0
	_mur(_face(Vector3.BACK, t.end.y), t.position.x, t.end.x, -3.2, ras)
	_mur(_face(Vector3.LEFT, -t.position.x), t.position.y - 2.4, t.end.y, -3.2, ras)
	_mur(_face(Vector3.RIGHT, t.end.x), -t.end.y, -t.position.y, -1.4, ras)
	_dur(t.position.x, t.end.x, t.position.y, t.end.y, -5.0, 0.0, "La terrasse")
	# Clôture de planches orangées, ouverte devant l'entrée côté parking
	var coin := t.end - Vector2(0.15, 0.15)
	var autre := Vector2(t.position.x + 0.15, coin.y)
	_cloture(autre, coin)
	_cloture(coin, Vector2(coin.x, 11.6))
	_cloture(autre, Vector2(autre.x, 8.2))
	_barriere()
	for i in 34:      # pierres sèches au pied du mur, côté parking
		var x := LARGE + 0.45 + _r.randf() * 0.9
		var z := _r.randf_range(-1.2, 6.6)
		var s := _r.randf_range(0.16, 0.36)
		_k.blob(Vector3(x, _sol(x, z) + s * 0.45, z), Vector3(s * 1.25, s * 0.8, s), PIERRES[_r.randi() % 7].lightened(0.08), _neige if i % 3 else Color.TRANSPARENT)
	# Poteau des sentiers sur le talus
	var m := Vector3(14.0, _sol(14.0, -4.0), -4.0)
	_k.cone(m - Vector3(0, 0.3, 0), 0.055, 0.05, 3.9, 8, Color("b4bcc2"))
	_k.at(m + Vector3(0.32, 3.25, 0), Vector3(0.75, 0.17, 0.05), Palette.PAPER)
	_k.at(m + Vector3(-0.25, 3.0, 0), Vector3(0.6, 0.17, 0.05), Palette.PAPER)
	_k.at(m + Vector3(-0.02, 3.55, 0), Vector3(0.24, 0.3, 0.2), Color("2b2b30"))
	_dur(m.x - 0.1, m.x + 0.1, m.z - 0.1, m.z + 0.1, m.y - 0.5, m.y + 3.5, "Un poteau")


func _cloture(a: Vector2, b: Vector2) -> void:
	var n := maxi(roundi(a.distance_to(b) / 2.4), 1)
	var tour := Basis(Vector3.UP, -(b - a).angle())
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		_k.at(Vector3(p.x, 0.58, p.y), Vector3(0.13, 1.16, 0.13), PLANCHE.darkened(0.2), _neige)
	for i in n:
		var c := a.lerp(b, (i + 0.5) / n)
		for k in 3:
			_k.box(Transform3D(tour, Vector3(c.x, 0.26 + k * 0.29, c.y)), Vector3(a.distance_to(b) / n, 0.21, 0.05),
				PLANCHE.darkened(_r.randf() * 0.12), _neige if k == 2 else Color.TRANSPARENT)
	var bas := a.min(b)
	var haut := a.max(b)
	_dur(bas.x - 0.06, haut.x + 0.06, bas.y - 0.06, haut.y + 0.06, 0.0, 1.05, "Une clôture")


## Vieille barrière de bois gris dans le pré, en contrebas.
func _barriere() -> void:
	var avant := Vector3.INF
	for i in 6:
		var x := -7.0 + i * 2.6
		var z := 26.5 + 0.35 * absf(i - 2.5)
		var p := Vector3(x, _sol(x, z), z)
		_k.box(Transform3D(Basis(Vector3.BACK, _r.randf_range(-0.05, 0.05)), p + Vector3(0, 0.45, 0)), Vector3(0.17, 1.5, 0.17), GRIS_BOIS, _neige)
		if avant != Vector3.INF:
			for y: float in [0.5, 1.0]:
				_k.box(MeshKit.between(avant + Vector3(0, y, 0.1), p + Vector3(0, y, 0.1), 0.12), Vector3.ONE, GRIS_BOIS.lightened(0.05))
			var a := transform * avant
			var b := transform * p
			if solids:
				solids.add_box((a.x + b.x) * 0.5, (a.z + b.z) * 0.5, Vector2(a.x - b.x, a.z - b.z).length(), 0.2, atan2(b.z - a.z, b.x - a.x),
					minf(a.y, b.y) - 0.3, minf(a.y, b.y) + 1.1, "Une barrière")
		avant = p
