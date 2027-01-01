class_name SkierModel
extends Node3D
## Skieur animé sans animation enregistrée : la physique donne l'équilibre, la
## cinématique inverse place genoux et coudes. Modèle : outils/blender/skieur.py.
## Repère local : x à droite, y perpendiculaire à la neige, -z vers l'avant.
## Vêtements, casque et matériel sont des pièces séparées, choisies par `wear` (voir skier_gear.gd).

const SCENE := "res://assets/models/skieur/skieur.glb"
const LEGER := "res://assets/models/skieur/skieur_leger.glb"
const SOLE := 0.034            ## semelle de la chaussure au-dessus de la semelle du ski
const PRISE := Vector3(0.016, 0.086, 0.0)   ## axe de la poignée dans la main ; comme dans skieur.py
const TIGE := 7.0             ## un bâton ne tourne pas plus vite dans la main (rad/s)
const TAILLE := Vector2(0.88, 0.66)      ## hauteur du centre de masse, corps ouvert puis groupé
const POLE := 1.03             ## de la poignée à la pointe
const TILT_MAX := 1.0          ## inclinaison du corps par rapport à la verticale (rad)
const BONES := ["bassin", "taille", "buste", "cou", "tete",
	"epaule_g", "coude_g", "main_g", "hanche_g", "genou_g", "pied_g", "epaule_d", "coude_d", "main_d", "hanche_d", "genou_d", "pied_d"]

## Famille -> début du nom de ses pièces dans le modèle.
const VETEMENTS := {"veste": "Veste", "pantalon": "Pantalon", "casque": "Casque", "masque": "Masque", "chaussure": "Chaussures", "gant": "Gants", "sac": "Sac"}

static var _shelf := {}        ## pièces seules pour les vignettes : nom -> Mesh
static var OUTFITS: Array = SkierGear.tenues()   ## ensembles du menu : name, hat, coat, pants, choix

var board := false
var tenue := 1.0             ## fixations : choc supporté avant l'ouverture
var _root := Node3D.new()
var _skeleton: Skeleton3D
var _bone := {}                ## nom -> [indice, repère de repos]
var _j := {}                   ## nom -> articulation au repos
var _parts := {}               ## nom de pièce -> MeshInstance3D attachée au squelette
var _meshes := {}              ## nom -> Mesh du matériel
var _skis: Array[MeshInstance3D] = []
var _fixes: Array[MeshInstance3D] = []
var _poles: Array[MeshInstance3D] = []
var _plank: MeshInstance3D
var _mats: Array[ShaderMaterial] = []
var _worn := {}                ## famille -> article porté
var _skins := false            ## peaux collées et fixations de randonnée

# Gestes lissés, en retard les uns sur les autres comme un vrai corps
var _lean := 0.0
var _tuck := 0.0
var _skid := 0.0
var _skid_side := 1.0
var _plow := 0.0
var _air := 0.0
var _base := Basis.IDENTITY    ## corps sans la figure en cours
var _socle := Vector3.ZERO     ## position sans le décalage de la figure
var _decale := Vector3.ZERO
var _vol := false
var _montre := {}              ## figure imposée par montrer_figure
var _montre_v := Vector3.ZERO
var _montre_q := Quaternion.IDENTITY
var _montre_t := 0.0
var _fig := 0.0                ## 1 pendant un saut à skis ou en planche
var _rond := 0.0               ## corps groupé
var _serre := 0.0              ## bras serrés dans une vrille
var _detend := 0.0             ## jambes tendues à la lèvre
var _ouvre := 0.0              ## le corps cherche la neige
var _arc := 0.0                ## buste cambré (+) ou enroulé (-)
var _devance := 0.0            ## avance des épaules sur les skis dans une vrille
var _nod := 0.0                ## tête levée (+) ou baissée
var _sens := 0.0               ## côté de la vrille, + à gauche
var _elan_bras := 0.0          ## bras lancés vers le haut
var _tourne := Vector3.ZERO    ## rotation du corps, en retard
var _retard := Vector3.ZERO    ## ce que skis, mains et bâtons ont de retard sur elle
var _aplomb := Basis.IDENTITY  ## corps penché qui se rattrape après la réception
var _flechi := 0.0
var _presse := 0.0             ## butter : 1 en appui sur les spatules, -1 sur les talons
var _main := 0.0               ## main à la neige : -1 à gauche, 1 à droite
var _grab_a := 0.0
var _grab_b := 0.0
var _push := 0.0
var _leg := 0.0
var _look := 0.0
var _counter := 0.0
var _wild := 0.0               ## déséquilibre
var _lie := 0.0                ## au sol
var _roll := 0.0
var _seat := 0.0
var _tow := 0.0
var _idle := 0.0               ## debout, détendu, pour se faire voir
var _plant := 0.0
var _plant_side := 1
var _plant_at := Vector3.ZERO
var _was_edge := 0.0
var _fast := 0.0
var _time := 0.0
var _hands: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _hands_v: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _powder := 0.0
const COLLEE := 0.50            ## neige que laisse une chute sur les vêtements
var _plumb := Vector3.UP        ## verticale du monde, dans le repère du skieur
var _skate := 0.0              ## pas de patineur, dès qu'on a pris un peu d'élan
var _walk := 0.0               ## 1 = à pied, skis sur l'épaule ; entre les deux, on déchausse
var _pace := 0.0               ## vitesse à pied (m/s)
var porte := true              ## à pied : skis sur l'épaule, sinon mains libres (piétons)
var droit := false             ## piéton en chaussures souples : la jambe d'appui se tend
var _still := 1.0              ## 1 à l'arrêt, 0 lancé
var _tips: Array[Vector3] = [Vector3.BACK, Vector3.BACK]      ## direction des bâtons
var _tiges: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]      ## direction affichée, sans saut
var _tips_v: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _ground := Callable()
var _gait := Gait.new()        ## où sont les pieds quand on patine ou qu'on marche
var _hip := Vector3.ZERO       ## le bassin suit avec l'inertie du corps
var _hip_v := Vector3.ZERO
var _soft: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY, Basis.IDENTITY]     ## bassin, buste, tête
var prise: Array[Vector3] = []    ## mains imposées, debout sous la voile
var _cale := {}                ## pose de conduite : pieds, bassin, buste, mains (voir pose_engin)
var _doll: SkierRagdoll
var _vus := {}                 ## orientation des volumes à la dernière image de chute
var _avant := []               ## os affichés au début de la chute
var sol := Callable()          ## hauteur du sol pour qui n'a pas de station (Pnj)
var depart := -1.0             ## au portillon : 0 debout, 1 ramassé, 2 bras tirés derrière les hanches ; < 0 : rien
var pointes: Array[Vector3] = []   ## alors : pointes des bâtons plantés, ou poignées tenues, en repère monde
var poignees := false
var _dep := 0.0
var _tire := 0.0
var perche: Array[Vector3] = []    ## téléski : bas et haut de la tige à tenir, en repère monde


func _init(light := false) -> void:
	add_child(_root)
	var scene := (load(LEGER if light else SCENE) as PackedScene).instantiate()
	_skeleton = scene.find_children("*", "Skeleton3D", true, false)[0]
	for n: String in BONES:
		var i := _skeleton.find_bone(n)
		_bone[n] = [i, _skeleton.get_bone_global_rest(i)]
		_j[n] = _skeleton.get_bone_global_rest(i).origin
	_skeleton.get_parent().remove_child(_skeleton)
	_skeleton.owner = null
	_root.add_child(_skeleton)
	for n: MeshInstance3D in _skeleton.find_children("*", "MeshInstance3D", true, false):
		n.extra_cull_margin = 2.0
		_parts[str(n.name)] = n
		_paint(n)
	for n: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		_meshes[str(n.name)] = n.mesh
	for i in 2:
		_skis.append(_gear(_root))
		_fixes.append(_gear(_skis[i]))
		_poles.append(_gear(_root))
	_plank = _gear(_root)
	_fixes.append(_gear(_plank))
	if not light:
		for n in _skis:
			n.add_child(ContactShade.new(1.9, 0.42))
		_plank.add_child(ContactShade.new(1.75, 0.6))
	scene.free()
	SkierGear.colorie(_mat("Tete"), {})
	SkierGear.colorie(_mat("TourDeCou"), {})


func _gear(parent: Node3D) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	parent.add_child(n)
	_paint(n)
	return n


func _paint(n: MeshInstance3D) -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/skier.gdshader")
	n.material_override = m
	_mats.append(m)


func _mat(piece: String) -> ShaderMaterial:
	return (_parts[piece] as MeshInstance3D).material_override as ShaderMaterial


## Un des ensembles du menu, à skis ou en snowboard.
func dress(index: int, snowboard: bool) -> void:
	board = snowboard
	wear(OUTFITS[posmod(index, OUTFITS.size())].choix)


## Habille le skieur pièce par pièce : {famille: « article » ou « article/coloris »} de game/data/materiel.json.
## Une famille absente ou inconnue garde l'article porté.
func wear(choix: Dictionary) -> void:
	for f: String in OUTFITS[0].choix:
		var a := SkierGear.article(f, str(choix.get(f, "")))
		if not a.is_empty():
			_worn[f] = a
		elif not _worn.has(f):
			_worn[f] = SkierGear.article(f, OUTFITS[0].choix[f])
	for f: String in VETEMENTS:
		var forme: String = _worn[f].get("forme", "")
		for n: String in _parts:
			if n.begins_with(VETEMENTS[f]):
				(_parts[n] as MeshInstance3D).visible = n == forme
		if forme:
			SkierGear.peindre(_mat(forme), f, _worn[f])
	if board:      # sur la planche, des bottes souples remplacent les chaussures de ski
		(_parts[_worn.chaussure.forme] as MeshInstance3D).visible = false
		(_parts["ChaussuresSouple"] as MeshInstance3D).visible = true
		SkierGear.colorie(_mat("ChaussuresSouple"), {"gant": "#25272b"})
	_mat(_worn.pantalon.forme).set_shader_parameter("cache_haut", _ourlet(_worn.veste.forme))
	_mat(_worn.veste.forme).set_shader_parameter("cache_bras", _poignet(_worn.gant.forme))
	for n in _poles:
		n.mesh = _meshes[_worn.baton.forme]
		SkierGear.peindre(n.material_override, "baton", _worn.baton)
	_plank.mesh = _meshes[_worn.snowboard.id]
	SkierGear.peindre(_plank.material_override, "snowboard", _worn.snowboard)
	_fixes[2].mesh = _meshes.FixPlanche
	SkierGear.colorie(_fixes[2].material_override, {})
	_mount()
	for n in _skis + _poles:
		n.visible = not board
	_plank.visible = board


## Le tissu caché n'est pas dessiné, pour ne jamais percer la pièce qui le couvre.
## Hauteur au repos au-dessus de laquelle la veste cache le pantalon.
func _ourlet(veste: String) -> float:
	return (_parts[veste] as MeshInstance3D).mesh.get_aabb().position.y + 0.012


## Plan au repos au-delà duquel un gant à manchette cache la manche ; les gants courts ne cachent rien.
func _poignet(gant: String) -> Vector4:
	if gant in ["GantsCourse", "GantsFin"]:
		return Vector4(0, 0, 0, 1)
	var n := ((_j.main_d as Vector3) - (_j.coude_d as Vector3)).normalized()
	return Vector4(n.x, n.y, n.z, n.dot(_j.main_d) - 0.095)


## Une pièce seule, à l'échelle, posée comme portée (skis à plat, spatule vers -z). À libérer par l'appelant.
static func piece(family: String, choice: String) -> Node3D:
	var out := Node3D.new()
	var a := SkierGear.article(family, choice)
	if _shelf.is_empty():
		var scene := (load(SCENE) as PackedScene).instantiate()
		for n: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			_shelf[str(n.name)] = n.mesh
		scene.free()
	var mesh: Mesh = _shelf.get(a.get("forme", a.get("id", "")))
	if mesh == null:
		return out
	if family == "gant":
		mesh = _paire(mesh)
	var at: Array = {"ski": [Vector3(-0.10, 0, 0), Vector3(0.10, 0, 0)], "fixation": [Vector3(-0.10, 0, 0), Vector3(0.10, 0, 0)], "baton": [Vector3(-0.14, 1.042, 0), Vector3(0.14, 1.042, 0)]}.get(family, [Vector3.ZERO])
	for p: Vector3 in at:
		out.add_child(_single(mesh, family, a, p))
	if family == "snowboard":
		out.add_child(_single(_shelf.FixPlanche, "", {}, Vector3.ZERO))
	return out


## Gants seuls : on les rapproche, car au repos les bras écartés les tiennent à un mètre l'un de l'autre.
static func _paire(mesh: Mesh) -> Mesh:
	if mesh.has_meta("paire"):
		return mesh.get_meta("paire")
	var a := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var c := mesh.get_aabb().size.x * 0.5 - 0.09
	for i in v.size():
		v[i].x -= signf(v[i].x) * (c - 0.10)
	a[Mesh.ARRAY_VERTEX] = v
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, mesh.surface_get_format(0) & ~Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	mesh.set_meta("paire", out)
	return out


static func _single(mesh: Mesh, family: String, a: Dictionary, at: Vector3) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.position = at
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/skier.gdshader")
	n.material_override = m
	if family:
		SkierGear.peindre(m, family, a)
	else:
		SkierGear.colorie(m, {})
	return n


## Skis et fixations. En peaux il faut un talon libre : on monte alors les fixations de randonnée.
func _mount() -> void:
	var fix: Dictionary = SkierGear.article("fixation", "dynafit_radical") if _skins else _worn.fixation
	for i in 2:
		_skis[i].mesh = _meshes[_worn.ski.id]
		SkierGear.peindre(_skis[i].material_override, "ski", _worn.ski, _skins)
		_fixes[i].mesh = _meshes[fix.forme]
		SkierGear.peindre(_fixes[i].material_override, "fixation", fix)


# ---------------------------------------------------------------- outils

static func _ease(rate: float, dt: float) -> float:
	return 1.0 - exp(-rate * dt)


static func _s(a: float, b: float, x: float) -> float:
	return smoothstep(a, b, x)


## Repère posé en `a`, y vers `b`, z à l'opposé de `front`.
static func _aim(a: Vector3, b: Vector3, front: Vector3) -> Transform3D:
	var y := (b - a).normalized()
	var z := -front + y * front.dot(y)
	z = z.normalized() if z.length_squared() > 1e-6 else y.cross(Vector3.RIGHT).normalized()
	return Transform3D(Basis(y.cross(z), y, z), a)


## Genou ou coude : troisième point du triangle, plié vers `hint`.
static func _joint(a: Vector3, b: Vector3, l1: float, l2: float, hint: Vector3) -> Vector3:
	var d := clampf(a.distance_to(b), 0.05, l1 + l2 - 0.001)
	var dir := (b - a).normalized()
	var x := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h := sqrt(maxf(l1 * l1 - x * x, 0.0))
	return a + dir * x + (hint - dir * hint.dot(dir)).normalized() * h


## Repousse la tige a-b hors du membre c-d de rayon r : rend la nouvelle direction de la tige.
static func _clear(a: Vector3, dir: Vector3, length: float, c: Vector3, d: Vector3, r: float, side: Vector3) -> Vector3:
	var pts := Geometry3D.get_closest_points_between_segments(a, a + dir * length, c, d)
	var gap := pts[0] - pts[1]
	var l := gap.length()
	var t := (pts[0] - a).dot(dir)
	if l >= r or t < 0.12:
		return dir
	var out := side - dir * side.dot(dir) if gap.dot(side) < 0.0 or l < 0.01 else gap / l
	return (dir + out.normalized() * minf((r - l) / t * 1.15, 1.0)).normalized()


## Place un os : `move` envoie la pose de repos vers la pose voulue.
func _put(bone: String, move: Transform3D) -> void:
	_skeleton.set_bone_pose(_bone[bone][0], move * (_bone[bone][1] as Transform3D))


static func _turned(origin: Vector3, basis_: Basis, rest: Vector3) -> Transform3D:
	return Transform3D(basis_, origin - basis_ * rest)


# ---------------------------------------------------------------- entrée : la physique

func pose_from(s: Skier, c: Skier.Controls, delta: float) -> void:
	var dead: Variant = s.get("death_time")
	if dead != null and float(dead) >= 0.0:
		_die(s, delta)
		return
	var down := s.fall_timer > 0.0
	if not down or s.engin is Parapente or not _doll is SkierChute:
		_doll = null
	if down and _doll == null and s.fall_timer > Tuning.RISE_TIME * 0.5 and not s.engin is Parapente:
		_doll = _tomber(s)
		_vus = {}
	_idle = 0.0
	var v := s.speed()
	_time += delta
	_dep = lerpf(_dep, clampf(depart, 0.0, 1.0) if depart >= 0.0 else 0.0, _ease(16.0, delta))
	_tire = clampf(depart - 1.0, 0.0, 1.0) if depart >= 0.0 else _tire
	_seat = 0.0
	_tow = 0.0
	var up := s.normal
	if s.airborne and s.figure_air.actif:      # le corps passe doucement de la pente du départ à celle de la réception
		up = up.slerp(s.figure_air.sol, smoothstep(0.0, 1.0, s.air_time / maxf(s.air_time + s.figure_air.reste, 0.3)))
	elif s.airborne:
		up = up.slerp(Vector3.UP, clampf(s.air_time * 0.9, 0.0, 0.6))
	var f := Vector3(-sin(s.view_yaw), 0, -cos(s.view_yaw))
	f = (f - up * f.dot(up)).normalized()
	var goal := Basis(f.cross(up).normalized(), up, -f).orthonormalized()
	var pivote := s.airborne or s.butter.sens != 0.0      # le corps tourne sur un cap qui ne bouge pas
	if not _vol or not pivote:
		_base = _root.basis      # réception : on repart de ce qui est affiché
	_base = _base.orthonormalized().slerp(goal, _ease(lerpf(12.0, 22.0, clampf(s.recu_age * 2.5, 0.0, 1.0)) if not s.airborne else 9.0, delta))
	_vol = pivote
	_presse = lerpf(_presse, s.butter.sens * float(not s.airborne and not down), _ease(7.0, delta))
	_socle = s.view_pos - up * s.dip()
	_acrobate(s, delta)
	_tourner(_montre.q if not _montre.is_empty() else s.figure_air.corps(), s.airborne, delta)
	_rattraper(s, goal)
	var regard := _chercher(s)
	_montre = {}

	var dos := -1.0 if s.arriere else 1.0      # en marche arrière, l'intérieur du virage est de l'autre côté du corps
	_fast = lerpf(_fast, clampf(v / 30.0, 0.0, 1.0), _ease(3.0, delta))
	# À l'arrêt ou presque, en travers de la pente, on se tient d'aplomb et non d'équerre avec la neige.
	_plumb = (_root.basis if s.butter.sens != 0.0 else _base).inverse() * Vector3.UP
	_still = (1.0 - smoothstep(0.0, Tuning.PLUMB_SPEED, v)) * float(not s.airborne)
	_lean = lerpf(_lean, s.lean * 0.95 * dos, _ease(16.0, delta))
	_tuck = lerpf(_tuck, s.crouch if s.charge < 0.05 else 0.35 * s.charge, _ease(8.0, delta))
	_air = lerpf(_air, float(s.airborne), _ease(9.0, delta))
	_push = lerpf(_push, s.pushing if s.mode == Skier.Mode.GLISSE else _s(0.1, 1.0, v) * float(s.mode == Skier.Mode.PEAUX), _ease(8.0, delta))
	_skate = lerpf(_skate, float(s.gait.kind == Gait.Kind.SKATE), _ease(6.5, delta))
	_gait = s.gait
	_walk = move_toward(_walk, float(s.mode == Skier.Mode.MARCHE), delta * 1.7)
	_pace = lerpf(_pace, v if s.mode == Skier.Mode.MARCHE and not s.airborne else 0.0, _ease(10.0, delta))
	_leg = lerpf(_leg, s.leg - 0.12 * s.charge, _ease(30.0, delta))
	if absf(s.edge) > 0.15:
		_skid_side = signf(s.edge)
	var stop := s.braking * float(not s.airborne and _doll == null)
	_skid = lerpf(_skid, stop * _s(3.5, 8.0, v) * _skid_side, _ease(9.0, delta))
	_plow = lerpf(_plow, maxf(stop * _s(7.0, 3.5, v), s.plow * float(not down)), _ease(8.0, delta))
	var drift := 0.0
	if v > 3.0:
		drift = clampf(wrapf(atan2(-s.vel.x, -s.vel.z) - s.view_yaw + (PI if s.arriere else 0.0), -PI, PI), -1.2, 1.2)
	var vers := drift * 0.6 - (c.steer * 0.55 + s.turn * 0.35) * float(not s.airborne)
	if s.butter.sens != 0.0:      # il regarde où il va, quel que soit son pivot
		vers = wrapf(s.butter.tour + (PI if s.arriere else 0.0), -PI, PI)
	elif s.arriere:      # par-dessus l'épaule
		vers = 1.1
	elif s.airborne:
		vers = regard.x
	_look = lerpf(_look, clampf(vers, -1.1, 1.1), _ease(10.0, delta))
	_nod = lerpf(_nod, regard.y, _ease(9.0, delta))
	_counter = lerpf(_counter, clampf(s.edge * 0.38 * dos + drift * 0.55 * float(not s.airborne), -0.8, 0.8), _ease(6.0, delta))
	_wild = lerpf(_wild, clampf((1.0 - s.balance) * 1.6, 0.0, 1.0), _ease(12.0, delta))
	_ground = s.ground if s.station and not s.airborne else Callable()
	if (s.mode == Skier.Mode.PEAUX) != _skins:
		_skins = s.mode == Skier.Mode.PEAUX
		_mount()

	# Planté de bâton au changement de carre.
	if s.edge * _was_edge < 0.0 and absf(s.edge) > 0.02 and v > 3.5 and _tuck < 0.5 and not s.airborne and not s.arriere and not down and not board:
		_plant = 1.0
		_plant_side = 1 if s.edge > 0.0 else 0
		var sx := 0.42 if s.edge > 0.0 else -0.42
		_plant_at = to_global(_root.basis * Vector3(sx, 0.0, -0.75)) + s.vel * 0.12
	if absf(s.edge) > 0.02:
		_was_edge = s.edge
	_plant = move_toward(_plant, 0.0, delta * 2.4)

	# Chute : le corps de chiffon prend la suite (_montrer_chute). Sous une voile froissée, on se recroqueville.
	if _doll:
		_lie = 0.0
		_roll = 0.0
		_powder = maxf(move_toward(_powder, 0.1, delta * 0.5 * s.rock), COLLEE * _s(0.1, 0.9, s.fall_age) * (1.0 - _s(0.15, 0.6, s.rock)) * float(not s.airborne))
		_leg = minf(_leg, -0.32 * _s(1.0, 0.55, 1.0 - s.fall_timer / Tuning.RISE_TIME))
	elif down:
		var rise := _s(Tuning.RISE_TIME, 0.12, s.fall_timer)
		_lie = _s(0.0, 0.20, s.fall_age) * (1.0 - rise)
		var flips := TAU * (1.0 if v > 7.0 or _roll > 0.5 else 0.0)
		_roll = maxf(_roll, flips * _s(0.0, 0.95, s.fall_age))
		_skid_side = s.fall_side
		_powder = maxf(move_toward(_powder, 0.1, delta * 0.5 * s.rock), COLLEE * _s(0.1, 0.9, s.fall_age) * (1.0 - _s(0.15, 0.6, s.rock)) * float(not s.airborne))
	else:
		_lie = lerpf(_lie, 0.0, _ease(12.0, delta))
		_roll = 0.0
		var storm := s.sky.snowfall() * 0.42 if s.sky else 0.0
		var plume := s.softness() * _fast * 0.5
		var goal_p := maxf(storm, plume)
		_powder = move_toward(_powder, goal_p, delta * (0.05 if goal_p > _powder else 0.22))
	_solve(s.push_phase, s.mode == Skier.Mode.PEAUX and _doll == null, delta)
	if _doll:
		_montrer_chute(s, delta)
	var bend := clampf((s.load_ - 1.0) * 0.035 + s.softness() * 0.06 * float(not s.airborne), -0.03, 0.10) * (1.0 - _air)
	bend = lerpf(bend, Tuning.BUTTER_FLEX.y / 0.7 if board else Tuning.BUTTER_FLEX.x, absf(_presse))
	for n in _skis:
		(n.material_override as ShaderMaterial).set_shader_parameter("flex", bend)
	(_plank.material_override as ShaderMaterial).set_shader_parameter("flex", bend * 0.7)
	for piece: String in [_worn.veste.forme, _worn.pantalon.forme]:
		_mat(piece).set_shader_parameter("flutter", clampf(_fast * 1.1 - 0.2, 0.0, 1.0))
	for m in _mats:
		m.set_shader_parameter("powder", _powder)


## Le corps tourné autour de son centre de masse ; le décalage s'efface après la réception.
func _tourner(corps: Basis, vol: bool, delta: float) -> void:
	_root.basis = _base * corps
	_decale = _base.y * TAILLE.x - _root.basis.y * lerpf(TAILLE.x, TAILLE.y, _rond) if vol else _decale * exp(-10.0 * delta) * float(_doll == null)
	position = _socle + _decale


## Phases d'un saut : extension et bras lancés, regroupement, ouverture. Tout vient de la rotation réelle du corps.
func _acrobate(s: Skier, delta: float) -> void:
	var a := s.figure_air
	var vol := float(s.airborne and a.actif)
	var w := a.corps_q.transposed() * a.vitesse
	var g := a.grab
	var groupe := a.groupe
	var serre := a.serre
	var lance := a.lance
	if not _montre.is_empty():
		w = _montre_v
		g = _montre.grab
		groupe = clampf(absf(w.x) / 3.5, 0.0, 1.0) * smoothstep(0.12, 0.35, a.reste)
		serre = clampf(absf(w.y) / 4.0, 0.0, 1.0) * smoothstep(0.12, 0.35, a.reste)
		lance = Vector2(clampf(w.x, -1.0, 1.0), clampf(-w.y, -1.0, 1.0))
		if g:
			groupe = maxf(groupe, 0.7)
	var t := s.air_time
	var jet := smoothstep(0.0, 0.08, t) * smoothstep(0.42, 0.15, t) * vol
	var prise_ := smoothstep(0.42, 0.14, t) * vol      # les bras partent avant les skis
	_fig = lerpf(_fig, vol, _ease(12.0, delta))
	_rond = lerpf(_rond, groupe * vol, _ease(16.0, delta))
	_serre = lerpf(_serre, serre * vol, _ease(14.0, delta))
	_detend = lerpf(_detend, jet * (1.0 if a.vrai else 0.35), _ease(26.0, delta))
	_ouvre = lerpf(_ouvre, vol * smoothstep(0.50, 0.12, a.reste) * smoothstep(0.1, 0.3, t), _ease(12.0, delta))
	_arc = lerpf(_arc, prise_ * (0.60 * maxf(lance.x, 0.0) + 0.45 * minf(lance.x, 0.0)) + clampf(w.x * 0.3, 0.0, 1.0) * lerpf(0.34, -0.15, clampf(groupe, 0.0, 1.0)) * (1.0 - _ouvre), _ease(9.0, delta))
	_elan_bras = lerpf(_elan_bras, prise_ * (absf(lance.x) + 0.3 * float(a.vrai)), _ease(16.0, delta))
	_devance = lerpf(_devance, clampf(w.y * 0.11, -0.55, 0.55) * (1.0 - 1.3 * _ouvre) - prise_ * lance.y * 0.40 - s.butter.tour_v * 0.09 * absf(_presse), _ease(9.0, delta))
	_sens = lerpf(_sens, clampf(w.y * 0.5, -1.0, 1.0), _ease(9.0, delta))
	if not s.airborne:
		w = Vector3.ZERO
	_tourne = _tourne.lerp(w, _ease(7.0, delta))
	_retard = (_tourne - w).limit_length(4.0) * vol
	_grab_a = lerpf(_grab_a, vol * float(g == "a") * (1.0 - _ouvre), _ease(9.0, delta))
	_grab_b = lerpf(_grab_b, vol * float(g == "b") * (1.0 - _ouvre), _ease(9.0, delta))


## Après la réception, les skis se posent tout de suite ; le corps, lui, garde son élan et se redresse en fléchissant.
func _rattraper(s: Skier, droit_: Basis) -> void:
	_aplomb = Basis.IDENTITY
	_flechi = 0.0
	_main = 0.0
	if s.airborne or s.fall_timer > 0.0 or s.recu_age > 1.4:
		return
	var t := s.recu_age
	var pied := droit_.inverse() * _root.basis.y
	var p := s.recu * exp(-3.6 * t) * cos(4.2 * t) - Vector2(pied.x, pied.z)
	var axe := Vector3(p.y, 0.0, -p.x)
	if axe.length() > 0.002:
		_aplomb = Basis(axe.normalized(), minf(axe.length(), 0.8))
	var appui := smoothstep(0.02, 0.16, t) * smoothstep(0.95, 0.40, t)
	_flechi = appui * (0.35 * minf(s.recu.length(), 0.6) + 0.10 * s.recu_main)
	_main = appui * s.recu_main * (-1.0 if s.recu.x < -0.15 else 1.0)


## Tête en l'air : elle mène la rotation, puis se fixe sur la réception dès qu'elle est visible. Lacet et tangage.
func _chercher(s: Skier) -> Vector2:
	if not s.airborne or not s.figure_air.actif:
		return Vector2.ZERO
	var w := _tourne
	var d := _root.basis.inverse() * (_base * Vector3(0.0, -0.30 - 0.20 * _ouvre, -1.0)).normalized()
	var lacet := atan2(-d.x, -d.z)
	var tangage := asin(clampf(d.y, -1.0, 1.0))
	if d.z > 0.0 and absf(w.x) > absf(w.y):      # la réception arrive par-dessus la tête
		lacet = 0.0
		tangage = signf(d.y) * (PI - absf(tangage))
	var vu := smoothstep(2.3, 1.1, d.angle_to(Vector3.FORWARD))
	return Vector2(clampf(w.y * 0.25, -0.95, 0.95), clampf(w.x * 0.11, -0.40, 0.50)).lerp(Vector2(clampf(lacet, -1.1, 1.1), clampf(tangage + 0.15, -0.55, 0.75)), vu)


## Figure d'un autre skieur : `flips` en tours (+ arrière), `vrille` en degrés (+ droite), `grab` "a", "b" ou rien.
## À appeler à chaque image du saut, avant ou après pose_from.
func montrer_figure(flips: float, vrille: float, grab: String) -> void:
	var q := SkierAir.rotation(flips * TAU, deg_to_rad(vrille), flips != 0.0 and vrille != 0.0)
	var n := q.get_rotation_quaternion()
	var ecart := _montre_q.inverse() * n
	if ecart.w < 0.0:
		ecart = -ecart
	var dt := _time - _montre_t
	if dt > 0.0:
		_montre_v = ecart.get_axis() * ecart.get_angle() / dt if dt < 0.1 and ecart.get_angle() > 1e-4 else Vector3.ZERO
		_montre_q = n
		_montre_t = _time
	_montre = {"q": q, "grab": grab}
	if _vol:
		_tourner(q, true, 0.0)


## N'importe quel corps qui marche ou patine : passant, moniteur, autre skieur. `lean` : inclinaison en virage.
func pose_gait(g: Gait, delta: float, lean := 0.0) -> void:
	_time += delta
	_doll = null
	_idle = 0.0
	_seat = 0.0
	_tow = 0.0
	_gait = g
	position = g.place
	_vol = false
	_decale = Vector3.ZERO
	_root.basis = _root.basis.orthonormalized().slerp(g._frame, _ease(22.0, delta))
	_plumb = _root.basis.inverse() * Vector3.UP
	_still = 1.0 - smoothstep(0.0, Tuning.PLUMB_SPEED, g.speed)
	_fast = lerpf(_fast, clampf(g.speed / 30.0, 0.0, 1.0), _ease(3.0, delta))
	_lean = lerpf(_lean, lean, _ease(12.0, delta))
	_walk = move_toward(_walk, float(g.kind == Gait.Kind.WALK), delta * 1.7)
	_skate = lerpf(_skate, float(g.kind == Gait.Kind.SKATE), _ease(9.0, delta))
	_push = _skate
	_pace = lerpf(_pace, g.speed if g.kind == Gait.Kind.WALK else 0.0, _ease(10.0, delta))
	_solve(g.phase, false, delta)


# ---------------------------------------------------------------- chute et mort : corps de chiffon

func _au_monde() -> Transform3D:
	return global_transform * _root.transform


func _sol_de(s: Skier) -> Callable:
	if sol.is_valid():
		return sol
	if s.station == null:
		return func(_x: float, _z: float) -> float: return s.view_pos.y
	if s.water_kind == Skier.Wet.OPEN:
		return func(_x: float, _z: float) -> float: return s.water_y - 0.2
	var creux := s.dip() if s.death_time < 0.0 else 0.0
	return func(x: float, z: float) -> float: return maxf(s.ground(x, z) - creux, s._deck)


## Articulations au repos et en repère monde.
func _capturer() -> Array[Dictionary]:
	_skeleton.force_update_transform()
	var to_world := _au_monde() * _skeleton.transform
	var now := {}
	var rest := {}
	for n: String in BONES:
		if not n in ["taille", "buste", "tete"]:
			rest[n] = _j[n]
			now[n] = to_world * _skeleton.get_bone_pose(_bone[n][0]).origin
	for k: Array in [["crane", "tete", Vector3(0, 0.13, 0)], ["orteil_g", "pied_g", Vector3(0, -0.09, -0.20)], ["orteil_d", "pied_d", Vector3(0, -0.09, -0.20)]]:
		rest[k[0]] = (_j[k[1]] as Vector3) + k[2]
		now[k[0]] = to_world * (_skeleton.get_bone_pose(_bone[k[1]][0]) * (k[2] as Vector3))
	return [rest, now]


## Ajoute aux points le matériel encore pris : bouts des skis ou de la planche, pointes des bâtons.
func _capturer_matos(rest: Dictionary, now: Dictionary, skis: bool, batons: bool) -> void:
	var m := _au_monde()
	if skis and board:
		now.nez = m * _plank.transform * Vector3(0, 0, -SkierChute.DEMI_PLANCHE)
		now.queue = m * _plank.transform * Vector3(0, 0, SkierChute.DEMI_PLANCHE)
	for i in 2:
		var e := "_g" if i == 0 else "_d"
		if skis and not board:
			for k: Array in [["spatule", -SkierChute.DEMI_SKI], ["talon", SkierChute.DEMI_SKI]]:
				now[k[0] + e] = m * _skis[i].transform * Vector3(0, 0, k[1])
				rest[k[0] + e] = Vector3((_j["pied" + e] as Vector3).x, 0.021 - SOLE, k[1])
		if batons:
			now["pointe" + e] = m * _poles[i].transform * Vector3(0, -POLE, 0)


## Orientation des grands volumes telle qu'elle est affichée, en repère monde.
func _volumes() -> Dictionary:
	var m := _au_monde().basis.orthonormalized()
	var out := {}
	for n: String in SkierChute.CADRES:
		out[n] = m * (_skeleton.get_bone_pose(_bone[n][0]).basis * (_bone[n][1] as Transform3D).basis.inverse())
	return out


func _os() -> Array:
	return BONES.map(func(n: String) -> Transform3D: return _skeleton.get_bone_pose(_bone[n][0]))


func _fondre(vers: Array, w: float) -> void:
	for i in BONES.size():
		var j: int = _bone[BONES[i]][0]
		_skeleton.set_bone_pose(j, _skeleton.get_bone_pose(j).interpolate_with(vers[i], w))


func _pieces() -> Array:
	return _skis + _poles + [_plank]


## Chute : on part de la pose affichée. Un gros choc ouvre les fixations, et l'on lâche ce qu'on portait.
func _tomber(s: Skier) -> SkierChute:
	var c := _capturer()
	var fort := s.fall_impact if s.fall_impact != Vector3.ZERO else s.vel
	var pied := _walk > 0.5
	var skis := not pied and (board or fort.length() < Tuning.FALL_LOSE * tenue)
	var batons := skis and not board
	_capturer_matos(c[0], c[1], skis, batons)
	_avant = _os()
	var d := SkierChute.new(c[0], c[1], s.vel, fort, board and not pied, _au_monde().basis.x.normalized(), s.fall_side, skis, batons)
	if pied and not porte:
		return d
	if pied and board:
		d.eject(_plank, _au_monde() * _plank.transform, fort, 1.0, false)
	if not skis and not board:
		for i in 2:
			var k := -1.0 if i == 0 else 1.0
			d.eject(_skis[i], _au_monde() * _skis[i].transform, fort, k, false)
			d.eject(_poles[i], _au_monde() * _poles[i].transform, fort, k * 1.3, true)
	return d


## Remplace la pose debout qu'on vient de calculer par celle du corps tombé, puis y revient.
func _montrer_chute(s: Skier, delta: float) -> void:
	var d := _doll as SkierChute
	var ground := _sol_de(s)
	d.ancre = s.view_pos
	d.elan = s.vel
	d.vole = s.airborne
	d.cap = s.view_yaw
	var debout := _os()
	var pieces := _pieces().map(func(n: Node3D) -> Transform3D: return n.transform)
	var t := 1.0 - s.fall_timer / Tuning.RISE_TIME
	if t <= 0.0 or _vus.is_empty():
		d.advance(delta, ground, s.solids)
	else:
		var c := _capturer()
		_capturer_matos(c[0], c[1], d.chausse, d.points.has("pointe_g"))
		d.lever(t, c[1], _volumes(), _vus, ground)
	_poser_corps(d)
	_vus = _volumes()
	var entree := _s(0.12, 0.0, s.fall_age)
	if entree > 0.0 and not _avant.is_empty():
		_fondre(_avant, entree)
	var fin := _s(0.62, 1.0, t)
	var tous := _pieces()
	if fin > 0.0:
		_fondre(debout, fin)
		for i in tous.size():
			tous[i].transform = (tous[i].transform as Transform3D).interpolate_with(pieces[i], fin)
	# Rechausser : les skis glissent sous les pieds, puis les bâtons reviennent aux mains.
	for x in d.debris:
		var w := _s(0.42, 0.92, t) if x.stick else _s(0.08, 0.50, t)
		x.node.transform = (_au_monde().affine_inverse() * x.xf).interpolate_with(pieces[tous.find(x.node)], w)


## Mort : le corps part en chiffon depuis la pose du moment, skis et bâtons éjectés.
func _die(s: Skier, delta: float) -> void:
	if _doll is SkierChute:
		(_doll as SkierChute).mourir()
	elif _doll == null:
		var c := _capturer()
		_doll = SkierRagdoll.new(c[0], c[1], s.death_impact, board)
		if not board:
			for i in 2:
				var k := -1.0 if i == 0 else 1.0
				_doll.eject(_skis[i], _au_monde() * _skis[i].transform, s.death_impact, k, false)
				_doll.eject(_poles[i], _au_monde() * _poles[i].transform, s.death_impact, k * 1.3, true)
	_doll.advance(delta, _sol_de(s), s.solids)
	_powder = move_toward(_powder, 0.1 if s.rock > 0.4 else COLLEE, delta * 0.8)
	for m in _mats:
		m.set_shader_parameter("powder", _powder)
	position = s.view_pos
	_poser_corps(_doll)
	for d in _doll.debris:
		d.node.transform = _au_monde().affine_inverse() * d.xf


## Pose les os et le matériel encore pris depuis les points du corps.
func _poser_corps(doll: SkierRagdoll) -> void:
	_skeleton.transform = Transform3D.IDENTITY
	var back := _au_monde().affine_inverse()
	var p := {}
	for n: String in doll.points:
		p[n] = back * (doll.points[n] as Vector3)
	var b := {}
	if doll is SkierChute:
		for n: String in (doll as SkierChute).bases:
			b[n] = back.basis.orthonormalized() * ((doll as SkierChute).bases[n] as Basis)
	var hips: Basis = b.get("bassin", _frame(p.hanche_d - p.hanche_g, p.cou - p.bassin))
	var ribs: Basis = b.get("buste", _frame(p.epaule_d - p.epaule_g, p.cou - p.bassin))
	var head: Basis = b.get("tete", _frame(p.epaule_d - p.epaule_g, p.crane - p.cou))
	var pelvis := _turned((p.hanche_g + p.hanche_d) * 0.5, hips, Vector3(0, (_j.hanche_g as Vector3).y, 0))
	var chest := _turned(p.cou, ribs, _j.cou)
	_put("bassin", pelvis)
	_put("taille", _turned((pelvis * (_j.taille as Vector3)).lerp(chest * (_j.taille as Vector3), 0.5), hips.slerp(ribs, 0.5), _j.taille))
	_put("buste", chest)
	var neck := _turned(p.cou, ribs.slerp(head, 0.45), _j.cou)
	_put("cou", neck)
	_put("tete", _turned(neck * (_j.tete as Vector3), head, _j.tete))
	var pris: bool = p.has("nez") or (board and not doll is SkierChute)
	var deck := Basis.IDENTITY
	if pris:
		var along: Vector3 = (p.pied_d - p.pied_g).normalized()
		var up: Vector3 = p.genou_g + p.genou_d - p.pied_g - p.pied_d if b.is_empty() else (b.pied_g as Basis).y + (b.pied_d as Basis).y
		up = (up - along * up.dot(along)).normalized()
		deck = Basis(up.cross(along), up, along)
		_plank.transform = Transform3D(deck, (p.pied_g + p.pied_d) * 0.5 - up * ((_j.pied_g as Vector3).y - 0.021 + SOLE))
	for i in 2:
		var e := "_g" if i == 0 else "_d"
		var k := -1.0 if i == 0 else 1.0
		var front: Vector3 = p["orteil" + e] - p["pied" + e]
		var shin := _aim(p["genou" + e], p["pied" + e], front)
		var foot := Basis(-shin.basis.x, -shin.basis.y, shin.basis.z).orthonormalized()
		if b.has("pied" + e):
			foot = b["pied" + e]
		elif p.has("spatule" + e):
			var along: Vector3 = (p["spatule" + e] - p["talon" + e]).normalized()
			var up: Vector3 = p["genou" + e] - p["pied" + e]
			up = (up - along * up.dot(along)).normalized()
			foot = Basis(along.cross(up), up, -along)
		elif pris:
			foot = deck * Basis(Vector3.UP, -PI * 0.5 + (0.26 if i == 0 else -0.10))
		_put("hanche" + e, _aim(p["hanche" + e], p["genou" + e], -hips.z + front * 0.5) * _aim(_j["hanche" + e], _j["genou" + e], Vector3.FORWARD).affine_inverse())
		_put("genou" + e, shin * _aim(_j["genou" + e], _j["pied" + e], Vector3.FORWARD).affine_inverse())
		var sole := _turned(p["pied" + e], foot, _j["pied" + e])
		_put("pied" + e, sole)
		if p.has("spatule" + e):
			_skis[i].transform = sole * Transform3D(Basis.IDENTITY, Vector3((_j["pied" + e] as Vector3).x, 0.021 - SOLE, 0))
		var rest_bend := Vector3(k * 0.3, -0.3, 0.9)
		var bend := ribs * rest_bend
		_put("epaule" + e, _aim(p["epaule" + e], p["coude" + e], bend) * _aim(_j["epaule" + e], _j["coude" + e], rest_bend).affine_inverse())
		_put("coude" + e, _aim(p["coude" + e], p["main" + e], bend) * _aim(_j["coude" + e], _j["main" + e], rest_bend).affine_inverse())
		if p.has("pointe" + e):
			_tenir_baton(i, p["main" + e], (p["main" + e] - p["coude" + e]).normalized(), p["pointe" + e])
		else:
			_put("main" + e, _aim(p["main" + e], (p["main" + e] as Vector3) * 2.0 - (p["coude" + e] as Vector3), bend) * _aim(_j["main" + e], (_j["main" + e] as Vector3) * 2.0 - (_j["coude" + e] as Vector3), rest_bend).affine_inverse())


## Main fermée sur la poignée d'un bâton dont la pointe est en `tip`.
func _tenir_baton(i: int, hand: Vector3, fore: Vector3, tip: Vector3) -> void:
	var s := "_g" if i == 0 else "_d"
	var dir := (tip - hand - fore * PRISE.y).normalized()
	var now := _poing(i, hand, fore, dir)
	var at := now * Vector3((-1.0 if i == 0 else 1.0) * PRISE.x, PRISE.y, 0)
	_poles[i].transform = Transform3D(Basis(dir.cross(now.basis.y).normalized(), -dir, -now.basis.y), at)


## Main fermée sur une tige de direction `dir`.
func _poing(i: int, hand: Vector3, fore: Vector3, dir: Vector3) -> Transform3D:
	var s := "_g" if i == 0 else "_d"
	var across := fore - dir * fore.dot(dir)
	if across.length() < 0.2:
		across = dir.cross(Vector3.UP if absf(dir.y) < 0.8 else Vector3.RIGHT)
	var rest_y := ((_j["main" + s] as Vector3) - (_j["coude" + s] as Vector3)).normalized()
	var rest := _aim(_j["main" + s], (_j["main" + s] as Vector3) + rest_y, Vector3.FORWARD)
	var now := _aim(hand, hand + across.normalized(), -dir)
	_put("main" + s, now * rest.affine_inverse())
	return now


## Repère dont x suit `right` et y `up` au mieux.
static func _frame(right: Vector3, up: Vector3) -> Basis:
	var x := right.normalized()
	var z := x.cross(up).normalized()
	return Basis(x, z.cross(x), z)


## Assis sur un télésiège, ou debout au téléski.
func pose_seated(xf: Transform3D, standing := false) -> void:
	var dt := get_process_delta_time()
	_time += dt
	position = xf.origin
	_root.basis = xf.basis.orthonormalized()
	_seat = 0.0 if standing else 1.0
	_tow = 1.0 if standing else 0.0
	_idle = 0.0
	_leg = -0.03
	_look = 0.7 * sin(_time * 0.23) * _s(0.2, 0.9, absf(sin(_time * 0.11)))
	if not _cale.is_empty():
		_look = lerpf(_look * 0.2, _cale.regard, 0.8)
	_rest(dt)


## Aux commandes d'un engin. `cale` : pieds et mains [gauche, droite], bassin, buste (penché en avant),
## pique (spatules), penche (de côté), regard ; repère de `xf`, avant vers -z.
func pose_engin(xf: Transform3D, cale: Dictionary, skis: bool, batons: bool) -> void:
	accroche(skis, batons)
	_cale = cale
	pose_seated(xf)
	_cale = {}


## Skis (ou planche) et bâtons visibles ou rangés.
func accroche(skis: bool, batons: bool) -> void:
	for n: MeshInstance3D in _skis + _fixes + [_plank]:
		n.layers = 1 if skis else 0
	for n in _poles:
		n.layers = 1 if batons else 0


## Retour aux skis.
func libre() -> void:
	prise = []
	accroche(true, true)


## Debout à l'arrêt, bâtons en main, skis ou planche aux pieds, à l'origine et face à -z : pour le vestiaire.
func pose_idle(delta: float) -> void:
	var dt := delta if _time > 0.0 else 1.0
	_time += delta
	_root.basis = Basis.IDENTITY
	_seat = 0.0
	_tow = 0.0
	_idle = 1.0
	_walk = 0.0
	_leg = 0.0
	_look = 0.16 * sin(_time * 0.31)
	if _skins:
		_skins = false
		_mount()
	_rest(dt)


## Corps au repos, sans physique.
func _rest(dt: float) -> void:
	_lean = 0.0
	_tuck = 0.0
	_skid = 0.0
	_plow = 0.0
	_air = 0.0
	_fig = 0.0
	_nod = 0.0
	_aplomb = Basis.IDENTITY
	_flechi = 0.0
	_main = 0.0
	_push = 0.0
	_skate = 0.0
	_pace = 0.0
	_lie = 0.0
	_roll = 0.0
	_wild = 0.0
	_plant = 0.0
	_fast = 0.0
	_counter = _look * -0.15
	_powder = move_toward(_powder, 0.0, dt * 0.1)
	for m in _mats:
		m.set_shader_parameter("powder", _powder)
	_plumb = Vector3.UP
	_still = 1.0
	_doll = null
	_ground = Callable()
	_solve(0.0, false, dt)


# ---------------------------------------------------------------- corps

func _solve(phase: float, climbing: bool, dt: float) -> void:
	var lean := _lean * (1.0 - _lie) * (1.0 - _air * 0.6)
	var side_in := signf(lean)
	var amount := absf(lean)
	var stand := 1.0 - _seat
	var walk := smoothstep(0.0, 1.0, _walk) * (1.0 - _lie) * float(_cale.is_empty())
	var upright := maxf(float(climbing), walk)
	var run := walk * _s(2.0, 3.6, _pace)
	var calm := maxf(_idle, _still * stand * (1.0 - _lie) * (1.0 - _push) * (1.0 - walk) * (1.0 - _plow) * float(not climbing)) * (1.0 - _dep)      # arrêté : on se redresse, bras posés
	var face := lerpf(-1.25, -0.75, _push) * stand * (1.0 - walk) if board else 0.0      # en snowboard, le corps est de profil
	var sway := clampf(-_gait.sway / 0.19, -1.0, 1.0) * _skate      # patineur : > 0 en appui sur le ski gauche
	var beat := sin(phase * TAU)                       # poussée : > 0 on tire sur les bâtons
	var thrust := lerpf(_push * maxf(beat, 0.0), _gait.pull, _skate) * float(not climbing)
	var recover := _push * maxf(-beat, 0.0) * float(not climbing) * (1.0 - _skate)
	var wave := Vector3(sin(_time * 9.0), sin(_time * 7.3 + 1.0), sin(_time * 8.1 + 2.0))
	var breath := sin(_time * 1.7) * 0.006 * (1.0 - _fast)

	# --- pieds et skis
	var skid_yaw := -_skid * 1.12
	# Arrêté en travers de la pente, on pose les carres ; le corps, lui, reste d'aplomb (voir plus bas).
	var hold := clampf(atan2(_plumb.x, _plumb.y), -0.3, 0.3) * _still * stand * (1.0 - _lie)
	var heels: Array[float] = [0.0, 0.0]
	var repli := maxf(_grab_a, _grab_b)
	var width := 0.125 + 0.05 * amount + 0.03 * _air + 0.18 * _plow + 0.05 * absf(_skid) + 0.10 * _lie + 0.02 * _tuck
	var soles: Array[Transform3D] = []
	for i in 2:
		var k := -1.0 if i == 0 else 1.0
		var ski_yaw := skid_yaw + k * _plow * 0.30      # chasse-neige : spatules serrées, talons ouverts
		var tilt := lean * 1.02 + signf(lean) * minf(amount, 0.3) * 0.35 + _skid * 0.42 - k * _plow * 0.30 + hold
		var ahead := -k * side_in * minf(amount, 0.6) * 0.17
		var at := Vector3(k * width, 0.0, ahead)
		var pitch := 0.0
		if board:
			at = Vector3(0, 0, -0.28 if i == 0 else 0.28)
			ski_yaw = skid_yaw
		if _skate > 0.01:
			var ski := _gait.feet[i]
			at = at.lerp(ski.seen + Vector3(0, ski.lift, 0), _skate)
			ski_yaw = lerpf(ski_yaw, ski.seen_turn, _skate)
			tilt = lerpf(tilt, -k * ski.edge, _skate)
			pitch -= 0.5 * ski.lift * _skate
		if climbing or (_push > 0.05 and not climbing and not board):
			var turn_ := phase * TAU + (0.0 if i == 0 else PI)
			if climbing:   # le ski glisse à plat, seul le talon se lève quand la jambe passe derrière
				at.z += sin(turn_) * 0.25 * _push
				heels[i] = pow(maxf(sin(turn_ + 0.35), 0.0), 1.5) * 0.62 * _push
			else:
				at.z += sin(turn_) * 0.05 * _push * (1.0 - _skate)
		at.y += _air * (0.10 + 0.03 * k * wave.x * _air) * (1.0 - _fig)
		pitch += _air * (0.16 + 0.05 * k) * (1.0 - _fig)
		if _fig > 0.01 and not board:      # skis ramenés sous le corps, jamais tout à fait parallèles
			var libre := _fig * (1.0 - 0.7 * maxf(_detend, _ouvre))
			at += Vector3(k * 0.02 * _rond, 0.10 * _rond + 0.012 * k * sin(_time * 3.1), 0.045 * k * (0.7 + 0.3 * sin(_time * 2.3))) * libre
			at.z -= 0.10 * _ouvre
			pitch += (0.07 + 0.10 * _rond + 0.06 * k * sin(_time * 2.3 + 1.0)) * libre + 0.05 * _retard.x - 0.10 * _detend
			ski_yaw += k * 0.035 * libre + 0.06 * _retard.y
			tilt += (0.05 * k + 0.10 * _sens) * libre + 0.04 * _retard.z
		elif _fig > 0.01:
			at.y += 0.10 * _rond * _fig
			pitch += 0.04 * _retard.x + 0.05 * sin(_time * 2.3) * _fig - 0.08 * _detend
			ski_yaw += 0.05 * _retard.y
		if repli > 0.01:      # genoux remontés, matériel ramené vers les mains
			at.y += 0.20 * repli
			if board:
				at += Vector3(0.10 * _grab_a - 0.16 * _grab_b, 0.0, 0.0)
				tilt += 0.55 * _grab_b - 0.30 * _grab_a
				ski_yaw -= 0.45 * _grab_b
			else:
				at.x += 0.12 * _grab_a
				ski_yaw += k * 0.42 * _grab_b      # skis croisés
				at += Vector3(-k * 0.04, 0.05 * k + 0.02, 0.0) * _grab_b
				tilt += 0.45 * _grab_a
		if absf(_presse) > 0.01:      # le ski plie : un bout à plat dans la neige, l'autre levé
			var pique := Tuning.BUTTER_PIQUE.y if board else Tuning.BUTTER_PIQUE.x
			var flex := Tuning.BUTTER_FLEX.y if board else Tuning.BUTTER_FLEX.x
			pitch -= pique * _presse
			at.y += absf(_presse) * pique * pique / (5.2 * flex)
			tilt += (0.03 * k + 0.03 * sin(_time * 2.7)) * absf(_presse) * float(not board)
		if _lie > 0.0:
			ski_yaw += _lie * (k * 0.55 + 0.25 * wave.x * _fast)
			pitch += _lie * k * 0.35
			at += Vector3(0.0, 0.16 * (1.0 + k), 0.14 * k + 0.10 * wave.y * _fast) * _lie
		if _seat > 0.0:
			at = Vector3(k * 0.13, -0.43, -0.47)
			pitch = -0.10 + 0.05 * sin(_time * 1.3 + k)
			ski_yaw = -k * 0.03
			tilt = 0.0
			if board:
				at = Vector3(k * 0.0, -0.43, -0.47) + Vector3(0.28 * k, 0, 0)
			if not _cale.is_empty():
				at = _cale.pieds[i]
				pitch = _cale.pique
		var b := Basis(Vector3.UP, ski_yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, -tilt)
		at = Basis(Vector3.UP, skid_yaw) * at if _seat == 0.0 else at
		at.y += absf(sin(tilt)) * (0.045 if not board else 0.11) * (1.0 - walk)
		if i == 0 or not board:
			(_plank if board else _skis[i]).transform = Transform3D(b if _seat == 0.0 or not board else Basis(Vector3.UP, PI * 0.5), at if not board else Vector3(0, at.y, 0) if _seat == 0.0 else (_cale.pieds[0] + _cale.pieds[1]) * 0.5 if not _cale.is_empty() else Vector3(0, -0.43, -0.47))
		var foot := b
		if board and _seat == 0.0:      # les pieds suivent la planche penchée
			at.y += at.z * sin(Tuning.BUTTER_PIQUE.y * _presse) + absf(_presse) * 1.3 * Tuning.BUTTER_FLEX.y * at.z * at.z
		if board:
			foot = b * Basis(Vector3.UP, (-PI * 0.5 + (0.26 if i == 0 else -0.10)) * stand)
		var sole := Transform3D(foot, at + b.y * SOLE)
		if heels[i] > 0.0 and not board:
			var pin := Vector3(0, 0.02, -0.17)
			sole = sole * Transform3D(Basis.IDENTITY, pin) * Transform3D(Basis(Vector3.RIGHT, -heels[i]), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -pin)
		if board and i == 1 and _push > 0.01:      # le pied arrière, déchaussé, pousse côté pointes
			var q := fposmod(phase, 1.0)
			var back_ := lerpf(-0.24, 0.46, q * 2.0) if q < 0.5 else lerpf(0.46, -0.24, _s(0.0, 1.0, q * 2.0 - 1.0))
			var up_ := 0.13 * sin(maxf(q * 2.0 - 1.0, 0.0) * PI)
			sole = sole.interpolate_with(Transform3D(Basis(Vector3.UP, -0.30) * Basis(Vector3.RIGHT, -0.45 * _s(0.30, 0.5, q) * _s(1.0, 0.6, q)), Vector3(0.27, up_, back_)), _push)
		if walk > 0.0:
			sole = sole.interpolate_with(_shoe(_gait.feet[i]), walk)
		soles.append(sole)

	# --- bassin : au-dessus des pieds, incliné vers l'intérieur du virage
	var height := (0.885 if climbing else lerpf(0.835 + 0.040 * calm, 0.862 - 0.03 * run + (0.014 + 0.02 * run) * absf(sin((phase - 0.06) * TAU)) * _s(0.1, 1.0, _pace), walk)) + breath + clampf(_leg, -0.36, 0.13) * (0.4 if climbing else 1.0) + _skate * (0.015 - 0.05 * _bend()) - 0.27 * _tuck - 0.07 * amount - 0.12 * absf(_skid) - 0.08 * _plow - 0.10 * thrust * (1.0 - 0.8 * _skate) + 0.03 * recover - 0.13 * _air - 0.14 * _wild - 0.16 * _rond - 0.10 * repli
	if _fig > 0.01:      # en l'air : tendu à la lèvre, souple, groupé, puis tendu vers la neige
		height = lerpf(height, lerpf(lerpf(0.735, 0.46, _rond), 0.90, clampf(_detend + 0.62 * _ouvre, 0.0, 1.0)) - 0.10 * repli + breath, _fig)
	height -= _flechi + 0.15 * absf(_presse)
	var jet := sin(_tire * PI)      # au départ : bassin en arrière, puis tout le corps se jette devant
	height -= _dep * ((0.05 if poignees else 0.13) - 0.05 * jet + 0.05 * _tire)
	height = clampf(lerpf(height, 0.56, _lie), 0.40, 0.90)
	var l1: float = (_j.hanche_g as Vector3).distance_to(_j.genou_g)
	var l2: float = (_j.genou_g as Vector3).distance_to(_j.pied_g)
	if droit:      # haut au milieu de l'appui, un peu plus bas quand les deux pieds portent
		height = l1 + l2 + (_j.pied_g as Vector3).y - 0.004 + breath * 0.3 - 0.03 * (1.0 - absf(sin((phase - 0.06) * TAU))) * _s(0.1, 1.0, _pace)
	var off := lean * 0.86
	var back := 0.01 + 0.05 * (1.0 - upright) - 0.04 * run + 0.13 * _tuck + 0.16 * absf(_skid) + 0.05 * _plow + 0.05 * thrust + (0.05 + 0.10 * _rond - 0.09 * maxf(_arc, 0.0)) * _air + _dep * (0.07 - 0.30 * jet)
	var hip := Vector3(sin(off) * height, cos(off) * height, back)
	if board:
		hip = Vector3(sin(off) * height - 0.10 * (1.0 - amount) - 0.10 * absf(_skid) * -signf(_skid), cos(off) * height, 0.0)
	hip.z -= _presse * (0.26 if _presse > 0.0 else 0.30)      # le poids passe au-dessus de l'appui
	hip.x += _gait.sway * maxf(_skate, walk)
	if board:      # d'un pied, le poids reste sur la jambe avant
		hip = hip.lerp(Vector3(0.05, hip.y, -0.16), _push * 0.8 * stand)
		hip = hip.lerp(Vector3(0.0, height, back), walk)
	# D'aplomb : tout droit à l'arrêt ou en montée, et jamais couché en l'air dans un mur.
	var plumb := Basis.IDENTITY
	if stand > 0.0 and _lie < 1.0:
		var axis := Vector3(sin(off), cos(off), 0.0)
		var vertical := Vector3(_plumb.x, _plumb.y, _plumb.z * lerpf(0.6, 1.0, upright)).normalized()
		var want := axis.slerp(vertical, maxf(_still, upright) * 0.92) if axis.angle_to(vertical) > 0.001 else axis
		var over := want.angle_to(_plumb) - lerpf(TILT_MAX, 0.30, _still)
		if over > 0.0:
			want = want.slerp(_plumb, clampf(over / want.angle_to(_plumb), 0.0, 1.0))
		if axis.angle_to(want) > 0.001:
			plumb = Basis.IDENTITY.slerp(Basis(Quaternion(axis, want)), 1.0 - _lie)
	plumb = _aplomb * plumb
	hip = plumb * hip
	if _seat > 0.0:
		hip = _cale.get("bassin", Vector3(0, 0.10, 0.03))
	var swing_yaw := sway * 0.13 - cos(phase * TAU) * 0.13 * walk * _s(0.1, 1.2, _pace)      # le bassin suit la jambe qui avance
	var pelvis_yaw := face + skid_yaw * 0.45 + _counter * 0.6 + swing_yaw + 0.4 * _devance
	var pelvis_b := plumb * Basis.from_euler(Vector3(lerpf(-0.24 + 0.17 * calm, -0.08 - 0.10 * run, upright) - 0.42 * _tuck - 0.18 * thrust * (1.0 - 0.5 * _skate) + 0.10 * _air - 0.25 * _rond + 0.35 * _arc + 0.35 * _seat - _dep * (0.22 + 0.22 * jet), pelvis_yaw, -lean * 0.52 + 0.10 * _skid))
	if board and stand > 0.0 and walk < 0.5:   # de profil, s'incliner c'est se pencher ou s'asseoir
		pelvis_b = plumb * Basis(Vector3.BACK, -lean * 0.45) * Basis(Vector3.UP, pelvis_yaw) * Basis(Vector3.RIGHT, -0.22 - 0.35 * _tuck)
	pelvis_b = pelvis_b * Basis(Vector3.BACK, sway * 0.07)      # la hanche du ski levé descend un peu
	# Le bassin a de la masse : il rejoint sa place sans à-coup, quelle que soit l'allure d'avant.
	if dt >= 0.5 or _seat > 0.0 or _hip.distance_to(hip) > 0.6:
		_hip = hip
		_hip_v = Vector3.ZERO
	else:
		var left := minf(dt, 0.1)
		while left > 0.0:
			var h := minf(left, 1.0 / 120.0)
			_hip_v += ((hip - _hip) * lerpf(900.0, 330.0, _fig) - _hip_v * lerpf(54.0, 30.0, _fig)) * h
			_hip += _hip_v * h
			left -= h
	hip = _hip
	pelvis_b = _follow(0, pelvis_b, lerpf(20.0, 12.0, _fig), dt)
	var mid := Vector3(0, (_j.hanche_g as Vector3).y, 0)
	var ankles: Array[Vector3] = []
	for i in 2:
		var rest: Vector3 = _j["pied_g" if i == 0 else "pied_d"]
		ankles.append(soles[i] * Vector3(0, rest.y - 0.021, rest.z))
	for n in 3:   # jamais plus loin que la longueur des jambes
		for i in 2:
			var h := hip + pelvis_b * ((_j["hanche_g" if i == 0 else "hanche_d"] as Vector3) - mid)
			var over := h.distance_to(ankles[i]) - (l1 + l2 - (0.004 if droit else 0.012))
			if over > 0.0:
				hip += (ankles[i] - h).normalized() * over
	var pelvis := _turned(hip, pelvis_b, mid)

	# --- buste : contre-rotation, angulation, dos rond
	var bow := lerpf(0.40 - 0.28 * calm, 0.12 + 0.08 * float(climbing) + 0.16 * run, upright) + 0.62 * _tuck + 0.62 * thrust * (1.0 - 0.6 * _skate) - 0.22 * recover * (1.0 - 0.6 * _skate) + 0.17 * _skate + 0.12 * absf(_skid) + 0.12 * amount - 0.12 * _air + 0.62 * _rond * (1.0 - 0.6 * repli) + 0.62 * repli + 0.9 * _flechi - 0.42 * _seat + 0.20 * _lie - 0.16 * _tow + _dep * (0.34 + 0.40 * _tire) + (0.34 if _presse > 0.0 else -0.30) * _presse * float(not board)
	bow = clampf(bow + 0.14 * _fast + _wild * 0.35 * wave.z, 0.0, 1.32)
	bow = _cale.get("buste", bow)
	var chest_yaw := face * 0.72 + skid_yaw * 0.10 + _counter - swing_yaw * 0.6 + _devance
	var chest_b := plumb * Basis.from_euler(Vector3(-bow, chest_yaw, -lean * 0.24 + _wild * 0.35 * wave.x - float(_cale.get("penche", 0.0))))
	if board and stand > 0.0 and walk < 0.5:
		chest_b = plumb * Basis(Vector3.BACK, -lean * 0.30) * Basis(Vector3.UP, chest_yaw) * Basis(Vector3.RIGHT, -0.36 - 0.5 * _tuck - 0.45 * _rond - 0.75 * _grab_a + 0.25 * _grab_b)
	chest_b = Basis(Vector3.RIGHT, _arc - (0.28 * _presse if board else 0.0)) * Basis(Vector3.BACK, 0.05 * sin(_time * 2.9) * absf(_presse)) * Basis(Vector3.BACK, 0.10 * _sens * _rond + 0.03 * _fig * sin(_time * 2.6)) * chest_b
	chest_b = _follow(1, Basis(Vector3.BACK, sway * 0.09) * chest_b, lerpf(14.0, 11.0, _fig), dt)      # le buste accompagne le ski qui glisse
	var waist := _turned(pelvis * (_j.taille as Vector3), pelvis_b.slerp(chest_b, 0.5), _j.taille)
	var chest := _turned(waist * (_j.buste as Vector3), chest_b, _j.buste)
	# Tête : elle regarde où l'on va, à plat malgré l'inclinaison.
	var shake := sin(_time * 26.0) * 0.45 * _s(0.75, 0.35, _lie) * _s(0.02, 0.2, _lie)
	var head_b := plumb * Basis.from_euler(Vector3(-0.10 - 0.14 * _tuck + 0.12 * _lie + 0.10 * thrust + _nod, _look + shake + face * 0.10, -lean * 0.16))
	head_b = _follow(2, head_b, 11.0, dt)
	var neck := _turned(chest * (_j.cou as Vector3), chest_b.slerp(head_b, 0.45), _j.cou)
	_put("bassin", pelvis)
	_put("taille", waist)
	_put("buste", chest)
	_put("cou", neck)
	_put("tete", _turned(neck * (_j.tete as Vector3), head_b, _j.tete))

	# --- jambes
	var legs := []
	for i in 2:
		var s := "_g" if i == 0 else "_d"
		var k := -1.0 if i == 0 else 1.0
		var h := pelvis * (_j["hanche" + s] as Vector3)
		var ahead := (soles[i].basis * Vector3.FORWARD) + Vector3(sin(lean) * 0.7 + k * 0.10 - k * _plow * 0.35, 0.12, 0)
		var knee := _joint(h, ankles[i], l1, l2, ahead)
		legs.append([h, knee, ankles[i], soles[i] * Vector3(0, 0.05, -0.17)])
		_put("hanche" + s, _aim(h, knee, ahead) * _aim(_j["hanche" + s], _j["genou" + s], Vector3.FORWARD).affine_inverse())
		_put("genou" + s, _aim(knee, ankles[i], ahead) * _aim(_j["genou" + s], _j["pied" + s], Vector3.FORWARD).affine_inverse())
		var rest: Vector3 = _j["pied" + s]
		_put("pied" + s, _turned(soles[i].origin, soles[i].basis, Vector3(rest.x, 0.021, 0)))

	_arms(chest, legs, lean, phase, climbing, wave, dt, calm, walk, run)
	if walk > 0.0 and porte:
		_carry(chest, walk)

	# --- culbute et position couchée : tout le corps tourne autour du bassin
	var pivot := Vector3(0, 0.42, 0)
	var tumble := Basis(Vector3.RIGHT, -_roll) * Basis(Vector3.BACK, -_skid_side * 1.30 * _lie)
	var lift := 0.40 * absf(sin(_roll * 0.5)) - 0.27 * _lie
	_skeleton.transform = Transform3D(tumble, pivot - tumble * pivot + Vector3(0, lift, 0))
	for n: MeshInstance3D in _skis + _poles + [_plank]:
		n.transform = _skeleton.transform * n.transform


## Flexion du patineur : on s'assoit sur le ski qui glisse, puis la jambe se détend.
func _bend() -> float:
	var q := fposmod(_gait.phase * 2.0, 1.0)
	return smoothstep(0.05, 0.55, q) * smoothstep(1.0, 0.75, q)


## Suit une orientation avec un retard régulier.
func _follow(i: int, goal: Basis, rate: float, dt: float) -> Basis:
	_soft[i] = goal if dt >= 0.5 or _seat > 0.0 else _soft[i].orthonormalized().slerp(goal.orthonormalized(), _ease(rate, dt))
	return _soft[i]


## Semelle du pied qui marche : posé, il ne bouge plus ; le talon se lève autour de la pointe.
static func _shoe(f: Gait.Foot) -> Transform3D:
	var pin := Vector3(0, 0.02, -0.17 if f.heel > 0.0 else 0.09)
	var at := Transform3D(Basis(Vector3.UP, f.seen_turn), f.seen.clamp(Vector3(-1, -0.3, -1), Vector3(1, 0.3, 1)) + Vector3(0, f.lift, 0))
	return at * Transform3D(Basis.IDENTITY, pin) * Transform3D(Basis(Vector3.RIGHT, -f.heel), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -pin)


## Skis base contre base sur l'épaule droite, les deux bâtons dans la main gauche ; planche sous le bras droit.
func _carry(chest: Transform3D, w: float) -> void:
	if board:
		_plank.transform = _plank.transform.interpolate_with(chest * Transform3D(Basis(Vector3.RIGHT, 0.06) * Basis(Vector3.BACK, -PI * 0.5), Vector3(0.262, 0.99, 0.02)), w)
		return
	for i in 2:
		var k := -1.0 if i == 0 else 1.0
		var on := Transform3D(Basis(Vector3.UP, 0.07) * Basis(Vector3.RIGHT, -0.10) * Basis(Vector3.BACK, -k * PI * 0.5), Vector3(0.212 + k * 0.004, 1.490, 0.0)) * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.24))
		_skis[i].transform = _skis[i].transform.interpolate_with(chest * on, w)
	_poles[1].transform = _poles[1].transform.interpolate_with(_poles[0].transform.translated_local(Vector3(0.022, 0.03, 0.012)), w)


func _arms(chest: Transform3D, legs: Array, lean: float, phase: float, climbing: bool, wave: Vector3, dt: float, calm: float, walk: float, run: float) -> void:
	var upper: float = (_j.epaule_g as Vector3).distance_to(_j.coude_g)
	var fore: float = (_j.coude_g as Vector3).distance_to(_j.main_g)
	var heart := chest * Vector3(0, 1.33, 0)
	var facing := Basis(Vector3.UP, _counter * 0.7 + (-1.0 * (1.0 - walk) if board and _seat == 0.0 else 0.0))
	for i in 2:
		var s := "_g" if i == 0 else "_d"
		var k := -1.0 if i == 0 else 1.0
		var inner := k * signf(lean) * minf(absf(lean), 0.7)       # > 0 : bras intérieur au virage
		var shoulder := chest * (_j["epaule" + s] as Vector3)
		# Mains devant, écartées, comme on tient un plateau.
		var goal := heart + facing * Vector3(k * (0.30 + 0.06 * _fast), -0.30 + 0.10 * inner, -0.36 - 0.05 * inner)
		goal = goal.lerp(heart + facing * Vector3(k * 0.27, -0.40, -0.23), calm)
		goal.x += lean * 0.05
		goal = goal.lerp(heart + facing * Vector3(k * 0.13, -0.19, -0.40), _tuck * (1.0 - _push))
		goal = goal.lerp(heart + facing * Vector3(k * 0.50, -0.10, -0.12) + wave * 0.05, _air * (1.0 - 0.7 * _tuck))
		goal += facing * Vector3(k * 0.10, 0.03, 0.06) * (absf(_skid) + _plow * 0.6)
		if _push > 0.01:
			if climbing:
				var swing := sin(phase * TAU + (0.0 if i == 1 else PI))
				goal = goal.lerp(heart + Vector3(k * 0.28, -0.30, -0.20 - 0.24 * swing), _push)
			else:   # double poussée : loin devant, puis derrière les hanches
				var pull := smoothstep(-0.9, 0.9, sin(phase * TAU - 0.9))
				goal = goal.lerp(heart + Vector3(k * 0.27, lerpf(-0.05, -0.50, pull), lerpf(-0.46, 0.16, pull)), _push * (1.0 - _skate))
				var r := _gait.reach      # patineur : mains hautes devant, puis tirées au-delà des hanches
				goal = goal.lerp(heart + facing * Vector3(k * (0.27 + 0.05 * r + 0.05 * sin(r * PI)), lerpf(-0.10, -0.56, r) + 0.05 * sin(r * PI), lerpf(-0.42, 0.20, r)), _skate)
				if _gait.planted:
					var tip := _root.basis.inverse() * (_gait.tips[i] - position)
					goal = goal.lerp(tip + (goal - tip).normalized() * (POLE + 0.05), _skate * 0.7)
		if _dep > 0.01:      # mains hautes au-dessus des bâtons plantés ou aux poignées, puis tirées derrière les hanches
			var tir := smoothstep(0.0, 1.0, _tire)
			var ou := heart + facing * Vector3(k * (0.31 + 0.05 * sin(tir * PI)), lerpf(-0.12, -0.56, tir), lerpf(-0.44, 0.26, tir))
			if pointes.size() == 2 and not (poignees and _tire > 0.7):
				var appui := _root.basis.inverse() * (pointes[i] - position)
				ou = appui if poignees else appui + (ou - appui).normalized() * (POLE + 0.05)
			goal = goal.lerp(ou, _dep)
		if _plant > 0.0 and i == _plant_side:
			var reach := sin(clampf(_plant, 0.0, 1.0) * PI)
			goal += facing * Vector3(-k * 0.02, 0.06, -0.15) * reach
		if _wild > 0.01:   # moulinets pour se rattraper
			goal = goal.lerp(heart + Vector3(k * 0.45, 0.10 + 0.26 * sin(_time * 15.0 + i * 2.2), 0.26 * cos(_time * 15.0 + i * 2.2)), _wild * 0.8)
		if _lie > 0.0:
			goal = goal.lerp(heart + Vector3(k * 0.34, 0.24 + 0.14 * wave.x * _fast, -0.16 * k + 0.14 * wave.z * _fast), _lie)
		if board and _seat == 0.0:
			var loose := Vector3(k * lerpf(0.44, 0.30, calm), lerpf(-0.28, -0.44, calm) - 0.12 * absf(lean) * float(i == 0), -0.10)
			goal = goal.lerp(heart + Basis(Vector3.UP, -0.95) * loose, 1.0 - maxf(_wild, _lie))
		if _fig > 0.01:
			goal = goal.lerp(heart + facing * _bras(k), _fig * (1.0 - _lie))
		if absf(_presse) > 0.01:      # bras écartés, qui cherchent l'équilibre chacun de son côté
			var large := Vector3(k * 0.54, -0.05 + 0.07 * k * sin(_time * 3.3) + 0.04 * sin(_time * 5.1 + k), 0.10 * _presse - 0.14 + 0.06 * k * sin(_time * 2.6))
			goal = goal.lerp(heart + facing * large, absf(_presse) * (1.0 - _lie))
		if _main * k > 0.01:      # une main se pose dans la neige
			goal = goal.lerp(Vector3(k * 0.50, 0.06, 0.12 + 0.10 * k), minf(_main * k * 1.3, 1.0))
		goal = _saisir(i, goal, heart, facing, k)
		if walk > 0.0:
			var free := Vector3(k * (0.27 - 0.03 * run), lerpf(-0.46, -0.30, run), -0.08 - 0.10 * run + (0.17 + 0.08 * run) * _s(0.1, 1.2, _pace) * cos(phase * TAU) * -k)      # à l'opposé de la jambe du même côté
			var hold_ := Vector3(0.30, -0.52, -0.04) if board else Vector3(0.17, 0.045, -0.36)
			goal = goal.lerp(heart + (free if i == 0 or not porte else chest.basis * hold_), walk * (1.0 - _lie))
		if _seat > 0.0:
			goal = _cale.mains[i] if not _cale.is_empty() else Vector3(k * 0.20, 0.27, -0.24)
		elif prise.size() == 2:
			goal = goal.lerp(prise[i], 1.0 - _lie)
		if _tow > 0.0:
			if perche.size() == 2:      # les deux mains sur la tige, l'une au-dessus de l'autre
				goal = _tige(shoulder.y - 0.20 + 0.09 * k) - fore_dir(shoulder, _tige(shoulder.y - 0.20 + 0.09 * k)) * PRISE.y
			else:
				goal = heart + facing * Vector3(k * 0.24, -0.34, -0.22)
		# Les mains suivent avec un peu de ressort.
		if dt >= 0.5 or _hands[i].distance_to(goal) > 1.5 or _seat > 0.0:
			_hands[i] = goal
			_hands_v[i] = Vector3.ZERO
		else:
			var left := minf(dt, 0.1)
			while left > 0.0:
				var h := minf(left, 1.0 / 120.0)
				_hands_v[i] += ((goal - _hands[i]) * lerpf(420.0, 190.0, _fig) - _hands_v[i] * lerpf(34.0, 21.0, _fig)) * h
				_hands[i] += _hands_v[i] * h
				left -= h
		var hand := shoulder + (_hands[i] - shoulder).limit_length(upper + fore - 0.015)
		var bend := facing * Vector3(k * lerpf(0.60, 0.30, maxf(calm, walk)), -0.55, 0.50)
		if _tuck > 0.5:
			bend = Vector3(k * 0.45, -0.85, 0.2)
		var elbow := _joint(shoulder, hand, upper, fore, bend)
		var rest_bend := Vector3(k * 0.3, -0.3, 0.9)
		_put("epaule" + s, _aim(shoulder, elbow, bend) * _aim(_j["epaule" + s], _j["coude" + s], rest_bend).affine_inverse())
		_put("coude" + s, _aim(elbow, hand, bend) * _aim(_j["coude" + s], _j["main" + s], rest_bend).affine_inverse())
		_grip(i, hand, (hand - elbow).normalized(), k, phase, climbing, legs, dt, calm, walk)


## Mains en l'air, par rapport au buste : lancées vers le haut, ramenées aux tibias, serrées dans la vrille,
## puis larges devant pour la réception. La gauche et la droite ne font jamais tout à fait pareil.
func _bras(k: float) -> Vector3:
	var hors := k * _sens      # > 0 : bras du côté opposé à la vrille
	var main := Vector3(k * 0.47, -0.20 + 0.05 * k + 0.04 * sin(_time * 3.7 + k), -0.20 + 0.05 * k + 0.03 * sin(_time * 2.9 + 2.0 * k))
	main = main.lerp(Vector3(k * 0.24, -0.41 - 0.03 * k, -0.27 - 0.05 * k), clampf(_rond, 0.0, 1.0))
	if _rond < 0.0:
		main = main.lerp(Vector3(k * 0.50, 0.30, -0.20), -_rond * 2.0)
	var tour := Vector3(k * lerpf(0.20, 0.34, clampf(-hors, 0.0, 1.0)), -0.22 - 0.06 * hors, lerpf(-0.12, -0.32, clampf(hors * 0.5 + 0.5, 0.0, 1.0)))
	main = main.lerp(tour, clampf(_serre, 0.0, 1.0) * (1.0 - 0.6 * clampf(_rond, 0.0, 1.0)))
	main = main.lerp(Vector3(k * 0.36, 0.42 + 0.05 * k, -0.30), clampf(_elan_bras * 1.25, 0.0, 1.0) * 0.95)
	main = main.lerp(Vector3(k * 0.50, -0.14 + 0.05 * k, -0.30), _ouvre * 0.9)
	return main + (_retard.cross(main) * 0.045).limit_length(0.16)


## Grabs. Skis : Safety (main droite au ski droit) et Mute (main gauche au ski droit, skis croisés).
## Planche : Indy (main arrière, côté pointes) et Method (main avant, côté talons). L'autre bras monte pour équilibrer.
func _saisir(i: int, goal: Vector3, heart: Vector3, facing: Basis, k: float) -> Vector3:
	for g: String in ["a", "b"]:
		var w := _grab_a if g == "a" else _grab_b
		if w < 0.01:
			continue
		var prend := i == (1 if g == "a" else 0)
		var but := heart + facing * Vector3(k * 0.52, 0.22, 0.02)
		if prend:
			var m := (_plank if board else _skis[1]).transform
			if board:
				but = m * (Vector3(0.14, 0.05, 0.02) if g == "a" else Vector3(-0.14, 0.05, -0.05))
			else:
				but = m * (Vector3(0.07, 0.06, -0.12) if g == "a" else Vector3(-0.02, 0.07, -0.42))
		goal = goal.lerp(but, w)
	return goal


## Point de la perche à la hauteur `y`, dans le repère du corps.
func _tige(y: float) -> Vector3:
	var r := _root.basis.inverse()
	var a := r * (perche[0] - position)
	var b := r * (perche[1] - position)
	return a.lerp(b, clampf((y - a.y) / maxf(b.y - a.y, 0.1), 0.0, 1.0))


static func fore_dir(from: Vector3, to: Vector3) -> Vector3:
	return (to - from).normalized()


## Bâton et main : le bâton traîne en arrière, pique au planté, se range sous le bras en recherche de vitesse.
## La main se tourne pour garder la poignée dans le poing ; la tige évite les jambes et la neige.
func _grip(i: int, hand: Vector3, fore: Vector3, k: float, phase: float, climbing: bool, legs: Array, dt: float, calm: float, walk: float) -> void:
	if _tow > 0.0 and perche.size() == 2:
		var tige := (_root.basis.inverse() * (perche[1] - perche[0])).normalized()
		var poing := _poing(i, hand, fore, tige)
		_tips[i] = Vector3(k * 0.30, -0.62, 0.72).normalized()      # bâtons pendus aux dragonnes
		_poles[i].transform = Transform3D(_aim(Vector3.ZERO, -_tips[i], Vector3.RIGHT).basis, poing * Vector3(k * PRISE.x, PRISE.y - 0.03, 0))
		return
	var dir := Vector3(k * 0.20, -0.60, 0.72)
	dir = dir.lerp(Vector3(k * 0.20, -0.95, -0.12), calm)
	dir = dir.lerp(Vector3(k * 0.26, -0.10, 1.0), _tuck * (1.0 - _push))
	dir = dir.lerp(Vector3(k * 0.45, -0.45, 0.75), maxf(_air, _wild))
	if _fig > 0.01:      # les bâtons traînent derrière la rotation
		dir = dir.lerp(Vector3(k * (0.40 + 0.08 * k), -0.32 + 0.06 * k, 0.85), _rond * _fig)
		dir += _retard.cross(dir) * 0.09
	dir = dir.lerp(Vector3(k * 0.62, -0.42, 0.62), absf(_presse))
	if _push > 0.01:
		var swing := sin(phase * TAU + (0.0 if i == 1 else PI)) if climbing else 0.0
		dir = dir.lerp(Vector3(k * (0.06 + 0.14 * _skate), -0.85, 0.42 - 0.25 * swing + 0.7 * _gait.reach * _skate), _push)
	if _lie > 0.0:
		dir = dir.lerp(Vector3(k * 0.9, 0.25, 0.4 * k), _lie)
	if _seat > 0.0:
		dir = Vector3(k * 0.28, -0.75, -0.42)
	elif board:   # mains libres, à demi ouvertes
		dir = fore.cross(Vector3(k, 0.3, 0.0))
	elif walk > 0.0:      # bâtons à gauche, traînés en arrière ; main droite sur la spatule des skis
		dir = dir.lerp(Vector3(k * 0.12, -0.62, 0.70) if i == 0 or not porte else Vector3(0.0, 0.10, -1.0), walk)
	dir = dir.normalized()
	# La tige balance avec un peu de retard autour de la main.
	if dt >= 0.5 or _seat > 0.0:
		_tips[i] = dir
		_tips_v[i] = Vector3.ZERO
	else:
		var left := minf(dt, 0.1)
		while left > 0.0:
			var h := minf(left, 1.0 / 120.0)
			_tips_v[i] += ((dir - _tips[i]) * lerpf(170.0, 95.0, _fig) - _tips_v[i] * lerpf(24.0, 14.0, _fig)) * h
			_tips[i] += _tips_v[i] * h
			left -= h
	dir = _tips[i].normalized()
	var grip := hand + fore * PRISE.y
	if _plant > 0.0 and i == _plant_side:
		var to := _root.basis.inverse() * (_plant_at - position) - grip
		var w := smoothstep(0.0, 0.35, _plant) * smoothstep(1.0, 0.75, _plant) * smoothstep(1.75, 1.15, to.length())
		if to.length() > 0.3 and w > 0.0:
			dir = dir.slerp(to.normalized(), w)
	if _gait.planted and _skate > 0.3 and _seat == 0.0 and _lie == 0.0:      # la pointe ne bouge plus de son trou
		dir = dir.slerp((_root.basis.inverse() * (_gait.tips[i] - position) - grip).normalized(), _s(0.3, 0.8, _skate))
		_tips[i] = dir
		_tips_v[i] = Vector3.ZERO
	if _dep > 0.01 and pointes.size() == 2 and not poignees and not board:
		dir = dir.slerp((_root.basis.inverse() * (pointes[i] - position) - grip).normalized(), _s(0.05, 0.5, _dep))
		_tips[i] = dir
		_tips_v[i] = Vector3.ZERO
	if not board:
		var side := Vector3(k, 0.15, 0)
		for n in 3:
			for l: Array in legs:
				dir = _clear(grip, dir, POLE, l[0], l[1], 0.135, side)
				dir = _clear(grip, dir, POLE, l[1], l[2], 0.115, side)
				dir = _clear(grip, dir, POLE, l[2], l[3], 0.095, side)
		if _seat == 0.0 and _lie < 0.5:
			dir = _above(grip, dir)
	# Le poignet casse au plus à soixante degrés.
	var slant := fore.dot(dir)
	if absf(slant) > 0.86:
		dir = (dir - fore * (slant - signf(slant) * 0.86)).normalized()
	var s := "_g" if i == 0 else "_d"
	var rest_y := ((_j["main" + s] as Vector3) - (_j["coude" + s] as Vector3)).normalized()
	var rest := _aim(_j["main" + s], (_j["main" + s] as Vector3) + rest_y, Vector3.FORWARD)
	var now: Transform3D
	var at: Vector3
	for n in 4:   # la neige passe avant le poignet ; tourner la main déplace un peu la poignée
		now = _aim(hand, hand + (fore - dir * fore.dot(dir)).normalized(), -dir)
		at = now * Vector3(k * PRISE.x, PRISE.y, 0)
		var free := dir if board or _seat > 0.0 or _lie >= 0.5 else _above(at, dir)
		if not board and _seat == 0.0 and _lie < 0.5 and _hits(at, free, legs):   # relevée par un mur raide ou retenue par le poignet, la tige passe à côté des jambes
			for a: float in [0.1, -0.1, 0.3, -0.3, 0.6, -0.6, 0.9, -0.9, 1.3, -1.3]:
				var autre := _above(at, dir.rotated(Vector3.UP, a))
				if not _hits(at, autre, legs):
					free = autre
					break
		if n == 3 or free.is_equal_approx(dir):
			break
		dir = free
	# Contourner une jambe peut changer la tige de côté d'un coup : elle y va, mais sans claquer.
	if dt < 0.5 and _seat == 0.0 and _tiges[i] != Vector3.ZERO:
		var angle := _tiges[i].angle_to(dir)
		if angle > 0.001 and angle < 3.1:
			dir = _tiges[i].slerp(dir, minf(_ease(30.0, dt), TIGE * dt / angle))
			if not board and _lie < 0.5:
				dir = _above(at, dir)
			now = _aim(hand, hand + (fore - dir * fore.dot(dir)).normalized(), -dir)
			at = now * Vector3(k * PRISE.x, PRISE.y, 0)
	_tiges[i] = dir
	_put("main" + s, now * rest.affine_inverse())
	_poles[i].transform = Transform3D(Basis(dir.cross(now.basis.y).normalized(), -dir, -now.basis.y), at)


func _hits(grip: Vector3, dir: Vector3, legs: Array) -> bool:
	for l: Array in legs:
		for n in 3:
			var pts := Geometry3D.get_closest_points_between_segments(grip, grip + dir * POLE, l[n], l[n + 1])
			if pts[0].distance_to(pts[1]) < 0.10 - 0.01 * n:
				return true
	return false


## Relève la pointe d'un bâton qui traverserait la neige, vraie surface comprise.
func _above(grip: Vector3, dir: Vector3) -> Vector3:
	for n in 6:
		var tip := grip + dir * POLE
		var low := -tip.y
		if _ground.is_valid():
			var w := position + _root.basis * tip
			low = (float(_ground.call(w.x, w.z)) - w.y) * _plumb.y   # épaisseur mesurée d'équerre avec la neige
		if low <= 0.0:
			break
		# On couche la tige juste assez : la relever tout droit la raccourcirait.
		var pique := clampf(-dir.y - (low + 0.01) / POLE, -0.9, 1.0)
		var plat := Vector3(dir.x, 0.0, dir.z)
		plat = plat.normalized() if plat.length() > 0.02 else Vector3.BACK
		dir = plat * sqrt(1.0 - pique * pique) - Vector3.UP * pique
	return dir
