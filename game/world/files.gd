class_name Files
extends RefCounted
## Les gens des remontées. Chaque siège a son groupe : il attend en file, avance quand le précédent part, glisse
## jusqu'à la ligne d'embarquement, s'assied, monte, se lève en haut et repart en patinant sur la neige.
## Tout est réglé sur l'avancement de la remontée ; ce sont des Pnj, dessinés par Foule comme les autres.

const PORTEE := 300.0         ## distance de la ligne où l'on suit les passagers
const RANG := 1.9             ## mètres entre deux groupes
const RANGS := 7
const VUS := 9                ## sièges à venir qui ont déjà leur groupe
const FENETRE := 11           ## sièges suivis de part et d'autre du joueur

class Ligne:
	var l: Lift
	var places: Array[Vector3] = []
	var sens := Vector3.FORWARD
	var charges := {}         ## numéro de siège -> Array[Pnj]
	var monte := 0.0          ## avancement où l'on s'assied, et où l'on se lève
	var descend := 0.0
	var sortie: Pnj.Trace
	var avant := 0.0          ## avancement à l'image précédente
	var neuve := true

var gens: Array[Pnj] = []     ## tous ceux qui sont tenus ici, à dessiner
var _f: Foule
var _lignes := {}             ## Lift -> Ligne
var _choix := 0.0


func setup(f: Foule) -> void:
	_f = f


func compte() -> int:
	var n := 0
	for q: Ligne in _lignes.values():
		for g: Array in q.charges.values():
			n += g.size()
	return n


func advance(delta: float) -> void:
	var ici := _f._joueur
	var lifts := _f.monde.lifts
	_choix -= delta
	if _choix < 0.0:
		_choix = 0.7
		for l: Lift in lifts._loops:
			if not l.kind in ["telesiege", "teleski"]:
				continue
			var pres: bool = l.boite.grow(PORTEE).has_point(ici) and l.nearest(ici).y < PORTEE
			if pres and not _lignes.has(l):
				_lignes[l] = _ouvrir(l)
			elif not pres and _lignes.has(l):
				for g: Array in (_lignes[l] as Ligne).charges.values():
					g.map(_f._rendre_modele)
				_lignes.erase(l)
	gens.clear()
	for l: Lift in _lignes:
		_tenir(_lignes[l], lifts, delta)


func _tenir(q: Ligne, lifts: LiftSystem, delta: float) -> void:
	var l := q.l
	var s: Dictionary = lifts._loops[l]
	var nombre: int = s.nombre
	var ici := _f._joueur
	var vides: Array[int] = []
	# --- en ligne, autour du joueur
	var centre := roundi((l.phase_of(l.nearest(ici).x if q.neuve else (s.e as Vector2).x, 1.0) - l.phase) * nombre)
	for j in FENETRE * 2 + 1:                        # du plus proche au plus lointain
		var v := posmod(centre + (j + 1) / 2 * (1 if j % 2 else -1), nombre)
		var phase := fposmod(l.phase + float(v) / nombre, 1.0)
		if phase >= q.monte and phase < q.descend and not q.charges.has(v):
			q.charges[v] = _groupe(l, 9)
	for v: int in q.charges:
		var phase := fposmod(l.phase + float(v) / nombre, 1.0)
		if phase < q.monte or phase > 0.75:
			continue                                 # en file
		var g: Array = q.charges[v]
		if phase >= q.descend:
			if phase < q.descend + 0.2:
				_debarquer(q, g, l)
			vides.append(v)
			continue
		if v == 0 and lifts._pris == l:              # le siège du joueur
			g.map(_f._rendre_modele)
			vides.append(v)
			continue
		if g.is_empty():
			continue
		var siege := l.boucle(phase)
		if siege.origin.distance_to(ici) > PORTEE + 40.0:
			g.map(_f._rendre_modele)
			vides.append(v)
		else:
			_asseoir(l, v, g, siege, delta)
	for v in vides:
		q.charges.erase(v)
	# --- la file
	if l.bottom.distance_to(ici) < 170.0 and q.places.size() > 1:
		_attendre(q, nombre, delta)
	q.neuve = false


## Sièges à venir, du plus proche au plus lointain : chaque départ fait avancer tout le monde d'un rang.
func _attendre(q: Ligne, nombre: int, delta: float) -> void:
	var l := q.l
	var base := (q.monte - l.phase) * nombre
	var pas := l.period / nombre
	var rang := 0.0
	var quai := l.boucle(q.monte)
	for j in VUS:
		var v := posmod(floori(base) - j, nombre)
		var reste := (fposmod(base, 1.0) + j) * pas          # secondes avant l'embarquement
		var bout := _place(q, rang)
		if not q.charges.has(v):
			var vu := not q.neuve and _f._visible(bout) and bout.distance_to(_f._joueur) < 120.0
			q.charges[v] = [] if vu or reste < 6.0 or rang > q.places.size() - 1.5 else _groupe(l, 17)
		var g: Array = q.charges[v]
		if g.is_empty():
			continue
		var va := smoothstep(7.5, 1.6, reste)
		var n := g.size()
		for i in n:
			var p: Pnj = g[i]
			var travers := q.sens.cross(Vector3.UP)
			var but := bout + travers * (i - (n - 1) * 0.5) * 0.85 + q.sens * (p.graine % 7) * 0.05
			if va > 0.0:
				but = but.lerp(_assise(l, quai, i, n), va)
			var yaw := lerp_angle(atan2(-q.sens.x, -q.sens.z), atan2(quai.basis.z.x, quai.basis.z.z), va)
			_glisser(p, but, yaw, delta, q.neuve)
			gens.append(p)
		rang += smoothstep(2.5, 6.5, reste)


func _place(q: Ligne, rang: float) -> Vector3:
	var i := clampi(int(rang), 0, q.places.size() - 2)
	return q.places[i].lerp(q.places[i + 1], clampf(rang - i, 0.0, 1.0))


## Il avance vers sa place à vitesse bornée, en patinant s'il faut.
func _glisser(p: Pnj, but: Vector3, yaw: float, dt: float, pose: bool) -> void:
	var s := p.s
	var vers := Vector2(but.x - s.pos.x, but.z - s.pos.z)
	var loin := vers.length()
	if pose or loin > 45.0:
		p.placer(but, Vector3(-sin(yaw), 0, -cos(yaw)))
		p.v = 0.0
		return
	p._temps += dt
	if loin < 0.15 and p.v == 0.0 and absf(angle_difference(s.yaw, yaw)) < 0.05:      # à sa place : il regarde autour
		p.c.steer = 1.3 * sin(p._temps * 0.5 + p.graine)
		s.vel = Vector3.ZERO
		s.pushing = 0.0
		return
	p.v = move_toward(p.v, minf(loin * 1.6, 1.9 if loin < 4.0 else 2.8) if loin > 0.15 else 0.0, 1.6 * dt)
	var pas := minf(p.v * dt, loin)
	var q := s.pos + Vector3(vers.x, 0, vers.y) / maxf(loin, 0.001) * pas
	q.y = _f.sol(q.x, q.z)
	var cap := atan2(-vers.x, -vers.y) if loin > 0.8 else yaw
	s.yaw = rotate_toward(s.yaw, cap, dt * 1.6)
	s.vel = (q - s.pos) / maxf(dt, 0.001)
	s.pos = q
	s.view_pos = q
	s.view_yaw = s.yaw
	s.normal = _f.station.normal_at(q.x, q.z)
	s.pushing = float(p.v > 0.35)
	p._patiner(dt)
	s.plow = 0.0
	s.leg = 0.0
	s.lean = lerpf(s.lean, 0.0, 1.0 - exp(-5.0 * dt))
	s.edge = 0.0
	p.biais = 0.0
	p.c.steer = 1.3 * sin(p._temps * 0.5 + p.graine) if p.v < 0.3 else 0.0


## Où se tient le passager `i` du siège : sous l'assise, au sol.
func _assise(l: Lift, xf: Transform3D, i: int, n: int) -> Vector3:
	var o := xf.origin
	if l.kind == "teleski":
		return _f.monde.lifts.tracte(xf).origin
	if l.kind == "telesiege":
		o = xf * Vector3((i - (n - 1) * 0.5) * _pas(l), 0, 0)
	return Vector3(o.x, _f.sol(o.x, o.z), o.z)


static func _pas(l: Lift) -> float:
	var places := clampi(int(l.info.seats), 1, 8)
	return minf(0.56, 2.0 * maxf(Lift.DEMI.telesiege, places * 0.27) / places)


func _asseoir(l: Lift, v: int, g: Array, xf: Transform3D, delta: float) -> void:
	for i in g.size():
		var p: Pnj = g[i]
		var but := xf
		if l.kind == "teleski":
			but = _f.monde.lifts.tracte(xf)
		else:
			but.origin = xf * Vector3((i - (g.size() - 1) * 0.5) * _pas(l), -2.93, 0.0)
		if not p.assis:
			var sol := but.origin if l.kind == "teleski" else _assise(l, xf, i, g.size())
			p.tire = l.kind == "teleski"
			p.passer(sol.y - but.origin.y)
			if p.s.pos.distance_to(sol) > 3.0:       # déjà en route quand on le découvre
				p.fondu = 1.0
			p.ecart = Vector3(p.s.pos.x - but.origin.x, 0.0, p.s.pos.z - but.origin.z) if p.tire and p.fondu < 1.0 else Vector3.ZERO
			p.assis = true
		p.fondu = minf(p.fondu + delta / 0.7, 1.0)
		if p.tire:
			but.origin += p.ecart * (1.0 - smoothstep(0.0, 1.0, p.fondu))
		p.siege = but
		if p.tire:
			p.perche.assign(_f.monde.lifts.tirer(l, v, xf, but, smoothstep(0.0, 1.0, p.fondu)))
		p.s.pos = but.origin
		p.s.view_pos = but.origin
		p.s.normal = but.basis.y
		p.s.view_yaw = atan2(but.basis.z.x, but.basis.z.z)
		p.s.yaw = p.s.view_yaw
		p.s.vel = Vector3.ZERO
		gens.append(p)


## En haut : on se lève, on glisse avec l'élan du siège, puis on patine jusqu'à la piste.
func _debarquer(q: Ligne, g: Array, l: Lift) -> void:
	for i in g.size():
		var p: Pnj = g[i]
		if l.top.distance_to(_f._joueur) > Foule.LOIN:
			_f._rendre_modele(p)
			continue
		var o := p.s.pos
		var sol := _f.sol(o.x, o.z)
		p.passer(o.y - sol)
		p.releve = 0.9
		p.assis = false
		p.trace = q.sortie
		p.k = 0
		p.arret = Pnj.Arret.NON
		p.arrive = false
		p.courbe = 0.0
		p.s.lean = 0.0
		p.voie = (i - (g.size() - 1) * 0.5) * 1.1
		p.s.pos.y = sol
		p.s.view_pos.y = sol
		p.s.normal = _f.station.normal_at(o.x, o.z)
		p.v = maxf(l.speed * l.pace(l.length - 3.0), 1.0)
		p._souffle = randf_range(25.0, 80.0)
		_f._pnjs.append(p)
	g.clear()


## Un siège sur deux environ, avec une à trois personnes différentes.
## `borne` : pas plus de monde que cela dans toutes les remontées.
func _groupe(l: Lift, borne: int) -> Array:
	var out := []
	if compte() + 1 >= borne * _f.part():
		return out
	var plein := _f.affluence()
	if plein < 0.1 and _f.monde.eclairage.ouvert():
		plein = 0.4
	if randf() > 0.55 * plein * minf(_f.part(), 1.4):
		return out
	var places := clampi(int(l.info.seats), 1, 8) if l.kind == "telesiege" else 1
	for i in mini(clampi([1, 1, 2, 2, 2, 3].pick_random(), 1, places), _f._plafond() - _f._compte()):
		out.append(_f.habitant(randf_range(0.1, 0.95)))
	return out


## Un skieur arrivé en bas près d'une remontée : la trace qui le mène au bout de la file, ou [].
func accueillir(p: Pnj) -> Array:
	for l: Lift in _lignes:
		var q: Ligne = _lignes[l]
		if l.bottom.distance_to(p.s.pos) > 80.0 or q.places.size() < 3:
			continue
		var bout := _place(q, minf(_longueur(q) + 0.8, q.places.size() - 1.0))
		var t := Pnj.Trace.new()
		t.chemin = true
		t.demi = 1.5
		var a := Vector2(p.s.pos.x, p.s.pos.z)
		var b := Vector2(bout.x, bout.z)
		if a.distance_to(b) < 9.0:
			continue
		var n := maxi(ceili(a.distance_to(b)), 2)
		var libre := true
		for i in range(1, n):
			var c := a.lerp(b, float(i) / n)
			libre = libre and _f.obstacle(Vector3(c.x, _f.station.height_at(c.x, c.y), c.y), 0.5) == Vector3.ZERO
		if not libre:
			continue
		n = maxi(n / int(Pnj.PAS), 2)
		for i in n + 1:
			t.pts.append(a.lerp(b, float(i) / n))
		p.file = l
		return [t, 0]
	return []


## Renversé dans la file, il y revient ensuite ; arraché à sa perche, il redescend par la piste.
func perdre(p: Pnj) -> void:
	for q: Ligne in _lignes.values():
		for v: int in q.charges:
			var g: Array = q.charges[v]
			if not p in g:
				continue
			g.erase(p)
			var ici := Vector2(p.s.pos.x, p.s.pos.z)
			if p.assis:
				p.assis = false
				p.tire = false
				p.arret = Pnj.Arret.NON
				p.arrive = false
				var pres := _f.autour(ici, 60.0).filter(func(e: Array) -> bool: return (e[0] as Pnj.Trace).reste(e[1]) > 60.0)
				pres.sort_custom(func(a: Array, b: Array) -> bool: return a[2] < b[2])
				p.trace = _f.ligne_de_pente(ici) if pres.is_empty() else pres[0][0]
				p.k = 0 if pres.is_empty() else pres[0][1]
			else:
				p.trace = Pnj.Trace.new()
				p.trace.chemin = true
				for i in 3:
					p.trace.pts.append(ici + Vector2(q.sens.x, q.sens.z) * i)
				p.k = 0
				p.file = q.l
				p.arret = Pnj.Arret.POSE
				p.attente = 1e9
				p.arrive = true
			_f._pnjs.append(p)
			return


func _longueur(q: Ligne) -> float:
	var n := 0.0
	for v: int in q.charges:
		if not (q.charges[v] as Array).is_empty() and not (q.charges[v][0] as Pnj).assis:
			n += 1.0
	return n


## Il prend le premier siège libre après ceux qui attendent déjà. Faux : pas de place, il reste où il est.
func prendre(p: Pnj) -> bool:
	if not _lignes.has(p.file):
		p.file = null
		return false
	var q: Ligne = _lignes[p.file]
	var nombre: int = _f.monde.lifts._loops[p.file].nombre
	var base := (q.monte - q.l.phase) * nombre
	var libre := -1
	for j in VUS:
		var v := posmod(floori(base) - j, nombre)
		if not (q.charges.get(v, []) as Array).is_empty():
			libre = -1
		elif libre < 0 and (fposmod(base, 1.0) + j) * q.l.period / nombre > 9.0 + p.s.pos.distance_to(q.l.bottom) / 1.6:
			libre = v
	if libre < 0:
		return false
	p.file = null
	q.charges[libre] = [p]
	return true


func _ouvrir(l: Lift) -> Ligne:
	var q := Ligne.new()
	q.l = l
	var d := 3.0 if l.kind == "telesiege" else 6.0
	q.monte = l.phase_of(d, 1.0)
	q.descend = l.phase_of(l.length - d, 1.0)
	_tracer(q)
	q.sortie = _sortie(l)
	return q


## Du siège à la piste : tout droit dans l'axe, l'esplanade d'arrivée, puis la trace la plus proche.
func _sortie(l: Lift) -> Pnj.Trace:
	var t := Pnj.Trace.new()
	t.chemin = true
	t.demi = 2.5
	var xf := l.boucle(l.phase_of(l.length - 3.0, 1.0))
	var ou := _f.monde.lifts.arrivee(l, 1.0)
	var o := Vector2(xf.origin.x, xf.origin.z)
	var f := Vector2(-xf.basis.z.x, -xf.basis.z.z)
	var arrivee := Vector2(ou.origin.x, ou.origin.z)
	var coins := PackedVector2Array([o, o + f * 9.0, arrivee])
	var pistes := _f.autour(arrivee, 140.0).filter(func(e: Array) -> bool: return (e[0] as Pnj.Trace).reste(e[1]) > 150.0)
	pistes.sort_custom(func(a: Array, b: Array) -> bool: return a[2] < b[2])
	if not pistes.is_empty():
		var e: Array = pistes[0]
		var k := mini(int(e[1]) + 2, (e[0] as Pnj.Trace).pts.size() - 3)
		coins.append((e[0] as Pnj.Trace).pts[k])
		t.ensuite = [e[0], k]
	t.pts.append(o)
	for i in coins.size() - 1:
		var n := maxi(roundi(coins[i].distance_to(coins[i + 1]) / Pnj.PAS), 1)
		for j in n:
			t.pts.append(coins[i].lerp(coins[i + 1], (j + 1.0) / n))
	for i in range(1, t.pts.size()):            # on passe à côté du pilier de la gare et des abris
		for essai in 4:
			var q := t.pts[i]
			var bute := _f.obstacle(Vector3(q.x, _f.station.height_at(q.x, q.y), q.y), 1.9)
			if bute == Vector3.ZERO:
				break
			t.pts[i] = q + Vector2(bute.x, bute.z) * 1.05
	return t


## Rangs libres derrière la gare de départ, du quai vers l'arrière.
func _tracer(q: Ligne) -> void:
	var l := q.l
	var f := -l.at(0.0, 1.0).basis.z
	var e: Vector3 = Lift.EMPRISE.get(l.kind, Vector3(1.6, 3.0, 1.6)) * Lift.ampleur(l.info)
	q.sens = f
	for tour: float in [0.0, 0.5, -0.5, 1.0, -1.0]:       # la file peut arriver de biais
		var g := f.rotated(Vector3.UP, tour)
		var places: Array[Vector3] = []
		for r in RANGS + 1:
			var p := l.bottom - f * (e.z + 0.6) - g * (r * RANG + 0.6)
			var libre := not _f.station.is_water(p.x, p.z) and _f.station.normal_at(p.x, p.z).y > 0.93
			for x: float in [-1.0, 0.0, 1.0]:
				var o := p + g.cross(Vector3.UP) * x
				o.y = _f.station.height_at(o.x, o.z)
				libre = libre and _f.obstacle(o, 0.45) == Vector3.ZERO
			if not libre:
				break
			places.append(p)
		if places.size() > q.places.size():
			q.places = places
			q.sens = g
