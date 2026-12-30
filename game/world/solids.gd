class_name Solids
extends RefCounted
## Tout ce qui est dur dans une station, au même endroit : murs, pylônes, panneaux, tables, rochers.
## Chaque système y inscrit ses objets pendant `setup` ; le skieur et la caméra n'interrogent que lui.
## Un volume est une boîte tournée ou un cylindre, avec un bas et un haut en y du monde.

const CELL := 16.0
const STEP_OVER := 0.30     ## en dessous (m), les skis passent dessus sans choc

enum Kind { BOX, ROUND }

class Solid:
	var kind := Kind.BOX
	var center := Vector2.ZERO
	var half := Vector2.ZERO    ## demi-longueur et demi-largeur ; rayon dans x pour un cylindre
	var angle := 0.0            ## même sens que les bâtiments d'OpenStreetMap : x local = (cos, sin)
	var bottom := 0.0
	var top := 0.0
	var label := ""             ## « Un pylône », « Une table » : affiché après une chute
	var qui: RefCounted         ## le Pnj, quand c'est quelqu'un : il peut être renversé

class Hit:
	var push := Vector3.ZERO    ## déplacement horizontal qui sort le point du volume
	var normal := Vector3.ZERO  ## du volume vers le point
	var solid: Solid

## Appelée avec les deux coins (x, z) de chaque recherche : la végétation y inscrit ses rochers et ses
## troncs au fur et à mesure, ils sont trop nombreux pour l'être au chargement.
var source: Callable
var count := 0
var _cells := {}                ## Vector2i(16 m) -> Array[Solid]


## Boîte : `length` le long de `angle`, `width` en travers.
func add_box(x: float, z: float, length: float, width: float, angle: float, bottom: float, top: float, label: String) -> Solid:
	var s := Solid.new()
	s.center = Vector2(x, z)
	s.half = Vector2(length, width) * 0.5
	s.angle = angle
	s.bottom = bottom
	s.top = top
	s.label = label
	return _store(s, s.half.length())


func add_round(x: float, z: float, radius: float, bottom: float, top: float, label: String) -> Solid:
	var s := Solid.new()
	s.kind = Kind.ROUND
	s.center = Vector2(x, z)
	s.half = Vector2(radius, radius)
	s.bottom = bottom
	s.top = top
	s.label = label
	return _store(s, radius)


func _store(s: Solid, reach: float) -> Solid:
	count += 1
	var a := Vector2i(((s.center - Vector2(reach, reach)) / CELL).floor())
	var b := Vector2i(((s.center + Vector2(reach, reach)) / CELL).floor())
	for i in range(a.x, b.x + 1):
		for j in range(a.y, b.y + 1):
			var c := Vector2i(i, j)
			if not _cells.has(c):
				_cells[c] = []
			_cells[c].append(s)
	return s


## Enlève un volume mobile (siège, cabine, wagon) avant de le reposer ailleurs.
func retire(s: Solid) -> void:
	count -= 1
	var r := Vector2.ONE * (s.half.x if s.kind == Kind.ROUND else s.half.length())
	var a := Vector2i(((s.center - r) / CELL).floor())
	var b := Vector2i(((s.center + r) / CELL).floor())
	for i in range(a.x, b.x + 1):
		for j in range(a.y, b.y + 1):
			(_cells[Vector2i(i, j)] as Array).erase(s)


## Copie figée, à interroger depuis un autre fil.
func snapshot() -> Solids:
	var s := Solids.new()
	s.count = count
	s._cells = _cells.duplicate(true)
	return s


## Volumes dont la case touche le disque donné, sans doublon. `sous_bois` faux : sans fabriquer celui de l'endroit.
func near(x: float, z: float, radius: float, sous_bois := true) -> Array[Solid]:
	if sous_bois and source.is_valid():
		source.call(Vector2(x - radius, z - radius), Vector2(x + radius, z + radius))
	var out: Array[Solid] = []
	var a := Vector2i(floori((x - radius) / CELL), floori((z - radius) / CELL))
	var b := Vector2i(floori((x + radius) / CELL), floori((z + radius) / CELL))
	for i in range(a.x, b.x + 1):
		for j in range(a.y, b.y + 1):
			for s: Solid in _cells.get(Vector2i(i, j), []):
				if not out.has(s):
					out.append(s)
	return out


## Contact le plus profond d'un corps debout en `p` (pieds), ou null.
func touch(p: Vector3, radius := 0.45, height := 1.75) -> Hit:
	var best: Hit = null
	var deepest := 0.0
	for s in near(p.x, p.z, radius):
		if s.top < p.y + STEP_OVER or s.bottom > p.y + height:
			continue
		var h := _overlap(s, Vector2(p.x, p.z), radius)
		if h != null and h.push.length() > deepest:
			deepest = h.push.length()
			best = h
	return best


## Vrai si une sphère touche un volume. Pour la caméra. `sous_bois` : comme `near`.
func blocks(p: Vector3, radius: float, sous_bois := true) -> bool:
	for s in near(p.x, p.z, radius, sous_bois):
		if s.top > p.y - radius and s.bottom < p.y + radius and _overlap(s, Vector2(p.x, p.z), radius) != null:
			return true
	return false


static func _overlap(s: Solid, p: Vector2, radius: float) -> Hit:
	var d := p - s.center
	var out := Vector2.ZERO
	if s.kind == Kind.ROUND:
		var gap := s.half.x + radius - d.length()
		if gap <= 0.0:
			return null
		out = (d.normalized() if d.length_squared() > 1e-6 else Vector2.RIGHT) * gap
	else:
		var l := d.rotated(-s.angle)
		var edge := l.clamp(-s.half, s.half)
		if edge != l:               # dehors : le coin ou le bord le plus proche
			var away := l - edge
			var gap := radius - away.length()
			if gap <= 0.0:
				return null
			out = (away.normalized() * gap).rotated(s.angle)
		else:                       # dedans : la face la plus proche
			var ox := s.half.x + radius - absf(l.x)
			var oz := s.half.y + radius - absf(l.y)
			if ox < oz:
				out = Vector2(ox if l.x >= 0.0 else -ox, 0.0)
			else:
				out = Vector2(0.0, oz if l.y >= 0.0 else -oz)
			out = out.rotated(s.angle)
	var h := Hit.new()
	h.push = Vector3(out.x, 0, out.y)
	h.normal = h.push.normalized()
	h.solid = s
	return h
