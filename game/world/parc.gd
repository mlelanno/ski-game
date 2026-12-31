class_name Parc
extends Node3D
## Le snowpark de la station : tremplins, bosses, rails, box et half-pipe en neige façonnée.
## L'emplacement vient de data/parcs.json (choisi par tests/parc_choix.gd dans les vraies zones OpenStreetMap,
## sinon au bord d'une vraie piste). Les modules sont calculés ici, sur le relief réel.
## Une seule formule donne la hauteur de neige ajoutée : le maillage et la glisse la lisent tous les deux.

const FICHIER := "res://data/parcs.json"
const LARGE := 7.5                 ## demi-largeur du couloir de la ligne (m)
const VOIE := 6.5                  ## écart des rails et des bosses à l'axe des tremplins
const FLANC := 0.9                 ## pente des côtés
const PORTEE := 480.0              ## rien n'est dessiné au-delà
const G := 9.81
## `vol` : durée de vol voulue (s). L'angle de la lèvre monte de `angle` à `raide` jusqu'à l'obtenir.
const TAILLES := {
	"petit": {"angle": 15.0, "raide": 26.0, "rayon": 12.0, "large": 2.0, "vol": 0.8, "mini": 6.5, "teinte": "bleue"},
	"moyen": {"angle": 20.0, "raide": 34.0, "rayon": 15.0, "large": 2.6, "vol": 1.5, "mini": 10.5, "teinte": "rouge"},
	"grand": {"angle": 25.0, "raide": 38.0, "rayon": 19.0, "large": 3.4, "vol": 2.15, "mini": 13.5, "teinte": "noire"},
}
const TABLE := 0.92                ## hauteur du plat et de la réception, en part de celle de la lèvre
const DROIT := 1.2                 ## bout droit avant la lèvre (m)
const FACE := 0.7                  ## face avant de la lèvre
const RAIL_HAUT := 0.45
const RAIL_ENTREE := 5.0
const RAIL_DEMI := 0.45            ## demi-largeur où les skis tiennent
const PIPE_FOND := 3.0
const PIPE_RAYON := 4.0
const PIPE_ANGLE := 1.257          ## 72 degrés au bord
const PIPE_BORD := 1.3
const PIPE_BOUT := 7.0             ## longueur où les murs montent puis redescendent
const NOMS := {"tremplin": "Tremplin", "bosses": "Bosses", "rail": "Rail", "box": "Box", "pipe": "Half-pipe"}

static var _doc := {}

var station: StationData
var solids: Solids
var modules: Array[Dictionary] = []
var _sites: Array[Dictionary] = []
var _cases := {}                   ## Vector2i(16 m) -> modules
var _s := 0.0                      ## dernier point lu, dans le repère de son module
var _c := 0.0
var _ds := 0.0                     ## pentes de la neige ajoutée, en long et en travers
var _dc := 0.0
var _lacher := 0.0


static func fiches(id: String) -> Array:
	if _doc.is_empty() and FileAccess.file_exists(FICHIER):
		_doc = JSON.parse_string(FileAccess.get_file_as_string(FICHIER))
	return _doc.get(id, [])


func setup(data: StationData) -> void:
	station = data
	for f: Dictionary in fiches(data.id):
		_dresser(f)


## Dame le couloir du parc dans la carte de surface, avant que le terrain et la neige ne la lisent.
static func damer(data: StationData) -> void:
	for f: Dictionary in fiches(data.id):
		_couloir(data, Vector2(f.x, f.z), Vector2(f.cx, f.cz), f.long, LARGE + 4.0)
		if f.has("pipe"):
			_couloir(data, Vector2(f.pipe.x, f.pipe.z), Vector2(f.pipe.cx, f.pipe.cz), f.pipe.long, 15.0)
		data.surface_image = Image.create_from_data(data.cols, data.rows, false, Image.FORMAT_RGBA8, data.surface)
		data.surface_image.generate_mipmaps()


static func _couloir(data: StationData, o: Vector2, d: Vector2, long: float, demi: float) -> void:
	var fin := o + d * (long + 15.0)
	var r := Rect2(o, Vector2.ZERO).expand(fin).grow(demi + 12.0)
	var a := Vector2i(((r.position + data.half) / data.cell).floor()).maxi(0)
	var b := Vector2i(((r.end + data.half) / data.cell).ceil())
	for z in range(a.y, mini(b.y, data.rows - 1) + 1):
		for x in range(a.x, mini(b.x, data.cols - 1) + 1):
			var q := Vector2(x, z) * data.cell - data.half
			var bord := demi - Geometry2D.get_closest_point_to_segment(q, o, fin).distance_to(q)
			var i := (z * data.cols + x) * 4
			data.surface[i] = maxi(data.surface[i], int(clampf(bord / 64.0 + 0.5, 0.0, 1.0) * 255.0))


func sites() -> Array[Dictionary]:
	return _sites


## Vrai si cette ligne traverse le parc : une course de vitesse n'a rien à y faire.
func sur_ligne(ligne: PackedVector2Array) -> bool:
	for i in ligne.size() - 1:
		var n := maxi(ceili(ligne[i].distance_to(ligne[i + 1]) / 4.0), 1)
		for k in n:
			var p := ligne[i].lerp(ligne[i + 1], float(k) / n)
			if hauteur(p.x, p.y) > 0.0:
				return true
	return false


## Disques à laisser libres : les modules, l'élan, les réceptions même trop longues ou de travers, la sortie. (x, z, rayon)
func reserve() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for m in modules:
		var n := ceili(float(m.long) / 5.0)
		for i in n + 1:
			var q: Vector2 = m.o + m.cap * (float(m.long) * i / n)
			out.append(Vector3(q.x, q.y, float(m.demi) + 2.5))
	for site in _sites:
		var n := ceili((float(site.long) + 30.0) / 6.0)
		for i in n + 1:
			var q: Vector2 = site.depart + site.cap * (i * 6.0 - 5.0)
			out.append(Vector3(q.x, q.y, LARGE + 1.5))
	return out


# ---------------------------------------------------------------- composition

func _dresser(f: Dictionary) -> void:
	var o := Vector2(f.x, f.z)
	var d := Vector2(f.cx, f.cz).normalized()
	var long := float(f.long)
	var v := _allures(o, d, long)
	var ici: Array[Dictionary] = []
	var curseur := 14.0
	var bas := 0.0
	for t: String in TAILLES:
		var s := curseur
		while s < long and v[int(s)] < float(TAILLES[t].mini):
			s += 1.0
		if s >= long:
			continue
		var m := _tremplin(o, d, s, t, v)
		if s + float(m.long) + 12.0 > long:
			continue
		ici.append(m)
		bas = s + float(m.long)
		curseur = bas + 15.0
	for a: Array in [["box", 12.0], ["bosses", 27.0], ["rail", 15.0], ["box", 14.0]]:
		_annexe(o, d, long, a[0], a[1], ici)
	if f.has("pipe"):
		var p: Dictionary = f.pipe
		ici.append({"genre": "pipe", "taille": "grand", "o": Vector2(p.x, p.z), "cap": Vector2(p.cx, p.cz).normalized(), "long": float(p.long), "large": 0.0,
			"demi": PIPE_FOND + PIPE_RAYON * sin(PIPE_ANGLE) + PIPE_BORD + PIPE_RAYON * (1.0 - cos(PIPE_ANGLE)) / FLANC})
	var gros := "petit"
	for m in ici:
		m.p = station.ground(m.o.x, m.o.y)
		modules.append(m)
		_ranger(m)
		if m.genre == "tremplin":
			gros = m.taille
	bas = minf(bas + 22.0, long)
	var ligne := PackedVector2Array()
	var n := ceili(bas / 5.0)
	for i in n + 1:
		ligne.append(o + d * (bas * i / n))
	var fin := o + d * bas
	var site := {"nom": f.nom, "reel": f.reel, "niveau": {"petit": "bleue", "moyen": "rouge", "grand": "noire"}[gros], "depart": o, "cap": d,
		"ligne": ligne, "arrivee": station.ground(fin.x, fin.y), "modules": ici, "long": bas}
	_sites.append(site)
	for m in ici:
		_batir(m)
	_panneau(site)


## Vitesse d'un skieur debout qui se laisse descendre, mètre par mètre.
func _allures(o: Vector2, d: Vector2, long: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var v := 3.0
	var y := station.height_at(o.x, o.y)
	for i in ceili(long) + 80:
		out.append(v)
		var q := o + d * (i + 1.0)
		var suite := station.height_at(q.x, q.y)
		var acc := G * ((y - suite) - 0.026) - 0.005 * v * v
		if v < 6.0:
			acc = maxf(acc, 0.9)          # deux coups de bâton au départ
		v = clampf(sqrt(maxf(v * v + 2.0 * acc, 1.0)), 1.0, 24.0)
		y = suite
	return out


## Le tremplin de cette taille le moins raide qui donne le vol voulu à l'allure `v`.
func _tremplin(o: Vector2, d: Vector2, s: float, t: String, v: PackedFloat32Array) -> Dictionary:
	var m := {}
	for degres in range(int(TAILLES[t].angle), int(TAILLES[t].raide) + 1):
		m = _rampe(o, d, s, t, v, deg_to_rad(degres))
		if float(m.air) >= float(TAILLES[t].vol):
			break
	return m


## Une rampe d'angle `a` : on simule le vol, puis on pose la réception sous la retombée.
func _rampe(o: Vector2, d: Vector2, s: float, t: String, v: PackedFloat32Array, a: float) -> Dictionary:
	var g: Dictionary = TAILLES[t]
	var arc := float(g.rayon) * sin(a)
	var levre := arc + DROIT
	var haut := float(g.rayon) * (1.0 - cos(a)) + DROIT * tan(a)
	var table := haut * TABLE
	var base := o + d * s
	var b := base + d * levre
	var avant := b - d * 1.0
	var pente := station.height_at(b.x, b.y) - station.height_at(avant.x, avant.y) + tan(a)
	var allure := sqrt(maxf(pow(v[int(s + levre)], 2.0) - 2.0 * G * haut, 20.0))
	var vx := allure / sqrt(1.0 + pente * pente)
	var vy := vx * pente
	var x := 0.0
	var y := station.height_at(b.x, b.y) + haut
	var temps := 0.0
	while temps < 4.0:
		var w := Vector2(vx, vy).length() * 0.005
		vy -= (G + vy * w) * 0.02
		vx -= vx * w * 0.02
		x += vx * 0.02
		y += vy * 0.02
		temps += 0.02
		var q := b + d * x
		if y < station.height_at(q.x, q.y) + table * 0.6:
			break
	var genou := levre + maxf(x * 0.73, FACE + 1.5)
	var fin := maxf(levre + x * 1.2, genou + table / tan(deg_to_rad(17.0)))
	return {"genre": "tremplin", "taille": t, "o": base, "cap": d, "large": float(g.large), "demi": float(g.large) + haut / FLANC,
		"arc": arc, "rayon": float(g.rayon), "tan": tan(a), "bosse": float(g.rayon) * (1.0 - cos(a)), "levre": levre, "haut": haut,
		"table": table, "genou": genou, "long": fin, "allure": allure, "portee": x, "air": temps}


## Rail, box ou bosses à côté de la ligne, au premier endroit libre.
func _annexe(o: Vector2, d: Vector2, long: float, genre: String, taille: float, ici: Array[Dictionary]) -> void:
	var r := Vector2(-d.y, d.x)
	var demi := 1.9 if genre == "bosses" else 1.4
	var s := 10.0
	while s + taille + 6.0 < long:
		for cote: float in [1.0, -1.0]:
			var c := VOIE * cote
			var libre := true
			for m in ici:
				var q: Vector2 = m.o - o
				var a := q.dot(d)
				if a < s + taille + 5.0 and a + float(m.long) > s - 5.0 and absf(q.dot(r) - c) < demi + float(m.demi):
					libre = false
					break
			if libre:
				ici.append({"genre": genre, "taille": "petit" if genre == "box" else "moyen", "o": o + d * s + r * c, "cap": d, "long": taille,
					"large": 1.4 if genre == "bosses" else 0.9, "demi": demi})
				return
		s += 2.0


func _ranger(m: Dictionary) -> void:
	var r := Vector2(-m.cap.y, m.cap.x)
	for i in ceili(float(m.long) / 6.0) + 1:
		for j in range(-2, 3):
			var q: Vector2 = m.o + m.cap * minf(i * 6.0, m.long) + r * (float(m.demi) * j * 0.5)
			var k := Vector2i(floori(q.x / 16.0), floori(q.y / 16.0))
			var l: Array = _cases.get_or_add(k, [])
			if not m in l:
				l.append(m)


# ---------------------------------------------------------------- surface

## Neige ajoutée à `s` m du début du module et `c` m à droite de son axe. Pose aussi les deux pentes.
func _epaisseur(m: Dictionary, s: float, c: float) -> float:
	_ds = 0.0
	_dc = 0.0
	if s < 0.0 or s > float(m.long) or absf(c) > float(m.demi):
		return 0.0
	var h := 0.0
	var pente := 0.0
	match m.genre:
		"pipe":
			return _pipe(m, s, c)
		"tremplin":
			if s <= float(m.arc):
				var k := sqrt(float(m.rayon) * float(m.rayon) - s * s)
				h = float(m.rayon) - k
				pente = s / k
			elif s <= float(m.levre):
				h = float(m.bosse) + (s - float(m.arc)) * float(m.tan)
				pente = m.tan
			elif s < float(m.levre) + FACE:
				pente = (float(m.table) - float(m.haut)) / FACE
				h = float(m.haut) + (s - float(m.levre)) * pente
			elif s <= float(m.genou):
				h = m.table
			else:
				pente = -float(m.table) / (float(m.long) - float(m.genou))
				h = (s - float(m.long)) * pente
		"bosses":
			var w := TAU / 9.0
			h = 0.24 * (1.0 - cos(s * w))
			pente = 0.24 * w * sin(s * w)
		_:
			if s >= RAIL_ENTREE:
				return RAIL_HAUT if absf(c) <= RAIL_DEMI else 0.0
			var u := s / RAIL_ENTREE
			h = RAIL_HAUT * u * u * (3.0 - 2.0 * u)
			pente = RAIL_HAUT * 6.0 * u * (1.0 - u) / RAIL_ENTREE
	var dehors := absf(c) - float(m.large)
	if dehors > 0.0:
		h -= FLANC * dehors
		_dc = -FLANC * signf(c)
	if h <= 0.0:
		_dc = 0.0
		return 0.0
	_ds = pente
	return h


func _pipe(m: Dictionary, s: float, c: float) -> float:
	var bout := minf(s, float(m.long) - s) / PIPE_BOUT
	var part := smoothstep(0.0, 1.0, bout)
	var x := absf(c) - PIPE_FOND
	if x <= 0.0 or part <= 0.0:
		return 0.0
	var levre := PIPE_RAYON * sin(PIPE_ANGLE)
	var haut := PIPE_RAYON * (1.0 - cos(PIPE_ANGLE))
	var h := haut
	var pente := 0.0
	if x <= levre:
		var k := sqrt(PIPE_RAYON * PIPE_RAYON - x * x)
		h = PIPE_RAYON - k
		pente = x / k
	elif x > levre + PIPE_BORD:
		h = haut - (x - levre - PIPE_BORD) * FLANC
		pente = -FLANC
	if h <= 0.0:
		return 0.0
	_dc = pente * part * signf(c)
	if bout < 1.0:
		_ds = h * 6.0 * bout * (1.0 - bout) / PIPE_BOUT * (1.0 if s < float(m.long) * 0.5 else -1.0)
	return h * part


## Module le plus haut sous ce point, lu pour un skieur à l'altitude `y` : à côté d'un rail on reste en bas.
func _sous(x: float, z: float, y := INF) -> Dictionary:
	var l: Array = _cases.get(Vector2i(floori(x / 16.0), floori(z / 16.0)), [])
	if l.is_empty():
		return {}
	var out := {}
	var mieux := 0.0
	var garde := Vector4.ZERO
	for m: Dictionary in l:
		var q := Vector2(x, z) - (m.o as Vector2)
		var s := q.dot(m.cap)
		var c := (m.cap as Vector2).cross(q)
		var h := _epaisseur(m, s, c)
		if h <= mieux:
			continue
		if s >= RAIL_ENTREE and (m.genre == "rail" or m.genre == "box") and y < station.height_at(x, z) + h - 0.25:
			continue
		mieux = h
		out = m
		garde = Vector4(s, c, _ds, _dc)
	_s = garde.x
	_c = garde.y
	_ds = garde.z
	_dc = garde.w
	return out


## Neige façonnée au-dessus du relief, en mètres ; 0 hors des modules.
func hauteur(x: float, z: float, y := INF) -> float:
	var m := _sous(x, z, y)
	return _epaisseur(m, _s, _c) if m else 0.0


## Pente d'un module, Vector3.ZERO ailleurs.
func normale(p: Vector3) -> Vector3:
	var m := _sous(p.x, p.z, p.y)
	if m.is_empty():
		return Vector3.ZERO
	var n := station.normal_at(p.x, p.z)
	var d: Vector2 = m.cap
	var g := d * _ds + Vector2(-d.y, d.x) * _dc
	return (n / n.y - Vector3(g.x, 0.0, g.y)).normalized()


# ---------------------------------------------------------------- glisse

## Le tremplin ou le bord de pipe d'où l'on s'envole, de 2,5 m avant la lèvre jusqu'au bord ; vide ailleurs.
func levre(p: Vector3) -> Dictionary:
	for m: Dictionary in _cases.get(Vector2i(floori(p.x / 16.0), floori(p.z / 16.0)), []):
		var q := Vector2(p.x, p.z) - (m.o as Vector2)
		var s := q.dot(m.cap)
		var c := absf((m.cap as Vector2).cross(q))
		if m.genre == "tremplin" and s > float(m.levre) - 2.5 and s < float(m.levre) + 0.4 and c < float(m.large) + 0.5:
			return m
		if m.genre == "pipe" and s > 0.0 and s < float(m.long) and c > PIPE_FOND + PIPE_RAYON * sin(PIPE_ANGLE) - 0.9 and c < float(m.demi):
			return m
	return {}


## Vrai si ce pas franchit une lèvre : le vol commence là, avec tout l'élan de la rampe.
func saute(avant: Vector3, s: Skier) -> bool:
	var v := Vector2(s.vel.x, s.vel.z)
	for m: Dictionary in _cases.get(Vector2i(floori(avant.x / 16.0), floori(avant.z / 16.0)), []):
		var d: Vector2 = m.cap
		var a := Vector2(avant.x, avant.z) - (m.o as Vector2)
		var b := Vector2(s.pos.x, s.pos.z) - (m.o as Vector2)
		if m.genre == "tremplin":
			if a.dot(d) <= float(m.levre) and b.dot(d) > float(m.levre) and absf(d.cross(a)) < float(m.large) + float(m.haut) / FLANC * 0.6 and v.dot(d) > 3.0:
				return true
		elif m.genre == "pipe":
			var bord := PIPE_FOND + PIPE_RAYON * sin(PIPE_ANGLE)
			var ca := d.cross(a)
			var cb := d.cross(b)
			if absf(ca) <= bord and absf(cb) > bord and s.vel.y > 0.2 and absf(ca) > bord - 1.5:
				# Le bord est presque vertical : l'élan part vers le haut et l'on retombe dans le mur.
				var r := Vector2(-d.y, d.x) * signf(cb)
				var recule := absf(cb) - bord + 0.06
				s.pos.x -= r.x * recule
				s.pos.z -= r.y * recule
				var vers := v.dot(r)
				s.vel.x -= r.x * (vers + 1.0)
				s.vel.z -= r.y * (vers + 1.0)
				s.vel.y = maxf(sqrt(s.vel.y * s.vel.y + vers * vers), 1.5)
				return true
	return false


## Sur un rail ou une box, les skis restent au milieu et glissent dans l'axe. Tourner à fond un instant en fait descendre.
func rail(s: Skier, dt: float, c: Skier.Controls) -> bool:
	var m := _sous(s.pos.x, s.pos.z, s.pos.y)
	if m.is_empty() or not m.genre in ["rail", "box"] or _s < RAIL_ENTREE * 0.8 or absf(_c) > RAIL_DEMI + 0.25 or s.fall_timer > 0.0 or s.mode != Skier.Mode.GLISSE:
		_lacher = 0.0
		return false
	_lacher = _lacher + dt if absf(c.steer) > 0.9 else 0.0
	var ecart := _c
	var d: Vector2 = m.cap
	var axe := Vector3(d.x, 0.0, d.y)
	var t := (axe - s.normal * axe.dot(s.normal)).normalized()
	var v := s.vel.dot(t)
	if v < 1.0 or _lacher > 0.7:
		return false
	v = maxf(v + (-G * t.y - 0.02 * G - 0.004 * v * v - c.brake * 2.0) * dt, 0.0)
	s.vel = t * v + Vector3(-d.y, 0.0, d.x) * (-ecart * 6.0)
	var cap := atan2(-d.x, -d.y)
	var off := wrapf(s.yaw - cap, -PI, PI)
	if absf(off) > PI * 0.5:
		off -= PI * signf(off)
	s.turn = c.steer * 2.6 if absf(c.steer) > 0.15 else off * 5.0
	s.yaw -= s.turn * dt
	s.edge = move_toward(s.edge, 0.0, dt * 4.0)
	s.pushing = 0.0
	s.slip = 0.6
	return true


# ---------------------------------------------------------------- image

## Point du maillage, dans le repère du module.
func _point(m: Dictionary, s: float, c: float, h: float) -> Vector3:
	var d: Vector2 = m.cap
	var q: Vector2 = m.o + d * s + Vector2(-d.y, d.x) * c
	return Vector3(q.x, station.height_at(q.x, q.y) + h, q.y) - (m.p as Vector3)


func _batir(m: Dictionary) -> void:
	var k := MeshKit.new()
	var neige := Modeles.neige()
	var teinte: Color = Palette.RUNS[TAILLES[m.taille].teinte]
	var rangs := PackedFloat32Array()
	var peints := {}                # début du rang -> couleur
	match m.genre:
		"tremplin":
			_rangs(rangs, 0.0, m.arc, 0.9)
			_rangs(rangs, m.arc, float(m.levre) - 0.35, 0.9)
			peints[rangs.size()] = teinte
			rangs.append_array([float(m.levre) - 0.35, m.levre, float(m.levre) + FACE])
			_rangs(rangs, float(m.levre) + FACE + 0.001, float(m.genou) - 0.25, 2.2)
			peints[rangs.size()] = teinte.lerp(neige, 0.45)
			rangs.append(float(m.genou) - 0.25)
			_rangs(rangs, m.genou, m.long, 2.2)
			rangs.append(m.long)
		"bosses":
			_rangs(rangs, 0.0, m.long, 0.75)
			rangs.append(m.long)
		"pipe":
			_rangs(rangs, 0.0, PIPE_BOUT, 0.7)
			_rangs(rangs, PIPE_BOUT, float(m.long) - PIPE_BOUT, 2.5)
			_rangs(rangs, float(m.long) - PIPE_BOUT, m.long, 0.7)
			rangs.append(m.long)
		_:
			_rangs(rangs, 0.0, RAIL_ENTREE, 0.7)
			rangs.append(RAIL_ENTREE - 0.001)
	var avant: Array[Vector3] = []
	for i in rangs.size():
		var l := _coupe(m, rangs[i])
		if i > 0:
			for j in l.size() - 1:
				var coul := neige
				if peints.has(i - 1) and j > 0 and j < l.size() - 2:
					coul = peints[i - 1]
				elif m.genre == "tremplin" and rangs[i] < float(m.levre) and (j == 1 or j == 3):
					coul = teinte      # les deux bords de la rampe
				elif m.genre == "pipe" and (j == 13 or j == l.size() - 15) and rangs[i] > PIPE_BOUT and rangs[i] < float(m.long) - PIPE_BOUT + 0.1:
					coul = Palette.RUNS.bleue
				k.quad(avant[j], l[j], l[j + 1], avant[j + 1], coul)
		avant = l
	if m.genre in ["rail", "box"]:
		_barre(m, k, teinte)
	elif m.genre == "tremplin":
		for cote: float in [-1.0, 1.0]:
			for q: Array in [[m.levre, float(m.large) + 0.3, 1.5, teinte], [m.genou, float(m.large) + 0.3, 1.1, Palette.YELLOW]]:
				var h := maxf(_epaisseur(m, float(q[0]) - 0.01, float(q[1]) * cote), 0.0)
				k.cone(_point(m, q[0], float(q[1]) * cote, h - 0.3), 0.045, 0.045, float(q[2]) + 0.3, 5, q[3])
	elif m.genre == "pipe":
		for s: float in [PIPE_BOUT, float(m.long) * 0.5, float(m.long) - PIPE_BOUT]:
			for cote: float in [-1.0, 1.0]:
				var c := (PIPE_FOND + PIPE_RAYON * sin(PIPE_ANGLE) + 0.7) * cote
				k.cone(_point(m, s, c, _epaisseur(m, s, c) - 0.3), 0.045, 0.045, 1.6, 5, Palette.RUNS.bleue)
	var vue := MeshKit.instance(k.mesh())
	vue.position = m.p
	vue.visibility_range_end = PORTEE
	add_child(vue)
	m.vue = vue


static func _rangs(l: PackedFloat32Array, a: float, b: float, pas: float) -> void:
	var n := maxi(ceili((b - a) / pas), 1)
	for i in n:
		l.append(lerpf(a, b, float(i) / n))


## Une tranche du module : les deux bords plongent sous la neige, les autres points sont sur la surface.
func _coupe(m: Dictionary, s: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if m.genre == "pipe":
		var bord := PIPE_FOND + PIPE_RAYON * sin(PIPE_ANGLE) + PIPE_BORD
		var demi: Array[float] = [float(m.demi) + 0.3, lerpf(bord, m.demi, 0.66), lerpf(bord, m.demi, 0.33), bord]
		for i in range(10, -1, -1):
			demi.append(PIPE_FOND + PIPE_RAYON * sin(PIPE_ANGLE * i / 10.0))
		var tout: Array[float] = []
		for c in demi:
			tout.append(-c)
		demi.reverse()
		tout.append_array(demi)
		for c in tout:
			var h := _epaisseur(m, s, c)
			var part := smoothstep(0.0, 1.0, minf(s, float(m.long) - s) / PIPE_BOUT)
			out.append(_point(m, s, c, h if part > 0.0 and absf(c) < float(m.demi) and absf(c) > PIPE_FOND + 0.01 else -0.12))
		return out
	var h := _epaisseur(m, s, 0.0)
	var w := float(m.large)
	var e := w + (h + 0.2) / FLANC
	for c: float in [-e, -w, 0.22 - w, w - 0.22, w, e]:
		out.append(_point(m, s, c, h if absf(c) < w + 0.01 else -0.2))
	return out


## La partie glissante d'un rail ou d'une box, ses pieds, et les volumes qui arrêtent qui vient de côté.
func _barre(m: Dictionary, k: MeshKit, teinte: Color) -> void:
	var a := RAIL_ENTREE - 0.4
	var n := ceili(float(m.long) - a)
	var acier := Color("59636f")
	for i in n:
		var p := _point(m, lerpf(a, m.long, float(i) / n), 0.0, RAIL_HAUT)
		var q := _point(m, lerpf(a, m.long, float(i + 1) / n), 0.0, RAIL_HAUT)
		var z := (p - q).normalized()
		var x := Vector3.UP.cross(z).normalized()
		var xf := Transform3D(Basis(x, z.cross(x), z), (p + q) * 0.5)
		var long := p.distance_to(q) + 0.02
		var demi := 0.3 if m.genre == "box" else 0.09
		if m.genre == "box":
			k.box(xf.translated_local(Vector3(0, -0.07, 0)), Vector3(0.6, 0.14, long), teinte, teinte.lightened(0.25))
			for cote: float in [-0.3, 0.3]:
				k.box(xf.translated_local(Vector3(cote, -0.03, 0)), Vector3(0.05, 0.07, long), acier)
		else:
			k.box(xf.translated_local(Vector3(0, -0.06, 0)), Vector3(0.18, 0.12, long), Palette.YELLOW)
		k.at((p + q) * 0.5 + Vector3(0, -0.45, 0), Vector3(0.12, 0.7, 0.12), acier)
		if solids:
			var o: Vector3 = m.p + (p + q) * 0.5
			solids.add_box(o.x, o.z, long, demi * 2.0, atan2(m.cap.y, m.cap.x), o.y - 0.9, o.y - 0.3, "Un rail" if m.genre == "rail" else "Une box")


## Panneau de départ : nom, niveau, et l'origine du parc quand il n'existe pas en vrai.
func _panneau(site: Dictionary) -> void:
	var d: Vector2 = site.cap
	var r := Vector2(-d.y, d.x)
	var q: Vector2 = site.depart + d * 3.0 - r * 7.8
	var p := station.ground(q.x, q.y)
	var n := Node3D.new()
	n.position = p
	n.rotation.y = atan2(-d.x, -d.y) + 0.35
	add_child(n)
	var k := MeshKit.new()
	for x: float in [-1.15, 1.15]:
		k.at(Vector3(x, 1.0, 0), Vector3(0.1, 3.0, 0.1), Palette.WOOD_NEW)
	k.at(Vector3(0, 1.85, 0), Vector3(2.7, 1.25, 0.08), Palette.INK)
	k.at(Vector3(-1.05, 2.12, 0.05), Vector3(0.36, 0.36, 0.03), Palette.RUNS[site.niveau].lightened(0.1))
	var vue := MeshKit.instance(k.mesh())
	vue.visibility_range_end = 220.0
	n.add_child(vue)
	var niveau: String = {"bleue": "Petits tremplins", "rouge": "Tremplins moyens", "noire": "Grands tremplins"}[site.niveau]
	_mot(n, site.nom, Vector3(0.2, 2.12, 0.06), 0.30, 1.9, Palette.PAPER)
	_mot(n, niveau, Vector3(0, 1.76, 0.06), 0.20, 2.4, Palette.PAPER)
	_mot(n, "Modules du jeu, vraie zone" if site.reel else "Ajouté pour le jeu", Vector3(0, 1.45, 0.06), 0.17, 2.4, Palette.SNOW_HALF)
	if solids:
		var a := atan2(-r.y, -r.x)
		solids.add_box(p.x, p.z, 2.4, 0.2, a - 0.35, p.y - 0.5, p.y + 2.5, "Un panneau")


static func _mot(parent: Node3D, texte: String, ou: Vector3, haut: float, large: float, c: Color) -> void:
	var l := Label3D.new()
	var f := UiKit.font(700)
	var taille := haut / 64.0
	taille = minf(taille, large / f.get_string_size(texte, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x)
	l.position = ou
	l.visibility_range_end = 70.0
	Texte3D.regler(l, {text = texte, font = f, font_size = 64, pixel_size = taille, modulate = c, outline_size = 0})
	parent.add_child(l)
