extends "res://tests/pose_sheet.gd"
## Contrôles du skieur : godot --headless --path game res://tests/v3_personnage.tscn [-- catalogue,habits,poses,mort,stations [station,…]]
## habits : toutes les paires de pièces voisines, dans six poses ; on compte les points d'une pièce qui sortent de celle qui la couvre.
## Quitte avec le code 1 au moindre échec.

const NOMBRES := {"ski": 10, "fixation": 5, "baton": 5, "snowboard": 5, "casque": 5, "masque": 5, "veste": 5, "pantalon": 5, "chaussure": 5, "gant": 5, "sac": 6}
const GESTES := ["Debout", "Glisse", "Virage droite", "Vitesse", "Compression", "Télésiège"]
## Dessus, dessous, tolérance (m) : épaisseur admise des coutures et des boucles.
const COUCHES := [["veste", "pantalon", 0.006], ["pantalon", "chaussure", 0.007], ["veste", "TourDeCou", 0.005], ["casque", "Tete", 0.003],
	["masque", "Tete", 0.003], ["masque", "casque", 0.006], ["gant", "veste", 0.006]]
## Matières qui forment la surface couvrante, par famille (indices de SkierGear.SLOTS).
const SURFACE := {"veste": ["veste", "empiecement"], "pantalon": ["pantalon", "genou"], "casque": ["casque"], "masque": ["ecran"], "gant": ["gant", "encre"]}
const MAILLE := 0.03
const PERMIS := 0.004           ## part de points percés admise

var failed := 0
var passed := 0
var _forme := {}               ## nom de pièce -> {p, n, slot, b, w} au repos
var _binds := {}               ## nom de pièce -> [os, bind]


func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  ÉCHEC : ", what)


func _ready() -> void:
	Save.persistent = false
	_stage = Node3D.new()
	add_child(_stage)
	var a := OS.get_cmdline_user_args()
	for w in (a[0].split(",") if a.size() > 0 else PackedStringArray(["catalogue", "habits", "poses", "mort", "stations"])):
		var t := Time.get_ticks_msec()
		await call("_t_" + w)
		print("%s : %.1f s" % [w, (Time.get_ticks_msec() - t) / 1000.0])
	_stage.free()
	print("%d vérifications réussies, %d échecs" % [passed, failed])
	get_tree().quit(mini(failed, 1))


func _t_catalogue() -> void:
	var m := SkierModel.new()
	var vus := {}
	for f: Dictionary in SkierGear.donnees().familles:
		if not f.get("portable", false):      # engins des pistes : le lot décor les contrôle
			continue
		check(f.articles.size() == NOMBRES.get(f.id, -1), "%s : %d articles" % [f.id, f.articles.size()])
		for x: Dictionary in f.articles:
			var nom := "%s/%s" % [f.id, x.id]
			check(not vus.has(nom), nom + " en double")
			vus[nom] = true
			if x.id == "sans_sac":
				continue
			check(str(x.source).begins_with("https://") and x.marque and x.modele and x.has("usage"), nom + " : fiche incomplète")
			var teintes: Array = [x.couleurs]
			for c: Dictionary in x.get("coloris", []):
				teintes.append(c.couleurs)
			for t: Array in teintes:
				check(t.size() == x.couleurs.size() and t.all(func(h: String) -> bool: return Color.html_is_valid(h)), nom + " : couleurs")
			if x.has("coloris"):
				check(x.coloris[0].couleurs == x.couleurs, nom + " : le premier coloris n'est pas celui par défaut")
			if f.id not in ["fixation", "gant"]:
				check(x.marque in SkierGear.MARQUES or f.id in ["ski", "snowboard"], nom + " : marque absente de la planche des noms")
			var seul := SkierModel.piece(f.id, x.id)
			check(seul.get_child_count() == (1 if f.id not in ["ski", "fixation", "baton", "snowboard"] else 2), nom + " : pièce seule vide")
			seul.free()
			m.wear({f.id: x.id})
			check(m._worn[f.id].id == x.id, nom + " : non porté")
	for t: Dictionary in SkierGear.donnees().tenues:
		check(t.choix.size() == NOMBRES.size(), t.nom + " : tenue incomplète")
		for f: String in t.choix:
			var a := SkierGear.article(f, t.choix[f])
			check(not a.is_empty(), "%s : %s inconnu" % [t.nom, t.choix[f]])
			if "/" in t.choix[f] and not a.is_empty():
				var id: String = str(t.choix[f]).get_slice("/", 1)
				check(a.coloris.any(func(c: Dictionary) -> bool: return c.id == id), "%s : coloris %s inconnu" % [t.nom, t.choix[f]])
	m.free()
	for leger: bool in [false, true]:
		m = SkierModel.new(leger)
		var pire := 0
		for i in SkierModel.OUTFITS.size():
			m.dress(i, false)
			var n := 0
			for x: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
				if x.visible and x.mesh and x != m._plank and x != m._fixes[2]:
					n += x.mesh.surface_get_array_index_len(0) / 3
			pire = maxi(pire, n)
		print("  triangles, version %s : %d" % ["légère" if leger else "complète", pire])
		check(pire < (5000 if leger else 60000), "%d triangles" % pire)
		m.free()


# ---------------------------------------------------------------- habits

func _charge(m: SkierModel, nom: String) -> void:
	var n: MeshInstance3D = m._parts[nom]
	var a := n.mesh.surface_get_arrays(0)
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var slots := PackedInt32Array()
	for q in uv:
		slots.append(int(q.x * 32.0))
	_forme[nom] = {"p": a[Mesh.ARRAY_VERTEX], "n": a[Mesh.ARRAY_NORMAL], "slot": slots, "i": a[Mesh.ARRAY_INDEX], "b": a[Mesh.ARRAY_BONES], "w": a[Mesh.ARRAY_WEIGHTS]}
	var binds := []
	for i in n.skin.get_bind_count():
		var os := n.skin.get_bind_bone(i)
		if os < 0:
			os = m._skeleton.find_bone(n.skin.get_bind_name(i))
		binds.append([os, n.skin.get_bind_pose(i)])
	_binds[nom] = binds


## Points d'une pièce dans la pose du moment : [positions, normales] ; `garde` limite aux matières voulues.
func _peau(m: SkierModel, nom: String, garde: Array, pas: int) -> Array:
	var f: Dictionary = _forme[nom]
	var os: Array[Transform3D] = []
	for b: Array in _binds[nom]:
		os.append(m._skeleton.get_bone_global_pose(b[0]) * (b[1] as Transform3D))
	var p: PackedVector3Array = f.p
	var nn: PackedVector3Array = f.n
	var slot: PackedInt32Array = f.slot
	var ib: PackedInt32Array = f.b
	var w: PackedFloat32Array = f.w
	var k := ib.size() / p.size()
	var oks := garde.map(func(s: String) -> int: return SkierGear.SLOTS.find(s))
	var out := PackedVector3Array()
	var dirs := PackedVector3Array()
	var repos := PackedVector3Array()
	for i in range(0, p.size(), pas):
		if not oks.is_empty() and slot[i] not in oks:
			continue
		var q := Vector3.ZERO
		var d := Vector3.ZERO
		for j in range(i * k, i * k + k):
			if w[j] > 0.0:
				q += (os[ib[j]] * p[i]) * w[j]
				d += (os[ib[j]].basis * nn[i]) * w[j]
		out.append(q)
		repos.append(p[i])
		dirs.append(d.normalized())
	var tri := PackedInt32Array()
	if pas == 1:        # triangles de la surface couvrante, renumérotés
		var neuf := {}
		for i in p.size():
			if oks.is_empty() or slot[i] in oks:
				neuf[i] = neuf.size()
		var ix: PackedInt32Array = f.i
		for i in range(0, ix.size(), 3):
			if neuf.has(ix[i]) and neuf.has(ix[i + 1]) and neuf.has(ix[i + 2]):
				tri.append_array([neuf[ix[i]], neuf[ix[i + 1]], neuf[ix[i + 2]]])
	return [out, dirs, tri, repos]


## Triangles rangés par case, d'après leur centre.
static func _grille(s: Array) -> Dictionary:
	var g := {}
	var p: PackedVector3Array = s[0]
	var t: PackedInt32Array = s[2]
	for i in range(0, t.size(), 3):
		var c := Vector3i(((p[t[i]] + p[t[i + 1]] + p[t[i + 2]]) / 3.0 / MAILLE).floor())
		if not g.has(c):
			g[c] = PackedInt32Array()
		g[c].append(i)
	return g


## Points de `dedans` posés devant la surface `dehors` : [nombre, profondeur du pire, où au repos].
## Un point compte s'il se projette dans un triangle tourné comme lui ; au-delà d'un ourlet il ne se projette sur rien.
static func _perces(dehors: Array, g: Dictionary, dedans: Array, tol: float, haut := 9.0, bras := Vector4(0, 0, 0, 1)) -> Array:
	var n := 0
	var pire := 0.0
	var ou := Vector3.ZERO
	var p: PackedVector3Array = dehors[0]
	var d: PackedVector3Array = dehors[1]
	var t: PackedInt32Array = dehors[2]
	var qs: PackedVector3Array = dedans[0]
	for k in qs.size():
		var q := qs[k]
		var o: Vector3 = dedans[3][k]
		if o.y > haut or (absf(o.x) > 0.30 and Vector3(absf(o.x), o.y, o.z).dot(Vector3(bras.x, bras.y, bras.z)) > bras.w):
			continue      # tissu que le shader ne dessine pas
		var c := Vector3i((q / MAILLE).floor())
		var h := INF
		for x in range(c.x - 1, c.x + 2):
			for y in range(c.y - 1, c.y + 2):
				for z in range(c.z - 1, c.z + 2):
					var l: Variant = g.get(Vector3i(x, y, z))
					if l == null:
						continue
					for i: int in l:
						var a := p[t[i]]
						var e := (d[t[i]] + d[t[i + 1]] + d[t[i + 2]]).normalized()
						var u := (q - a).dot(e)
						if absf(u) > 0.022 or absf(u) > absf(h) or e.dot(dedans[1][k]) < 0.6:
							continue
						var b := p[t[i + 1]] - a
						var f := p[t[i + 2]] - a
						var r := q - a
						var nn := b.cross(f)
						var aire := nn.length_squared()
						if aire < 1e-16:
							continue
						var s1 := r.cross(f).dot(nn) / aire
						var s2 := b.cross(r).dot(nn) / aire
						if s1 >= 0.0 and s2 >= 0.0 and s1 + s2 <= 1.0:
							h = u
		if h != INF and h > tol:
			n += 1
			if h > pire:
				pire = h
				ou = o
	return [n, pire, ou]

func _t_habits() -> void:
	var paires := 0
	var fautes := {}
	for geste: String in GESTES:
		var m: SkierModel
		if geste == "Debout":
			m = SkierModel.new()
			_stage.add_child(m)
			m.dress(0, false)
			for n in 40:
				m.pose_idle(1.0 / 60.0)
		else:
			var spec: Dictionary = {}
			for c: Array in CASES:
				if c[0] == geste:
					spec = c[1]
			m = _person(spec, Vector3.ZERO, 0.0, 0, false)
		if _forme.is_empty():
			for nom: String in m._parts:
				_charge(m, nom)
		var cache := {}
		for couche: Array in COUCHES:
			for dessus: Dictionary in SkierGear.articles(couche[0]):
				var dessous: Array = SkierGear.articles(couche[1])
				if dessous.is_empty():
					dessous = [{"id": couche[1], "forme": couche[1]}]
				for autre: Dictionary in dessous:
					var a: String = dessus.forme
					var b: String = autre.forme
					var fam: String = couche[0]
					if fam == "gant" and a in ["GantsCourse", "GantsFin"]:     # gants courts : sous la manche
						a = autre.forme
						b = dessus.forme
						fam = "veste"
					if not cache.has(a):
						var s := _peau(m, a, SURFACE[fam], 1)
						cache[a] = [s, _grille(s)]
					if not cache.has("." + b):
						cache["." + b] = _peau(m, b, [], 3)
					var r := _perces(cache[a][0], cache[a][1], cache["." + b], couche[2],
						m._ourlet(a) if fam == "veste" and couche[1] == "pantalon" else 9.0, m._poignet(a) if fam == "gant" else Vector4(0, 0, 0, 1))
					paires += 1
					if r[0] > PERMIS * cache["." + b][0].size():
						var cle := "%s sur %s" % [a, b]
						if not fautes.has(cle):
							fautes[cle] = []
						fautes[cle].append("%s %d pts, %.0f mm au repos en %.3v" % [geste, r[0], r[1] * 1000.0, r[2]])
		m.free()
	for cle: String in fautes:
		print("    ", cle, " : ", " ; ".join(fautes[cle].slice(0, 3)))
	print("  %d paires posées contrôlées, %d combinaisons percées" % [paires, fautes.size()])
	check(fautes.is_empty(), "%d combinaisons de pièces se traversent" % fautes.size())


# ---------------------------------------------------------------- poses

## Bâtons hors des jambes et de la neige, corps jamais couché, mains à la poignée.
func _controle(m: SkierModel, nom: String, sol: Callable) -> void:
	var xf := m.global_transform * m._root.transform
	var os := func(b: String) -> Vector3: return xf * m._skeleton.transform * m._skeleton.get_bone_global_pose(m._bone[b][0]).origin
	for i in 2:
		var baton := xf * m._poles[i].transform
		var haut := baton.origin
		var bas := baton * Vector3(0, -SkierModel.POLE, 0)
		var g: float = sol.call(bas.x, bas.z)
		check(bas.y > g - 0.03, "%s : pointe du bâton à %.0f cm sous la neige" % [nom, (g - bas.y) * 100.0])
		for e: String in ["_g", "_d"]:
			for l: Array in [["hanche", "genou", 0.085], ["genou", "pied", 0.065]]:
				var pts := Geometry3D.get_closest_points_between_segments(haut, bas, os.call(l[0] + e), os.call(l[1] + e))
				check(pts[0].distance_to(pts[1]) > l[2], "%s : bâton dans la jambe (%.0f cm de l'axe)" % [nom, pts[0].distance_to(pts[1]) * 100.0])
	var axe: Vector3 = os.call("cou") - (os.call("hanche_g") + os.call("hanche_d")) * 0.5
	var pente := rad_to_deg(axe.angle_to(Vector3.UP))
	check(pente < 88.0, "%s : buste à %.0f°" % [nom, pente])
	var jambes: Vector3 = (os.call("hanche_g") + os.call("hanche_d")) * 0.5 - xf.origin
	var couche := rad_to_deg(jambes.angle_to(Vector3.UP))
	check(couche < 62.0, "%s : corps couché à %.0f°" % [nom, couche])


func _t_poses() -> void:
	for c: Array in CASES:
		var spec: Dictionary = c[1]
		if spec.has("fall") or spec.has("seat"):
			continue
		var tan_ := tan(deg_to_rad(spec.get("slope", 0.0)))
		var m := _person(spec, Vector3.ZERO, 0.0, 0, false)
		_controle(m, c[0], func(_x: float, z: float) -> float: return z * tan_ if not spec.has("air") else -9.0)
		m.free()


# ---------------------------------------------------------------- mort

func _t_mort() -> void:
	for board: bool in [false, true]:
		for v: Vector3 in [Vector3(0, -4, -14), Vector3(12, -2, -20), Vector3(0, -18, 0), Vector3(-35, -8, -35)]:
			var s := Mort.new()
			s.death_time = -1.0
			s.station = StationData.new()
			s.vel = v
			s.normal = Vector3(0, 1, 0).rotated(Vector3.RIGHT, -deg_to_rad(PENTE))
			var m := SkierModel.new()
			_stage.add_child(m)
			m.dress(1, board)
			for n in 30:
				m.pose_from(s, Skier.Controls.new(), 1.0 / 60.0)
			s.death_time = 0.0
			s.death_impact = v
			var sain := true
			var fond := 0.0
			var avant := Vector3.ZERO
			var vite := 0.0
			for n in 150:
				m.pose_from(s, Skier.Controls.new(), 1.0 / 60.0)
				for p: String in m._doll.points:
					var q: Vector3 = m._doll.points[p]
					sain = sain and q.is_finite() and q.length() < 200.0
					fond = maxf(fond, s.ground(q.x, q.z) - q.y)
				var ici: Vector3 = m._doll.points.bassin
				vite = ici.distance_to(avant) * 60.0
				avant = ici
			var nom := "mort %s à %.0f m/s" % ["en snowboard" if board else "à skis", v.length()]
			check(sain, nom + " : corps perdu")
			check(fond < 0.12, "%s : corps à %.0f cm sous la neige" % [nom, fond * 100.0])
			check(vite < 1.5, "%s : le corps bouge encore à %.1f m/s après 2,5 s" % [nom, vite])
			s.death_time = -1.0
			m.pose_from(s, Skier.Controls.new(), 1.0 / 60.0)
			check(m._doll == null and m._skis[0].transform.origin.length() < 2.0, nom + " : le retour ne remet pas le skieur debout")
			m.free()


# ---------------------------------------------------------------- stations

## Le skieur est posé à l'arrêt, lancé, freinant et en montée au départ, au milieu et au pied de chaque descente des stations.
func _t_stations() -> void:
	var a := OS.get_cmdline_user_args()
	for id in (Array(a[1].split(",")) if a.size() > 1 else Array(StationData.list_ids())):
		var w := World.build(id)
		add_child(w)
		var s := Skier.new()
		s.setup(w.station, w.snow, w.sky)
		var m := SkierModel.new()
		_stage.add_child(m)
		m.dress(0, false)
		var avant := failed
		var n := 0
		for run: Dictionary in w.activities.runs:
			for part: float in [0.02, 0.5, 0.97]:
				var p: Vector2 = run.points[int(part * (run.points.size() - 1))]
				var nn := w.station.normal_at(p.x, p.y, 8.0)
				for cas in 4:
					s.place(p.x, p.y, Vector3(nn.x, 0, nn.z) if cas != 0 else Vector3(-nn.z, 0, nn.x))
					s.mode = Skier.Mode.PEAUX if cas == 3 else Skier.Mode.GLISSE
					s.vel = Vector3(-sin(s.yaw), 0, -cos(s.yaw)) * [0.0, 16.0, 9.0, 1.0][cas]
					s.normal = nn
					s.braking = float(cas == 2)
					s.edge = 0.5 if cas == 1 else 0.0
					s.lean = 0.4 if cas == 1 else 0.0
					m._hands = [Vector3.ONE * 9.0, Vector3.ONE * 9.0]
					for i in 40:
						m.pose_from(s, Skier.Controls.new(), 1.0 / 30.0)
					_controle(m, "%s %s %d%% cas %d" % [id, run.get("name", "?"), int(part * 100.0), cas], s.ground)
					n += 1
		print("  %s : %d poses, %d défauts" % [id, n, failed - avant])
		m.free()
		w.queue_free()
		await get_tree().process_frame
