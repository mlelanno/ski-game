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
const POLE := 1.03             ## de la poignée à la pointe
const TILT_MAX := 1.0          ## inclinaison du corps par rapport à la verticale (rad)
const BONES := ["bassin", "taille", "buste", "cou", "tete",
	"epaule_g", "coude_g", "main_g", "hanche_g", "genou_g", "pied_g", "epaule_d", "coude_d", "main_d", "hanche_d", "genou_d", "pied_d"]

## Famille -> début du nom de ses pièces dans le modèle.
const VETEMENTS := {"veste": "Veste", "pantalon": "Pantalon", "casque": "Casque", "masque": "Masque", "chaussure": "Chaussures", "gant": "Gants", "sac": "Sac"}

static var _shelf := {}        ## pièces seules pour les vignettes : nom -> Mesh
static var OUTFITS: Array = SkierGear.tenues()   ## ensembles du menu : name, hat, coat, pants, choix

var board := false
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
var _plumb := Vector3.UP        ## verticale du monde, dans le repère du skieur
var _skate := 0.0              ## pas de patineur, dès qu'on a pris un peu d'élan
var _walk := 0.0               ## 1 = à pied, skis sur l'épaule ; entre les deux, on déchausse
var _pace := 0.0               ## vitesse à pied (m/s)
var porte := true              ## à pied : skis sur l'épaule, sinon mains libres (piétons)
var droit := false             ## piéton en chaussures souples : la jambe d'appui se tend
var _still := 1.0              ## 1 à l'arrêt, 0 lancé
var _tips: Array[Vector3] = [Vector3.BACK, Vector3.BACK]      ## direction des bâtons
var _tips_v: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _ground := Callable()
var _gait := Gait.new()        ## où sont les pieds quand on patine ou qu'on marche
var _hip := Vector3.ZERO       ## le bassin suit avec l'inertie du corps
var _hip_v := Vector3.ZERO
var _soft: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY, Basis.IDENTITY]     ## bassin, buste, tête
var prise: Array[Vector3] = []    ## mains imposées, debout sous la voile
var _cale := {}                ## pose de conduite : pieds, bassin, buste, mains (voir pose_engin)
var _doll: SkierRagdoll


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
	_doll = null
	_idle = 0.0
	var v := s.speed()
	_time += delta
	_seat = 0.0
	_tow = 0.0
	var up := s.normal if not s.airborne else s.normal.slerp(Vector3.UP, clampf(s.air_time * 0.9, 0.0, 0.6))
	var f := Vector3(-sin(s.view_yaw), 0, -cos(s.view_yaw))
	f = (f - up * f.dot(up)).normalized()
	var goal := Basis(f.cross(up).normalized(), up, -f).orthonormalized()
	_root.basis = _root.basis.orthonormalized().slerp(goal, _ease(22.0 if not s.airborne else 9.0, delta))
	position = s.view_pos - up * s.dip()

	var down := s.fall_timer > 0.0
	_fast = lerpf(_fast, clampf(v / 30.0, 0.0, 1.0), _ease(3.0, delta))
	# À l'arrêt ou presque, en travers de la pente, on se tient d'aplomb et non d'équerre avec la neige.
	_plumb = _root.basis.inverse() * Vector3.UP
	_still = (1.0 - smoothstep(0.0, Tuning.PLUMB_SPEED, v)) * float(not s.airborne)
	_lean = lerpf(_lean, s.lean * 0.95, _ease(16.0, delta))
	_tuck = lerpf(_tuck, s.crouch if s.charge < 0.05 else 0.35 * s.charge, _ease(8.0, delta))
	_air = lerpf(_air, float(s.airborne), _ease(9.0, delta))
	_push = lerpf(_push, s.pushing if s.mode == Skier.Mode.GLISSE else _s(0.1, 1.0, v) * float(s.mode == Skier.Mode.PEAUX), _ease(8.0, delta))
	_skate = lerpf(_skate, float(s.gait.kind == Gait.Kind.SKATE), _ease(9.0, delta))
	_gait = s.gait
	_walk = move_toward(_walk, float(s.mode == Skier.Mode.MARCHE), delta * 1.7)
	_pace = lerpf(_pace, v if s.mode == Skier.Mode.MARCHE and not s.airborne else 0.0, _ease(10.0, delta))
	_leg = lerpf(_leg, s.leg - 0.12 * s.charge, _ease(30.0, delta))
	if absf(s.edge) > 0.15:
		_skid_side = signf(s.edge)
	var stop := s.braking * float(not s.airborne)
	_skid = lerpf(_skid, stop * _s(3.5, 8.0, v) * _skid_side, _ease(9.0, delta))
	_plow = lerpf(_plow, maxf(stop * _s(7.0, 3.5, v), s.plow), _ease(8.0, delta))
	var drift := 0.0
	if v > 3.0:
		drift = clampf(wrapf(atan2(-s.vel.x, -s.vel.z) - s.view_yaw, -PI, PI), -1.2, 1.2)
	_look = lerpf(_look, clampf(-c.steer * 0.55 - s.turn * 0.35 + drift * 0.6, -1.1, 1.1), _ease(10.0, delta))
	_counter = lerpf(_counter, clampf(s.edge * 0.38 + drift * 0.55, -0.8, 0.8), _ease(6.0, delta))
	_wild = lerpf(_wild, clampf((1.0 - s.balance) * 1.6, 0.0, 1.0), _ease(12.0, delta))
	_ground = s.ground if s.station else Callable()
	if (s.mode == Skier.Mode.PEAUX) != _skins:
		_skins = s.mode == Skier.Mode.PEAUX
		_mount()

	# Planté de bâton au changement de carre.
	if s.edge * _was_edge < 0.0 and absf(s.edge) > 0.02 and v > 3.5 and _tuck < 0.5 and not s.airborne and not down and not board:
		_plant = 1.0
		_plant_side = 1 if s.edge > 0.0 else 0
		var sx := 0.42 if s.edge > 0.0 else -0.42
		_plant_at = to_global(_root.basis * Vector3(sx, 0.0, -0.75)) + s.vel * 0.12
	if absf(s.edge) > 0.02:
		_was_edge = s.edge
	_plant = move_toward(_plant, 0.0, delta * 2.4)

	# Chute : culbute, glissade sur le flanc, puis on se redresse en secouant la neige.
	if down:
		var rise := _s(Tuning.RISE_TIME, 0.12, s.fall_timer)
		_lie = _s(0.0, 0.20, s.fall_age) * (1.0 - rise)
		var flips := TAU * (1.0 if v > 7.0 or _roll > 0.5 else 0.0)
		_roll = maxf(_roll, flips * _s(0.0, 0.95, s.fall_age))
		_skid_side = s.fall_side
		_powder = maxf(_powder, 0.95 * _s(0.1, 0.5, s.fall_age))
	else:
		_lie = lerpf(_lie, 0.0, _ease(12.0, delta))
		_roll = 0.0
		var storm := s.sky.snowfall() * 0.42 if s.sky else 0.0
		var plume := s.softness() * _fast * 0.5
		var goal_p := maxf(storm, plume)
		_powder = move_toward(_powder, goal_p, delta * (0.05 if goal_p > _powder else 0.22))
	_solve(s.push_phase, s.mode == Skier.Mode.PEAUX, delta)
	var bend := clampf((s.load_ - 1.0) * 0.035 + s.softness() * 0.06 * float(not s.airborne), -0.03, 0.10) * (1.0 - _air)
	for n in _skis:
		(n.material_override as ShaderMaterial).set_shader_parameter("flex", bend)
	(_plank.material_override as ShaderMaterial).set_shader_parameter("flex", bend * 0.7)
	for piece: String in [_worn.veste.forme, _worn.pantalon.forme]:
		_mat(piece).set_shader_parameter("flutter", clampf(_fast * 1.1 - 0.2, 0.0, 1.0))
	for m in _mats:
		m.set_shader_parameter("powder", _powder)


## N'importe quel corps qui marche ou patine : passant, moniteur, autre skieur. `lean` : inclinaison en virage.
func pose_gait(g: Gait, delta: float, lean := 0.0) -> void:
	_time += delta
	_doll = null
	_idle = 0.0
	_seat = 0.0
	_tow = 0.0
	_gait = g
	position = g.place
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


## Mort : le corps part en chiffon depuis la pose du moment, skis et bâtons éjectés.
func _die(s: Skier, delta: float) -> void:
	var ground: Callable = s.ground if s.station else func(_x: float, _z: float) -> float: return s.view_pos.y
	if _doll == null:
		_skeleton.force_update_transform()
		var to_world := global_transform * _root.transform * _skeleton.transform
		var now := {}
		var rest := {}
		for n: String in BONES:
			rest[n] = _j[n]
			now[n] = to_world * _skeleton.get_bone_pose(_bone[n][0]).origin
		for k: Array in [["crane", "tete", Vector3(0, 0.13, 0)], ["orteil_g", "pied_g", Vector3(0, -0.09, -0.20)], ["orteil_d", "pied_d", Vector3(0, -0.09, -0.20)]]:
			rest[k[0]] = (_j[k[1]] as Vector3) + k[2]
			now[k[0]] = to_world * (_skeleton.get_bone_pose(_bone[k[1]][0]) * (k[2] as Vector3))
		for n: String in ["taille", "buste", "tete"]:
			rest.erase(n)
			now.erase(n)
		var impact: Variant = s.get("death_impact")
		var hit: Vector3 = impact if impact != null else s.vel
		_doll = SkierRagdoll.new(rest, now, hit, board)
		if not board:
			for i in 2:
				var k := -1.0 if i == 0 else 1.0
				_doll.eject(_skis[i], global_transform * _root.transform * _skis[i].transform, hit, k, false)
				_doll.eject(_poles[i], global_transform * _root.transform * _poles[i].transform, hit, k * 1.3, true)
	_doll.advance(delta, ground, s.solids)
	_powder = move_toward(_powder, 0.8, delta * 1.2)
	for m in _mats:
		m.set_shader_parameter("powder", _powder)
	position = s.view_pos
	_skeleton.transform = Transform3D.IDENTITY
	var back := (Transform3D(Basis.IDENTITY, s.view_pos) * _root.transform).affine_inverse()
	var p := {}
	for n: String in _doll.points:
		p[n] = back * (_doll.points[n] as Vector3)
	var hips := _frame(p.hanche_d - p.hanche_g, p.cou - p.bassin)
	var ribs := _frame(p.epaule_d - p.epaule_g, p.cou - p.bassin)
	var head := _frame(p.epaule_d - p.epaule_g, p.crane - p.cou)
	var pelvis := _turned((p.hanche_g + p.hanche_d) * 0.5, hips, Vector3(0, (_j.hanche_g as Vector3).y, 0))
	var chest := _turned(p.cou, ribs, _j.cou)
	_put("bassin", pelvis)
	_put("taille", _turned((pelvis * (_j.taille as Vector3)).lerp(chest * (_j.taille as Vector3), 0.5), hips.slerp(ribs, 0.5), _j.taille))
	_put("buste", chest)
	var neck := _turned(p.cou, ribs.slerp(head, 0.45), _j.cou)
	_put("cou", neck)
	_put("tete", _turned(neck * (_j.tete as Vector3), head, _j.tete))
	for i in 2:
		var e := "_g" if i == 0 else "_d"
		var k := -1.0 if i == 0 else 1.0
		var front: Vector3 = p["orteil" + e] - p["pied" + e]
		var shin := _aim(p["genou" + e], p["pied" + e], front)
		_put("hanche" + e, _aim(p["hanche" + e], p["genou" + e], -hips.z + front * 0.5) * _aim(_j["hanche" + e], _j["genou" + e], Vector3.FORWARD).affine_inverse())
		_put("genou" + e, shin * _aim(_j["genou" + e], _j["pied" + e], Vector3.FORWARD).affine_inverse())
		_put("pied" + e, _turned(p["pied" + e], Basis(-shin.basis.x, -shin.basis.y, shin.basis.z).orthonormalized(), _j["pied" + e]))
		var rest_bend := Vector3(k * 0.3, -0.3, 0.9)
		var bend := ribs * rest_bend
		_put("epaule" + e, _aim(p["epaule" + e], p["coude" + e], bend) * _aim(_j["epaule" + e], _j["coude" + e], rest_bend).affine_inverse())
		_put("coude" + e, _aim(p["coude" + e], p["main" + e], bend) * _aim(_j["coude" + e], _j["main" + e], rest_bend).affine_inverse())
		_put("main" + e, _aim(p["main" + e], (p["main" + e] as Vector3) * 2.0 - (p["coude" + e] as Vector3), bend) * _aim(_j["main" + e], (_j["main" + e] as Vector3) * 2.0 - (_j["coude" + e] as Vector3), rest_bend).affine_inverse())
	for d in _doll.debris:
		d.node.transform = back * d.xf
	if board:
		var mid: Vector3 = (p.orteil_g + p.orteil_d + p.pied_g + p.pied_d) * 0.25
		var along: Vector3 = (p.pied_d - p.pied_g).normalized()
		var up: Vector3 = (p.genou_g + p.genou_d - p.pied_g - p.pied_d) * 0.5
		up = (up - along * up.dot(along)).normalized()
		_plank.transform = Transform3D(Basis(up.cross(along), up, along), mid - up * 0.12)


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
	var calm := maxf(_idle, _still * stand * (1.0 - _lie) * (1.0 - _push) * (1.0 - walk) * (1.0 - _plow) * float(not climbing))      # arrêté : on se redresse, bras posés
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
		at.y += _air * (0.10 + 0.03 * k * wave.x * _air)
		pitch += _air * (0.16 + 0.05 * k)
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
	var height := (0.885 if climbing else lerpf(0.835 + 0.040 * calm, 0.862 - 0.03 * run + (0.014 + 0.02 * run) * absf(sin((phase - 0.06) * TAU)) * _s(0.1, 1.0, _pace), walk)) + breath + clampf(_leg, -0.36, 0.13) * (0.4 if climbing else 1.0) + _skate * (0.015 - 0.05 * _bend()) - 0.27 * _tuck - 0.07 * amount - 0.12 * absf(_skid) - 0.08 * _plow - 0.10 * thrust * (1.0 - 0.8 * _skate) + 0.03 * recover - 0.13 * _air - 0.14 * _wild
	height = clampf(lerpf(height, 0.56, _lie), 0.40, 0.90)
	var l1: float = (_j.hanche_g as Vector3).distance_to(_j.genou_g)
	var l2: float = (_j.genou_g as Vector3).distance_to(_j.pied_g)
	if droit:      # haut au milieu de l'appui, un peu plus bas quand les deux pieds portent
		height = l1 + l2 + (_j.pied_g as Vector3).y - 0.004 + breath * 0.3 - 0.03 * (1.0 - absf(sin((phase - 0.06) * TAU))) * _s(0.1, 1.0, _pace)
	var off := lean * 0.86
	var back := 0.01 + 0.05 * (1.0 - upright) - 0.04 * run + 0.13 * _tuck + 0.16 * absf(_skid) + 0.05 * _plow + 0.05 * thrust + 0.05 * _air
	var hip := Vector3(sin(off) * height, cos(off) * height, back)
	if board:
		hip = Vector3(sin(off) * height - 0.10 * (1.0 - amount) - 0.10 * absf(_skid) * -signf(_skid), cos(off) * height, 0.0)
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
	hip = plumb * hip
	if _seat > 0.0:
		hip = _cale.get("bassin", Vector3(0, 0.10, 0.03))
	var swing_yaw := sway * 0.13 - cos(phase * TAU) * 0.13 * walk * _s(0.1, 1.2, _pace)      # le bassin suit la jambe qui avance
	var pelvis_yaw := face + skid_yaw * 0.45 + _counter * 0.6 + swing_yaw
	var pelvis_b := plumb * Basis.from_euler(Vector3(lerpf(-0.24 + 0.17 * calm, -0.08 - 0.10 * run, upright) - 0.42 * _tuck - 0.18 * thrust * (1.0 - 0.5 * _skate) + 0.10 * _air + 0.35 * _seat, pelvis_yaw, -lean * 0.52 + 0.10 * _skid))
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
			_hip_v += ((hip - _hip) * 900.0 - _hip_v * 54.0) * h
			_hip += _hip_v * h
			left -= h
	hip = _hip
	pelvis_b = _follow(0, pelvis_b, 20.0, dt)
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
	var bow := lerpf(0.40 - 0.28 * calm, 0.12 + 0.08 * float(climbing) + 0.16 * run, upright) + 0.62 * _tuck + 0.62 * thrust * (1.0 - 0.6 * _skate) - 0.22 * recover * (1.0 - 0.6 * _skate) + 0.17 * _skate + 0.12 * absf(_skid) + 0.12 * amount - 0.12 * _air - 0.42 * _seat + 0.20 * _lie - 0.16 * _tow
	bow = clampf(bow + 0.14 * _fast + _wild * 0.35 * wave.z, 0.0, 1.32)
	bow = _cale.get("buste", bow)
	var chest_yaw := face * 0.72 + skid_yaw * 0.10 + _counter - swing_yaw * 0.6
	var chest_b := plumb * Basis.from_euler(Vector3(-bow, chest_yaw, -lean * 0.24 + _wild * 0.35 * wave.x - float(_cale.get("penche", 0.0))))
	if board and stand > 0.0 and walk < 0.5:
		chest_b = plumb * Basis(Vector3.BACK, -lean * 0.30) * Basis(Vector3.UP, chest_yaw) * Basis(Vector3.RIGHT, -0.36 - 0.5 * _tuck)
	chest_b = _follow(1, Basis(Vector3.BACK, sway * 0.09) * chest_b, 14.0, dt)      # le buste accompagne le ski qui glisse
	var waist := _turned(pelvis * (_j.taille as Vector3), pelvis_b.slerp(chest_b, 0.5), _j.taille)
	var chest := _turned(waist * (_j.buste as Vector3), chest_b, _j.buste)
	# Tête : elle regarde où l'on va, à plat malgré l'inclinaison.
	var shake := sin(_time * 26.0) * 0.45 * _s(0.75, 0.35, _lie) * _s(0.02, 0.2, _lie)
	var head_b := plumb * Basis.from_euler(Vector3(-0.10 - 0.14 * _tuck + 0.12 * _lie + 0.10 * thrust, _look + shake + face * 0.10, -lean * 0.16))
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
		if walk > 0.0:
			var free := Vector3(k * (0.27 - 0.03 * run), lerpf(-0.46, -0.30, run), -0.08 - 0.10 * run + (0.17 + 0.08 * run) * _s(0.1, 1.2, _pace) * cos(phase * TAU) * -k)      # à l'opposé de la jambe du même côté
			var hold_ := Vector3(0.30, -0.52, -0.04) if board else Vector3(0.17, 0.045, -0.36)
			goal = goal.lerp(heart + (free if i == 0 or not porte else chest.basis * hold_), walk * (1.0 - _lie))
		if _seat > 0.0:
			goal = _cale.mains[i] if not _cale.is_empty() else Vector3(k * 0.20, 0.27, -0.24)
		elif prise.size() == 2:
			goal = goal.lerp(prise[i], 1.0 - _lie)
		if _tow > 0.0:
			goal = heart + Vector3(k * 0.05, -0.20 + 0.10 * k, -0.34)
		# Les mains suivent avec un peu de ressort.
		if dt >= 0.5 or _hands[i].distance_to(goal) > 1.5 or _seat > 0.0:
			_hands[i] = goal
			_hands_v[i] = Vector3.ZERO
		else:
			var left := minf(dt, 0.1)
			while left > 0.0:
				var h := minf(left, 1.0 / 120.0)
				_hands_v[i] += ((goal - _hands[i]) * 420.0 - _hands_v[i] * 27.0) * h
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


## Bâton et main : le bâton traîne en arrière, pique au planté, se range sous le bras en recherche de vitesse.
## La main se tourne pour garder la poignée dans le poing ; la tige évite les jambes et la neige.
func _grip(i: int, hand: Vector3, fore: Vector3, k: float, phase: float, climbing: bool, legs: Array, dt: float, calm: float, walk: float) -> void:
	var dir := Vector3(k * 0.20, -0.60, 0.72)
	dir = dir.lerp(Vector3(k * 0.20, -0.95, -0.12), calm)
	dir = dir.lerp(Vector3(k * 0.26, -0.10, 1.0), _tuck * (1.0 - _push))
	dir = dir.lerp(Vector3(k * 0.45, -0.45, 0.75), maxf(_air, _wild))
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
			_tips_v[i] += ((dir - _tips[i]) * 170.0 - _tips_v[i] * 17.0) * h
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
		if free != dir and _hits(at, free, legs):   # mur raide : la tige relevée passe à côté des jambes
			for a: float in [0.3, -0.3, 0.6, -0.6, 0.9, -0.9, 1.3, -1.3]:
				var autre := _above(at, dir.rotated(Vector3.UP, a))
				if not _hits(at, autre, legs):
					free = autre
					break
		if n == 3 or free.is_equal_approx(dir):
			break
		dir = free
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
