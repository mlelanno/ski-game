class_name Files
extends RefCounted
## Les gens des remontées : passagers assis ou tirés, files d'attente au départ. Rien n'est simulé :
## chacun est placé d'après l'heure de la remontée, et dessiné par Foule en silhouettes.

const PORTEE := 340.0         ## distance de la ligne où l'on dessine les passagers
const RANG := 1.7             ## mètres entre deux rangs
const RANGS := 7

var _f: Foule
var _proches: Array[Lift] = []
var _files := {}              ## Lift -> {places: Array[Vector3], yaw, colonnes}
var _choix := 0.0


func setup(f: Foule) -> void:
	_f = f


func advance(f: Foule, delta: float) -> void:
	_f = f
	_choix -= delta
	var ici := f._joueur
	var lifts := f.monde.lifts
	if _choix < 0.0:
		_choix = 0.7
		_proches.clear()
		for l: Lift in lifts.lifts:
			if l.boite.grow(PORTEE).has_point(ici) and l.kind in ["telesiege", "teleski", "telecabine", "tapis", "telepherique"]:
				_proches.append(l)
	var plein := f.affluence()
	if plein < 0.1 and f.monde.eclairage.ouvert():
		plein = 0.4
	if plein < 0.05:
		return
	for l in _proches:
		if lifts._loops.has(l) and l.kind != "telecabine" and (lifts._loops[l].e as Vector2).y < PORTEE:
			_passagers(l, lifts, plein)
		if l.bottom.distance_to(ici) < 160.0:
			_attente(l, plein)


## Une personne, toujours la même pour un numéro donné.
static func teintes(n: int) -> Vector3:
	var h := hash(n * 7919)
	return Silhouettes.teintes(Color(Foule.VESTES[h % Foule.VESTES.size()]), Color(Foule.PANTALONS[(h >> 5) % Foule.PANTALONS.size()]),
		Color(Foule.CASQUES[(h >> 9) % Foule.CASQUES.size()]), Color(Foule.SKIS[(h >> 13) % Foule.SKIS.size()]))


func _passagers(l: Lift, lifts: LiftSystem, plein: float) -> void:
	var s: Dictionary = lifts._loops[l]
	var nombre: int = s.nombre
	var ecart := l.length * 2.0 / nombre
	var centre := roundi((l.phase_of((s.e as Vector2).x, 1.0) - l.phase) * nombre)
	var portee := mini(int(260.0 / ecart), 12)
	var places := clampi(int(l.info.seats), 1, 8) if l.kind == "telesiege" else 1
	var m0 := l.phase_of(13.0, 1.0)                 # entre les deux gares seulement
	var m1 := l.phase_of(l.length - 13.0, 1.0)
	for k in range(centre - portee, centre + portee + 1):
		var v := posmod(k, nombre)
		if v == 0 and lifts._pris == l:
			continue
		var h := hash(v * 131 + l.index * 7)
		if (h % 100) * 0.01 > 0.25 + 0.65 * plein:
			continue
		var phase := fposmod(l.phase + float(v) / nombre, 1.0)
		if phase < m0 or phase > m1:
			continue
		var xf := l.boucle(phase)
		if l.kind == "teleski":
			var g := _f.station.ground(xf.origin.x, xf.origin.z)
			var surf := (h >> 8) % 6 == 0
			_f.montrer(Silhouettes.DEBOUT_SURF if surf else Silhouettes.TIRE, Foule._repere(_f.station.normal_at(g.x, g.z), atan2(xf.basis.z.x, xf.basis.z.z)), g, teintes(h), sin(_f._temps * 0.5 + v))
			_f.corps(g, 0.45, 1.75)
			continue
		var n := 1 + (h >> 7) % places
		var pas := minf(0.56, 2.0 * maxf(Lift.DEMI.telesiege, places * 0.27) / places)
		for i in n:
			var o := xf * Vector3((i - (n - 1) * 0.5) * pas, -2.93, 0.0)
			_f.montrer(Silhouettes.ASSIS_SURF if (h >> (10 + i)) % 7 == 0 else Silhouettes.ASSIS, xf.basis, o, teintes(h + i), sin(_f._temps * 0.35 + v + i * 2.0))


## La file avance d'un rang chaque fois qu'un véhicule part.
func _attente(l: Lift, plein: float) -> void:
	if not _files.has(l):
		_files[l] = _tracer(l)
	var q: Dictionary = _files[l]
	var rangs: int = q.places.size()
	if rangs < 2:
		return
	var cadence := 7.0
	var t := _f._temps / cadence + l.index * 0.37
	var pousse := smoothstep(0.0, 0.25, fposmod(t, 1.0))
	var tour := floori(t)
	var longueur := clampi(roundi(rangs * plein * (0.55 + 0.45 * sin(tour * 0.11 + l.index))), 1, rangs - 1)
	for r in longueur:
		var a: Vector3 = q.places[r + 1]
		var b: Vector3 = q.places[r]
		if r == 0 and pousse > 0.9:       # parti avec son siège
			continue
		var p := a.lerp(b, pousse)
		for c: int in q.colonnes:
			var n := (tour + r) * 11 + c + l.index * 1009
			var h := hash(n)
			if h % 5 == 0:
				continue
			var o: Vector3 = p + (q.travers as Vector3) * ((c - (q.colonnes - 1) * 0.5) * 0.95 + ((h >> 4) % 10) * 0.02) + (q.sens as Vector3) * ((h >> 8) % 10) * 0.03
			o.y = _f.sol(o.x, o.z)
			var surf := (h >> 12) % 6 == 0
			_f.montrer(Silhouettes.DEBOUT_SURF if surf else Silhouettes.DEBOUT, Foule._repere(_f.station.normal_at(o.x, o.z).slerp(Vector3.UP, 0.4), q.yaw), o, teintes(h), sin(_f._temps * 0.5 + h % 100))
			_f.corps(o, 0.4, 1.75)


## Rangs libres derrière la gare de départ, du quai vers l'arrière.
func _tracer(l: Lift) -> Dictionary:
	var f := -l.at(0.0, 1.0).basis.z
	var travers := f.cross(Vector3.UP)
	var e: Vector3 = Lift.EMPRISE.get(l.kind, Vector3(1.6, 3.0, 1.6)) * Lift.ampleur(l.info)
	var colonnes := 2 if l.kind in ["teleski", "tapis"] else clampi(int(l.info.seats), 2, 4)
	var mieux: Array[Vector3] = []
	var sens := f
	for tour: float in [0.0, 0.5, -0.5, 1.0, -1.0]:       # la file peut arriver de biais
		var g := f.rotated(Vector3.UP, tour)
		var places: Array[Vector3] = []
		for r in RANGS + 1:
			var p := l.bottom - f * (e.z + 0.6) - g * (r * RANG + 0.6)
			var libre := not _f.station.is_water(p.x, p.z) and _f.station.normal_at(p.x, p.z).y > 0.93
			for c in colonnes:
				var o := p + g.cross(Vector3.UP) * (c - (colonnes - 1) * 0.5) * 0.95
				o.y = _f.station.height_at(o.x, o.z)
				libre = libre and _f.obstacle(o, 0.45) == Vector3.ZERO
			if not libre:
				break
			places.append(p)
		if places.size() > mieux.size():
			mieux = places
			sens = g
	return {"places": mieux, "sens": sens, "travers": sens.cross(Vector3.UP), "yaw": atan2(-sens.x, -sens.z), "colonnes": colonnes if colonnes > 0 else 1}
