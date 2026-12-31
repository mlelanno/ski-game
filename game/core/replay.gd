class_name Replay
extends Node
## Garde en mémoire les 90 dernières secondes et sait les remettre en scène.
## On relit ce qui a été affiché (os, matériel, engins, caméra, son), jamais la simulation :
## une chute se rejoue donc telle qu'on l'a vue.

const DUREE := 90.0
const PAS := 1.0 / 75.0          ## écart minimal entre deux images gardées
const GENS := 4                  ## les skieurs proches sont relevés une image sur quatre
const ETAT: Array[StringName] = [&"pos", &"vel", &"yaw", &"normal", &"airborne", &"fall_timer", &"edge", &"braking", &"load_", &"slip",
	&"wind", &"depth", &"hardness", &"wet", &"sink", &"water_kind", &"view_pos", &"view_yaw", &"mode", &"engin", &"death_time", &"board", &"air_time", &"arriere"]
const VUE := 16                  ## rang de view_pos dans ETAT
const ENGIN := 19

class Instant:
	var t := 0.0
	var saut := false            ## rien à interpoler depuis l'image précédente
	var noeuds: Array            ## Node3D suivis, liste partagée entre images
	var poses: Array[Transform3D] = []
	var vus: PackedInt32Array    ## calques et visibilité
	var os: Array[Transform3D] = []
	var voile: Array = []
	var chenille := 0.0
	var etat: Array = []
	var cam: Transform3D
	var fov := 60.0
	var remontee: Lift
	var d := 0.0
	var cote := 1.0
	var traits := 0
	var points := 0
	var sillon := 0              ## dernière trace des autres skieurs, la plus récente d'abord
	var tissu := Vector3.ZERO    ## neige collée, flexion des skis, flottement des vêtements
	var eclat := 0.0
	var foule: Array = []
	var gens: Array = []         ## [modèle, [repère, os…]] ; le même tableau sert à plusieurs images
	var gens_t := 0.0
	var voitures: Array = []
	var son: PackedVector2Array

var main: Main
var fantome := Skier.new()       ## porte l'état relu, pour la neige projetée
var pose_t := 0.0                ## instant affiché
var cout := 0.0                  ## coût moyen d'une image gardée (µs)

var _images: Array[Instant] = []
var _tete := 0
var _t := 0.0
var _depuis := 1.0
var _monde: Object
var _noeuds: Array = []
var _visuels: Array[bool] = []
var _liste_t := 0.0
var _engins := 0
var _voiles: Array = []          ## [ShaderMaterial, [paramètres]]
var _eclat := 0.0
var _saut := true
var _micro := AudioEffectCapture.new()
var _taux := 48000.0
var _rang := 0

var _scene := false              ## on est en train de rejouer
var _phases := {}
var _vus_traits := 0
var _bout := Vector2i(-1, -1)
var _sillon := 0


func _init(m: Main) -> void:
	main = m
	name = "Replay"


func _ready() -> void:
	_micro.buffer_length = 0.5
	AudioServer.add_bus_effect(0, _micro)
	_taux = AudioServer.get_mix_rate()
	main.skier.landed.connect(func(choc: float, _a: float, _s: float) -> void: _eclat = maxf(_eclat, clampf((choc - 1.2) / 9.0, 0.0, 1.0)))
	main.skier.crashed.connect(func(_r: String) -> void: _eclat = 0.9)
	main.skier.died.connect(func(_c: String) -> void: _eclat = 1.0)


func _exit_tree() -> void:
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, i) == _micro:
			AudioServer.remove_bus_effect(0, i)
			return


func vider() -> void:
	_images.clear()
	_tete = 0
	_saut = true
	_noeuds = []
	_voiles.clear()


func nombre() -> int:
	return _images.size() - _tete


func debut() -> float:
	return _images[_tete].t if nombre() else 0.0


func fin() -> float:
	return _images[-1].t if nombre() else 0.0


func duree() -> float:
	return fin() - debut()


# ---------------------------------------------------------------- enregistrement

func _process(delta: float) -> void:
	if _scene:
		return
	if main.world != _monde:
		_monde = main.world
		vider()
	if _monde == null or not main.is_processing() or main.ui_open() or main.state not in [Main.State.GLISSE, Main.State.REMONTEE]:
		if _micro.get_frames_available() > 0:
			_micro.clear_buffer()
		return
	noter(minf(delta, 0.1))


## Garde l'image qui vient d'être simulée.
func noter(delta: float) -> void:
	_t += delta
	_depuis += delta
	if _depuis < PAS:
		return
	_depuis = 0.0
	var t0 := Time.get_ticks_usec()
	_images.append(_relever())
	while _tete < _images.size() - 2 and _t - _images[_tete].t > DUREE:
		_images[_tete] = null
		_tete += 1
	if _tete > 900:
		_images = _images.slice(_tete)
		_tete = 0
	var us := float(Time.get_ticks_usec() - t0)
	cout = lerpf(cout, us, 0.02) if cout > 0.0 else us


func _lister() -> void:
	_liste_t = _t
	_engins = main.engins.get_child_count()              # l'aile arrive au premier vol
	var l: Array = [main.model]
	l.append_array(main.model.find_children("*", "Node3D", true, false))
	var depart := l.size()
	l.append_array(main.engins.find_children("*", "Node3D", true, false))
	if l == _noeuds:
		return
	_noeuds = l
	_visuels.clear()
	_voiles.clear()
	var connus := {}
	for i in l.size():
		_visuels.append(l[i] is VisualInstance3D)
		var g := l[i] as MeshInstance3D
		if i < depart or g == null:
			continue
		var m := g.material_override as ShaderMaterial
		if m == null and g.mesh and g.mesh.get_surface_count():
			m = g.get_active_material(0) as ShaderMaterial
		if m == null or m.shader == null or connus.has(m):
			continue
		connus[m] = true
		var noms: Array[StringName] = []
		for u: Dictionary in m.shader.get_shader_uniform_list():
			if u.type in [TYPE_FLOAT, TYPE_VECTOR3, TYPE_BASIS] and m.get_shader_parameter(u.name) != null:
				noms.append(StringName(u.name))
		if not noms.is_empty():
			_voiles.append([m, noms])


func _relever() -> Instant:
	var s := main.skier
	if _noeuds.is_empty() or _t - _liste_t > 1.0 or _engins != main.engins.get_child_count() or not is_instance_valid(_noeuds[-1]):
		_lister()
	var avant: Instant = _images[-1] if nombre() else null
	var n := Instant.new()
	n.t = _t
	n.noeuds = _noeuds
	var vus := PackedInt32Array()
	vus.resize(_noeuds.size())
	n.poses.resize(_noeuds.size())
	for i in _noeuds.size():
		if not is_instance_valid(_noeuds[i]):
			continue
		var o: Node3D = _noeuds[i]
		n.poses[i] = o.transform
		vus[i] = int(o.visible) | ((o as VisualInstance3D).layers << 1 if _visuels[i] else 0)
	n.vus = avant.vus if avant and avant.vus == vus else vus
	var sq := main.model._skeleton
	n.os.resize(sq.get_bone_count())
	for i in n.os.size():
		n.os[i] = sq.get_bone_pose(i)
	if main.engins.voile and main.engins.voile.visible:
		for v: Array in _voiles:
			for p: StringName in v[1]:
				n.voile.append((v[0] as ShaderMaterial).get_shader_parameter(p))
	if main.engins.moto:
		n.chenille = main.engins.moto._tour
	n.etat.resize(ETAT.size())
	for i in ETAT.size():
		n.etat[i] = s.get(ETAT[i])
	n.remontee = main.riding
	if n.remontee:
		n.etat[VUE] = s.pos
	n.cam = main.cam.global_transform
	n.fov = main.cam.fov
	n.d = main.ride_d
	n.cote = main.ride_side
	n.traits = main.world.tracks._strokes.size()
	n.points = main.world.tracks._now.points.size()
	n.sillon = main.world.tracks._root.get_child(0).get_instance_id()
	n.tissu = Vector3(main.model._powder, _nombre(main.model._skis[0].material_override.get_shader_parameter("flex")), clampf(main.model._fast * 1.1 - 0.2, 0.0, 1.0))
	n.eclat = _eclat
	_eclat = 0.0
	n.saut = _saut or avant == null or s.pos.distance_to(avant.etat[0]) > maxf(5.0, s.vel.length() * (_t - avant.t) * 3.0)
	_saut = false
	_relever_gens(n, avant)
	var k := _micro.get_frames_available()
	if k > 0:
		n.son = _micro.get_buffer(k)
	return n


func _nombre(x: Variant) -> float:
	return x if x is float else 0.0


func _relever_gens(n: Instant, avant: Instant) -> void:
	var f := main.world.foule
	n.foule.assign(f._listes)
	_rang += 1
	if avant == null or _rang % GENS == 0:
		n.gens_t = _t
		for p: Pnj in f._pnjs:
			_relever_un(n, p)
		for id: String in f._invites:
			_relever_un(n, f._invites[id])
	else:
		n.gens = avant.gens
		n.gens_t = avant.gens_t
	for a: Trafic.Voiture in main.world.trafic.voitures:
		n.voitures.append([a.nom, a.xf, Color(a.tourne, a.braque, 3.0, a.teinte)])


func _relever_un(n: Instant, p: Pnj) -> void:
	if p.model == null or not is_instance_valid(p.model) or not p.model.is_visible_in_tree():
		return
	var os: Array[Transform3D] = [p.model.global_transform]
	var sq := p.model._skeleton
	for i in sq.get_bone_count():
		os.append(sq.get_bone_pose(i))
	n.gens.append([p.model, os])


# ---------------------------------------------------------------- remise en scène

## Fige l'instant présent, pour y revenir exactement, et prend la main sur les nœuds.
func entrer() -> void:
	_t += 1.0 / 60.0
	_micro.clear_buffer()
	_rang = -1                                          # les gens aussi
	_images.append(_relever())
	_images[-1].saut = true
	_scene = true
	fantome.station = main.skier.station
	fantome.snow = main.skier.snow
	_phases.clear()
	for l in main.world.lifts.lifts:
		_phases[l] = l.phase
	_vus_traits = main.world.tracks._strokes.size()
	_bout = Vector2i(-1, -1)
	_sillon = 0
	pose_t = fin()


## Rend la partie telle qu'on l'a laissée.
func sortir() -> void:
	if not _scene:
		return
	if is_instance_valid(_monde) and _monde == main.world:
		poser(fin(), 0.0)
		for l: Lift in _phases:
			l.phase = _phases[l]
		main.world.lifts.advance(0.0, main.skier.pos, main.riding)
		var tr := main.world.tracks
		for i in tr._root.get_child_count():
			(tr._root.get_child(i) as CanvasItem).visible = true
		(tr._live.mesh as ArrayMesh).clear_surfaces()
		tr._dirty = true
		tr._behind = [true, true, true]
		main.spray.stop()
		main.spray._last = main.skier.view_pos
	_images.pop_back()                                  # l'image de garde
	_scene = false
	_saut = true
	_depuis = 1.0
	_micro.clear_buffer()


func rang(t: float) -> int:
	var a := _tete
	var b := _images.size() - 1
	while a < b:
		var m := (a + b + 1) / 2
		if _images[m].t <= t:
			a = m
		else:
			b = m - 1
	return a


func instant(t: float) -> Instant:
	return _images[rang(t)]


## Part du chemin vers l'image suivante, 0 si rien ne les relie.
func _part(i: int, t: float) -> float:
	if i + 1 >= _images.size() or _images[i + 1].saut:
		return 0.0
	return clampf((t - _images[i].t) / maxf(_images[i + 1].t - _images[i].t, 1e-5), 0.0, 1.0)


func position(t: float) -> Vector3:
	var i := rang(t)
	var p: Vector3 = _images[i].etat[VUE]
	var k := _part(i, t)
	return p.lerp(_images[i + 1].etat[VUE], k) if k > 0.0 else p


## Caméra du joueur à cet instant : [repère, ouverture].
func camera(t: float) -> Array:
	var i := rang(t)
	var a := _images[i]
	var k := _part(i, t)
	if k == 0.0:
		return [a.cam, a.fov]
	return [a.cam.interpolate_with(_images[i + 1].cam, k), lerpf(a.fov, _images[i + 1].fov, k)]


func en_vol(t: float) -> bool:
	return instant(t).etat[ENGIN] is Parapente


## Affiche l'instant `t`. `avance` : secondes de film passées depuis l'image d'avant, 0 pour un saut dans le temps.
func poser(t: float, avance: float) -> void:
	t = clampf(t, debut(), fin())
	var i := rang(t)
	var a := _images[i]
	var k := _part(i, t)
	var b := _images[i + 1] if k > 0.0 else a
	var lies := k > 0.0 and a.noeuds == b.noeuds
	for j in a.noeuds.size():
		if not is_instance_valid(a.noeuds[j]):
			continue
		var o: Node3D = a.noeuds[j]
		o.transform = a.poses[j].interpolate_with(b.poses[j], k) if lies and a.poses[j] != b.poses[j] else a.poses[j]
		o.visible = a.vus[j] & 1 == 1
		if o is VisualInstance3D:
			(o as VisualInstance3D).layers = a.vus[j] >> 1
	for o: Node in main.engins.get_children():
		if o is Node3D and o not in a.noeuds:            # pas encore sortie à cet instant
			(o as Node3D).visible = false
	var sq := main.model._skeleton
	for j in a.os.size():
		sq.set_bone_pose(j, a.os[j].interpolate_with(b.os[j], k) if k > 0.0 else a.os[j])
	_poser_tissu(a.tissu.lerp(b.tissu, k))
	_poser_voile(a, b, k)
	var moto := main.engins.moto
	if moto and moto.visible:
		moto._tour = lerpf(a.chenille, b.chenille, k)
		moto._enrouler()
	for j in ETAT.size():
		fantome.set(ETAT[j], a.etat[j])
	fantome.pos = position(t)
	fantome.view_pos = fantome.pos
	var w := main.world
	# Remontées : leur phase avance du même temps que la partie.
	for l: Lift in _phases:
		l.phase = fposmod(_phases[l] - (fin() - t) / l.period, 1.0)
	if a.remontee:
		w.lifts.ride(a.remontee, lerpf(a.d, b.d, k) if b.remontee == a.remontee else a.d, a.cote)
	w.lifts.advance(0.0, fantome.pos, a.remontee)
	_poser_traces(a, b, k)
	_poser_foule(a, b, k)
	_poser_gens(a, i, t)
	_poser_voitures(a, b, k)
	if avance > 0.0:
		main.spray.drive(fantome, a.remontee == null)
		for j in range(rang(pose_t) + 1, i + 1):
			if _images[j].eclat > 0.0:
				main.spray.burst(fantome, _images[j].eclat)
	else:
		main.spray._last = fantome.view_pos
	w.sky._flakes.advance(avance, w.sky.wind_at(fantome.pos), w.sky.snowfall(), w.sky._now[SkyCycle.WIND], w.sky.gust())
	w.eclairage.advance(0.0, fantome.pos, w.sky)
	pose_t = t


func _poser_tissu(x: Vector3) -> void:
	var m := main.model
	for n in m._skis + [m._plank]:
		(n.material_override as ShaderMaterial).set_shader_parameter("flex", x.y * (0.7 if n == m._plank else 1.0))
	for piece: String in [m._worn.veste.forme, m._worn.pantalon.forme]:
		m._mat(piece).set_shader_parameter("flutter", x.z)
	for mat in m._mats:
		mat.set_shader_parameter("powder", x.x)


func _poser_voile(a: Instant, b: Instant, k: float) -> void:
	if a.voile.is_empty():
		return
	var j := 0
	var suite := b.voile.size() == a.voile.size()
	for v: Array in _voiles:
		for p: StringName in v[1]:
			if j >= a.voile.size():
				return
			var x: Variant = a.voile[j]
			(v[0] as ShaderMaterial).set_shader_parameter(p, lerp(x, b.voile[j], k) if suite and not x is Basis else x)
			j += 1


## Ne montre que les traces déjà faites à cet instant.
func _poser_traces(a: Instant, b: Instant, k: float) -> void:
	var tr := main.world.tracks
	var ici := Vector2i(a.traits, a.points if k < 0.5 or b.traits != a.traits else b.points)
	if ici != _bout:
		var premier := tr._root.get_child_count() - tr._strokes.size()   # avant : traces des autres, puis ruban en cours
		for i in range(mini(ici.x, _vus_traits), mini(maxi(ici.x, _vus_traits), tr._strokes.size())):
			(tr._root.get_child(premier + i) as CanvasItem).visible = i < ici.x
		_vus_traits = ici.x
		_bout = ici
		var source: Tracks.Stroke = tr._strokes[ici.x] if ici.x < tr._strokes.size() else tr._now
		var part := Tracks.Stroke.new()
		part.starts = source.starts
		part.steps = source.steps
		part.points = source.points.slice(0, ici.y)
		var m := tr._live.mesh as ArrayMesh
		if part.points.size() > 1:
			tr._build(m, part)
		else:
			m.clear_surfaces()
		tr._behind = [true, true, true]
	if a.sillon != _sillon:
		_sillon = a.sillon
		var fait := false
		for n: CanvasItem in tr._root.get_children():
			if n == tr._live:
				break
			fait = fait or n.get_instance_id() == _sillon
			n.visible = fait
		tr._behind = [true, true, true]
	tr._dirty = false
	tr.advance(fantome.pos)
	main.world.snow._push()


## Silhouettes lointaines : des listes de 16 nombres par personne.
func _poser_foule(a: Instant, b: Instant, k: float) -> void:
	var f := main.world.foule
	for i in mini(a.foule.size(), f._dessins.size()):
		var l: PackedFloat32Array = (a.foule[i] as PackedFloat32Array).duplicate()
		var n := mini(l.size() / 16, Foule.PLACES)
		f._noeuds[i].visible = n > 0
		if n == 0:
			continue
		if k > 0.0 and i < b.foule.size() and (b.foule[i] as PackedFloat32Array).size() == l.size():
			var m: PackedFloat32Array = b.foule[i]
			for j in range(0, n * 16, 16):
				if absf(l[j + 3] - m[j + 3]) + absf(l[j + 11] - m[j + 11]) < 1.5:   # la même personne
					for c in 12:
						l[j + c] = lerpf(l[j + c], m[j + c], k)
		l.resize(Foule.PLACES * 16)
		f._dessins[i].buffer = l
		f._dessins[i].visible_instance_count = n


## Skieurs animés, relevés de loin en loin : on glisse vers le relevé suivant.
func _poser_gens(a: Instant, i: int, t: float) -> void:
	var c := i
	while c < _images.size() - 1 and _images[c].gens_t == a.gens_t and not _images[c + 1].saut:
		c += 1
	var g := _images[c]
	var h := clampf((t - a.gens_t) / (g.gens_t - a.gens_t), 0.0, 1.0) if g.gens_t > a.gens_t else 0.0
	var montres := {}
	for q: Array in a.gens:
		if not is_instance_valid(q[0]):
			continue
		var m: SkierModel = q[0]
		var os: Array[Transform3D] = q[1]
		var vers := os
		for r: Array in g.gens:
			if is_same(r[0], q[0]) and (r[1][0] as Transform3D).origin.distance_to(os[0].origin) < 6.0:
				vers = r[1]
		montres[m] = true
		m.visible = true
		m.global_transform = os[0].interpolate_with(vers[0], h)
		for j in range(1, os.size()):
			m._skeleton.set_bone_pose(j - 1, os[j].interpolate_with(vers[j], h))
	var f := main.world.foule
	for p: Pnj in f._pnjs + f._invites.values():
		if is_instance_valid(p.model) and not montres.has(p.model):
			p.model.visible = false


func _poser_voitures(a: Instant, b: Instant, k: float) -> void:
	var lots: Dictionary = main.world.trafic._lots
	for nom: String in lots:
		var lot: MultiMeshInstance3D = lots[nom]
		var n := 0
		for j in a.voitures.size():
			var v: Array = a.voitures[j]
			if v[0] != StringName(nom) or n >= lot.multimesh.instance_count:
				continue
			var xf: Transform3D = v[1]
			if j < b.voitures.size() and b.voitures[j][0] == v[0] and (b.voitures[j][1] as Transform3D).origin.distance_to(xf.origin) < 3.0:
				xf = xf.interpolate_with(b.voitures[j][1], k)
			lot.multimesh.set_instance_transform(n, xf)
			lot.multimesh.set_instance_custom_data(n, v[2])
			n += 1
		lot.multimesh.visible_instance_count = n
		lot.visible = n > 0


# ---------------------------------------------------------------- son

## Tout le son d'un seul tenant : [échantillons, premier échantillon de chaque image].
func bande() -> Array:
	var tout := PackedVector2Array()
	var debuts := PackedInt32Array()
	for i in range(_tete, _images.size()):
		tout.append_array(_images[i].son)                # le son relevé précède l'image
		debuts.append(tout.size())
	return [tout, debuts]


## Échantillon entendu à l'instant `t`.
func echantillon(son: Array, t: float) -> float:
	var i := rang(t)
	return son[1][i - _tete] + (t - _images[i].t) * _taux
