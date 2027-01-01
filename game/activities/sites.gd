class_name Sites
extends RefCounted
## Où commencent et finissent les épreuves : une plate-forme dégagée, dans l'axe, avec de la pente et de la vue
## devant ; une arrivée d'aplomb, dégagée et visible de loin. Cherche aussi les faces de freeride.

const NON := -1e9

var w: World
var st: StationData


func _init(monde: World) -> void:
	w = monde
	st = monde.station


static func longueur(l: PackedVector2Array) -> float:
	var s := 0.0
	for i in l.size() - 1:
		s += l[i].distance_to(l[i + 1])
	return s


## Point à `d` mètres du début de la ligne.
static func point(l: PackedVector2Array, d: float) -> Vector2:
	for i in l.size() - 1:
		var s := l[i].distance_to(l[i + 1])
		if d <= s or i == l.size() - 2:
			return l[i].lerp(l[i + 1], d / maxf(s, 0.01))
		d -= s
	return l[-1]


func _h(p: Vector2) -> float:
	return st.height_at(p.x, p.y)


## Note d'un départ en `p` face à `cap`, d'après la seule forme du terrain ; NON si on ne peut pas y partir.
func note_depart(p: Vector2, cap: Vector2) -> float:
	var y := _h(p)
	if not st.inside(p.x, p.y, 40.0) or y - _h(p + cap * 20.0) < 1.8 or y - _h(p + cap * 60.0) < 5.0:
		return NON
	var n := st.normal_at(p.x, p.y, 5.0)
	var pente := Vector2(n.x, n.z) / maxf(n.y, 0.2)
	var vue := 0.0
	for d: float in [150.0, 350.0, 700.0, 1300.0]:
		var q := p + cap * d
		if st.inside(q.x, q.y, 5.0):
			vue += clampf((y - _h(q)) / d, -0.3, 0.4) * 0.25
	return vue * 9.0 - maxf(pente.length() - 0.30, 0.0) * 9.0 - absf(pente.dot(cap.orthogonal())) * 5.0


## Ce que les arbres, murs et remontées retirent à cette note ; NON si la place est prise.
func gene_depart(p: Vector2, cap: Vector2) -> float:
	if not Stade.degage(w, p, 2.4, 6.5) or not w.lifts.nearest_station(st.ground(p.x, p.y), Vector3.ZERO, 14.0).is_empty():
		return NON
	return _gene(p, cap, [-3.0, 5.0, 11.0, 18.0, 26.0], 1.6, 6.0) * 0.8


func _gene(p: Vector2, cap: Vector2, ou: Array, r: float, cote: float) -> float:
	var gene := 0
	for d: float in ou:
		if not Stade.degage(w, p + cap * d, r, 4.6):
			return NON
		for x: float in [-cote, cote]:
			gene -= int(not Stade.degage(w, p + cap * d + cap.orthogonal() * x, 1.0, 2.8))
	return gene


## Note d'une arrivée en `p`, atteinte dans le sens `cap` ; `oeil` : d'où on la découvre.
func note_arrivee(p: Vector2, cap: Vector2, oeil: Vector2) -> float:
	if not st.inside(p.x, p.y, 60.0):
		return NON
	var r := cap.orthogonal()
	var travers := absf(_h(p + r * 8.0) - _h(p - r * 8.0)) / 16.0
	var suite := (_h(p) - _h(p + cap * 30.0)) / 30.0
	return -travers * 13.0 - absf(suite - 0.10) * 7.0 - 2.5 * float(not vu(oeil, p))


func gene_arrivee(p: Vector2, cap: Vector2) -> float:
	var aire := p + cap * 16.0
	var file := 0.0 if w.lifts.nearest_station(st.ground(aire.x, aire.y), Vector3.ZERO, 38.0).is_empty() else 3.0      # pas dans la file d'une remontée
	return _gene(p, cap, [0.0, -20.0, -10.0, 8.0, 16.0, 26.0], 2.0, 7.0) * 0.6 - file


## Le meilleur de `essais` ([note, lieu, cap, s]) une fois la place vérifiée : on s'arrête dès que rien ne peut faire mieux.
static func _meilleur(essais: Array, gene: Callable) -> float:
	essais.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var mieux := NON * 0.5
	var ou := -1.0
	for e: Array in essais:
		if e[0] <= mieux:
			break
		var note: float = e[0] + gene.call(e[1], e[2])
		if note > mieux:
			mieux = note
			ou = e[3]
	return ou


## La banderole en `p`, à 5 m du sol, se voit-elle depuis `o` ?
func vu(o: Vector2, p: Vector2) -> bool:
	var a := _h(o) + 1.7
	var b := _h(p) + 5.0
	for i in range(1, 12):
		var k := i / 12.0
		if _h(o.lerp(p, k)) > lerpf(a, b, k):
			return false
	return true


## La même ligne entre son meilleur départ et sa meilleure arrivée, un point tous les 55 m ; vide si rien ne convient.
## `reste` : part minimale gardée ; `long` : longueur au plus.
func tailler(l: PackedVector2Array, reste := 0.55, long := INF) -> PackedVector2Array:
	var total := longueur(l)
	var essais := []
	var s := 0.0
	while s <= minf(total * 0.3, 320.0):
		var p := point(l, s)
		var cap := (point(l, s + Activities.CHECK) - p).normalized()
		essais.append([note_depart(p, cap) - s * 0.006, p, cap, s])
		s += 10.0
	var a := _meilleur(essais, gene_depart)
	if a < 0.0:
		return PackedVector2Array()
	total = minf(total, a + long)
	essais = []
	s = total
	while s >= maxf(total * (0.5 + reste * 0.3), a + 220.0):
		var p := point(l, s)
		var cap := (p - point(l, s - 30.0)).normalized()
		essais.append([note_arrivee(p, cap, point(l, s - 110.0)) - (total - s) * 0.004, p, cap, s])
		s -= 10.0
	var b := _meilleur(essais, gene_arrivee)
	return entre(l, a, b) if b > 0.0 else PackedVector2Array()


## Montée : les deux bouts d'aplomb et dégagés, `long` mètres au plus.
func tailler_montee(l: PackedVector2Array, long: float) -> PackedVector2Array:
	var total := minf(longueur(l), long)
	var bouts := []
	for plage: Vector2 in [Vector2(0.0, minf(total * 0.25, 200.0)), Vector2(total * 0.7, total)]:
		var mieux := NON * 0.5
		var ou := -1.0
		var s := plage.x
		while s <= plage.y:
			var p := point(l, s)
			var cap := (point(l, s + 15.0) - point(l, maxf(s - 15.0, 0.0))).normalized()
			var r := cap.orthogonal()
			if Stade.degage(w, p, 2.4, 5.0) and Stade.degage(w, p + cap * 8.0, 2.0, 4.0) and Stade.degage(w, p - cap * 8.0, 2.0, 4.0):
				var note := -absf(_h(p + r * 6.0) - _h(p - r * 6.0)) / 12.0 * 10.0 - absf(s - (0.0 if bouts.is_empty() else plage.y)) * 0.004
				if note > mieux:
					mieux = note
					ou = s
			s += 10.0
		bouts.append(ou)
	return entre(l, bouts[0], bouts[1]) if bouts[0] >= 0.0 and bouts[1] > bouts[0] + 300.0 else PackedVector2Array()


static func entre(l: PackedVector2Array, a: float, b: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var s := a
	while s < b - 20.0:
		out.append(point(l, s))
		s += Activities.CHECK
	out.append(point(l, b))
	return out


# ---------------------------------------------------------------- freeride

## Creux et bosses de part et d'autre d'un point (m) : couloirs, arêtes, ruptures.
func _relief(p: Vector2, cap: Vector2) -> float:
	var r := cap.orthogonal()
	var y := _h(p) * 2.0
	return minf(absf(_h(p + r * 14.0) + _h(p - r * 14.0) - y) + 0.6 * absf(_h(p + cap * 14.0) + _h(p - cap * 14.0) - y), 5.0)


## Les plus belles faces hors piste : raides, creusées, longues, avec un départ et une arrivée corrects.
## `pistes` : [{nom, ligne}] ; rend [{nom, niveau, ligne, chute, relief}].
func faces(pistes: Array) -> Array:
	var germes: Array = []
	for d: Dictionary in pistes:
		germes.append([d.nom, d.ligne[0]])
	for l in w.lifts.lifts:
		germes.append([l.title(), Vector2(l.top.x, l.top.z)])
	var essais: Array = []
	for g: Array in germes:
		for rayon: float in [70.0]:
			for a in 8:
				var f := _face(g[1] + Vector2.from_angle(a * TAU / 8.0) * rayon)
				if not f.is_empty():
					f.nom = "Sous " + str(g[0])
					essais.append(f)
	essais.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.note > b.note)
	var out: Array = []
	for f: Dictionary in essais.slice(0, 40):
		if out.size() >= 3 or f.note < essais[0].note * 0.3:      # une face moyenne ne vaut pas la belle
			break
		if out.any(func(x: Dictionary) -> bool: return x.nom == f.nom or x.ligne[0].distance_to(f.ligne[0]) < 120.0):
			continue
		var l := tailler(f.ligne, 0.7)
		if l.size() < 6:
			continue
		f.ligne = l
		f.chute = _h(l[0]) - _h(l[-1])
		out.append(f)
	return out


func _face(q: Vector2) -> Dictionary:
	var l := PackedVector2Array()
	var cap := Vector2.ZERO
	var hors := 0
	var relief := 0.0
	var pentes := 0.0
	while l.size() < 26:
		if not st.inside(q.x, q.y, 160.0) or st.is_water(q.x, q.y) or st.forest_at(q.x, q.y) > 0.4:
			break
		var n := st.normal_at(q.x, q.y, 12.0)
		var g := Vector2(n.x, n.z)
		var pente := g.length() / maxf(n.y, 0.1)
		if pente < 0.10 or pente > 0.85 and l.size() > 1 or l and _h(q) > _h(l[-1]) - 4.0:
			break
		l.append(q)
		hors += int(st.piste_distance(q.x, q.y) < -8.0)
		pentes += minf(pente, 0.75)
		cap = (cap + g.normalized() * 1.2).normalized()
		relief += _relief(q, cap)
		q += cap * Activities.CHECK
	if l.size() < 7:
		return {}
	var part := float(hors) / l.size()
	if part < 0.6:
		return {}
	relief /= l.size()
	var chute := _h(l[0]) - _h(l[-1])
	return {"niveau": "itineraire", "ligne": l, "chute": chute, "relief": relief,
		"note": chute * part * part * (0.35 + minf(relief / 2.2, 1.2)) * smoothstep(0.18, 0.5, pentes / l.size()) * (1.0 - 0.9 * smoothstep(0.52, 0.68, pentes / l.size()))}      # raide, pas une paroi