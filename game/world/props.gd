class_name Props
extends Node3D
## Mobilier du domaine : balises, panneaux, filets, engins, terrasses, lieux, ponts, animaux, slaloms.
## Noms, couleurs, largeurs, lieux et ponts viennent des données ; le petit mobilier est composé autour.

const POI_ICON := {"sommet": "Sommet", "refuge": "Refuge", "restaurant": "Restaurant", "panorama": "Panorama",
	"cascade": "Cascade", "glacier": "Glacier", "chapelle": "Chapelle"}
const FAUNA_LABELS := Faune.NOMS

## Teintes B des objets : les couleurs de piste d'abord.
const VERTE := 0
const BLEUE := 1
const ROUGE := 2
const NOIRE := 3
const ORANGE := 4
const VERMILLON := 5
const JAUNE := 6
const INCONNUE := 7
const RANG := {"verte": VERTE, "bleue": BLEUE, "rouge": ROUGE, "noire": NOIRE, "itineraire": ORANGE, "inconnue": INCONNUE}

const CELLULE := 200.0
const PORTEES := {"petit": 170.0, "moyen": 330.0, "grand": 900.0}
const PAS_BALISE := 50.0
const DECK := Vector2(6.0, 5.0)
const AVANT_TOIT := 1.35                  ## débord de toit le plus large (Architecture.STYLES)
const ENTERRE := 0.4                      ## au-delà (m), un objet posé de niveau disparaît dans la pente
## Neige amassée au pied : [x, long, large, haut] ; elle suit la pente, l'objet reste d'aplomb.
const TAS := {"panneau_a": [[0.1, 3.3, 1.1, 0.26]], "panneau_b": [[0.0, 2.1, 1.0, 0.24]], "panneau_c": [[0.0, 1.2, 1.1, 0.28]],
	"poteau_lieu": [[0.0, 1.0, 0.9, 0.24]], "plan_pistes": [[0.0, 5.2, 1.4, 0.3]], "enneigeur_perche": [[0.0, 2.2, 1.9, 0.34]],
	"enneigeur_canon": [[0.0, 2.6, 2.4, 0.42]], "cairn_a": [[0.1, 2.6, 2.3, 0.3]], "cairn_b": [[0.0, 1.5, 1.4, 0.24]],
	"croix_sommet": [[0.0, 3.2, 3.0, 0.32]], "croix_bois": [[0.0, 2.0, 1.8, 0.26]], "orientation": [[0.0, 2.0, 1.8, 0.26]],
	"oratoire": [[0.0, 2.1, 1.9, 0.3]], "abri": [[0.0, 7.0, 5.8, 0.5]], "depart": [[-5.0, 1.7, 2.6, 0.35], [5.0, 1.7, 2.6, 0.35]],
	"bonhomme_a": [[0.0, 2.1, 2.0, 0.22]], "bonhomme_b": [[0.0, 2.1, 2.0, 0.22]], "bonhomme_c": [[0.0, 2.1, 2.0, 0.22]]}

var station: StationData
var font: Font = UiKit.font(900)
var snowmen: Array[Node3D] = []
var faune := Faune.new()
var animals: Array[Dictionary] = faune.betes
var gates: Array = []                     ## par slalom : Array[Node3D]
var solids: Solids                        ## registre commun : tout ce que le mobilier a de dur s'y inscrit
var engins: Array = []                    ## ancien registre des engins et abris, au format des bâtiments
var poses: Array[Array] = []              ## [nom, repère] de chaque exemplaire fixe, pour les tests
var panneaux: Array[Dictionary] = []     ## {nom, p} : pied de chaque panneau, pour les tests
var remontees: LiftSystem                 ## fournies par World : leurs abords et le passage des véhicules restent libres
var parc: Parc                            ## sa place est gardée, et les passants montent sur ses modules
var _ponts: Array[Dictionary] = []
var kastelberg: Kastelberg   ## fournie par World, à La Bresse
var rampe := Callable()        ## rampe de départ du stade : épaisseur de neige en (x, z)
var _planchers: Array[Dictionary] = []   ## volumes des terrasses, dont le dessus se foule
var _cables := {}                         ## Vector2i(32 m) -> tronçons de remontée [a, b, au ras du sol]
var _souples := {}                        ## Vector2i(8 m) -> balises : {mm, i, xf, t, axe}
var _plies: Array[Dictionary] = []        ## balises en train de se redresser
var _fin := Transform3D()                 ## repère du dernier objet posé
var _lots := {}                           ## [cellule, portée] -> Modeles.Lot
var _axes := {}                           ## Vector2i(32 m) -> tronçons de piste [a, b, demi-largeur]
var _murs := {}                           ## Vector2i(64 m) -> bâtiments
var _pris := {}                           ## Vector2i(8 m) -> Array[Vector3(x, z, rayon)]
var _mat: ShaderMaterial
var _poil: ShaderMaterial
var _r := RandomNumberGenerator.new()


func setup(data: StationData) -> void:
	station = data
	_r.seed = hash(data.id)
	_mat = Modeles.matiere([Palette.WOOD_NEW], [Palette.RUNS.verte, Palette.RUNS.bleue, Palette.RUNS.rouge, Palette.RUNS.noire, Palette.RUNS.itineraire,
		Palette.VERMILION, Palette.YELLOW, Palette.RUNS.inconnue], Vector2(-1.0, 1e9), "objets")
	_poil = Modeles.matiere([Palette.WOOD_NEW], [Palette.WOOD_NEW], Vector2(-1.0, 1e9), "faune")
	for b: Array in data.doc.buildings:
		_mur(b)
	for p: Dictionary in data.doc.pistes:
		_axe(p)
	for l: Dictionary in data.doc.lifts:  # les gares gardent leur place
		for p: Array in [l.points[0], l.points[-1]]:
			_prendre(p[0], p[2], 9.0 if l.kind in ["teleski", "tapis"] else 14.0)
		_cable(l)
	var routes := Routes.lire(data.id)      # rien ne se pose sur une route, une place de parking ou un lampadaire
	for t: Dictionary in routes.get("troncons", []):
		for q: Array in t.p:
			_prendre(q[0], q[1], float(t.w) * 0.5 + 0.8)
	for g: Array in routes.get("garees", []):
		_prendre(g[0], g[1], 2.7)
	for g: Array in routes.get("lampes", []):
		_prendre(g[0], g[1], 0.6)
	if parc:
		for q in parc.reserve():
			_prendre(q.x, q.y, q.z)
	_lire_ponts()
	for p: Dictionary in data.doc.poi:
		_lieu(p)
	_departs()
	for l: Dictionary in data.doc.get("liaisons", []):
		_liaison(l)
	for p: Dictionary in data.doc.pistes:
		if p.tracked:
			_piste(p)
	for a: Dictionary in data.doc.get("areas", []):
		if a.kind == "snow_park":
			_snowpark(a)
	for s: Dictionary in data.doc.slaloms:
		_slalom(s)
	for i in (data.doc.secrets as Array).size():
		snowmen.append(_bonhomme(data.doc.secrets[i], i))
	add_child(faune)
	faune.setup(self)
	for cle: Array in _lots:
		var n := Node3D.new()
		add_child(n)
		var lot: Modeles.Lot = _lots[cle]
		lot.noeuds(n, _mat, 12.0, GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cle[1] != "petit" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		for g: GeometryInstance3D in n.get_children():
			g.visibility_range_end = PORTEES[cle[1]] + lot.boite.size.length() * 0.5
		_retenir(lot, n)
	_lots.clear()


## Garde la place des balises, pour les faire plier au passage.
func _retenir(lot: Modeles.Lot, n: Node3D) -> void:
	var rang := 0
	for nom: StringName in lot.pieces:
		var vue: MultiMeshInstance3D = n.get_child(rang)
		rang += 1
		if String(nom) not in Volumes.SOUPLES:
			continue
		var b: PackedFloat32Array = lot.pieces[nom]
		for i in b.size() / 16:
			var k := i * 16
			var xf := Transform3D(Vector3(b[k], b[k + 4], b[k + 8]), Vector3(b[k + 1], b[k + 5], b[k + 9]), Vector3(b[k + 2], b[k + 6], b[k + 10]), Vector3(b[k + 3], b[k + 7], b[k + 11]))
			var c := Vector2i(floori(xf.origin.x / 8.0), floori(xf.origin.z / 8.0))
			if not _souples.has(c):
				_souples[c] = []
			_souples[c].append({"mm": vue.multimesh, "i": i, "xf": xf, "t": -1.0, "axe": Vector3.RIGHT})


# --------------------------------------------------------------------- pose

func _pose(nom: String, xf: Transform3D, teinte := 0, portee := "petit") -> void:
	var cle := [Vector2i(floori(xf.origin.x / CELLULE), floori(xf.origin.z / CELLULE)), portee]
	if not _lots.has(cle):
		_lots[cle] = Modeles.Lot.new()
	(_lots[cle] as Modeles.Lot).pose(StringName(nom), xf, Vector2.ZERO, _r.randf() * 97.0, Modeles.teintes(0, teinte))
	poses.append([StringName(nom), xf])


## Pose un objet, ses pieds dans la neige, et inscrit ce qu'il a de dur. Refuse s'il flotterait ou toucherait quelque chose.
## `au_sol` faux : l'objet repose déjà sur un plancher. `sauf` : ouvrages auxquels il est fixé.
func _objet(nom: String, xf: Transform3D, teinte := 0, portee := "petit", au_sol := true, sauf: Array = []) -> bool:
	if au_sol:
		var ecart := _assise(nom, xf)
		if ecart.y > ENTERRE:
			return false
		xf.origin.y += ecart.x
	var vols := Volumes.monde(nom, xf)
	if not vols.all(func(v: Dictionary) -> bool: return _passe(v, sauf)):
		return false
	_inscrire(vols)
	_pose(nom, xf, teinte, portee)
	_tas(nom, xf)
	_fin = xf
	return true


## De combien descendre l'objet pour que tous ses pieds touchent, et ce qui s'enfonce alors côté amont.
func _assise(nom: String, xf: Transform3D) -> Vector2:
	var p := Volumes.pieds(StringName(nom))
	var r: Rect2 = p[0]
	var ecart := 0.0
	var amont := -INF
	for k: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(0.5, 0.5)]:
		var c := r.position + r.size * k
		var bas := xf * Vector3(c.x, p[1], c.y)
		ecart = minf(ecart, station.height_at(bas.x, bas.z) - bas.y)
		var neige := xf * Vector3(c.x, 0, c.y)
		amont = maxf(amont, station.height_at(neige.x, neige.z) - neige.y)
	return Vector2(ecart, amont - ecart)


## Vrai si ce volume ne touche ni mur, ni toit, ni piste, ni arbre, ni remontée, ni rien d'inscrit.
func _passe(v: Dictionary, sauf: Array = []) -> bool:
	var sol := station.height_at(v.x, v.z)
	var portee := Vector2(v.long, v.large).length() * 0.5
	if station.is_water(v.x, v.z) or _dans_mur(v) or _sous_cable(v, float(v.haut) - sol) or remontees.gene(v):
		return false
	if float(v.bas) - sol < 2.2 and not "piste" in sauf:
		for q in Volumes.contour(v):
			if _bord(q.x, q.y) > 0.0:
				return false
	for t: Vector3 in station.trees_near(v.x, v.z):
		if Vector2(t.x - float(v.x), t.y - float(v.z)).length() < portee + 0.5:
			return false
	for s in solids.near(v.x, v.z, portee):
		if s.label in sauf:
			continue
		var d := Volumes.solide(s)
		if s.label in ["Un panneau", "Une cabane"]:      # rien sous une enseigne ni contre la porte du conducteur
			d.bas = float(d.bas) - 3.0
			d.long = float(d.long) + 0.7
			d.large = float(d.large) + 0.7
		if Volumes.croise(v, d):
			return false
	return true


func _dans_mur(v: Dictionary) -> bool:
	var portee := Vector2(v.long, v.large).length() * 0.5 + AVANT_TOIT
	var c := Vector2i(floori(float(v.x) / 64.0), floori(float(v.z) / 64.0))
	for i in range(-1, 2):
		for j in range(-1, 2):
			for b: Array in _murs.get(c + Vector2i(i, j), []):
				if Vector2(float(b[0]) - float(v.x), float(b[1]) - float(v.z)).length() > portee + Vector2(b[2], b[3]).length() * 0.5:
					continue
				var sol := station.footprint(b[0], b[1], b[2], b[3], b[4])
				var haut := float(b[5])
				var mur := {"rond": false, "x": b[0], "z": b[1], "long": float(b[2]), "large": float(b[3]), "angle": b[4], "bas": sol.x - 5.0, "haut": sol.y + haut}
				if Volumes.croise(v, mur):
					return true
				mur.long += AVANT_TOIT * 2.0
				mur.large += AVANT_TOIT * 2.0
				mur.bas = sol.x + haut - 0.6
				mur.haut = sol.y + haut + 4.0
				if Volumes.croise(v, mur):
					return true
	return false


## Range la trace d'une remontée ; au ras du sol pour un téléski ou un tapis.
func _cable(l: Dictionary) -> void:
	var ras: bool = l.kind in ["teleski", "tapis"]
	var large := 2.0 if ras or not Lift.DEMI.has(l.kind) else (float(Lift.SIDE[l.kind]) + float(Lift.DEMI[l.kind])) * Lift.ampleur(l) + 0.3
	var bouts := [Vector2(l.points[0][0], l.points[0][2]), Vector2(l.points[-1][0], l.points[-1][2])]
	for i in (l.points as Array).size() - 1:
		var a := Vector2(l.points[i][0], l.points[i][2])
		var b := Vector2(l.points[i + 1][0], l.points[i + 1][2])
		var r := Rect2(a, Vector2.ZERO).expand(b).grow(8.0)
		for x in range(floori(r.position.x / 32.0), floori(r.end.x / 32.0) + 1):
			for z in range(floori(r.position.y / 32.0), floori(r.end.y / 32.0) + 1):
				var c := Vector2i(x, z)
				if not _cables.has(c):
					_cables[c] = []
				_cables[c].append([a, b, ras, large, bouts])


## Vrai sur la trace d'un téléski, ou sous une ligne aérienne pour un objet de plus de 2,8 m ;
## près d'une gare, où les véhicules passent au ras du sol, pour tout objet.
func _sous_cable(v: Dictionary, haut: float) -> bool:
	var q := Vector2(v.x, v.z)
	var portee := maxf(v.long, v.large) * 0.5
	for t: Array in _cables.get(Vector2i(floori(q.x / 32.0), floori(q.y / 32.0)), []):
		var bas: bool = t[2] or t[4].any(func(g: Vector2) -> bool: return g.distance_to(q) < 45.0)
		if (bas or haut > 2.8) and Geometry2D.get_closest_point_to_segment(q, t[0], t[1]).distance_to(q) < portee + maxf(t[3], 2.0 if t[2] else 4.0):
			return true
	return false


func _inscrire(vols: Array[Dictionary]) -> void:
	for v in vols:
		if v.rond:
			solids.add_round(v.x, v.z, float(v.long) * 0.5, v.bas, v.haut, v.nom)
		else:
			solids.add_box(v.x, v.z, v.long, v.large, v.angle, v.bas, v.haut, v.nom)


func _tas(nom: String, xf: Transform3D) -> void:
	for t: Array in TAS.get(nom, []):
		var o := xf * Vector3(t[0], 0, 0)
		var x := xf.basis.x * (float(t[1]) * 0.5)
		var z := xf.basis.z * (float(t[2]) * 0.5)
		var b := Basis(station.ground(o.x + x.x, o.z + x.z) - station.ground(o.x - x.x, o.z - x.z), Vector3.UP * float(t[3]),
			station.ground(o.x + z.x, o.z + z.z) - station.ground(o.x - z.x, o.z - z.z))
		_pose("tas_pied", Transform3D(b, station.ground(o.x, o.z)), 0, "moyen")


## Repère posé au sol, face +z tournée vers `vers` (x, z).
func _droit(x: float, z: float, vers: Vector2, ech := 1.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, atan2(vers.x, vers.y)).scaled(Vector3.ONE * ech), station.ground(x, z))


## Même repère, dont l'axe x suit la pente entre deux pieds écartés de `demi`.
func _pente(x: float, z: float, vers: Vector2, demi: float) -> Transform3D:
	var xf := _droit(x, z, vers)
	var a := xf * Vector3(-demi, 0, 0)
	var b := xf * Vector3(demi, 0, 0)
	xf.basis.x = (station.ground(b.x, b.z) - station.ground(a.x, a.z)) / (2.0 * demi)
	xf.origin.y = (station.height_at(a.x, a.z) + station.height_at(b.x, b.z)) * 0.5
	return xf


## Pièce étirée entre deux points du sol (filets, fanions).
func _entre(a: Vector2, b: Vector2) -> Transform3D:
	var p := station.ground(a.x, a.y)
	var q := station.ground(b.x, b.y)
	var d := (b - a).normalized()
	return Transform3D(Basis(q - p, Vector3.UP, Vector3(-d.y, 0, d.x)), (p + q) * 0.5)


## `contenu` : un nom propre, jamais traduit, ou une fonction qui donne le texte dans la langue du moment.
func _texte(contenu: Variant, xf: Transform3D, large: float, haut: float, encre := Palette.PAPER, portee := 95.0) -> void:
	var t := Label3D.new()
	Texte3D.regler(t, {
		font = font, font_size = 64, outline_size = 0, modulate = encre, double_sided = false, shaded = true,
		texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC,
	})
	Texte3D.ajuster(t, contenu, 900, 64, haut * 64.0 / font.get_height(64), large)
	t.transform = xf
	t.visibility_range_end = portee
	add_child(t)


# ------------------------------------------------------------- place libre

func _mur(b: Array) -> void:
	var c := Vector2i(floori(float(b[0]) / 64.0), floori(float(b[1]) / 64.0))
	if not _murs.has(c):
		_murs[c] = []
	_murs[c].append(b)


## Bâtiment le plus proche du point, à moins de `rayon` de ses murs, ou tableau vide.
func _batiment(x: float, z: float, rayon: float) -> Array:
	var mieux := rayon
	var trouve := []
	var c := Vector2i(floori(x / 64.0), floori(z / 64.0))
	for i in range(-1, 2):
		for j in range(-1, 2):
			for b: Array in _murs.get(c + Vector2i(i, j), []):
				var q := Vector2(x - float(b[0]), z - float(b[1])).rotated(-float(b[4])).abs() - Vector2(b[2], b[3]) * 0.5
				var d := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length()
				if d < mieux:
					mieux = d
					trouve = b
	return trouve


func _prendre(x: float, z: float, rayon: float) -> void:
	var c := Vector2i(floori(x / 32.0), floori(z / 32.0))
	if not _pris.has(c):
		_pris[c] = []
	_pris[c].append(Vector3(x, z, rayon))


## Vrai si un objet de ce rayon tient ici sans mordre sur une piste, un mur, l'eau ou un autre objet.
func _libre(x: float, z: float, rayon: float, bord := 0.0) -> bool:
	if not station.inside(x, z, 40.0) or station.is_water(x, z) or _bord(x, z) > bord - rayon or (rayon >= 1.0 and station.piste_distance(x, z) > 0.0):
		return false
	return _seul(x, z, rayon) and _batiment(x, z, rayon + (0.6 if rayon < 1.2 else 1.3)).is_empty() and (rayon < 1.2 or _degage(x, z, rayon))


## Vrai si aucun arbre ne pousse dans ce rayon.
func _degage(x: float, z: float, rayon: float) -> bool:
	return station.trees_near(x, z).all(func(t: Vector3) -> bool: return Vector2(t.x - x, t.y - z).length() > rayon + 1.4)


func _seul(x: float, z: float, rayon: float) -> bool:
	var c := Vector2i(floori(x / 32.0), floori(z / 32.0))
	for i in range(-1, 2):
		for j in range(-1, 2):
			for v: Vector3 in _pris.get(c + Vector2i(i, j), []):
				if Vector2(x - v.x, z - v.y).length() < rayon + v.z:
					return false
	return true


## La carte des surfaces ignore les pistes non damées : on garde l'axe et la largeur de chacune.
## Là où OSM dessine la surface, c'est elle qui fait foi ; la largeur moyenne n'y dirait rien du bord.
func _axe(p: Dictionary) -> void:
	var demi := float(p.get("width_m", 24.0)) * 0.5
	if p.get("width_source", "") == "osm_surface":
		demi = minf(demi, 6.0)
	for l: Array in p.lines:
		for i in l.size() - 1:
			var a := Vector2(l[i][0], l[i][1])
			var b := Vector2(l[i + 1][0], l[i + 1][1])
			var r := Rect2(a, Vector2.ZERO).expand(b).grow(demi + 4.0)
			for x in range(floori(r.position.x / 32.0), floori(r.end.x / 32.0) + 1):
				for z in range(floori(r.position.y / 32.0), floori(r.end.y / 32.0) + 1):
					var c := Vector2i(x, z)
					if not _axes.has(c):
						_axes[c] = []
					_axes[c].append([a, b, demi])


## Distance signée au bord de piste (positive dessus) : carte lissée entre ses points, puis axes.
func _bord(x: float, z: float) -> float:
	var c := station.cell
	var u := (x + station.half.x) / c
	var v := (z + station.half.y) / c
	var x0 := floorf(u) * c - station.half.x
	var z0 := floorf(v) * c - station.half.y
	var haut := lerpf(station.piste_distance(x0, z0), station.piste_distance(x0 + c, z0), fposmod(u, 1.0))
	var bas := lerpf(station.piste_distance(x0, z0 + c), station.piste_distance(x0 + c, z0 + c), fposmod(u, 1.0))
	var bord := lerpf(haut, bas, fposmod(v, 1.0))
	var q := Vector2(x, z)
	for t: Array in _axes.get(Vector2i(floori(x / 32.0), floori(z / 32.0)), []):
		bord = maxf(bord, float(t[2]) - Geometry2D.get_closest_point_to_segment(q, t[0], t[1]).distance_to(q))
	return bord


## Cherche une place en spirale autour d'un point. Renvoie INF si rien ne convient.
func _place(x: float, z: float, rayon: float, debut := 4.0, fin := 40.0, plat := 0.95) -> Vector2:
	var d := debut
	var a := _r.randf() * TAU
	while d < fin:
		var q := Vector2(x, z) + Vector2.from_angle(a) * d
		if _libre(q.x, q.y, rayon) and station.normal_at(q.x, q.y, 3.0).y > plat:
			_prendre(q.x, q.y, rayon)
			return q
		a += 2.4
		d += 0.7
	return Vector2.INF


# ------------------------------------------------------------------ pistes

func _piste(p: Dictionary) -> void:
	if not RANG.has(p.difficulty):
		return
	var teinte: int = RANG[p.difficulty]
	var demi := float(p.get("width_m", 24.0)) * 0.5
	var ouest := Palette.modele(station.id) in ["jackson_hole", "niseko"]
	var sure: bool = p.get("width_source", "") != "estimee"
	var equipee: bool = teinte != NOIRE and demi > 10.0 and p.get("groomed") != false and Palette.modele(station.id) != "niseko"
	var compte := 0
	for ligne: Array in p.lines:
		if (ligne.size() > 1 and station.height_at(ligne[0][0], ligne[0][1]) < station.height_at(ligne[-1][0], ligne[-1][1])):
			ligne = ligne.duplicate()
			ligne.reverse()
		var reste := 22.0
		for i in ligne.size() - 1:
			var a := Vector2(ligne[i][0], ligne[i][1])
			var b := Vector2(ligne[i + 1][0], ligne[i + 1][1])
			var long := a.distance_to(b)
			var d := (b - a) / maxf(long, 0.01)
			var droite := Vector2(-d.y, d.x)
			while reste < long:
				var c := a + d * reste
				compte += 1
				for cote: float in [-1.0, 1.0]:
					var q := _rive(c, droite * cote, demi)
					if q == Vector2.INF or not _libre(q.x, q.y, 0.3, 0.6) or not _seul(q.x, q.y, 6.0) or not _degage(q.x, q.y, -0.6):
						continue
					if _sous_cable({"x": q.x, "z": q.y, "long": 0.4, "large": 0.4}, 2.0) or solids.touch(station.ground(q.x, q.y), 0.35) != null:
						continue
					_prendre(q.x, q.y, 1.0)
					var nom := "jalon"
					if ouest:
						nom = "bambou"
					elif sure or demi > 9.0:
						nom = "balise_d" if cote > 0.0 else "balise_g"
					_pose(nom, _droit(q.x, q.y, (-d).rotated(_r.randf_range(-0.2, 0.2)), _r.randf_range(0.94, 1.05)), teinte)
					if _vide(q, droite * cote):
						_filets(q, d, droite * cote)
					elif equipee and cote > 0.0 and compte % 3 == 1:
						_enneigeur(q + droite * cote * 2.4, -droite * cote - d * 0.6)
				reste += PAS_BALISE
			reste -= long
	_panneau(p, teinte, demi, ouest)


## Itinéraire balisé propre au jeu : un jalon tous les 45 m, un panneau en haut qui dit où il mène.
func _liaison(l: Dictionary) -> void:
	var cote := 1.0
	var reste := 45.0
	for i in (l.line as Array).size() - 1:
		var a := Vector2(l.line[i][0], l.line[i][1])
		var b := Vector2(l.line[i + 1][0], l.line[i + 1][1])
		var d := (b - a).normalized()
		if i == 0:
			var q := a + d * 14.0 + d.orthogonal() * 3.5
			if _objet("poteau_lieu", _droit(q.x, q.y, -d, 1.15), JAUNE, "moyen"):
				_texte(l.name, _fin.orthonormalized().translated_local(Vector3(0.66, 2.59, 0.157)), 1.22, 0.30, Palette.PAPER, 80.0)
				panneaux.append({"nom": l.name, "p": q})
		while reste < a.distance_to(b):
			var q := a + d * reste + d.orthogonal() * cote * 4.0
			cote = -cote
			reste += 45.0
			if _libre(q.x, q.y, 0.3, 0.6) and solids.touch(station.ground(q.x, q.y), 0.35) == null:
				_prendre(q.x, q.y, 1.0)
				_pose("jalon", _droit(q.x, q.y, -d), JAUNE)
		reste -= a.distance_to(b)


## Vrai bord de la piste dans une direction : la largeur donnée, puis le bord peint sur la carte.
func _rive(c: Vector2, n: Vector2, demi: float) -> Vector2:
	var d := maxf(demi * 0.7, 3.0)
	while d < demi + 22.0:
		var q := c + n * d
		if _bord(q.x, q.y) < 0.2:
			return q + n * 0.6
		d += 1.5
	return Vector2.INF


## Vrai si le terrain se dérobe derrière le bord.
func _vide(q: Vector2, n: Vector2) -> bool:
	var h := station.height_at(q.x, q.y)
	return h - station.height_at(q.x + n.x * 6.0, q.y + n.y * 6.0) > 4.6 and h - station.height_at(q.x + n.x * 14.0, q.y + n.y * 14.0) > 10.5


func _filets(q: Vector2, d: Vector2, n: Vector2) -> void:
	for k in range(-3, 4):
		var a := q + n * 0.9 + d * (k * 5.0 - 2.5)
		var b := a + d * 5.0
		var m := (a + b) * 0.5
		var fleche := station.height_at(m.x, m.y) - (station.height_at(a.x, a.y) + station.height_at(b.x, b.y)) * 0.5
		if absf(fleche) < 0.3 and _bord(a.x, a.y) < 0.4 and _bord(b.x, b.y) < 0.4 and _vide(m, n):
			var xf := _entre(a, b)
			var vols := Volumes.monde(&"filet", xf)
			if vols.all(func(v: Dictionary) -> bool: return _passe(v, ["Un filet", "piste"])):
				_inscrire(vols)
				_pose("filet", xf)


func _enneigeur(q: Vector2, vers: Vector2) -> void:
	if not _libre(q.x, q.y, 1.0) or not _degage(q.x, q.y, 1.1):
		return
	var canon: bool = _r.randf() < {"zermatt": 0.2, "jackson_hole": 0.7, "markstein": 0.8}.get(Palette.modele(station.id), 0.45)
	if _objet("enneigeur_canon" if canon else "enneigeur_perche", _droit(q.x, q.y, vers), [JAUNE, VERMILLON, VERTE, BLEUE][hash(station.id) % 4], "moyen"):
		_prendre(q.x, q.y, 2.0)
		engins.append([q.x, q.y, 1.0, 1.0, 0.0, 3.5])
		if canon:
			_marque("TT10", Vector3(0.575, 2.1, 0), 90.0, Vector2(0.28, 0.12))
		else:
			_marque("TL8", Vector3(-0.395, 0.86, 0), -90.0, Vector2(0.26, 0.11))


## Nom du modèle réel, en lettres, sur l'engin qui vient d'être posé (sources : docs/credits/v3_decor.md).
func _marque(nom: String, lieu: Vector3, tour: float, place: Vector2, encre := Palette.INK) -> void:
	_texte(nom, _fin.translated_local(lieu).rotated_local(Vector3.UP, deg_to_rad(tour)), place.x, place.y, encre, 40.0)


## Panneau au départ de la piste, à droite, tourné vers le skieur qui arrive d'en haut.
func _panneau(p: Dictionary, teinte: int, demi: float, ouest: bool) -> void:
	if p.name == "" and p.get("ref", "") == "":
		return
	var ligne: Array = p.lines[0]
	if station.height_at(ligne[0][0], ligne[0][1]) < station.height_at(ligne[-1][0], ligne[-1][1]):
		ligne = ligne.duplicate()
		ligne.reverse()
	var a := Vector2(ligne[0][0], ligne[0][1])
	var d := (Vector2(ligne[1][0], ligne[1][1]) - a).normalized()
	for k in 20:
		var c := a + d * (8.0 + k * 4.0)
		var n := Vector2(-d.y, d.x) * (1.0 if k % 2 == 0 else -1.0)
		var q := _rive(c, n, demi)
		if q == Vector2.INF:
			continue
		q += n * 0.8
		if not _libre(q.x, q.y, 1.0) or not _seul(q.x, q.y, 1.6) or not _degage(q.x, q.y, 1.2):
			continue
		var xf := _droit(q.x, q.y, -d - n * 0.35)
		if not _objet("panneau_b" if ouest else "panneau_c" if Palette.modele(station.id) in ["poiana_brasov", "markstein"] else "panneau_a", xf, 0 if ouest else teinte, "moyen"):
			continue
		_prendre(q.x, q.y, 1.6)
		xf = _fin
		var nom: String = p.name if p.name != "" else p.ref
		panneaux.append({"nom": nom, "p": q})
		var detail := func() -> String:
			return "%s, %s" % [Langue.t(StationData.DIFF_LABELS.get(p.difficulty, "Piste")), UiKit.length_text(p.length_m)]
		if ouest:
			_pose({"noire": "signe_losange", "bleue": "signe_carre"}.get(p.difficulty, "signe_rond") if Palette.modele(station.id) == "jackson_hole" else "signe_rond", xf.translated_local(Vector3(-1.02, 2.2, 0.06)), teinte)
			_texte(nom, xf.translated_local(Vector3(0.18, 2.2, 0.056)), 1.95, 0.40)
			_texte(detail, xf.translated_local(Vector3(0.45, 1.66, 0.042)), 1.3, 0.24)
		elif Palette.modele(station.id) in ["poiana_brasov", "markstein"]:
			_texte(nom, xf.translated_local(Vector3(-0.05, 2.2, 0.195)), 1.9, 0.38)
		else:
			_texte(nom, xf.translated_local(Vector3(0, 2.24, 0.112)), 2.4, 0.46)
			_texte(detail, xf.translated_local(Vector3(0, 1.70, 0.076)), 2.0, 0.27)
		return


## Limite d'un snowpark réel. Ses modules sont dans world/parc.gd.
## Vrai si ce segment barre l'axe d'une piste : la limite du parc y reste ouverte.
func _coupe_piste(a: Vector2, b: Vector2) -> bool:
	var large := (b - a) * 0.6
	for p: Dictionary in station.doc.pistes:
		for l: Array in p.lines:
			for i in l.size() - 1:
				if Geometry2D.segment_intersects_segment(a - large, b + large, Vector2(l[i][0], l[i][1]), Vector2(l[i + 1][0], l[i + 1][1])) != null:
					return true
	return false


func _snowpark(zone: Dictionary) -> void:
	for anneau: Array in zone.rings:
		var reste := 0.0
		for i in anneau.size():
			var a := Vector2(anneau[i][0], anneau[i][1])
			var b := Vector2(anneau[(i + 1) % anneau.size()][0], anneau[(i + 1) % anneau.size()][1])
			var long := a.distance_to(b)
			while reste + 5.0 < long:
				var p := a.lerp(b, reste / long)
				var q := a.lerp(b, (reste + 5.0) / long)
				if station.inside(p.x, p.y, 20.0) and _batiment(p.x, p.y, 6.0).is_empty() and _seul(p.x, p.y, 1.0) and _seul(q.x, q.y, 1.0) and not _coupe_piste(p, q):
					var xf := _entre(p, q)
					_pose("fanions", xf)
					if solids:
						solids.add_box(xf.origin.x, xf.origin.z, 5.0, 0.12, (q - p).angle(), xf.origin.y - 0.4, xf.origin.y + 1.0, "Des fanions")
				reste += 15.0
			reste = maxf(reste - long, 0.0)


# ------------------------------------------------------------------ scènes

## Autour des départs : plan des pistes, bancs, râteliers, barrières ; un engin de damage au repos.
func _departs() -> void:
	var plans: Array[Vector2] = []
	var gares: Array[Vector2] = []
	for l: Dictionary in station.doc.lifts:
		if l.kind in ["teleski", "tapis"]:
			continue
		var p := Vector2(l.points[0][0], l.points[0][2])
		if plans.all(func(q: Vector2) -> bool: return q.distance_to(p) > 260.0):
			for essai in 6:
				var q := _place(p.x, p.y, 2.6, 15.0, 45.0)
				if q != Vector2.INF and _objet("plan_pistes", _droit(q.x, q.y, p - q), 0, "moyen"):
					plans.append(p)
					_texte(String(station.doc.name), _fin.translated_local(Vector3(0, 2.86, 0.16)), 2.6, 0.26, Palette.PAPER, 60.0)
					_solide(_fin, 4.4, 0.5)
					break
		for k in 3:
			var q := _place(p.x, p.y, 1.5, 14.0, 34.0)
			if q != Vector2.INF:
				_objet(["porte_skis", "banc_a", "banc_b"][k], _droit(q.x, q.y, (p - q).rotated(_r.randf_range(-0.3, 0.3))), VERMILLON)
		var file := _place(p.x, p.y, 2.4, 14.0, 26.0)
		if file != Vector2.INF:
			var xf := _droit(file.x, file.y, p - file)
			for k in 2:
				var o := xf * Vector3(-1.15 + k * 2.2, 0, 0.12 * k)
				_objet("barriere", _pente(o.x, o.z, (p - file).rotated(k * 0.14), 1.0), BLEUE)
		var lampe := _place(p.x, p.y, 0.6, 13.0, 24.0)
		if lampe != Vector2.INF:
			_objet("lampadaire", _droit(lampe.x, lampe.y, Vector2.from_angle(_r.randf() * TAU)), 0, "moyen")
		if gares.size() < 7 and gares.all(func(q: Vector2) -> bool: return q.distance_to(p) > 700.0):
			for essai in 6:
				var q := _place(p.x, p.y, 5.2, 22.0, 75.0, 0.985)
				if q == Vector2.INF or not _objet("dameuse", _couche(_droit(q.x, q.y, Vector2.from_angle(_r.randf() * TAU))), VERMILLON, "grand"):
					continue
				gares.append(p)
				_solide(_fin, 4.6, 7.6)
				for cote: float in [-1.0, 1.0]:
					_marque("PistenBully 600", Vector3(cote * 1.078, 1.62, -0.62), cote * 90.0, Vector2(0.74, 0.16), Palette.PAPER)
				var m := _place(q.x, q.y, 1.6, 7.0, 16.0)
				if m != Vector2.INF and _objet("motoneige", _couche(_droit(m.x, m.y, Vector2.from_angle(_r.randf() * TAU))), JAUNE, "moyen"):
					_solide(_fin, 1.2, 3.0)
					for cote: float in [-1.0, 1.0]:
						_marque("SKANDIC", Vector3(cote * 0.266, 0.405, -0.5), cote * 90.0, Vector2(0.6, 0.075), Palette.PAPER)
				break


## Incline un engin selon la pente.
func _couche(xf: Transform3D) -> Transform3D:
	var n := station.normal_at(xf.origin.x, xf.origin.z, 3.0)
	var z := (xf.basis.z - n * xf.basis.z.dot(n)).normalized()
	return Transform3D(Basis(n.cross(z), n, z), xf.origin + n * 0.04)


func _solide(xf: Transform3D, lx: float, lz: float) -> void:
	engins.append([xf.origin.x, xf.origin.z, lx, lz, -atan2(-xf.basis.x.z, xf.basis.x.x), 3.0])


func _lieu(p: Dictionary) -> void:
	if not station.inside(p.x, p.z, 30.0):
		return
	var signal_ := VERMILLON
	var ou := Vector2(p.x, p.z)
	match p.kind:
		"sommet":
			_sommet(ou, float(p.alt))
		"refuge":
			if _batiment(p.x, p.z, 45.0).is_empty():
				for essai in 6:
					var q := _place(p.x, p.z, 4.2, 0.0, 30.0)
					if q != Vector2.INF and _objet("abri", _droit(q.x, q.y, Vector2(0.3, 1.0)), VERMILLON, "grand"):
						_solide(_fin, 5.2, 4.0)
						break
			_mobilier(ou, ["banc_b", "luge"])
		"restaurant":
			signal_ = JAUNE
			if kastelberg and "Kastelberg" in p.name:
				_terrasse_kastelberg()
			else:
				_terrasse(ou)
		"panorama":
			signal_ = BLEUE
			var q := _place(p.x, p.z, 1.6, 0.0, 14.0)
			if q != Vector2.INF:
				_objet("orientation", _droit(q.x, q.y, Vector2(0, 1)), 0, "moyen")
			_mobilier(ou, ["longue_vue", "banc_a"])
		"cascade", "glacier":
			signal_ = BLEUE
		"chapelle":
			signal_ = VERTE
			var q := _place(p.x, p.z, 1.4, 8.0, 24.0)
			if q != Vector2.INF:
				_objet("oratoire", _droit(q.x, q.y, ou - q), 0, "moyen")
	if p.name == "":
		return
	for essai in 6:
		var pied := _place(p.x, p.z, 1.2, 3.0, 26.0)
		if pied == Vector2.INF:
			return
		if not _objet("poteau_lieu", _droit(pied.x, pied.y, pied - ou if p.kind == "sommet" else Vector2(0.2, 1.0), 1.15), signal_, "moyen"):
			continue
		panneaux.append({"nom": p.name, "p": pied})
		_texte(p.name, _fin.orthonormalized().translated_local(Vector3(0.66, 2.59, 0.157)), 1.22, 0.30, Palette.PAPER, 80.0)
		return


## Croix dans les massifs où c'est l'usage, cairn ailleurs et sur les sommets secondaires.
## Le point d'OSM tombe parfois sur une paroi : on prend l'épaulement praticable le plus haut autour de lui.
func _sommet(ou: Vector2, alt: float) -> void:
	var croix := Palette.modele(station.id) not in ["jackson_hole", "niseko"] and hash(roundi(alt)) % 5 < 2
	var nom := "cairn_a"
	if croix:
		nom = "croix_sommet" if alt > 2200.0 else "croix_bois"
	var places: Array[Vector3] = []
	for k in 60:
		var q := ou + Vector2.from_angle(k * 2.4) * sqrt(k) * 3.2
		if _libre(q.x, q.y, 1.2) and station.normal_at(q.x, q.y, 1.5).y > 0.9:
			places.append(Vector3(q.x, station.height_at(q.x, q.y) - q.distance_to(ou) * 0.4, q.y))
	places.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.y > b.y)
	for q in places:
		if _objet(nom, _droit(q.x, q.z, Vector2.from_angle(_r.randf() * TAU)), 0, "moyen"):
			_prendre(q.x, q.z, 1.8)
			_mobilier(Vector2(q.x, q.z), ["cairn_b"])
			return


func _mobilier(ou: Vector2, noms: Array) -> void:
	for nom: String in noms:
		var q := _place(ou.x, ou.y, 1.2, 3.5, 22.0)
		if q != Vector2.INF:
			_objet(nom, _droit(q.x, q.y, (q - ou).rotated(_r.randf_range(-0.5, 0.5))), VERMILLON)


## Tables-bancs en rangs et parasols rouges de la ferme-auberge, sur sa terrasse à elle.
func _terrasse_kastelberg() -> void:
	_planchers.append(kastelberg.plancher)
	for i in 12:
		var o := Vector3(-6.6 + (i % 4) * 3.5, 0, 10.2 + (i / 4) * 2.7)
		_objet("table_bancs", kastelberg.transform.translated_local(o).rotated_local(Vector3.UP, _r.randf_range(-0.06, 0.06)), 0, "moyen", false)
		if i in [0, 5, 8]:
			_objet("parasol_ouvert", kastelberg.transform.translated_local(o + Vector3(1.75, 0, 0)), VERMILLON, "moyen", false)
	_objet("porte_skis", _au_pied(kastelberg.transform, Vector3(10.2, 0, 12.0)).rotated_local(Vector3.UP, PI * 0.5), VERMILLON)


## Terrasse vide contre le restaurant, du côté libre le plus au soleil.
func _terrasse(ou: Vector2) -> void:
	var b := _batiment(ou.x, ou.y, 30.0)
	if b.is_empty():
		_mobilier(ou, ["table_bancs", "table_bancs", "ardoise"])
		return
	var axe := Vector2.from_angle(float(b[4]))
	var mieux := Transform3D()
	var note := -1e9
	for k in 4:
		var n := axe.rotated(k * PI / 2)
		var c := Vector2(b[0], b[1]) + n * (float(b[2 + k % 2]) * 0.5 + DECK.y * 0.5 + 1.4)
		var bas := 1e9
		var haut := -1e9
		var ok := _seul(c.x, c.y, 3.0) and _degage(c.x, c.y, 3.6)
		for i in 9:
			var q := c + n * (i / 3 - 1) * DECK.y * 0.5 + n.orthogonal() * (i % 3 - 1) * DECK.x * 0.5
			var h := station.height_at(q.x, q.y)
			bas = minf(bas, h)
			haut = maxf(haut, h)
			ok = ok and _bord(q.x, q.y) < 0.0 and not station.is_water(q.x, q.y)
			var voisin := _batiment(q.x, q.y, 1.3)
			ok = ok and (voisin.is_empty() or voisin == b)
		ok = ok and haut - bas < 1.2 and _passe(Volumes.monde(&"deck", Transform3D(Basis(Vector3.UP, atan2(n.x, n.y)), Vector3(c.x, haut - 0.05, c.y)))[0])
		if ok and n.y * 1.5 - (haut - bas) > note:
			note = n.y * 1.5 - (haut - bas)
			mieux = Transform3D(Basis(Vector3.UP, atan2(n.x, n.y)), Vector3(c.x, haut - 0.05, c.y))
	if note < -1e8:
		_mobilier(ou, ["table_bancs", "ardoise", "tonneau"])
		return
	_prendre(mieux.origin.x, mieux.origin.z, 4.2)
	var toile: int = [VERMILLON, JAUNE, VERTE, BLEUE][_r.randi() % 4]
	var cote := _plancher(mieux)
	var tables := ["table_ronde", "table_bancs", "table_ronde"] if _r.randf() < 0.6 else ["table_bancs", "table_ronde", "table_bancs"]
	for k in 3:  # chaque terrasse a son désordre
		var o := Vector3((-1.95 + k * 1.95) * cote, 0, _r.randf_range(0.7, 1.1) if k % 2 == 0 else -0.6)
		if k == 2 and _r.randf() < 0.3:
			_sur(mieux, "tonneau", o)
			continue
		_sur(mieux, tables[k], o)
		if k != 1:
			_sur(mieux, "parasol_ouvert" if _r.randf() < 0.45 else "parasol_ferme", o + Vector3(0.75, 0, -0.95), toile)
	_sur(mieux, "tonneau", Vector3(2.5 * cote, 0, -1.9))
	if _r.randf() < 0.6:
		_sur(mieux, "brasero", Vector3(0.55 * cote, 0, 1.55))
	_objet("ardoise", _au_pied(mieux, Vector3(-3.9 * cote, 0, 1.6)))
	_objet("lampadaire", _au_pied(mieux, Vector3(3.5 * cote, 0, 2.2)), 0, "moyen")
	_objet("porte_skis", _au_pied(mieux, Vector3(_r.randf_range(0.2, 1.4) * cote, 0, 3.9)).rotated_local(Vector3.UP, _r.randf_range(-0.2, 0.2)), VERMILLON)
	for k in _r.randi_range(0, 3):
		_objet("transat", _au_pied(mieux, Vector3((-1.7 - k * 1.1) * cote, 0, 4.0 + k * 0.25)).rotated_local(Vector3.UP, _r.randf_range(-0.3, 0.3)), toile)


## Plancher, garde-corps et marches du côté où le sol est le plus haut. Renvoie le côté opposé aux marches.
func _plancher(xf: Transform3D) -> float:
	var ouvrage := ["Une terrasse", "Une rambarde"]
	var vols := Volumes.monde(&"deck", xf)
	_inscrire(vols)
	_planchers.append(vols[0])
	_pose("deck", xf, 0, "moyen")
	_objet("deck_rambarde", xf.translated_local(Vector3(0, 0, DECK.y * 0.5 - 0.1)), 0, "moyen", false, ouvrage)
	var gauche := xf * Vector3(-DECK.x * 0.5 - 0.5, 0, -1.55)
	var droite := xf * Vector3(DECK.x * 0.5 + 0.5, 0, -1.55)
	var marche := -1.0 if station.height_at(gauche.x, gauche.z) > station.height_at(droite.x, droite.z) else 1.0
	for s: float in [-1.0, 1.0]:
		for z: float in ([1.2] if s == marche else [1.2, -1.22]):
			_objet("deck_garde", xf.translated_local(Vector3(s * (DECK.x * 0.5 - 0.1), 0, z)).rotated_local(Vector3.UP, s * PI * 0.5), 0, "moyen", false, ouvrage)
	for k in 8:
		var m := xf.translated_local(Vector3(marche * (DECK.x * 0.5 + 0.23 + k * 0.4), 0.29 - (k + 1) * 0.17, -1.55)).rotated_local(Vector3.UP, marche * PI * 0.5)
		if m.origin.y < station.height_at(m.origin.x, m.origin.z) + 0.04 or not _objet("deck_marche", m, 0, "petit", false, ouvrage):
			break
	return -marche


## Pose un meuble sur le plancher, un peu tourné, s'il y a la place.
func _sur(repere: Transform3D, nom: String, o: Vector3, teinte := 0) -> void:
	for essai in 5:
		var xf := repere.translated_local(o + Vector3(0, 0.29, 0)).rotated_local(Vector3.UP, _r.randf_range(-0.5, 0.5))
		if _objet(nom, xf, teinte, "moyen" if nom.begins_with("parasol") else "petit", false):
			return


func _au_pied(repere: Transform3D, ecart: Vector3) -> Transform3D:
	var o := repere * ecart
	return Transform3D(repere.basis, station.ground(o.x, o.z))


# ------------------------------------------------------------------- ponts

## Ponts skiables d'OSM : le tablier relie les deux rives du relief réel et suit leur dévers.
## Ponts relevés de la station : bouts a et b, leurs altitudes, largeur et creux franchi.
## Sans creux, le relief porte déjà le chemin ; à moins de 14 m du bout d'une remontée, c'est la gare qui tient la place.
static func ponts(s: StationData) -> Array[Dictionary]:
	var r: Array[Dictionary] = []
	var chemin := "%s/%s/bridges.json" % [StationData.ROOT, s.id]
	if not FileAccess.file_exists(chemin):
		return r
	for p: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(chemin)).bridges:
		var a := Vector2(p.line[0][0], p.line[0][1])
		var b := Vector2(p.line[-1][0], p.line[-1][1])
		var d := (b - a).normalized()
		a -= d * 1.5
		b += d * 1.5
		var pont := {"a": a, "b": b, "large": float(p.width_m), "ya": s.height_at(a.x, a.y), "yb": s.height_at(b.x, b.y), "creux": 0.0}
		for i in 9:
			var q := a.lerp(b, i / 8.0)
			pont.creux = maxf(pont.creux, lerpf(pont.ya, pont.yb, i / 8.0) - s.height_at(q.x, q.y))
		if pont.creux >= 0.7 and (s.doc.lifts as Array).all(func(l: Dictionary) -> bool:
				return [l.points[0], l.points[-1]].all(func(g: Array) -> bool:
					var q := Vector2(g[0], g[2])
					return Geometry2D.get_closest_point_to_segment(q, a, b).distance_to(q) > (9.0 if l.kind in ["teleski", "tapis"] else 14.0))):
			r.append(pont)
	return r


func _lire_ponts() -> void:
	for p in ponts(station):
		var a: Vector2 = p.a
		var b: Vector2 = p.b
		var d := (b - a).normalized()
		var large: float = p.large
		var ya: float = p.ya
		var yb: float = p.yb
		var creux: float = p.creux
		if range(9).any(func(i: int) -> bool:
				var q := a.lerp(b, i / 8.0)
				return not _batiment(q.x, q.y, large * 0.5).is_empty() or not _seul(q.x, q.y, 0.0)):
			continue  # le tablier entrerait dans un mur
		var long := a.distance_to(b)
		var da := _devers(a, d, large)
		var db := _devers(b, d, large)
		var travees := maxi(maxi(2, roundi(long / 5.0)), mini(roundi(long / 2.5), ceili(absf(da - db) / 0.04)))
		var pont := {"a": a, "d": d, "long": long, "demi": large * 0.5, "y": PackedFloat32Array(), "devers": PackedFloat32Array()}
		for i in travees + 1:
			pont.y.append(lerpf(ya, yb, float(i) / travees))
			pont.devers.append(lerpf(da, db, float(i) / travees))
		_cintrer(pont)
		_ponts.append(pont)
		var droite := Vector3(-d.y, 0, d.x)
		for i in travees:
			var o := a.lerp(b, (i + 0.5) / travees)
			var dev: float = (pont.devers[i] + pont.devers[i + 1]) * 0.5
			var pas: Vector3 = Vector3(b.x - a.x, 0, b.y - a.y) / travees + Vector3.UP * (pont.y[i + 1] - pont.y[i])
			var xf := Transform3D(Basis(-(droite + Vector3.UP * dev) * large, Vector3.UP, pas), Vector3(o.x, (pont.y[i] + pont.y[i + 1]) * 0.5 - 0.02, o.y))
			_pose("pont_travee", xf, 0, "grand")
			_inscrire(Volumes.monde(&"pont_travee", xf))
			var demi := absf(pas.y) * 0.5 + absf(dev) * large * 0.5
			solids.add_box(o.x, o.y, large, long / travees, atan2(xf.basis.x.z, xf.basis.x.x), xf.origin.y - 0.6 - demi, xf.origin.y - 0.02 - demi, "Le tablier du pont")
		for bout: Array in [[a, ya, d, da], [b, yb, -d, -db]]:
			var o: Vector2 = bout[0] + bout[2] * 0.4
			var travers := Vector3(bout[2].y, -float(bout[3]), -bout[2].x) * large
			_pose("pont_culee", Transform3D(Basis(travers, Vector3.UP * (creux + 2.5), Vector3(bout[2].x, 0, bout[2].y)), Vector3(o.x, float(bout[1]) - 0.3, o.y)), 0, "grand")
		_neige_pont(pont)
		_prendre((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, long * 0.5)


## Pente en travers de la rive, vers la droite de `d`.
func _devers(o: Vector2, d: Vector2, large: float) -> float:
	var n := Vector2(-d.y, d.x)
	var s := 0.0
	for k in [-2, -1, 1, 2]:
		var q: Vector2 = o + n * large * 0.25 * k
		s += k * station.height_at(q.x, q.y)
	return s / (large * 0.25 * 10.0)


## Relève le tablier là où le relief le traverserait.
func _cintrer(p: Dictionary) -> void:
	var n: int = p.y.size() - 1
	var hausse := PackedFloat32Array()
	hausse.resize(n + 1)
	for i in n * 4 + 1:
		for c in [-1.0, -0.5, 0.0, 0.5, 1.0]:
			var t := float(i) / (n * 4)
			var q: Vector2 = p.a + p.d * p.long * t + Vector2(-p.d.y, p.d.x) * p.demi * c
			var trop := station.height_at(q.x, q.y) + 0.04 - _tablier(p, p.long * t, p.demi * c)
			if trop > 0.0:
				for j in n + 1:
					var loin := maxf(absf(t - float(j) / n) - 1.0 / n, 0.0) * float(p.long)
					hausse[j] = maxf(hausse[j], minf(trop - loin * 0.12, 0.32 if j % n == 0 else INF))
	for j in n + 1:
		p.y[j] += hausse[j]


## Dessus de la neige du pont, à `t` m de la rive a et `c` m de l'axe.
func _tablier(p: Dictionary, t: float, c: float) -> float:
	var n: int = p.y.size() - 1
	var u := clampf(t / float(p.long), 0.0, 1.0) * n
	var i := mini(int(u), n - 1)
	var bord := clampf(minf(t, float(p.long) - t) / 1.5, 0.0, 1.0)
	return lerpf(p.y[i], p.y[i + 1], u - i) + lerpf(p.devers[i], p.devers[i + 1], u - i) * c + lerpf(0.03, 0.12, bord)


## Un seul tapis de neige d'une rive à l'autre, fondu dans le sol à ses bouts.
func _neige_pont(p: Dictionary) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Modeles.mesh(&"tas_pied").surface_get_arrays(0)[Mesh.ARRAY_COLOR][0])
	st.set_uv(Vector2.ZERO)
	st.set_uv2(Vector2(0, 4))
	var rangs := ceili(p.long) + 1
	var cols := 11
	for r in rangs + 2:
		var t: float = -1.6 if r == 0 else (p.long + 1.6 if r == rangs + 1 else p.long * (r - 1) / (rangs - 1))
		for k in cols:
			var c := clampf((k - 1) / float(cols - 3), 0.0, 1.0) * 2.0 - 1.0
			var q: Vector2 = p.a + p.d * t + Vector2(-p.d.y, p.d.x) * p.demi * c
			var y := _tablier(p, t, p.demi * c) - (0.16 if k == 0 or k == cols - 1 else 0.0)
			if r == 0 or r == rangs + 1:
				y = station.height_at(q.x, q.y) - 0.06
			st.add_vertex(Vector3(q.x, y, q.y))
	for r in rangs + 1:
		for k in cols - 1:
			var i := r * cols + k
			for e: int in [i, i + 1, i + cols, i + 1, i + cols + 1, i + cols]:
				st.add_index(e)
	st.generate_normals()
	var vue := MeshInstance3D.new()
	vue.mesh = st.commit()
	vue.material_override = _mat
	vue.visibility_range_end = PORTEES.grand
	add_child(vue)


## Hauteur d'un tablier de pont ou d'une terrasse au-dessus du sol. Avec `y` (pieds du skieur), rien pour qui passe dessous.
func ramp_height(x: float, z: float, y := INF) -> float:
	if rampe.is_valid():
		var h: float = rampe.call(x, z)
		if h > 0.0:
			return h
	for v in _planchers:
		var l := Vector2(x - float(v.x), z - float(v.z)).rotated(-float(v.angle)).abs()
		if l.x < float(v.long) * 0.5 and l.y < float(v.large) * 0.5:
			return maxf(float(v.haut) - station.height_at(x, z), 0.0) if y > float(v.haut) - Solids.STEP_OVER - 0.05 else 0.0
	for p in _ponts:
		var q := Vector2(x, z) - (p.a as Vector2)
		var t: float = q.dot(p.d)
		var c: float = (p.d as Vector2).cross(q)
		if t >= 0.0 and t <= p.long and absf(c) < p.demi + 0.1:
			var dessus := _tablier(p, t, c)
			return maxf(dessus - station.height_at(x, z), 0.0) if y > dessus - 1.0 else 0.0
	return parc.hauteur(x, z, y) if parc else 0.0


# ------------------------------------------------- bonshommes et animaux

## Un modèle seul dans son nœud, pour ce qui bouge ou se retire.
func _seul_noeud(nom: String, teinte: int, portee: float, mat: ShaderMaterial) -> Node3D:
	var n := Node3D.new()
	var lot := Modeles.Lot.new()
	lot.pose(StringName(nom), Transform3D.IDENTITY, Vector2.ZERO, _r.randf() * 97.0, Modeles.teintes(0, teinte))
	lot.noeuds(n, mat, 3.0)
	for g: GeometryInstance3D in n.get_children():
		g.visibility_range_end = portee
	add_child(n)
	return n


func _bonhomme(s: Array, i: int) -> Node3D:
	var n := _seul_noeud("bonhomme_" + "abc"[i % 3], [VERMILLON, JAUNE, BLEUE, VERTE][i % 4], 500.0, _mat)
	var nom := "bonhomme_" + "abc"[i % 3]
	for k in 24:  # au plus près du lieu prévu, mais jamais sur une piste ni contre un obstacle
		var q := Vector2(s[0], s[1]) + Vector2.from_angle(k * 2.4) * (k * 0.8)
		n.transform = Transform3D(Basis(Vector3.UP, i * 1.7), station.ground(q.x, q.y))
		n.position.y += _assise(nom, n.transform).x
		if Volumes.monde(StringName(nom), n.transform).all(func(v: Dictionary) -> bool: return _passe(v)):
			break
	_inscrire(Volumes.monde(StringName(nom), n.transform))
	_tas(nom, n.transform)
	return n


## Vrai si une bête peut se tenir là : ni mur, ni eau, ni objet dur.
func _praticable(p: Vector2) -> bool:
	return station.inside(p.x, p.y, 20.0) and not station.is_water(p.x, p.y) and _batiment(p.x, p.y, 1.6).is_empty() and solids.near(p.x, p.y, 0.7).is_empty()


## `de` + `pas`, tourné puis allongé jusqu'à un endroit praticable ; infini s'il n'y en a pas.
func _ecart_libre(de: Vector2, pas: Vector2) -> Vector2:
	for loin: float in [1.0, 2.0, 4.0, 8.0]:
		for angle: float in [0.0, 0.8, -0.8, 1.6, -1.6, 2.4, -2.4, PI]:
			var p := de + pas.rotated(angle) * loin
			if _praticable(p):
				return p
	return Vector2.INF


## Une balise touchée se couche dans le sens du passage, puis se redresse en vibrant.
func _plier(delta: float, player: Vector3) -> void:
	var c := Vector2i(floori(player.x / 8.0), floori(player.z / 8.0))
	for i in range(-1, 2):
		for j in range(-1, 2):
			for b: Dictionary in _souples.get(c + Vector2i(i, j), []):
				var e: Vector3 = (b.xf as Transform3D).origin - player
				if Vector2(e.x, e.z).length() > 0.6 or absf(e.y) > 1.8:
					continue
				if b.t < 0.0:
					_plies.append(b)
					b.axe = Vector3.UP.cross(Vector3(e.x, 0, e.z)).normalized()
				b.t = 0.0
	for k in range(_plies.size() - 1, -1, -1):
		var b := _plies[k]
		var xf: Transform3D = b.xf
		b.t += delta
		if b.t > 2.2 or (b.axe as Vector3).is_zero_approx():
			b.t = -1.0
			_plies.remove_at(k)
		else:
			xf.basis = Basis(b.axe as Vector3, 1.25 * exp(-float(b.t) * 2.4) * cos(float(b.t) * 9.0)) * xf.basis
		(b.mm as MultiMesh).set_instance_transform(b.i, xf)


func animate(delta: float, player: Vector3, t: float) -> void:
	_plier(delta, player)
	faune.advance(delta, player, t)


# ----------------------------------------------------------------- slaloms

func _slalom(s: Dictionary) -> void:
	var portes: Array[Node3D] = []
	for i in (s.gates as Array).size():
		var g: Array = s.gates[i]
		var n := _seul_noeud("porte", VERMILLON if i % 2 == 0 else BLEUE, 380.0, _mat)
		n.transform = _pente(g[0], g[1], -Vector2.from_angle(g[2]), 3.3)
		n.set_meta("pose", n.transform)
		portes.append(n)
	gates.append(portes)


func reset_gates(index: int) -> void:
	for n: Node3D in gates[index]:
		n.transform = n.get_meta("pose")


## Porte franchie : elle vibre ; porte manquée : elle se couche.
func pass_gate(index: int, gate: int, ok: bool) -> void:
	var n: Node3D = gates[index][gate]
	var pose: Transform3D = n.get_meta("pose")
	var tw := create_tween()
	if ok:
		for a: float in [0.16, -0.10, 0.05, 0.0]:
			tw.tween_property(n, "transform", pose.rotated_local(Vector3.RIGHT, a), 0.09)
	else:
		tw.tween_property(n, "transform", pose.rotated_local(Vector3.RIGHT, -1.25), 0.35).set_trans(Tween.TRANS_BACK)
