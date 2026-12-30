class_name SkierChute
extends SkierRagdoll
## Chute dont on se relève : le même corps désarticulé, qui garde un peu de tonus et suit la place que lui donne
## la physique du skieur. Skis, planche et bâtons tiennent au corps tant que le choc ne les arrache pas.
## `lever` le remet ensuite debout : pieds, bassin, buste, puis mains, en appui dans la neige.

const DEMI_SKI := 0.80
const DEMI_PLANCHE := 0.72
const LEGERS := ["spatule_g", "spatule_d", "talon_g", "talon_d", "pointe_g", "pointe_d", "nez", "queue"]
const CADRES := ["bassin", "buste", "tete", "pied_g", "pied_d"]

var ancre := Vector3.ZERO        ## où la physique situe le corps, et sa vitesse
var elan := Vector3.ZERO
var vole := false
var cap := 0.0                   ## cap du skieur : les skis y reviennent en glissant
var chausse := true              ## skis ou planche aux pieds
var bases := {}                  ## orientation des grands volumes pendant le relevé
var _repos := {}
var _up := Vector3.UP
var _leve := false
var _couche := {}
var _cadres := {}
var _angle := 0.0
var _ecart := Vector3.ZERO       ## recalage du bassin sur les jambes, et l'heure du dernier pas de `lever`
var _heure := 0.0
var _plies := {}
var _mort := false


## `v` : vitesse gardée ; `impact` : vitesse avant le choc ; `cote` : flanc sur lequel on tombe ; `skis`, `batons` : restent-ils pris.
func _init(rest: Dictionary, now: Dictionary, v: Vector3, impact: Vector3, board: bool, right: Vector3, cote: float, skis: bool, batons: bool) -> void:
	super(rest, now, impact, board)
	_repos = rest
	chausse = skis
	if skis and not board:
		for e: String in ["_g", "_d"]:
			for l: Array in [["pied", "spatule", 1.0], ["pied", "talon", 1.0], ["spatule", "talon", 1.0], ["orteil", "spatule", 0.8], ["genou", "spatule", 0.25], ["genou", "talon", 0.25]]:
				_long[[l[0] + e, l[1] + e, l[2]]] = (rest[l[0] + e] as Vector3).distance_to(rest[l[1] + e])
		_ecarts = _ecarts + [["spatule_g", "spatule_d", 0.14], ["talon_g", "talon_d", 0.14]]
	elif skis:
		for l: Array in [["pied_g", "nez", 1.0], ["pied_d", "nez", 1.0], ["pied_g", "queue", 1.0], ["pied_d", "queue", 1.0], ["nez", "queue", 1.0], ["genou_g", "nez", 0.15], ["genou_d", "queue", 0.15]]:
			_long[l] = (now[l[0]] as Vector3).distance_to(now[l[1]])
	if batons:
		for e: String in ["_g", "_d"]:
			_long[["main" + e, "pointe" + e, 1.0]] = (now["main" + e] as Vector3).distance_to(now["pointe" + e])
			_long[["coude" + e, "pointe" + e, 0.06]] = 1.05
			_ecarts = _ecarts + [["pointe" + e, "bassin", 0.40], ["pointe" + e, "cou", 0.45]]
	# Du tonus : jambes et bras à demi repliés, pas ceux d'un pantin.
	for e: String in ["_g", "_d"]:
		_long[["hanche" + e, "pied" + e, 0.004]] = 0.62
		_long[["epaule" + e, "main" + e, 0.006]] = 0.42
	# Le corps garde la vitesse de la physique ; il verse sur un flanc et bascule dans le sens du choc.
	var vite := impact.length()
	var plat := Vector3(impact.x, 0, impact.z)
	var spin := Vector3.UP.cross(right) * cote * lerpf(2.6, 1.2, smoothstep(6.0, 16.0, vite))
	if vite > 1.0:
		spin += Vector3.UP.cross(plat / vite) * clampf(vite * 0.28, 0.4, 5.0)
	var c := _centre()
	for n: String in points:
		_old[n] = points[n] - (v + spin.cross(points[n] - c) + Vector3.UP * clampf(vite * 0.07, 0.2, 1.4)) * STEP


func _centre() -> Vector3:
	return (points.bassin * 2.0 + points.cou + (points.pied_g + points.pied_d) * 0.5) * 0.25


## Le choc suivant est mortel : plus rien ne retient le corps.
func mourir() -> void:
	_mort = true


## Arrachés, skis et bâtons partent bas : ils suivent la pente avec le corps.
func eject(node: Node3D, xf: Transform3D, impact: Vector3, k: float, stick: bool) -> void:
	super(node, xf, impact, k, stick)
	debris[-1].vel.y = minf(debris[-1].vel.y, impact.y + 1.2)
	debris[-1].spin *= 0.6


func advance(delta: float, ground: Callable, solids: Object) -> void:
	if _leve:                        # rejeté à terre avant d'être debout
		_leve = false
		_old = points.duplicate()
	bases = {}
	var gap := ancre - _centre()
	if not _mort and Vector2(gap.x, gap.z).length() > 3.0:
		for n: String in points:
			points[n] += gap
			_old[n] += gap
	super(delta, ground, solids)


func _tick(ground: Callable, solids: Object) -> void:
	_up = super._pente(points.bassin, ground)
	if not _mort:
		var c := _centre()
		var u: Vector3 = (points.bassin - _old.bassin + points.cou - _old.cou) * 0.5 / STEP
		var a := (ancre - c) * 25.0 + (elan - u) * 8.0
		if vole:
			a.y += 9.8 + 25.0 * 0.6
		else:
			a.y = 0.0
		var pousse := a.limit_length(60.0) * STEP * STEP
		var tourne := 0.0
		if points.has("spatule_g"):
			var d: Vector3 = points.spatule_g - points.talon_g + points.spatule_d - points.talon_d
			tourne = wrapf(cap - atan2(-d.x, -d.z), -PI, PI) * 0.9 * STEP * smoothstep(0.5, 4.0, elan.length())
		var b := Basis(Vector3.UP, tourne)
		for n: String in points:
			points[n] = c + b * (points[n] - c) + pousse
			_old[n] = c + b * (_old[n] - c)
	super(ground, solids)


## Les skis pèsent peu : c'est le corps qui les entraîne.
func _tie(a: String, b: String, length: float, stiff: float) -> void:
	var d: Vector3 = points[b] - points[a]
	var l := maxf(d.length(), 1e-4)
	var wa := 3.0 if a in LEGERS else 1.0
	var wb := 3.0 if b in LEGERS else 1.0
	var fix := d * ((l - length) / l * stiff / (wa + wb))
	points[a] += fix * wa
	points[b] -= fix * wb


func _pente(_p: Vector3, _ground: Callable) -> Vector3:
	return _up


func _frotte(move: Vector3) -> Vector3:
	if _mort:
		return super(move)
	var l := move.length()
	return move * maxf(1.0 - 7.0 * STEP * STEP / maxf(l, 1e-6), 0.0) * (0.995 if l / STEP > 1.0 else 0.93)


## Skis et bâtons perdus glissent à côté du corps : il faudra les rechausser.
func _fly(d: Debris, ground: Callable, solids: Object) -> void:
	if not _mort:
		var gap := ancre - d.xf.origin
		var loin := Vector2(gap.x, gap.z).length()
		if loin > 1.3:
			var but := elan + gap * (1.0 - 1.3 / loin) * 2.5
			d.vel += Vector3(but.x - d.vel.x, 0, but.z - d.vel.z) * 4.0 * STEP
	super(d, ground, solids)
	# Posé sur un seul bout, il bascule à plat.
	var axe := d.xf.basis.y if d.stick else d.xf.basis.z
	var o := d.xf.origin
	var a := o - axe * (1.0 if d.stick else 0.8)
	var b := o + axe * (0.05 if d.stick else 0.8)
	var ha := a.y - float(ground.call(a.x, a.z))
	var hb := b.y - float(ground.call(b.x, b.z))
	if minf(ha, hb) < 0.06 and absf(ha - hb) > 0.04:
		var bas := a if ha < hb else b
		var tourne := Basis(axe.cross(Vector3.UP).normalized() * (1.0 if ha > hb else -1.0), minf(3.2 * STEP, absf(ha - hb) * 0.1))
		d.xf = Transform3D(tourne * d.xf.basis, bas + tourne * (o - bas))


# ---------------------------------------------------------------- se relever

func _os(a: String, b: String) -> Vector3:
	return (_repos[b] as Vector3) - (_repos[a] as Vector3)


## Avance le relevé jusqu'à `t` (0 à 1). `cible`, `droit` : points et volumes de la pose debout ; `vus` : volumes affichés.
func lever(t: float, cible: Dictionary, droit: Dictionary, vus: Dictionary, ground: Callable) -> void:
	if not _leve:
		_leve = true
		_ecart = Vector3.ZERO
		_heure = 0.0
		_plies = {}
		for n: String in points:
			_couche[n] = points[n] - ancre
		_cadres = vus.duplicate()
		var a := _cap(vus)
		var b := _cap(droit)
		_angle = clampf(wrapf(b - a, -PI, PI), -2.4, 2.4) if not is_nan(a) and not is_nan(b) else 0.0
	var tour := Basis(Vector3.UP, _angle * smoothstep(0.0, 0.60, t))
	var la := {}
	for n: String in _couche:
		la[n] = ancre + tour * (_couche[n] as Vector3)
	var w := {"pied_g": smoothstep(0.0, 0.42, t), "pied_d": smoothstep(0.10, 0.52, t), "bassin": smoothstep(0.18, 0.80, t), "buste": smoothstep(0.28, 0.90, t), "tete": smoothstep(0.10, 0.75, t)}
	bases = {}
	for n: String in CADRES:
		bases[n] = Basis(Quaternion((tour * (_cadres[n] as Basis)).orthonormalized()).slerp(Quaternion((droit[n] as Basis).orthonormalized()), w[n]))
	var bb: Basis = bases.bassin
	var bt: Basis = bases.buste
	var cuisse := _os("hanche_g", "genou_g").length()
	var tibia := _os("genou_g", "pied_g").length()
	var bras := _os("epaule_g", "coude_g").length()
	var avant := _os("coude_g", "main_g").length()
	# Pieds, puis bassin à portée des pieds.
	for e: String in ["_g", "_d"]:
		var pied: Vector3 = (la["pied" + e] as Vector3).lerp(cible["pied" + e], w["pied" + e])
		if t < 0.8:
			pied.y = maxf(pied.y, minf(float(ground.call(pied.x, pied.z)) + 0.08, pied.y + 0.3))
		points["pied" + e] = pied
	var bassin: Vector3 = (la.bassin as Vector3).lerp(cible.bassin, w.bassin)
	bassin.y = maxf(bassin.y, float(ground.call(bassin.x, bassin.z)) + 0.15)
	var pose := bassin
	for essai in 4:
		for e: String in ["_g", "_d"]:
			var d: Vector3 = points["pied" + e] - (bassin + bb * _os("bassin", "hanche" + e))
			bassin += d.normalized() * (maxf(d.length() - cuisse - tibia + 0.012, 0.0) + minf(d.length() - 0.34, 0.0))
	_ecart = _ecart.lerp(bassin - pose, 1.0 - exp(-(t - _heure) * 16.0))
	var ecoule := t - _heure
	_heure = t
	bassin = pose + _ecart
	points.bassin = bassin
	# Buste et tête.
	var dos0: Vector3 = la.cou - la.bassin
	var dos1: Vector3 = cible.cou - cible.bassin
	points.cou = bassin + dos0.normalized().slerp(dos1.normalized(), w.buste) * lerpf(dos0.length(), dos1.length(), w.buste)
	points.crane = points.cou + (bases.tete as Basis) * _os("cou", "crane")
	var db: Basis = droit.bassin
	var cote := Vector3(db.x.x, 0, db.x.z).normalized()
	var plis := smoothstep(0.0, 0.45, t)
	for e: String in ["_g", "_d"]:
		var k := -1.0 if e == "_g" else 1.0
		var bp: Basis = bases["pied" + e]
		points["hanche" + e] = bassin + bb * _os("bassin", "hanche" + e)
		points["epaule" + e] = points.cou + bt * _os("cou", "epaule" + e)
		points["genou" + e] = SkierModel._joint(points["hanche" + e], points["pied" + e], cuisse, tibia, _pli(la, "hanche" + e, "genou" + e, "pied" + e).slerp((-bp.z - bb.z * 0.6 + Vector3.UP * 0.3).normalized(), plis))
		points["orteil" + e] = points["pied" + e] + bp * _os("pied" + e, "orteil" + e)
		# Les mains poussent dans la neige à côté du bassin, puis reprennent leur place.
		var appui: Vector3 = bassin + cote * k * 0.36 - Vector3(db.z.x, 0, db.z.z).normalized() * 0.12
		appui.y = float(ground.call(appui.x, appui.z)) + 0.07
		var epaule: Vector3 = points["epaule" + e]
		var main: Vector3 = (la["main" + e] as Vector3).lerp(appui, smoothstep(0.0, 0.25, t)).lerp(cible["main" + e], smoothstep(0.48, 0.96, t))
		main = epaule + (main - epaule).limit_length(bras + avant - 0.015)
		main.y = maxf(main.y, float(ground.call(main.x, main.z)) + 0.06)
		points["main" + e] = main
		points["coude" + e] = SkierModel._joint(epaule, main, bras, avant, _pli(la, "epaule" + e, "coude" + e, "main" + e).slerp((bt * Vector3(k * 0.6, -0.55, 0.5)).normalized(), plis))
		# Coudes et genoux ne sautent pas d'un côté à l'autre du membre.
		for n: String in ["genou" + e, "coude" + e]:
			var ou: Vector3 = points[n]
			ou.y = maxf(ou.y, float(ground.call(ou.x, ou.z)) + 0.06)
			if _plies.has(n):
				ou = ancre + (_plies[n] as Vector3) + (ou - ancre - _plies[n]).limit_length(0.03 + ecoule * 3.0)
			points[n] = ou
			_plies[n] = ou - ancre
		if points.has("pointe" + e):
			var d0: Vector3 = la["pointe" + e] - la["main" + e]
			var d1: Vector3 = cible["pointe" + e] - cible["main" + e]
			var bout: Vector3 = main + d0.normalized().slerp(d1.normalized(), smoothstep(0.40, 0.95, t)) * d1.length()
			bout.y = maxf(bout.y, float(ground.call(bout.x, bout.z)) + 0.02)
			points["pointe" + e] = bout


## Sens où pliait un genou ou un coude, couché.
static func _pli(la: Dictionary, a: String, m: String, b: String) -> Vector3:
	var d: Vector3 = (la[m] as Vector3) * 2.0 - (la[a] as Vector3) - (la[b] as Vector3)
	return d.normalized() if d.length() > 0.02 else Vector3.UP


## Cap des pieds, ou du bassin quand les pointes regardent le ciel.
static func _cap(b: Dictionary) -> float:
	var f: Vector3 = -(b.pied_g as Basis).z - (b.pied_d as Basis).z
	if Vector2(f.x, f.z).length() < 0.7:
		f = -(b.bassin as Basis).z
	if Vector2(f.x, f.z).length() < 0.35:
		return NAN
	return atan2(-f.x, -f.z)
