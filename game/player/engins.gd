class_name Engins
extends Node3D
## Les engins du joueur : lequel prendre, où la motoneige attend, commandes montrées la première fois.
## Une touche par engin. À la manette, un seul bouton : lancé ou face à la pente, la voile ; ailleurs, la motoneige.

const PRES := 3.2                ## portée pour monter sur la motoneige (m)
const LOIN := 300.0              ## au-delà, elle va attendre à la gare la plus proche
const LECONS := {
	"motoneige": [["tuck", "Gaz"], ["steer_left", "Tourner et pencher le corps"], ["brake", "Freiner ; à l'arrêt, marche arrière"],
		["jump", "Secouer la machine enlisée"], ["machine", "À l'arrêt, descendre"]],
	"parapente": [["tuck", "Glisser dans la pente : la voile décolle seule"], ["steer_left", "Tourner"],
		["brake", "Monter : ça coûte de la vitesse"], ["tuck", "Piquer : ça en redonne"], ["glider", "Une fois posé, replier la voile"]],
}

var main: Main
var moto: Motoneige
var voile: Parapente
var logan: Logan

var _solide: Solids.Solid
var _elan := Vector3.ZERO        ## la machine sans pilote glisse encore
var _posee := false              ## elle est quelque part dans ce monde
var _ronde := 0.0
var _releve := 0.0
var _cap := 0.0
var _su := 0.0
var _prevenu := false            ## « pas assez de pente » déjà dit pour cet élan
var _logan_solide: Solids.Solid
var _logan_mode := Skier.Mode.GLISSE
var _clin := false


func _init(m: Main) -> void:
	main = m


## Nouvelle station : les engins de l'ancienne n'y sont plus.
func monde() -> void:
	_solide = null
	_logan_solide = null
	_posee = false
	_elan = Vector3.ZERO
	if moto:
		moto.visible = false
	if voile:
		voile.visible = false
	main.skier.engin = null
	_logan_au_parking()


# ---------------------------------------------------------------- les touches

func _occupe() -> bool:
	return main.riding != null or main.dead() or main.skier.fall_timer > 0.0


## Manette : un seul bouton, le contexte choisit.
func bascule() -> void:
	var s := main.skier
	if s.engin == voile and voile or (s.engin == null and not _moto_pres() and not _logan_pres() and (s.speed() > 4.0 or _face_pente())):
		parapente()
	else:
		motoneige()


func parapente() -> void:
	var s := main.skier
	if _occupe():
		return
	if s.engin == voile and voile:
		if s.airborne:
			_dire("En plein vol", "Pose-toi avant de replier la voile.")
		else:
			_dire("Voile repliée", "Elle est dans ton sac.", false)
			quitter()
	elif s.engin:
		_dire("Sur la motoneige" if s.engin == moto else "Au volant", Langue.t("Descends d'abord : touche %s.", UiKit.key_name("machine", main._pad)))
	elif not s.airborne and s.water_kind != Skier.Wet.OPEN:
		_deployer()


func motoneige() -> void:
	var s := main.skier
	if _occupe():
		return
	if s.engin == voile and voile:
		_dire("Voile sortie", Langue.t("Replie-la d'abord : touche %s.", UiKit.key_name("glider", main._pad)) if not s.airborne else "Pose-toi d'abord.")
	elif s.engin:
		_descendre()
	elif _logan_pres():
		_prendre_logan()
	elif s.airborne or s.water_kind == Skier.Wet.OPEN:
		return
	elif _moto_pres():
		if moto.couchee:
			_releve = 0.9
			Sfx.play("land_soft", 0.8)
		else:
			_monter()
	elif s.speed() > 4.0:
		_dire("Un peu vite", "Arrête-toi pour appeler la motoneige.")
	else:
		_appeler()


func _face_pente() -> bool:
	var n := main.world.station.normal_at(main.skier.pos.x, main.skier.pos.z, 6.0)
	return main.skier.forward().dot(Vector3(n.x, 0, n.z)) > 0.20


func _moto_pres() -> bool:
	return _posee and _releve <= 0.0 and moto.position.distance_to(main.skier.pos) < PRES


func _deployer() -> void:
	var s := main.skier
	if s.mode == Skier.Mode.MARCHE:
		_dire("Skis aux pieds", "Le parapente décolle en glissant.")
		return
	for t: Vector3 in main.world.station.trees_near(s.pos.x, s.pos.z):
		if Vector2(t.x - s.pos.x, t.y - s.pos.z).length() < 5.0:
			_dire("Trop d'arbres", "Il faut dix mètres libres pour étaler la voile.")
			return
	if voile == null:
		voile = Parapente.new()
		add_child(voile)
	voile.deployer()
	_prevenu = not _face_pente() and s.speed() < 4.0
	if _prevenu:
		_dire("Voile étalée", "Tourne-toi vers la descente et prends de l'élan.", false)
	s.engin = voile
	Sfx.play("voile_claque", 0.8)


func _appeler() -> void:
	var s := main.skier
	var f := s.forward()
	var r := Vector3(-f.z, 0, f.x)
	for d: Vector3 in [r * 2.6, -r * 2.6, f * 4.5, r * 4.0 + f * 3.0, -r * 4.0 + f * 3.0, -f * 5.0, f * 8.0, r * 7.0, -r * 7.0]:
		var p := main.world.station.ground(s.pos.x + d.x, s.pos.z + d.z)
		if absf(p.y - s.pos.y) < 3.0 and _place_libre(p, s.yaw):
			_garer(p, s.yaw)
			_dire("Motoneige", "Elle est à côté de toi.", false)
			main.spray.burst(s, 0.5)
			Sfx.play("land_soft", 0.7)
			return
	_dire("Pas de place ici", "La motoneige a besoin d'un endroit dégagé et peu raide.")


func _monter() -> void:
	var s := main.skier
	_retirer()
	main.world.tracks.cut()
	_elan = Vector3.ZERO
	moto.prendre(s)
	s.engin = moto
	Sfx.play("click")


## À l'arrêt seulement, et d'un côté où il y a de la neige pour poser les pieds.
func _descendre() -> void:
	var s := main.skier
	if s.airborne or s.speed() > 1.5:
		_dire("Un peu vite", "Arrête-toi avant de descendre.")
		return
	var f := s.forward()
	var r := Vector3(-f.z, 0, f.x)
	var mode := _logan_mode if s.engin == logan else Skier.Mode.GLISSE
	for d: Vector3 in [-r * 1.7 - f * 0.1, r * 1.7, -f * 3.2, f * 3.0] if s.engin == logan else [-r * 1.4, r * 1.4, -f * 2.7, f * 2.2]:
		var p := main.world.station.ground(s.pos.x + d.x, s.pos.z + d.z)
		if absf(p.y - s.pos.y) < 1.3 and main.world.solids.touch(p, 0.5) == null and _sans_arbre(p, 0.6) \
				and int(main.world.water.surface_at(p.x, p.z).kind) != Skier.Wet.OPEN:
			quitter()
			s.place(p.x, p.z, f)
			s.mode = mode
			main.world.tracks.cut()
			Sfx.play("click")
			return
	_dire("Pas ici", "Il n'y a pas la place de poser le pied.")


# ---------------------------------------------------------------- la voiture de l'auberge

func _logan_pres() -> bool:
	var s := main.skier
	if logan == null or not logan.visible or s.airborne or main.courses.phase != Courses.Phase.LIBRE:
		return false
	var p := logan.to_local(s.pos)
	return Vector2(p.x + 1.1, p.z + 0.2).length() < 1.9


func _prendre_logan() -> void:
	var s := main.skier
	if s.speed() > 4.0:
		return
	_logan_mode = s.mode
	main.world.solids.retire(_logan_solide)
	_logan_solide = null
	main.world.tracks.cut()
	logan.prendre(s)
	s.engin = logan
	Sfx.play("click")
	if not _clin:
		_clin = true
		_dire("La clé était sur le contact", "Elle démarre au quart de tour, comme en 2009.")


func _garer_logan(p: Vector3, cap: float) -> void:
	if _logan_solide:
		main.world.solids.retire(_logan_solide)
	logan.garer(p, cap, main.world.station)
	_logan_solide = main.world.solids.add_box(p.x, p.z, 4.4, 1.7, PI * 0.5 - cap, p.y - 0.5, p.y + 1.6, "Une voiture")


## Sa place devant l'auberge du Kastelberg, et nulle part ailleurs.
func _logan_au_parking() -> void:
	var place := _place_logan()
	if logan:
		logan.visible = false
	if place == Transform3D():
		return
	if logan == null:
		logan = Logan.new()
		add_child(logan)
	logan.trafic = main.world.trafic
	logan.traces = main.world.tracks
	logan.foule = main.world.foule
	logan.parking = place.origin
	_garer_logan(place.origin, atan2(place.basis.z.x, place.basis.z.z))


func _place_logan() -> Transform3D:
	var gerants: Variant = main.world.get("gerants")
	var donnee: Variant = gerants.get("place_logan") if gerants else null
	if donnee is Transform3D and donnee != Transform3D():
		return donnee
	if main.world.station.id != "la_bresse":
		return Transform3D()
	for q: Dictionary in main.world.station.doc.poi:
		if q.name != "Kastelberg":
			continue
		var auberge := Vector2(q.x + 791.1, q.z + 727.6)      # d'après OpenStreetMap, comptée depuis le sommet
		for d: float in range(12, 60, 3):
			for i in 16:
				var p := auberge + Vector2.from_angle(i * TAU / 16.0) * d
				var au_sol := main.world.station.ground(p.x, p.y)
				if main.world.station.normal_at(p.x, p.y, 3.0).y > 0.975 and main.world.solids.touch(au_sol, 4.0) == null and _sans_arbre(au_sol, 3.5):
					return Transform3D(Basis(Vector3.UP, 0.8), au_sol)
	return Transform3D()


# ---------------------------------------------------------------- quitter, garer

## Laisse l'engin sans rien demander : remontée, plan, retour en piste.
func quitter() -> void:
	var s := main.skier
	if s.engin == null:
		return
	var moteur := s.engin == moto
	if s.engin == logan:
		_garer_logan(s.pos if not s.airborne else main.world.station.ground(s.pos.x, s.pos.z), s.yaw)
	s.engin = null
	if s.airborne:
		s.air_time = 0.0            # le vol sous la voile n'est pas un saut à ski
	main.model.libre()
	if voile:
		voile.visible = false
	if moteur:
		if s.airborne:
			_ranger()
		else:
			_garer(s.pos, s.yaw)


## Chute ou mort : le pilote est éjecté, la machine se couche plus loin ; sous la voile on descend d'abord.
func chute() -> void:
	var s := main.skier
	if s.engin == null or s.engin.tient(s):
		return
	if s.engin == voile:
		Sfx.play("voile_claque")
		quitter()
		return
	if s.engin == logan:
		quitter()
		if int(main.world.water.surface_at(s.pos.x, s.pos.z).kind) == Skier.Wet.OPEN:
			_logan_au_parking()
		return
	s.engin = null
	main.model.libre()
	var p := main.world.station.ground(s.pos.x, s.pos.z)
	if int(main.world.water.surface_at(p.x, p.z).kind) == Skier.Wet.OPEN:
		_ranger()
		return
	_garer(p, s.yaw, true)
	_elan = Vector3(s.vel.x, 0, s.vel.z) * 0.7 + s.forward().cross(Vector3.UP) * 1.5
	var q := s.pos + s.vel.normalized() * 0.5      # éjecté devant la machine, ni dans un mur ni sous la neige
	if s.solids == null or not s.solids.blocks(q + Vector3.UP * 0.9, 0.1):
		s.pos = q
	s.pos.y = maxf(s.pos.y, s.ground(s.pos.x, s.pos.z))


func _garer(p: Vector3, cap: float, flanc := false) -> void:
	if moto == null:
		moto = Motoneige.new()
		add_child(moto)
	_retirer()
	_cap = cap
	_posee = true
	_elan = Vector3.ZERO
	moto.garer(p, cap, main.world.station, flanc)


func _retirer() -> void:
	if _solide:
		main.world.solids.retire(_solide)
		_solide = null


## Près de la gare la plus proche du joueur.
func _ranger() -> void:
	var best := INF
	var ou := Transform3D()
	for l: Lift in main.world.lifts.lifts:
		for sens: float in [-1.0, 1.0]:
			var o := l.top if sens > 0.0 else l.bottom
			var d := o.distance_to(main.skier.pos)
			if d < best:
				best = d
				ou = main.world.lifts.arrivee(l, sens)
	_posee = false
	_retirer()
	if moto:
		moto.visible = false
	if best == INF:
		return
	var f := -ou.basis.z
	for d: Vector3 in [ou.basis.x * 4.0, -ou.basis.x * 4.0, f * 6.0, ou.basis.x * 7.0, -ou.basis.x * 7.0]:
		var p := main.world.station.ground(ou.origin.x + d.x, ou.origin.z + d.z)
		if _place_libre(p, atan2(-f.x, -f.z)):
			_garer(p, atan2(-f.x, -f.z))
			return


func _place_libre(p: Vector3, cap: float) -> bool:
	var w := main.world
	if w.station.normal_at(p.x, p.z, 2.0).y < 0.82 or not w.station.inside(p.x, p.z, 60.0) or not _sans_arbre(p, 1.9):
		return false
	if int(w.water.surface_at(p.x, p.z).kind) != Skier.Wet.NONE:
		return false
	var f := Vector3(-sin(cap), 0, -cos(cap))
	for d: float in [-1.2, 0.0, 1.0]:
		var q := p + f * d
		if w.solids.touch(q, 0.8) or w.lifts.blocks(q + Vector3.UP, 0.6) or w.props.ramp_height(q.x, q.z) > 0.05:
			return false
	return true


func _sans_arbre(p: Vector3, marge: float) -> bool:
	return not main.world.station.trees_near(p.x, p.z).any(func(t: Vector3) -> bool: return Vector2(t.x - p.x, t.y - p.z).length() < t.z + marge)


# ---------------------------------------------------------------- chaque image

func suivre(delta: float) -> void:
	var s := main.skier
	var vole: bool = voile and s.engin == voile and s.airborne
	main.hud._mode.modulate = Color(0.35, 1.0, 0.55) if vole and voile.vario > 0.2 else Color.WHITE      # vario vert : ça monte
	if s.engin == voile and voile:
		if voile.plat > 8.0 and not _prevenu:
			_prevenu = true
			_dire("Pas assez de pente", "Tourne-toi vers la descente et prends de l'élan.")
		_prevenu = _prevenu and not s.airborne
		if s.fall_timer > 0.0 and not s.airborne:
			chute()
		elif voile.a_vole and not s.airborne and s.speed() < 0.6 and voile.gonfle < 0.05:
			_dire("Beau vol", Langue.t("%d min %02d s en l'air. Voile repliée.", [int(voile.duree / 60.0), int(voile.duree) % 60]), false)
			quitter()
	if s.engin:
		if s.engin != logan:
			_lecon(delta)
		return
	if _releve > 0.0:            # on la redresse à la main
		_releve -= delta
		moto.garer(main.world.station.ground(moto.position.x, moto.position.z), _cap, main.world.station)
		moto.basis = moto.basis * Basis(Vector3.BACK, -1.35 * smoothstep(0.0, 0.9, _releve))
		return
	if _elan.length() > 0.4:
		var p := moto.position + _elan * delta
		_elan = _elan.move_toward(Vector3.ZERO, 7.0 * delta)
		if main.world.solids.touch(p, 0.8) or not _sans_arbre(p, 0.7):
			_elan = Vector3.ZERO
		else:
			moto.garer(main.world.station.ground(p.x, p.z), _cap, main.world.station, true)
	elif _posee and _solide == null and moto.position.distance_to(s.pos) > 2.4:
		_cap = moto.rotation.y if not moto.couchee else _cap
		var g := moto.position.y
		_solide = main.world.solids.add_box(moto.position.x, moto.position.z, 2.9, 0.8, PI * 0.5 - _cap, g - 0.5, g + 0.9, "La motoneige")
	_ronde -= delta
	if _ronde < 0.0:
		_ronde = 2.0
		if not _posee or (moto.position.distance_to(s.pos) > LOIN and not main.cam.is_position_in_frustum(moto.position)):
			_ranger()


## [geste, texte] à montrer, vide sinon.
func invite() -> Array:
	var s := main.skier
	if s.engin == logan and logan:
		if logan.renversee > 0.8:
			return ["jump", "Remettre sur ses roues"]
		if logan.bute > 2.5:
			return ["jump", "Dégager la voiture"]
		return ["brake", "Marche arrière"] if logan.bute > 0.8 and not logan.recule else []
	if s.engin == null:
		if _logan_pres() and s.speed() < 4.0:
			return ["machine", "Prendre le volant"]
		if _moto_pres() and s.speed() < 4.0:
			return ["machine", "Relever la motoneige" if moto.couchee else "Prendre la motoneige"]
		return []
	if s.engin == moto and moto.trou > 0.27:
		return ["brake", "Enlisée : recule, ou secoue avec le saut"]
	if s.engin == moto and moto.bute > 0.6:
		return ["brake", "Marche arrière"]
	var su: Dictionary = Save.settings.hints
	var cle := "motoneige" if s.engin == moto else "parapente"
	var i := int(su.get(cle, 0))
	return LECONS[cle][i] if i < LECONS[cle].size() else []


## Une commande après l'autre, chacune jusqu'à ce qu'on s'en soit servi.
func _lecon(delta: float) -> void:
	var a := invite()
	if a.is_empty():
		return
	var cle := "motoneige" if main.skier.engin == moto else "parapente"
	var i := int(Save.settings.hints.get(cle, 0))
	if i >= LECONS[cle].size() or a != LECONS[cle][i]:
		return
	var fait: bool = Input.is_action_pressed(a[0]) or (a[0] == "steer_left" and Input.is_action_pressed("steer_right"))
	_su += delta * (6.0 if fait else 0.5)
	if _su > 5.0:
		_su = 0.0
		Save.settings.hints[cle] = i + 1


func _dire(titre: String, texte: String, essentiel := true) -> void:
	main.hud.toast(titre, texte, UiKit.TEAL, essentiel)
