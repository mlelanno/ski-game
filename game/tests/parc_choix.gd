extends Node
## Choisit l'emplacement du snowpark de chaque station et l'écrit dans data/parcs.json :
## godot --headless --path game res://tests/parc_choix.tscn [-- station,station… [pipe]]
## « pipe » : garde la ligne déjà choisie et ne replace que le half-pipe.
## D'abord dans les vraies zones OpenStreetMap, sinon au bord d'une piste large et douce.

## Pistes d'OpenStreetMap qui sont de vrais parcs (les noms trompeurs, « Hyde Park », « Pipeline », sont écartés).
const PISTES := {
	"alpe_dhuez": ["Snowpark de Marcel", "Snowpark des Sagnes", "Boarder Cross", "Halfpipe de Marcel"],
	"cardrona": ["Big Air", "International Pipe", "Olympic Pipe"], "gudauri": ["Snow Park"], "hakuba": ["HAPPO PARKS"],
	"hemsedal": ["Panoramaparken", "Ski cross arena"], "niseko": ["Hanazono Park"], "sierra_nevada": ["Pista Half Pipe"],
	"val_thorens": ["BK Park", "Boardercross", "Skicross Jean-Fred Chapuis"],
	"whistler": ["Blackcomb Terrain Park Intermediate Zone", "Blackcomb Terrain Park Expert Zone", "Whistler Beginner Terrain Park", "Gemini Freestyle Center", "Blackcomb Upper Halfpipe"],
}
const FAUX := ["slalom", "ballet", "bosses"]

var w: World
var st: StationData
var cables: Array[PackedVector2Array] = []
var axes: Array[Dictionary] = []
var souple := false              ## seconde passe, moins exigeante sur la pente et la longueur


func _ready() -> void:
	Save.persistent = false
	GameInput.install()
	var a := OS.get_cmdline_user_args()
	var ids := StationData.list_ids()
	if not a.is_empty():
		ids.assign(Array(a[0].split(",")))
	var doc := {}
	if FileAccess.file_exists(Parc.FICHIER):
		doc = JSON.parse_string(FileAccess.get_file_as_string(Parc.FICHIER))
	for id in ids:
		var garde: Dictionary = doc[id][0] if a.size() > 1 else {}
		doc.erase(id)
		Parc._doc = {"-": []}
		var fil := Thread.new()  # comme le jeu
		fil.start(World.build.bind(id))
		while fil.is_alive():
			await get_tree().process_frame
		w = fil.wait_to_finish()
		add_child(w)
		await get_tree().process_frame
		st = w.station
		var f := garde if garde else _choisir(id)
		if garde:
			_cables()
			f.erase("pipe")
			_pipe(f)
			print("%s : half-pipe %s" % [id, f.get("pipe", "aucun")])
		if id == "alpe_dhuez" and f and not f.has("pipe"):      # « Halfpipe de Marcel » sans half-pipe
			f.nom = "Snowpark de l'Alpe d'Huez"
		if not f.is_empty():
			doc[id] = [f]
		w.queue_free()
		await get_tree().process_frame
		var out := FileAccess.open(Parc.FICHIER, FileAccess.WRITE)
		out.store_string(JSON.stringify(doc, "\t", true) + "\n")
		out.close()
	get_tree().quit()


func _cables() -> void:
	souple = false
	cables.clear()
	axes.clear()
	for l: Dictionary in st.doc.lifts:
		cables.append(_plat(l.points))
	for p: Dictionary in st.doc.pistes:
		for l: Array in p.lines:
			axes.append({"nom": str(p.get("name", "")), "l": _plat(l), "diff": p.difficulty, "large": float(p.width_m)})


func _choisir(id: String) -> Dictionary:
	_cables()
	var f := {}
	for passe in 4:
		souple = passe % 2 == 1
		f = _meilleur(_vraies(id) if passe < 2 else _ajoutees())
		if f:
			break
	print("%s : choix %s%s" % [id, "souple " if souple else "", f])
	return f


func _vraies(id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for z: Dictionary in st.doc.areas:
		var nom := str(z.get("name", ""))
		if z.kind == "snow_park" and not FAUX.any(func(m: String) -> bool: return m in nom.to_lower()):
			out.append_array(_dans_zone(z, "Snowpark" if nom == "" else nom))
	for x in axes:
		if x.nom in PISTES.get(id, []):
			out.append_array(_sur_piste(x, true))
	return out


func _ajoutees() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for x in axes:
		if x.nom != "" and not x.diff in ["noire", "itineraire"]:
			out.append_array(_sur_piste(x, false))
	return out


static func _plat(l: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q: Array in l:
		out.append(Vector2(q[0], q[q.size() - 1] if q.size() == 2 else q[2]))
	return out


static func _ecart(q: Vector2, l: PackedVector2Array) -> float:
	var d := INF
	for i in l.size() - 1:
		d = minf(d, Geometry2D.get_closest_point_to_segment(q, l[i], l[i + 1]).distance_to(q))
	return d


func _dans_zone(z: Dictionary, nom: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var tour := _plat(z.rings[0])
	var r := Rect2(tour[0], Vector2.ZERO)
	for q in tour:
		r = r.expand(q)
	var pas := maxf(8.0, sqrt(r.get_area() / 1500.0))
	var x := r.position.x
	while x < r.end.x:
		var y := r.position.y
		while y < r.end.y:
			var q := Vector2(x, y)
			if Geometry2D.is_point_in_polygon(q, tour):
				out.append_array(_essayer(q, nom, true, tour, {}))
			y += pas
		x += pas
	return out


func _sur_piste(x: Dictionary, reel: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var l: PackedVector2Array = x.l
	for i in l.size() - 1:
		var d := (l[i + 1] - l[i]).normalized()
		for k in maxi(int(l[i].distance_to(l[i + 1]) / 12.0), 1):
			var q := l[i] + d * k * 12.0
			for c: float in ([0.0, -8.0, 8.0] if reel else [-9.0, 9.0, -13.0, 13.0]):
				out.append_array(_essayer(q + Vector2(-d.y, d.x) * c, x.nom, reel, PackedVector2Array(), x))
	return out


func _essayer(o: Vector2, nom: String, reel: bool, tour: PackedVector2Array, piste: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var n := st.normal_at(o.x, o.y, 12.0)
	var d := Vector2(n.x, n.z)
	if d.length() < 0.1:
		return out
	d = d.normalized()
	for t: float in [0.0, -0.2, 0.2]:
		var f := _mesurer(o, d.rotated(t), reel, tour, piste)
		if not f.is_empty():
			f.nom = nom
			out.append(f)
	return out


## Longueur utile d'un couloir droit : pente régulière, rien dedans. Vide s'il est trop court.
func _mesurer(o: Vector2, d: Vector2, reel: bool, tour: PackedVector2Array, piste: Dictionary, demi := 7.5) -> Dictionary:
	var r := Vector2(-d.y, d.x)
	var pipe := demi > 9.0
	var y0 := st.height_at(o.x, o.y)
	var y := y0
	var rude := 0.0
	var avant := -1.0
	var s := 0.0
	var gauche := true
	var droite := true
	while s < (70.0 if pipe else 260.0):
		var q := o + d * (s + 5.0)
		if not st.inside(q.x, q.y, 60.0):
			break
		var h := st.height_at(q.x, q.y)
		var pente := (y - h) / 5.0
		var devers := absf(st.height_at((q + r * 5.0).x, (q + r * 5.0).y) - st.height_at((q - r * 5.0).x, (q - r * 5.0).y)) / 10.0
		if pente < (0.05 if souple else 0.08) or pente > (0.5 if souple else 0.42) or devers > (0.2 if souple else 0.14):
			break
		if tour and not Geometry2D.is_point_in_polygon(q, tour):
			break
		if reel and piste and _ecart(q, piste.l) > maxf(float(piste.large) * 0.5, 12.0):
			break
		if not reel:
			if st.piste_distance(q.x, q.y) < demi - (4.0 if souple else 2.0):
				break
			for k: float in [demi + 1.0, demi + 4.5, demi + 8.0]:
				gauche = gauche and st.piste_distance((q - r * k).x, (q - r * k).y) > 0.0
				droite = droite and st.piste_distance((q + r * k).x, (q + r * k).y) > 0.0
			if not gauche and not droite:
				break
		if not _libre(q, demi, reel, piste):
			break
		if avant >= 0.0:
			rude += absf(pente - avant)
		avant = pente
		y = h
		s += 5.0
	if s < (45.0 if pipe else (75.0 if souple else 110.0)):
		return {}
	var moyenne := (y0 - y) / s
	if moyenne < (0.10 if souple else 0.13) or moyenne > (0.42 if souple else 0.34):
		return {}
	return {"x": snappedf(o.x, 0.1), "z": snappedf(o.y, 0.1), "cx": snappedf(d.x, 0.0001), "cz": snappedf(d.y, 0.0001), "long": s, "reel": reel,
		"note": minf(s, 200.0) - 350.0 * absf(moyenne - 0.23) - 60.0 * rude}


func _libre(q: Vector2, demi: float, reel: bool, piste: Dictionary) -> bool:
	if st.is_water(q.x, q.y):
		return false
	for t: Vector3 in st.solids_near(q.x, q.y):
		if Vector2(t.x, t.y).distance_to(q) < demi + 1.0 + t.z:
			return false
	for l in cables:
		if _ecart(q, l) < demi + 4.5:
			return false
	for a in axes:
		if reel and (not piste or a.nom == piste.nom):
			continue
		if _ecart(q, a.l) < (4.0 if reel else demi - (3.5 if souple else 1.0)):
			return false
	return not w.solids.blocks(st.ground(q.x, q.y), demi + 1.0)


func _meilleur(l: Array[Dictionary]) -> Dictionary:
	l.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.note > b.note)
	var out := {}
	var mieux := -INF
	for i in mini(l.size(), 40):
		var p := Parc.new()
		p.station = st
		p._dresser(l[i])
		var note := float(l[i].note) * 0.25
		for m in p.modules:
			note += {"petit": 40.0, "moyen": 70.0, "grand": 60.0}[m.taille] if m.genre == "tremplin" else 8.0
		p.free()
		if note > mieux:
			mieux = note
			out = l[i]
	if out:
		out = out.duplicate()
		_pipe(out)
		out.erase("note")
		out.nom = str(out.nom)
		var bas: String = out.nom.to_lower()
		if not out.reel or not ["park", "parc", "pipe", "cross", "freestyle", "big air"].any(func(x: String) -> bool: return x in bas):
			out.nom = "Snowpark" if "sans nom" in out.nom else "Snowpark " + out.nom
	return out


## Un half-pipe à côté du couloir, si la place et la pente le permettent.
func _pipe(f: Dictionary) -> void:
	var o := Vector2(f.x, f.z)
	var d := Vector2(f.cx, f.cz)
	var r := Vector2(-d.y, d.x)
	var mieux := {}
	var p := Parc.new()                   # les mâts des portiques du concours, à 12 m de l'axe
	p.station = st
	p._dresser(f)
	var site: Dictionary = p.sites()[0]
	p.free()
	var mats: Array[Vector2] = []
	for q: Vector2 in [site.depart + site.cap * 3.4, Vector2(site.arrivee.x, site.arrivee.z)]:
		mats.append_array([q + r * 12.0, q - r * 12.0])
	for c: float in [21.0, -21.0, 24.0, -24.0, 27.0, -27.0, 31.0, -31.0, 36.0, -36.0]:
		var s := 0.0
		while s < float(f.long) - 30.0:
			var q := o + d * s + r * c
			var m := _mesurer(q, d, f.reel, PackedVector2Array(), {}, 11.5)
			if m and (mieux.is_empty() or m.note > mieux.note):
				for long: float in [70.0, 60.0, 50.0, 45.0]:      # plus court si la sortie l'exige
					var pris := mats.any(func(x: Vector2) -> bool: return Geometry2D.get_closest_point_to_segment(x, q, q + d * long).distance_to(x) < 11.7)
					if long <= float(m.long) and not pris and _sortie(q + d * long, d):
						m.long = long
						mieux = m
						break
			s += 3.0
	if mieux:
		f.pipe = {"x": mieux.x, "z": mieux.z, "cx": mieux.cx, "cz": mieux.cz, "long": mieux.long}


## De quoi s'arrêter après le half-pipe : rien de dur sur 50 m.
func _sortie(o: Vector2, d: Vector2) -> bool:
	for i in 11:
		var q := o + d * (i * 5.0)
		if w.solids.blocks(st.ground(q.x, q.y) + Vector3.UP, 6.5):
			return false
		for t: Vector3 in st.solids_near(q.x, q.y):
			if Vector2(t.x, t.y).distance_to(q) < 6.5 + t.z:
				return false
	return true
