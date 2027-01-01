class_name Terrassement
extends RefCounted
## Plateformes des gares de remontées : le terrain est nivelé sous la gare et le quai, puis rejoint
## la pente en douceur. Les gares restent à leur place réelle ; seul le sol bouge, de quelques mètres.

const FONDU := 16.0     ## largeur du raccord, en mètres
const MAXI := 4.0       ## déblai ou remblai maximal ; au-delà, ce sont les fondations qui descendent
## Demi-largeur, longueur devant (vers la ligne), longueur derrière.
const QUAIS := {"telesiege": Vector3(6.5, 14.0, 8.0), "telecabine": Vector3(8.0, 14.0, 10.0),
	"telepherique": Vector3(11.0, 9.0, 14.0), "teleski": Vector3(4.0, 8.0, 4.0), "tapis": Vector3(2.5, 4.0, 3.0)}


static func gares(s: StationData) -> void:
	var somme := {}     # case -> [poids, poids * niveau visé, poids le plus fort]
	var plafond := {}   # case -> niveau à ne pas dépasser dans une halle et contre ses murs
	for l: Dictionary in s.doc.lifts:
		if not QUAIS.has(l.kind):
			continue
		var q: Vector3 = QUAIS[l.kind] * (Lift.ampleur(l) if l.kind != "tapis" else 1.0)
		var n: int = l.points.size()
		for bout: Array in [[l.points[0], l.points[1]], [l.points[n - 1], l.points[n - 2]]]:
			var p := Vector2(bout[0][0], bout[0][2])
			var f := (Vector2(bout[1][0], bout[1][2]) - p).normalized()
			_quai(s, p, f, q, somme, plafond if l.kind in ["telecabine", "telepherique"] else {})
	var bc := int(s.doc.bounds_cells)
	var large := ceili((s.cols - 1) / float(bc))
	for k: int in somme:
		var e: Array = somme[k]
		var h := s.heights[k]
		h += clampf(e[1] / e[0] - h, -MAXI, MAXI) * float(e[2])
		h = minf(h, plafond.get(k, h))
		s.heights[k] = h
		var i := k % s.cols
		var j := k / s.cols
		for bi in range(maxi(i - 2, 0) / bc, mini((i + 2) / bc, large - 1) + 1):
			for bj in range(maxi(j - 2, 0) / bc, (j + 2) / bc + 1):
				var b := (bj * large + bi) * 2
				if b + 1 < s.block_bounds.size():
					s.block_bounds[b] = minf(s.block_bounds[b], h)
					s.block_bounds[b + 1] = maxf(s.block_bounds[b + 1], h)


static func _quai(s: StationData, p: Vector2, f: Vector2, q: Vector3, somme: Dictionary, plafond: Dictionary) -> void:
	var niveau := 0.0
	var n := 0
	for i in 5:
		for j in 7:
			var m := p + f * lerpf(-q.z, q.y, j / 6.0) + f.orthogonal() * lerpf(-q.x, q.x, i / 4.0)
			niveau += s.height_at(m.x, m.y)
			n += 1
	niveau /= n
	var portee := maxf(q.y, q.z) + q.x + FONDU
	var a := Vector2i(((p + s.half - Vector2(portee, portee)) / s.cell).floor())
	var b := Vector2i(((p + s.half + Vector2(portee, portee)) / s.cell).ceil())
	for j in range(maxi(a.y, 0), mini(b.y, s.rows - 1) + 1):
		for i in range(maxi(a.x, 0), mini(b.x, s.cols - 1) + 1):
			var k := j * s.cols + i
			if s.surface[k * 4 + 2] > 8:
				continue    # ni lac ni ruisseau
			var d := Vector2(i, j) * s.cell - s.half - p
			var le_long := d.dot(f)
			var dehors := Vector2(maxf(maxf(le_long - q.y, -le_long - q.z), 0.0), maxf(absf(d.dot(f.orthogonal())) - q.x, 0.0)).length()
			var w := 1.0 - smoothstep(s.cell * 0.8, FONDU, dehors)
			if w <= 0.001:
				continue
			var e: Array = somme.get_or_add(k, [0.0, 0.0, 0.0])
			e[0] += w
			e[1] += w * niveau
			e[2] = maxf(e[2], w)
			plafond[k] = minf(plafond.get(k, INF), niveau + maxf(dehors - s.cell, 0.0))    # la butte est déblayée, son talus part à 45°
