class_name Eclairage
extends Node3D
## Lumières de la nuit : lampadaires, pistes éclairées, gares, dameuses, phares des voitures, lampe frontale.
## Chaque ampoule a son halo ; seules les plus proches du joueur éclairent vraiment, avec une réserve de lampes
## qui passent de l'une à l'autre en fondu. Une seule porte une ombre : la frontale.

const CASE := 64.0
const LAMPES := 16
const PROJECTEURS := 12
const PHARES := 4                 ## voitures dont les phares éclairent la route
const CHAUD := Color(1.0, 0.76, 0.48)
const BLANC := Color(0.90, 0.95, 1.0)


class Source:
	var p := Vector3.ZERO
	var vers := Vector3.ZERO       ## nul : lampe ronde ; sinon axe du projecteur
	var couleur := CHAUD
	var portee := 15.0
	var energie := 1.0
	var piste := false             ## éteinte hors des heures de la piste


var solids: Solids
var station: StationData
var monde: World                   ## donné par World
var frontale := false
var ski := Vector2.ZERO            ## heures d'ouverture du soir, ou zéro
var feux := Vector2(16.5, 20.0)    ## heures d'allumage des pistes éclairées
var sources := 0
var masts: Array[Transform3D] = []
var _cases := {}                   ## Vector2i(CASE) -> Array[Source]
var _lampes: Array[Light3D] = []
var _tient: Array[Source] = []     ## source de chaque lampe de la réserve
var _voulues := {}                 ## Source -> vrai
var _phares: Array[SpotLight3D] = []
var _front := SpotLight3D.new()
var _halos: MultiMeshInstance3D
var _halos_piste: MultiMeshInstance3D
var _choix := 0.0


func setup(data: StationData) -> void:
	station = data
	var doc := Routes.lire(data.id)
	var lot := {}
	for l: Array in doc.get("lampes", []):
		_lampadaire(l, lot)
	for p: Array in monde.props.poses:
		var nom := String(p[0])
		var xf: Transform3D = p[1]
		if nom == "lampadaire":
			_ajouter(xf * Vector3(0.5, 3.05, 0.0), Vector3.ZERO, CHAUD, 15.0, 0.55)
		elif nom == "dameuse":
			_ajouter(xf * Vector3(0, 2.7, 1.9), (xf.basis.z - xf.basis.y * 0.18).normalized(), BLANC, 45.0, 1.6)
	for l in monde.lifts._loops:
		for q: Vector3 in [l.bottom, l.top]:
			_ajouter(q + Vector3(0, 4.6, 0), Vector3.ZERO, CHAUD.lerp(BLANC, 0.5), 20.0, 0.7)
	for m: Array in doc.get("projecteurs", []):
		_mat(m, lot)
	var mat := Modeles.matiere([Palette.WOOD_NEW], [Palette.WOOD_NEW], Vector2(-1.0, 1e9), "objets")
	for c: Vector2i in lot:
		var n := Node3D.new()
		add_child(n)
		var ici: Modeles.Lot = lot[c]
		ici.noeuds(n, mat, 10.0)
		for g: GeometryInstance3D in n.get_children():
			g.visibility_range_end = 420.0 + ici.boite.size.length() * 0.5
	var soir: Variant = doc.get("soir")
	if soir is Dictionary:
		if soir.get("ski") is Array:
			ski = Vector2(soir.ski[0], soir.ski[1])
			feux = Vector2(ski.x - 0.5, ski.y + 0.5)
		for t in monde.foule.traces:
			t.eclairee = t.nom in soir.pistes
	_halos = _lueurs(false)
	_halos_piste = _lueurs(true)
	for i in LAMPES + PROJECTEURS:
		var o: Light3D = OmniLight3D.new() if i < LAMPES else SpotLight3D.new()
		o.visible = false
		o.light_specular = 0.3
		o.light_volumetric_fog_energy = 0.0
		add_child(o)
		_lampes.append(o)
		_tient.append(null)
	for i in PHARES:
		var s := SpotLight3D.new()
		s.spot_range = 32.0
		s.spot_angle = 34.0
		s.spot_attenuation = 0.5
		s.light_color = Color(1.0, 0.95, 0.86)
		s.light_volumetric_fog_energy = 0.0
		s.visible = false
		add_child(s)
		_phares.append(s)
	_front.spot_range = 45.0
	_front.spot_angle = 44.0
	_front.spot_attenuation = 0.45
	_front.spot_angle_attenuation = 1.1
	_front.light_color = Color(0.93, 0.96, 1.0)
	_front.shadow_enabled = true
	_front.shadow_bias = 0.05
	_front.light_volumetric_fog_energy = 0.0
	_front.visible = false
	add_child(_front)


func _ajouter(p: Vector3, vers: Vector3, couleur: Color, portee: float, energie: float, piste := false) -> void:
	var s := Source.new()
	s.p = p
	s.vers = vers
	s.couleur = couleur
	s.portee = portee
	s.energie = energie
	s.piste = piste
	var c := Vector2i((Vector2(p.x, p.z) / CASE).floor())
	if not _cases.has(c):
		_cases[c] = []
	_cases[c].append(s)
	sources += 1


func _poser(nom: StringName, xf: Transform3D, lot: Dictionary) -> void:
	var o := Vector2(xf.origin.x, xf.origin.z)
	var c := Vector2i((o / 256.0).floor())
	if not lot.has(c):
		lot[c] = Modeles.Lot.new()
	lot[c].pose(nom, xf, o, float(hash(o) % 80) * 0.1, Modeles.teintes(0, 0))
	for v in Volumes.monde(nom, xf):
		if v.rond:
			solids.add_round(v.x, v.z, v.long * 0.5, v.bas, v.haut, v.nom)
		else:
			solids.add_box(v.x, v.z, v.long, v.large, v.angle, v.bas, v.haut, v.nom)


func _lampadaire(l: Array, lot: Dictionary) -> void:
	var p := station.ground(l[0], l[1])
	if not station.inside(p.x, p.z, 20.0) or solids.touch(p + Vector3(0, 0.1, 0), 0.35, 3.0):
		return
	var c := cos(l[2])
	var s := sin(l[2])
	var xf := Transform3D(Basis(Vector3(c, 0, s), Vector3.UP, Vector3(-s, 0, c)), p)
	if Volumes.monde(&"lampadaire", xf).any(monde.lifts.gene):
		return
	_poser(&"lampadaire", xf, lot)
	_ajouter(xf * Vector3(0.5, 3.05, 0.0), Vector3.ZERO, CHAUD, 15.0, 0.55)


## Mât de piste éclairée : reculé jusqu'au bord, hors de la neige damée et des arbres.
func _mat(m: Array, lot: Dictionary) -> void:
	var d := Vector2.from_angle(m[2])
	var q := Vector2(m[0], m[1])
	for i in 22:
		if _place(q):
			var p := station.ground(q.x, q.y)
			var xf := Transform3D(Basis(Vector3(d.y, 0, -d.x), Vector3.UP, Vector3(d.x, 0, d.y)), p)
			_poser(&"projecteur", xf, lot)
			masts.append(xf)
			var vise := station.ground(q.x + d.x * 17.0, q.y + d.y * 17.0)
			var o := xf * Vector3(0, 9.0, 0.3)
			_ajouter(o, (vise - o).normalized(), BLANC, 62.0, 3.0, true)
			return
		q -= d


func _place(q: Vector2) -> bool:
	if station.piste_distance(q.x, q.y) > -1.2 or not station.inside(q.x, q.y, 20.0) or station.is_water(q.x, q.y):
		return false
	var p := station.ground(q.x, q.y)
	if monde.village.push_out(p, 3.0) != Vector3.ZERO:      # devant une maison, il faut pouvoir passer
		return false
	return solids.touch(p + Vector3(0, 0.1, 0), 0.5, 9.0) == null and not Volumes.monde(&"projecteur", Transform3D(Basis(), p)).any(monde.lifts.gene)


## Un halo par ampoule, en un seul appel de dessin.
func _lueurs(piste: bool) -> MultiMeshInstance3D:
	var ici: Array[Source] = []
	for c: Vector2i in _cases:
		for s: Source in _cases[c]:
			if s.piste == piste:
				ici.append(s)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = QuadMesh.new()
	mm.instance_count = ici.size()
	for i in ici.size():
		var c := ici[i].couleur * 0.5
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, ici[i].p))
		mm.set_instance_custom_data(i, Color(c.r, c.g, c.b, 1.6 if piste else 1.0))
	mm.custom_aabb = AABB(Vector3(-2e4, -1e3, -2e4), Vector3(4e4, 7e3, 4e4))
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/halo.gdshader")
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.visible = false
	add_child(n)
	return n


func advance(delta: float, focus: Vector3, sky: SkyCycle) -> void:
	var nuit := smoothstep(0.10, -0.15, sky.sun_height())
	var piste := sky.hour > feux.x and sky.hour < feux.y
	_halos.visible = nuit > 0.02 and sources > 0
	_halos_piste.visible = _halos.visible and piste
	_eclairer_frontale(focus, sky)
	_eclairer_routes(focus, nuit)
	if nuit < 0.02:
		for i in _lampes.size():
			_lampes[i].visible = false
			_tient[i] = null
		return
	_choix -= delta
	if _choix <= 0.0:
		_choix = 0.25
		_choisir(focus, piste)
	for i in _lampes.size():
		var s := _tient[i]
		if s == null:
			continue
		var o := _lampes[i]
		var but := s.energie * nuit if _voulues.has(s) else 0.0
		o.light_energy = move_toward(o.light_energy, but, delta * s.energie * 2.5)
		if o.light_energy <= 0.001 and but == 0.0:
			_tient[i] = null
			o.visible = false


## Les ampoules les plus proches, un peu devant le regard.
func _choisir(focus: Vector3, piste: bool) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var centre := focus
	if cam:
		centre -= Vector3(cam.global_basis.z.x, 0, cam.global_basis.z.z).normalized() * 18.0
	var ici := [[], []]
	var c := Vector2i((Vector2(centre.x, centre.z) / CASE).floor())
	for i in range(c.x - 2, c.x + 3):
		for j in range(c.y - 2, c.y + 3):
			for s: Source in _cases.get(Vector2i(i, j), []):
				if piste or not s.piste:
					ici[0 if s.vers == Vector3.ZERO else 1].append([s.p.distance_squared_to(centre), s])
	_voulues.clear()
	for k in 2:
		ici[k].sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for e: Array in ici[k].slice(0, LAMPES if k == 0 else PROJECTEURS):
			_voulues[e[1]] = true
	for s: Source in _voulues:
		if s in _tient:
			continue
		var ronde := s.vers == Vector3.ZERO
		for i in range(0 if ronde else LAMPES, LAMPES if ronde else _lampes.size()):
			if _tient[i] == null:
				_allumer(i, s)
				break


func _allumer(i: int, s: Source) -> void:
	var o := _lampes[i]
	_tient[i] = s
	o.position = s.p
	o.light_color = s.couleur
	o.light_energy = 0.0
	o.visible = true
	if o is OmniLight3D:
		var r := o as OmniLight3D
		r.omni_range = s.portee
		r.omni_attenuation = 0.6
	else:
		var p := o as SpotLight3D
		p.spot_range = s.portee
		p.spot_angle = 52.0
		p.spot_attenuation = 0.5
		p.spot_angle_attenuation = 0.8
		p.basis = Basis.looking_at(s.vers, Vector3.UP)


## Lampe frontale : éclaire devant le skieur, dans l'axe de la caméra.
func _eclairer_frontale(focus: Vector3, sky: SkyCycle) -> void:
	_front.visible = frontale and sky.sun_height() < 0.25
	if not _front.visible or not is_inside_tree():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var f := -cam.global_basis.z
	f = Vector3(f.x, 0, f.z).normalized()
	var o := focus + Vector3(0, 2.0, 0) + f * 0.4
	var vise := focus + f * 15.0
	vise.y = station.height_at(vise.x, vise.z) + 0.3
	_front.position = o
	_front.basis = Basis.looking_at((vise - o).normalized(), Vector3.UP)
	_front.light_energy = 3.0


func _eclairer_routes(focus: Vector3, nuit: float) -> void:
	var k := 0
	if nuit > 0.02:
		for a in monde.trafic.voitures:
			if k < PHARES and a.xf.origin.distance_squared_to(focus) < 25000.0:
				var s := _phares[k]
				s.visible = true
				s.position = a.xf * Vector3(0, 0.75, float(Trafic.COTES[String(a.nom)][0]) * 0.5 + 0.1)
				s.basis = Basis.looking_at((a.xf.basis.z - Vector3(0, 0.07, 0)).normalized(), Vector3.UP)
				s.light_energy = 1.3 * nuit
				k += 1
	for i in range(k, PHARES):
		_phares[i].visible = false


## Vrai quand des pistes sont éclairées et ouvertes ce soir.
func ouvert() -> bool:
	return ski != Vector2.ZERO and monde.sky.hour >= ski.x and monde.sky.hour < ski.y
