class_name Stade
extends Node3D
## Le stade qui se forme autour d'une épreuve : portillon et cabane, barrières, drapeaux des pays, public,
## tribunes, écran géant, arche et aire d'arrivée. Tout suit la pente et laisse la piste libre.
## Peu de dessins : un maillage par bout, une planche de drapeaux et un public en MultiMesh.

const MARINE := Color("14286b")
const CLAIR := Color("f4f6fb")
const GRIS := Color("aab4c4")
const BOIS := Color("8a5c36")
const TEINTES := {
	"descente": Color("e23a2e"), "slalom": Color("1fa3d6"), "geant": Color("12a594"), "course": Color("f2a51e"), "parallele": Color("c2398f"),
	"flambeaux": Color("f07a1c"), "freeride": Color("12a594"), "sauts": Color("c2398f"), "motoneige": Color("f2a51e"), "vol": Color("1fa3d6"),
}
const VESTES := ["d5402f", "2563b8", "f0b429", "1f8f6b", "e9ecf2", "7b3fa0", "ef7f2d", "27324f", "c43b78", "3fa9c9"]
const PLANCHE := Vector2i(6, 7)
const PORTEE := 420.0
const RAMPE := Vector2(-2.2, 6.0)      ## de l'arrière au bas de la rampe de départ, en mètres devant le coureur
const COULOIR := 1.2                  ## m entre deux places de la grille
const COULOIR_DUEL := 5.0             ## même écart que Courses.COULOIR

static var _personne: ArrayMesh
static var _toile: ArrayMesh
static var _planche: ImageTexture
static var _rangs := {}                 ## code pays -> case de la planche

var main: Main
var genre := ""
var accent := Color.WHITE
var pays: Array = []
var demi_depart := 6.0
var demi_arrivee := 9.0

var _joie := 0.12
var _cible := 0.12
var _public := ShaderMaterial.new()
var _solides: Array[Solids.Solid] = []
var _bornes: Array[Solids.Solid] = [] ## portillon, couloirs et rampe : durs une fois tout le monde parti
var _apres: Array[Callable] = []      ## volumes posés une fois le stade fini, pour ne pas gêner sa mise en place
var _battants: Array[Node3D] = []     ## barrette, ou volets de la grille
var _couloirs: Array[float] = []      ## places de la grille, à droite de l'axe
var _axe: Bout
var _rampe := Vector2.ZERO            ## demi-largeur et hauteur de la rampe de départ
var _ecran: Ecran
var _vue: SubViewport
var _ouvert := false
var _bouts: Array[Vector3] = []
var _hasard := RandomNumberGenerator.new()
var _nuit := false
var _traces: Array = []                ## là où l'on court : rien de dur à moins de 2 m
var _cloches := 4.0


## Monte le stade. `pays` : codes des drapeaux à montrer ; `sortie` : sens de la glisse à l'arrivée ;
## `large` : demi-largeur libre au départ (deux couloirs, par exemple) ; `traces` : lignes de course à dégager.
static func monter(m: Main, depart: Vector2, cap: Vector2, arrivee: Vector3, titre: String, sorte: String,
		drapeaux: Array = [], sortie := Vector2.ZERO, large := 0.0, traces: Array = []) -> Stade:
	var s := Stade.new()
	s.main = m
	s.genre = sorte
	s._traces = traces
	s.name = "Stade"
	m.world.add_child(s)
	s._monter(depart, cap.normalized(), arrivee, titre, drapeaux, sortie.normalized(), large)
	s.position.y = -7.0                 # il sort de la neige, sous le fondu
	s.create_tween().tween_property(s, "position:y", 0.0, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	return s


func _monter(depart: Vector2, cap: Vector2, arrivee: Vector3, titre: String, drapeaux: Array, sortie: Vector2, large: float) -> void:
	var st := main.world.station
	_hasard.seed = hash(titre) + int(depart.x)
	accent = TEINTES.get(genre, TEINTES.slalom)
	_nuit = main.world.sky.is_night()
	_public.shader = load("res://shaders/public.gdshader")
	pays = Drapeaux.station(st.id, str(st.doc.country))
	for c: String in drapeaux + ["fr", "ch", "at", "it", "no", "us", "ca", "jp", "se", "de", "si", "fi"]:
		if c not in pays and pays.size() < 12 and Drapeaux.texture(c) != null:
			pays.append(c)
	var bas := Vector2(arrivee.x, arrivee.z)
	var ecart := depart.distance_to(bas)
	if sortie == Vector2.ZERO:
		var n := st.normal_at(bas.x, bas.y, 6.0)
		sortie = ((bas - depart).normalized() * 0.4 + Vector2(n.x, n.z) * 3.0).normalized()
	_ecran_neuf(titre)
	var saut := 12.6 if genre == "sauts" else 0.0      # tout l'élan et toute la réception restent libres
	demi_depart = maxf(_demi(depart, cap, 5.0, 8.0), maxf(large, saut))
	demi_arrivee = maxf(_demi(bas, sortie, 7.0, 12.0), saut)
	_depart(Bout.new(self, depart, cap), titre, clampf(ecart * 0.35, 8.0, 27.0))
	_arrivee(Bout.new(self, bas, sortie), clampf(ecart * 0.35, 6.0, 34.0))
	for poser in _apres:
		poser.call()
	_apres.clear()
	ecran(titre, "", ["Prêts au départ"])


## Fait monter l'ambiance : 0 rien, 1 une victoire. Elle retombe toute seule.
func acclamer(force: float) -> void:
	force = clampf(force, 0.0, 1.0)
	_joie = maxf(_joie, force)
	var d := INF
	for b in _bouts:
		d = minf(d, b.distance_to(main.skier.pos))
	var v := clampf(1.15 - d / 130.0, 0.12, 1.0)
	if force > 0.2:
		Sfx.play("clameur", v * lerpf(0.35, 1.0, force), lerpf(0.96, 1.05, force))
	if force > 0.45:
		Sfx.play("cloches", v * 0.8)


## La barrette cède sous les tibias, ou la grille tombe d'un coup.
func ouvrir() -> void:
	if _ouvert:
		return
	_ouvert = true
	if _battants.is_empty():
		return
	var une := _couloirs.is_empty()
	Sfx.play("portillon", 0.8 if une else 1.0, 1.0 if une else 0.72)
	for b in _battants:
		var t := create_tween()
		if une:                       # la barrette fouette, puis revient un peu
			t.tween_property(b, "rotation:y", -1.75, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			t.tween_property(b, "rotation:y", -1.35, 0.35).set_trans(Tween.TRANS_SINE)
		else:
			t.tween_property(b, "rotation:x", -1.50, 0.13).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			t.tween_property(b, "rotation:x", -1.38, 0.07)
			t.tween_property(b, "rotation:x", -1.50, 0.07)


func fermer() -> void:
	_ouvert = false
	_retirer(_bornes)
	for b in _battants:
		b.rotation = Vector3.ZERO


## Le texte des écrans géants : une ligne, un grand chiffre, quelques lignes.
func ecran(haut: String, grand: String, lignes: Array = []) -> void:
	if _ecran and _ecran.poser(haut, grand, lignes):
		_vue.render_target_update_mode = SubViewport.UPDATE_ONCE


func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_TRANSLATION_CHANGED and _ecran:
		_ecran.queue_redraw()
		_vue.render_target_update_mode = SubViewport.UPDATE_ONCE


## Tout s'enfonce dans la neige et disparaît.
func demonter() -> void:
	if is_queued_for_deletion():
		return
	_retirer(_solides)
	_retirer(_bornes)
	if main.world.props.rampe == epaisseur:
		main.world.props.rampe = Callable()
	set_process(false)
	for n in find_children("*", "AudioStreamPlayer3D", true, false):
		(n as AudioStreamPlayer3D).stop()
	var t := create_tween()
	t.tween_property(self, "position:y", -9.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(queue_free)


func _retirer(liste: Array[Solids.Solid]) -> void:
	for s in liste:
		main.world.solids.retire(s)
	liste.clear()


## Tout le monde est parti : portillon, couloirs et flancs de la rampe deviennent des obstacles comme les autres.
func durcir() -> void:
	if _axe == null or _bornes:
		return
	var xs: Array[float] = [-0.66, 0.66]
	if _couloirs:
		xs.clear()
		for x in _couloirs:
			for k: float in [-0.6, 0.6]:
				if not xs.any(func(y: float) -> bool: return absf(y - x - k) < 0.1):
					xs.append(x + k)
	for x in xs:
		if _couloirs:
			_bornes.append(_mur(_axe.plan(x, -0.9), _axe.plan(x, 1.25), 0.14, dessus(x, 1.25).y - 1.0, dessus(x, 0.45).y + 1.0, "La grille de départ"))
		else:
			_bornes.append(_mur(_axe.plan(x, 0.32), _axe.plan(x, 0.52), 0.2, dessus(x, 0.42).y - 1.0, dessus(x, 0.42).y + 1.05, "Le portillon"))
	var w := _rampe.x - 0.15
	for k: float in [-1.0, 1.0]:
		for d: float in [-2.0, -0.4, 1.2]:
			_bornes.append(_mur(_axe.plan(k * w, d), _axe.plan(k * w, d + 1.6), 0.3, _axe.lieu(k * w, d + 1.6).y - 1.0, dessus(k * w, d + 1.6).y, "La rampe"))
	_bornes.append(_mur(_axe.plan(-w, RAMPE.x + 0.15), _axe.plan(w, RAMPE.x + 0.15), 0.3, _axe.lieu(0, RAMPE.x).y - 1.5, minf(dessus(-w, RAMPE.x + 0.2).y, dessus(w, RAMPE.x + 0.2).y), "La rampe"))


func _process(delta: float) -> void:
	_joie = lerpf(_joie, _cible, 1.0 - exp(-delta * 0.45))
	_public.set_shader_parameter("joie", _joie)
	_cloches -= delta
	if _cloches < 0.0:
		_cloches = _hasard.randf_range(5.0, 11.0)
		for b in _bouts:
			var d := b.distance_to(main.skier.pos)
			if d < 90.0:
				Sfx.play("cloches", 0.35 * (1.0 - d / 100.0))


# ---------------------------------------------------------------- terrain

func sol(p: Vector2) -> Vector3:
	return Vector3(p.x, main.world.station.height_at(p.x, p.y) + main.world.snow.relief_at(p.x, p.y), p.y)


## Ni arbre, ni mur, ni remontée, ni eau à moins de `r` mètres, jusqu'à `haut` mètres.
func libre(p: Vector2, r: float, haut := 3.0) -> bool:
	return _hors_trace(p, r + 2.2) and degage(main.world, p, r, haut)


func _hors_trace(p: Vector2, r: float) -> bool:
	for l: PackedVector2Array in _traces:
		for i in l.size() - 1:
			if Geometry2D.get_closest_point_to_segment(p, l[i], l[i + 1]).distance_to(p) < r:
				return false
	return true


static func degage(w: World, p: Vector2, r: float, haut := 3.0) -> bool:
	var st := w.station
	if not st.inside(p.x, p.y, 12.0) or st.is_water(p.x, p.y):
		return false
	for a: Vector3 in st.solids_near(p.x, p.y):
		if Vector2(a.x, a.y).distance_to(p) < a.z + r + 0.6:
			return false
	var y := st.height_at(p.x, p.y)
	var h := 1.0
	while h <= haut + 0.1:
		var q := Vector3(p.x, y + h, p.y)
		if w.solids.blocks(q, r) or w.village.blocks(q, r) or w.lifts.blocks(q, r):
			return false
		h += 1.8
	return true


## Demi-largeur à laisser libre : celle de la piste, bornée.
func _demi(c: Vector2, f: Vector2, bas: float, haut: float) -> float:
	var st := main.world.station
	if st.piste_distance(c.x, c.y) < 1.0:
		return lerpf(bas, haut, 0.4)
	var r := Vector2(-f.y, f.x)
	var w := bas
	while w < haut and st.piste_distance(c.x + r.x * w, c.y + r.y * w) > 1.0 and st.piste_distance(c.x - r.x * w, c.y - r.y * w) > 1.0:
		w += 0.5
	return w


# ---------------------------------------------------------------- départ

func _depart(b: Bout, titre: String, long: float) -> void:
	_bouts.append(b.lieu(0, 0))
	var w := demi_depart
	var sauvage := genre in ["freeride", "vol"]
	if genre in Depart.GRILLE:
		_couloirs.assign([-COULOIR_DUEL, COULOIR_DUEL] if genre == "parallele" else range(8).map(func(i: int) -> float: return (i - 3.5) * COULOIR))
		_elever(b)
		_grille(b)
	elif genre in Depart.PORTILLON:
		_elever(b)
		_portillon(b)
	# Portique : deux mâts en treillis et une toile. On passe dessous.
	var pw := minf(w - 0.8, 5.2) if not genre in ["parallele", "sauts"] else w - 0.6
	_portique(b, 3.4, pw, 4.3, 1.15, "DÉPART", titre)
	# Cabane du starter, du côté le plus libre.
	var cote := -1.0
	for k: float in [-1.0, 1.0]:
		if not sauvage and libre(b.plan(k * (w + 2.6), 0.6), 1.9):
			_cabane(b, k * (w + 2.6), 0.6)
			cote = k
			break
	_barrieres(b, w, -5.0, long, 0.0)
	_mats(b, w + 0.9, -4.0, long, 5.2)
	_foule(b, w + 1.7, -3.0, long, 2 if not sauvage else 1, 0.62 if not sauvage else 0.35, cote * (w + 2.6))
	if not sauvage:
		_grand_ecran(b, w + 5.0, long * 0.62, 5.6)
	_oriflammes(b, w + 0.5, 7.0, long)
	if _nuit:
		_projecteur(b, w + 2.0, 6.0)
	b.finir()
	_son(b.lieu(0, 8), 0.55)


## Petite rampe de neige sur une charpente : le skieur, ses rivaux et leurs bâtons la suivent (Props.rampe).
func _elever(b: Bout) -> void:
	_axe = b
	var pente := (b.lieu(0, -1.5).y - b.lieu(0, 7.0).y) / 8.5
	_rampe = Vector2(1.25 if _couloirs.is_empty() else absf(_couloirs[0]) + 0.95, 1.35 * clampf(1.0 - (pente - 0.25) * 1.6, 0.35, 1.0))
	main.world.props.rampe = epaisseur
	var w := _rampe.x
	var n := 14
	var m := maxi(roundi(w), 1)
	for i in n:
		var d0 := lerpf(RAMPE.x, RAMPE.y, float(i) / n)
		var d1 := lerpf(RAMPE.x, RAMPE.y, float(i + 1) / n)
		for j in m:
			var x0 := lerpf(-w, w, float(j) / m)
			var x1 := lerpf(-w, w, float(j + 1) / m)
			b.tas.face(dessus(x0, d0), dessus(x0, d1), dessus(x1, d1), dessus(x1, d0), Color("eef3fa"))
		for k: float in [-1.0, 1.0]:
			_flanc(b, k, w, d0, d1, 0.0, 9.0, MARINE)
			_flanc(b, k, w + 0.012, d0, d1, 0.0, 0.16, accent)
	var bas := Vector3(0, 0.6, 0)
	b.tas.face(b.lieu(-w, RAMPE.x) - bas, dessus(-w, RAMPE.x), dessus(w, RAMPE.x), b.lieu(w, RAMPE.x) - bas, MARINE)


## Côté de la rampe, du dessus jusqu'à `haut` mètres plus bas, au plus loin sous la neige.
func _flanc(b: Bout, k: float, w: float, d0: float, d1: float, de: float, haut: float, teinte: Color) -> void:
	var a := dessus(k * w, d0) - Vector3(0, de, 0)
	var z := dessus(k * w, d1) - Vector3(0, de, 0)
	var a2 := Vector3(a.x, maxf(a.y - haut, b.lieu(k * w, d0).y - 0.3), a.z)
	var z2 := Vector3(z.x, maxf(z.y - haut, b.lieu(k * w, d1).y - 0.3), z.z)
	if k > 0.0:
		b.tas.face(a, z, z2, a2, teinte)
	else:
		b.tas.face(z, a, a2, z2, teinte)


## Hauteur de neige ajoutée par la rampe à `d` mètres devant le départ.
func _profil(d: float) -> float:
	return _rampe.y * pow(1.0 - clampf((d - RAMPE.x) / (RAMPE.y - RAMPE.x), 0.0, 1.0), 1.6)


func epaisseur(x: float, z: float) -> float:
	var q := Vector2(x, z) - _axe.c
	var d := q.dot(_axe.f)
	return _profil(d) if d > RAMPE.x and d < RAMPE.y and absf(q.dot(_axe.r)) < _rampe.x else 0.0


func dessus(x: float, d: float) -> Vector3:
	return _axe.lieu(x, d) + Vector3(0, _profil(d), 0)


## Contre-la-montre : deux bornes à poignée et la barrette à hauteur de tibia.
func _portillon(b: Bout) -> void:
	for k: float in [-1.0, 1.0]:
		var p := dessus(k * 0.66, 0.42)
		b.tas.boite(b.repere(p + Vector3(0, 0.45, 0)), Vector3(0.12, 1.1, 0.16), accent)
		b.tas.boite(b.repere(p + Vector3(0, 1.02, 0)), Vector3(0.18, 0.08, 0.24), CLAIR)
	var battant := Node3D.new()
	battant.transform = b.repere(dessus(0.60, 0.42) + Vector3(0, 0.46, 0))
	var pivot := Node3D.new()
	var tige := Tas.new()
	tige.boite(Transform3D(Basis.IDENTITY, Vector3(-0.52, 0, 0)), Vector3(1.0, 0.045, 0.045), Color("ffd23c"))
	tige.boite(Transform3D(Basis.IDENTITY, Vector3(-0.02, 0, 0)), Vector3(0.10, 0.12, 0.12), GRIS)
	tige.poser(pivot, _matiere(), true)
	battant.add_child(pivot)
	add_child(battant)
	_battants.append(pivot)


## Course à plusieurs : un couloir et deux poignées chacun, un volet devant les spatules.
func _grille(b: Bout) -> void:
	var bornes := {}
	for x in _couloirs:
		for k: float in [-0.6, 0.6]:
			bornes[snappedf(x + k, 0.1)] = true
			b.tas.boite(b.repere(dessus(x + k * 0.85, 0.45) + Vector3(0, 0.97, 0)), Vector3(0.22, 0.05, 0.06), CLAIR)
		var volet := Node3D.new()
		var pente := atan2(dessus(x, 1.6).y - dessus(x, 0.9).y, 0.7)
		volet.transform = b.repere(dessus(x, 1.22) + Vector3(0, 0.05, 0)) * Transform3D(Basis(Vector3.RIGHT, pente), Vector3.ZERO)
		var pan := Tas.new()
		pan.boite(Transform3D(Basis.IDENTITY, Vector3(0, 0.24, 0)), Vector3(COULOIR - 0.14, 0.46, 0.05), accent)
		pan.boite(Transform3D(Basis.IDENTITY, Vector3(0, 0.40, 0)), Vector3(COULOIR - 0.12, 0.09, 0.07), CLAIR)
		var pivot := Node3D.new()
		pan.poser(pivot, _matiere(), true)
		volet.add_child(pivot)
		add_child(volet)
		_battants.append(pivot)
	for x: float in bornes:
		b.tas.boite(b.repere(dessus(x, 0.45) + Vector3(0, 0.45, 0)), Vector3(0.10, 1.12, 0.12), MARINE)
		b.tas.panneau(dessus(x, -0.9), dessus(x, 0.45), 0.0, 0.34, 0.06, MARINE)
		b.tas.panneau(dessus(x, 0.45), dessus(x, 1.25), 0.0, 0.30, 0.06, MARINE)


func _cabane(b: Bout, x: float, d: float) -> void:
	var y0 := INF
	var y1 := -INF
	for i: float in [-1.4, 1.4]:
		for j: float in [-1.4, 1.4]:
			var h := b.lieu(x + i, d + j).y
			y0 = minf(y0, h)
			y1 = maxf(y1, h)
	if y1 - y0 > 2.6:
		return
	var o := b.lieu(x, d)
	o.y = y1 + 0.1
	var t := b.tas
	var r := b.repere(o)
	t.boite(r * Transform3D(Basis.IDENTITY, Vector3(0, (y0 - o.y - 0.4) * 0.5, 0)), Vector3(2.7, o.y - y0 + 0.4, 2.7), BOIS.darkened(0.35))
	t.boite(r * Transform3D(Basis.IDENTITY, Vector3(0, 0.55, 0)), Vector3(2.6, 1.1, 2.6), MARINE)
	t.boite(r * Transform3D(Basis.IDENTITY, Vector3(0, 1.13, 0)), Vector3(2.66, 0.10, 2.66), accent)
	t.boite(r * Transform3D(Basis.IDENTITY, Vector3(0, 1.6, 0)), Vector3(2.45, 0.9, 2.45), Color("20304c"))
	for i: float in [-1.2, 1.2]:
		for j: float in [-1.2, 1.2]:
			t.boite(r * Transform3D(Basis.IDENTITY, Vector3(i, 1.6, j)), Vector3(0.16, 1.0, 0.16), CLAIR)
	t.boite(r * Transform3D(Basis.IDENTITY, Vector3(0, 2.16, 0)), Vector3(3.1, 0.16, 3.1), CLAIR)
	t.toit(r * Transform3D(Basis.IDENTITY, Vector3(0, 2.24, 0)), 3.1, 0.75, accent)
	_dur(b, x, d, 2.7, 2.7, o.y - 1.0, o.y + 2.3, "La cabane de départ")


# ---------------------------------------------------------------- arrivée

func _arrivee(b: Bout, long: float) -> void:
	_bouts.append(b.lieu(0, 4))
	var w := demi_arrivee
	_portique(b, 0.0, w - 0.6, 5.6, 1.5, "ARRIVÉE", str(main.world.station.doc.name))
	_portique_dos(b, 0.0, w - 0.6, 5.6, 1.5)
	# La ligne, et les bords de l'aire peints dans la neige.
	b.neige.ruban(self, b.plan(-w + 0.6, 0.0), b.plan(w - 0.6, 0.0), 0.7, accent)
	for k: float in [-1.0, 1.0]:
		b.neige.ruban(self, b.plan(k * (w - 0.7), -long), b.plan(k * (w - 0.7), 0.0), 0.22, Color("2f6fd0"))
	b.neige.ruban(self, b.plan(-w + 0.6, 22.0), b.plan(w - 0.6, 22.0), 0.35, Color("2f6fd0"))
	_barrieres(b, w, -long, 30.0, 0.16)
	_mats(b, w + 1.0, -long + 2.0, 1.0, 6.4)
	var assis := false
	for k: float in [-1.0, 1.0]:
		var pris := 0
		for i in 3:
			if _gradin(b, k, w + 2.6 + (4.0 + i * 6.2) * 0.16, 6.0 + i * 6.2):
				pris += 1
		assis = assis or pris > 0
		_foule_cote(b, k, w + 1.8, -long + 3.0, 2.0 if pris > 0 else 28.0, 2, 0.7, INF, 0.16)
	_grand_ecran(b, w + 6.5, 29.0, 8.0)
	_oriflammes(b, w + 0.5, -long + 4.0, -2.0)
	# Rang de drapeaux au fond, assez espacés pour sortir entre deux.
	var n := 7
	for i in n:
		var x := lerpf(-w - 4.0, w + 4.0, float(i) / (n - 1))
		if libre(b.plan(x, 35.0), 0.4, 5.0):
			_mat(b, x, 35.0, i, 6.5)
	if _nuit:
		_projecteur(b, w + 2.0, -3.0)
		_projecteur(b, -w - 2.0, 24.0)
	b.finir()
	_son(b.lieu(0, 12), 1.0)


## Une travée de tribune de 6 m : quatre marches et leur public.
func _gradin(b: Bout, k: float, x: float, d: float) -> bool:
	var haut := -INF
	var bas := INF
	for i in 4:
		for j: float in [-2.8, 0.0, 2.8]:
			var xx := x + i * 1.0
			if not libre(b.plan(k * xx, d + j), 0.9, 2.6):
				return false
			var y := b.lieu(k * xx, d + j).y
			haut = maxf(haut, y - i * 0.55)
			bas = minf(bas, y)
	if haut - bas > 4.2:
		return false
	var base := haut + 0.15
	var t := b.tas
	for i in 4:
		var y := base + i * 0.55
		var o := b.lieu(k * (x + i), d)
		o.y = y
		t.boite(b.repere(o + Vector3(0, 0.06, 0)), Vector3(1.02, 0.12, 6.0), CLAIR if i % 2 == 0 else GRIS)
		t.boite(b.repere(o + Vector3(0, -0.22, 0)).translated_local(Vector3(-k * 0.49, 0, 0)), Vector3(0.05, 0.5, 6.0), accent if i % 2 == 0 else MARINE)
		for q in 11:
			if _hasard.randf() < 0.86:
				var p := b.lieu(k * (x + i + 0.1), d - 2.75 + q * 0.55 + _hasard.randf_range(-0.08, 0.08))
				p.y = y + 0.12
				b.personne(p, Vector2(-k * b.r.x, -k * b.r.y) - b.f * 0.5, _hasard)
	for j: float in [-2.9, 2.9]:
		for i: float in [0.0, 3.0]:
			var p := b.lieu(k * (x + i), d + j)
			var y := base + i * 0.55
			t.boite(b.repere(Vector3(p.x, (p.y - 0.5 + y) * 0.5, p.z)), Vector3(0.12, maxf(y - p.y + 0.5, 0.2), 0.12), GRIS.darkened(0.3))
	# Garde-corps et bâche au dos.
	var dos := b.lieu(k * (x + 3.5), d)
	dos.y = base + 1.9
	t.boite(b.repere(dos), Vector3(0.06, 1.1, 6.0), MARINE)
	t.boite(b.repere(dos + Vector3(0, 0.6, 0)), Vector3(0.10, 0.12, 6.0), accent)
	_dur(b, k * (x + 1.5), d, 4.0, 6.0, bas - 0.5, base + 1.9, "La tribune")
	return true


# ---------------------------------------------------------------- pièces

func _portique(b: Bout, d: float, w: float, haut: float, toile: float, mot: String, sous: String) -> void:
	var g := b.lieu(-w, d)
	var e := b.lieu(w, d)
	var c := b.lieu(0, d)
	var y := maxf(c.y, (g.y + e.y) * 0.5) + haut
	y = maxf(y, maxf(g.y, e.y) + haut * 0.7)
	var t := b.tas
	for k: float in [-1.0, 1.0]:
		var p := g if k < 0.0 else e
		var h := y + toile - p.y + 0.5
		for i: float in [-0.17, 0.17]:
			for j: float in [-0.17, 0.17]:
				t.boite(b.repere(Vector3(p.x, p.y - 0.5 + h * 0.5, p.z)).translated_local(Vector3(i, 0, j)), Vector3(0.07, h, 0.07), CLAIR)
		var z := 0.0
		while z < h - 0.7:
			var o := b.repere(Vector3(p.x, p.y + z, p.z))
			t.boite(o.translated_local(Vector3(0, 0.05, 0)), Vector3(0.40, 0.05, 0.40), GRIS)
			z += 0.7
		# Housse de couleur au pied : elle protège et elle signe.
		t.boite(b.repere(p + Vector3(0, 0.7, 0)), Vector3(0.62, 1.9, 0.62), accent)
		t.boite(b.repere(p + Vector3(0, 1.72, 0)), Vector3(0.66, 0.14, 0.66), CLAIR)
		_dur(b, k * w, d, 0.6, 0.6, p.y - 0.5, y, "Le portique")
	var o := b.repere(Vector3(c.x, y + toile * 0.5, c.z))
	t.boite(o, Vector3(w * 2.0 + 0.5, toile, 0.30), MARINE)
	t.boite(o.translated_local(Vector3(0, toile * 0.5 + 0.06, 0)), Vector3(w * 2.0 + 0.7, 0.12, 0.42), accent)
	t.boite(o.translated_local(Vector3(0, -toile * 0.5 - 0.04, 0)), Vector3(w * 2.0 + 0.7, 0.08, 0.42), CLAIR)
	for k: float in [-1.0, 1.0]:      # biais de couleur aux deux bouts
		for i in 3:
			for z: float in [-0.16, 0.16]:
				t.biais(o.translated_local(Vector3(k * (w - 0.35 - i * 0.62), 0, z)), 0.34, toile, k * 0.35, [accent, CLAIR, accent.lightened(0.35)][i])
	var larg := w * 2.0 - 4.2
	add_child(_mot(mot, o.translated_local(Vector3(0, toile * 0.13, 0.17)), toile * 0.62, larg, CLAIR))
	add_child(_mot(sous, o.translated_local(Vector3(0, -toile * 0.32, 0.17)), toile * 0.24, larg, accent.lightened(0.55)))


## Le même mot lu de l'aval : l'aire d'arrivée se regarde aussi d'en bas.
func _portique_dos(b: Bout, d: float, w: float, haut: float, toile: float) -> void:
	var g := b.lieu(-w, d)
	var e := b.lieu(w, d)
	var y := maxf(maxf(b.lieu(0, d).y, (g.y + e.y) * 0.5) + haut, maxf(g.y, e.y) + haut * 0.7)
	var c := b.lieu(0, d)
	var o := b.repere(Vector3(c.x, y + toile * 0.5, c.z)) * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	add_child(_mot("ARRIVÉE", o.translated_local(Vector3(0, 0, 0.17)), toile * 0.7, w * 2.0 - 4.2, CLAIR))


## Barrières habillées des deux côtés, avec un biais de couleur ; `ouvre` : elles s'écartent vers l'aval.
func _barrieres(b: Bout, w: float, d0: float, d1: float, ouvre: float) -> void:
	for k: float in [-1.0, 1.0]:
		var n := maxi(roundi((d1 - d0) / 2.4), 2)
		for i in n:
			var a := lerpf(d0, d1, float(i) / n)
			var z := lerpf(d0, d1, float(i + 1) / n)
			var pa := b.plan(k * (w + maxf(a, 0.0) * ouvre), a)
			var pz := b.plan(k * (w + maxf(z, 0.0) * ouvre), z)
			if not libre((pa + pz) * 0.5, 0.9, 1.2):
				continue
			var fond: Color = [MARINE, accent, MARINE, CLAIR][i % 4]
			b.tas.panneau(sol(pa), sol(pz), 0.10, 1.0, 0.05, fond)
			b.tas.motif(sol(pa), sol(pz), 0.16, 0.94, 0.034, [accent, CLAIR, CLAIR, MARINE][i % 4])
			b.tas.panneau(sol(pa), sol(pz), 1.0, 1.07, 0.08, GRIS)
			b.tas.boite(b.repere(sol(pa) + Vector3(0, 0.45, 0)), Vector3(0.09, 1.25, 0.09), GRIS)
			var dehors := b.r * k * 0.12
			_bande(pa + dehors, pz + dehors, 0.3, 1.1, "Une barrière")


func _mats(b: Bout, w: float, d0: float, d1: float, pas: float) -> void:
	var i := 0
	var d := d0
	while d <= d1:
		for k: float in [-1.0, 1.0]:
			if libre(b.plan(k * w, d), 0.5, 5.0):
				_mat(b, k * w, d, i, 5.2)
			i += 1
		d += pas


func _mat(b: Bout, x: float, d: float, i: int, haut: float) -> void:
	var p := b.lieu(x, d)
	b.tas.boite(b.repere(p + Vector3(0, haut * 0.5 - 0.3, 0)), Vector3(0.07, haut + 0.6, 0.07), CLAIR)
	b.tas.boite(b.repere(p + Vector3(0, haut + 0.04, 0)), Vector3(0.13, 0.13, 0.13), accent)
	b.drapeau(p + Vector3(0, haut - 0.05, 0), pays[i % pays.size()], _hasard.randf())
	_rond(p, 0.08, haut, "Un mât")


## Voiles d'oriflamme : couleurs de l'épreuve, dressées le long des barrières.
func _oriflammes(b: Bout, w: float, d0: float, d1: float) -> void:
	var d := d0
	var i := 0
	while d <= d1:
		for k: float in [-1.0, 1.0]:
			if libre(b.plan(k * w, d + 2.0), 0.6, 4.0):
				b.tas.voile(b.repere(b.lieu(k * w, d + 2.0)), 0.85, 3.7, accent if i % 2 == 0 else MARINE, CLAIR)
				_rond(b.lieu(k * w, d + 2.0), 0.1, 3.7, "Une oriflamme")
			i += 1
		d += 7.8


func _grand_ecran(b: Bout, x: float, d: float, large: float) -> void:
	for k: float in [1.0, -1.0]:
		for dd: float in [d, d - 6.0, d + 6.0]:
			var p := b.plan(k * x, dd)
			if not libre(p, large * 0.42, 6.0):
				continue
			var haut := large * 9.0 / 16.0
			var o := sol(p)
			# Il regarde le skieur qui descend.
			var r := Transform3D(Basis(Vector3.UP, -k * 0.42), Vector3.ZERO)
			var y := maxf(b.lieu(k * x, dd - 6.0).y - o.y, 0.0) * 0.4 + 2.0
			var c := b.repere(o + Vector3(0, y + haut * 0.5, 0)) * r
			var t := b.tas
			t.boite(c.translated_local(Vector3(0, 0, -0.18)), Vector3(large + 0.35, haut + 0.35, 0.32), Color("10141f"))
			t.boite(c.translated_local(Vector3(0, haut * 0.5 + 0.28, -0.18)), Vector3(large + 0.5, 0.2, 0.4), accent)
			for i: float in [-1.0, 1.0]:
				var q := c * Vector3(i * large * 0.42, 0, -0.45)
				var s := sol(Vector2(q.x, q.z)).y - 0.5
				t.boite(b.repere(Vector3(q.x, (s + o.y + y + haut) * 0.5, q.z)) * r, Vector3(0.24, o.y + y + haut - s, 0.24), GRIS.darkened(0.25))
			var n := MeshInstance3D.new()
			var quad := QuadMesh.new()
			quad.size = Vector2(large, haut)
			n.mesh = quad
			n.transform = c
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_texture = _vue.get_texture()
			n.material_override = m
			n.visibility_range_end = PORTEE
			add_child(n)
			_dur(b, k * x, dd, large * 0.9, 0.8, o.y - 1.0, o.y + y + haut, "L'écran géant")
			return


func _projecteur(b: Bout, x: float, d: float) -> void:
	var p := b.lieu(x, d)
	b.tas.boite(b.repere(p + Vector3(0, 3.5, 0)), Vector3(0.14, 8.0, 0.14), GRIS)
	b.tas.boite(b.repere(p + Vector3(0, 7.6, 0)), Vector3(1.1, 0.6, 0.3), CLAIR)
	_rond(p, 0.12, 8.0, "Un projecteur")
	var l := SpotLight3D.new()
	l.light_color = Color("fff1da")
	l.light_energy = 9.0
	l.spot_range = 45.0
	l.spot_angle = 58.0
	l.shadow_enabled = false
	add_child(l)
	l.look_at_from_position(p + Vector3(0, 7.6, 0), b.lieu(0, d + 9.0))


# ---------------------------------------------------------------- public et sons

func _foule(b: Bout, w: float, d0: float, d1: float, rangs: int, part: float, cabane: float) -> void:
	for k: float in [-1.0, 1.0]:
		_foule_cote(b, k, w, d0, d1, rangs, part, cabane, 0.0)


func _foule_cote(b: Bout, k: float, w: float, d0: float, d1: float, rangs: int, part: float, cabane: float, ouvre: float) -> void:
	var pris := {}                       # un volume tous les 3 m, là où il y a du monde
	for rang in rangs:
		var d := d0 + rang * 0.35
		while d < d1:
			var x := k * (w + rang * 0.75 + maxf(d, 0.0) * ouvre + _hasard.randf_range(-0.14, 0.14))
			var vide := cabane != INF and signf(cabane) == k and d < 2.8
			if not vide and _hasard.randf() < part and _hors_trace(b.plan(x, d), 5.5) and libre(b.plan(x, d), 0.35, 1.2):
				b.personne(b.lieu(x, d), Vector2(-k * b.r.x, -k * b.r.y) - b.f * _hasard.randf_range(0.0, 0.7), _hasard)
				pris[floori(d / 3.0)] = true
			d += _hasard.randf_range(0.6, 0.95)
	for i: int in pris:
		var a := i * 3.0
		var x := w + (rangs - 1) * 0.375
		_bande(b.plan(k * (x + maxf(a, 0.0) * ouvre), a), b.plan(k * (x + maxf(a + 3.0, 0.0) * ouvre), a + 3.0), (rangs - 1) * 0.75 + 0.6, 1.75, "Le public")


func _son(p: Vector3, force: float) -> void:
	var s := AudioStreamPlayer3D.new()
	var f: AudioStreamOggVorbis = load("res://audio/foule_stade_1.ogg")
	f.loop = true
	s.stream = f
	s.bus = "Ambiance"
	s.volume_linear = force
	s.unit_size = 16.0
	s.max_distance = 190.0
	add_child(s)
	s.position = p
	if DisplayServer.get_name() != "headless":
		s.play(_hasard.randf() * 12.0)


## Volume droit de `a` à `z`, posé sur la neige.
func _bande(a: Vector2, z: Vector2, large: float, haut: float, nom: String) -> void:
	var y0 := sol(a).y
	var y1 := sol(z).y
	_apres.append(func() -> void: _solides.append(_mur(a, z, large, minf(y0, y1) - 0.6, maxf(y0, y1) + haut, nom)))


func _mur(a: Vector2, z: Vector2, large: float, bas: float, haut: float, nom: String) -> Solids.Solid:
	var c := (a + z) * 0.5
	return main.world.solids.add_box(c.x, c.y, a.distance_to(z), large, (z - a).angle(), bas, haut, nom)


func _rond(p: Vector3, r: float, haut: float, nom: String) -> void:
	_apres.append(func() -> void: _solides.append(main.world.solids.add_round(p.x, p.z, r, p.y - 0.5, p.y + haut, nom)))


func _dur(b: Bout, x: float, d: float, large: float, long: float, bas: float, haut: float, nom: String) -> void:
	var p := b.plan(x, d)
	_solides.append(main.world.solids.add_box(p.x, p.y, large, long, b.r.angle(), bas, haut, nom))


# ---------------------------------------------------------------- matières et maillages communs

static func _matiere() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.7
	m.metallic_specular = 0.3
	return m


static func _mot(texte: String, ou: Transform3D, haut: float, large: float, c: Color) -> Label3D:
	var l := Courses._mot(texte, Vector3.ZERO, haut, large, c)
	l.transform = ou
	l.double_sided = false
	l.shaded = false
	l.visibility_range_end = PORTEE
	return l


func _ecran_neuf(titre: String) -> void:
	_vue = SubViewport.new()
	_vue.size = Vector2i(640, 360)
	_vue.disable_3d = true
	_vue.render_target_update_mode = SubViewport.UPDATE_ONCE
	_ecran = Ecran.new()
	_ecran.accent = accent
	_ecran.pays = pays.slice(0, 1)
	_ecran.haut = titre
	_vue.add_child(_ecran)
	add_child(_vue)


## Une personne debout, 1,7 m : corps à six pans, tête, bonnet, bras articulés dans le shader.
static func personne() -> ArrayMesh:
	if _personne:
		return _personne
	var t := Tas.new()
	t.tour(Vector3(-0.09, 0, 0), [[0.0, 0.10, 0.13], [0.45, 0.085, 0.09], [0.85, 0.11, 0.12]], 5, 0.0, 1.0)
	t.tour(Vector3(0.09, 0, 0), [[0.0, 0.10, 0.13], [0.45, 0.085, 0.09], [0.85, 0.11, 0.12]], 5, 0.0, 1.0)
	t.tour(Vector3.ZERO, [[0.74, 0.22, 0.17], [1.05, 0.21, 0.16], [1.32, 0.24, 0.15], [1.45, 0.10, 0.09]], 7, 0.0, 0.0)
	t.tour(Vector3.ZERO, [[1.42, 0.06, 0.06], [1.50, 0.10, 0.11], [1.60, 0.115, 0.125]], 7, 0.0, 2.0)
	t.tour(Vector3.ZERO, [[1.58, 0.13, 0.14], [1.66, 0.125, 0.135], [1.74, 0.07, 0.075], [1.79, 0.03, 0.03]], 7, 0.0, 3.0)
	for k: float in [-1.0, 1.0]:
		var o := Vector3(k * 0.20, 0, 0)
		t.tour(o, [[0.84, 0.045, 0.05], [1.10, 0.055, 0.06], [1.40, 0.075, 0.08]], 5, k, 0.0)
		t.tour(o, [[0.74, 0.04, 0.05], [0.80, 0.055, 0.06], [0.86, 0.05, 0.05]], 5, k, 3.0)
	_personne = t.maillage()
	return _personne


static func toile() -> ArrayMesh:
	if _toile:
		return _toile
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		for j in 2:
			for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				var u := (Vector2(i, j) + q) / Vector2(8, 2)
				s.set_uv(u)
				s.set_normal(Vector3.BACK)
				s.add_vertex(Vector3(u.x * 1.55, -u.y * 1.16, 0))
	_toile = s.commit()
	return _toile


## Tous les drapeaux connus sur une seule planche, composée au premier stade.
static func planche() -> ImageTexture:
	if _planche:
		return _planche
	var im := Image.create_empty(PLANCHE.x * 128, PLANCHE.y * 96, false, Image.FORMAT_RGBA8)
	im.fill(Color.WHITE)
	var i := 0
	for c: String in Identites._lire().pays:
		var t := Drapeaux.texture(c)
		var f := t.get_image() if t else null
		if f == null or f.is_empty() or i >= PLANCHE.x * PLANCHE.y:
			continue
		f = f.duplicate()
		if f.is_compressed():
			f.decompress()
		f.convert(Image.FORMAT_RGBA8)
		f.resize(128, 96, Image.INTERPOLATE_LANCZOS)
		im.blit_rect(f, Rect2i(0, 0, 128, 96), Vector2i(i % PLANCHE.x * 128, i / PLANCHE.x * 96))
		_rangs[c] = Vector2i(i % PLANCHE.x, i / PLANCHE.x)
		i += 1
	im.generate_mipmaps()
	_planche = ImageTexture.create_from_image(im)
	return _planche


# ---------------------------------------------------------------- un bout du stade

class Bout:
	var s: Stade
	var c: Vector2
	var f: Vector2
	var r: Vector2
	var tas := Tas.new()
	var neige := Tas.new()
	var _gens: Array = []
	var _toiles: Array = []

	func _init(stade: Stade, centre: Vector2, sens: Vector2) -> void:
		s = stade
		c = centre
		f = sens
		r = Vector2(-f.y, f.x)

	## Point du plan à `x` mètres à droite et `d` mètres devant.
	func plan(x: float, d: float) -> Vector2:
		return c + r * x + f * d

	func lieu(x: float, d: float) -> Vector3:
		return s.sol(plan(x, d))

	func repere(o: Vector3) -> Transform3D:
		return Transform3D(Basis(Vector3(r.x, 0, r.y), Vector3.UP, Vector3(-f.x, 0, -f.y)), o)

	func personne(p: Vector3, vers: Vector2, h: RandomNumberGenerator) -> void:
		var k := h.randf_range(0.88, 1.1)
		if h.randf() < 0.12:
			k *= 0.72
		var a := atan2(-vers.x, -vers.y) + h.randf_range(-0.35, 0.35)
		_gens.append([Transform3D(Basis(Vector3.UP, a).scaled(Vector3(k * h.randf_range(0.95, 1.15), k, k)), p), Color(VESTES[h.randi() % VESTES.size()]), Color(h.randf(), h.randf(), h.randf(), h.randf())])

	func drapeau(p: Vector3, code: String, phase: float) -> void:
		Stade.planche()
		var q: Vector2i = Stade._rangs.get(code, Vector2i.ZERO)
		var d := (r * 0.8 - f * 0.3 + s.main.world.sky.wind_axis * 0.7).normalized()
		_toiles.append([Transform3D(Basis(Vector3(d.x, 0, d.y), Vector3.UP, Vector3(-d.y, 0, d.x)), p), Color(q.x, q.y, phase, 0)])

	func finir() -> void:
		tas.poser(s, Stade._matiere(), true)
		if not neige.v.is_empty():
			neige.poser(s, Stade._matiere(), false)
		_semer(_gens, Stade.personne(), s._public, true)
		if not _toiles.is_empty():
			var m := ShaderMaterial.new()
			m.shader = load("res://shaders/pavillon.gdshader")
			m.set_shader_parameter("planche", Stade.planche())
			m.set_shader_parameter("cases", Vector2(PLANCHE))
			_semer(_toiles, Stade.toile(), m, false)

	func _semer(liste: Array, maillage: Mesh, matiere: Material, couleur: bool) -> void:
		if liste.is_empty():
			return
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = couleur
		mm.use_custom_data = true
		mm.mesh = maillage
		mm.instance_count = liste.size()
		for i in liste.size():
			mm.set_instance_transform(i, liste[i][0])
			if couleur:
				mm.set_instance_color(i, liste[i][1])
			mm.set_instance_custom_data(i, liste[i][-1])
		var n := MultiMeshInstance3D.new()
		n.multimesh = mm
		n.material_override = matiere
		n.visibility_range_end = PORTEE
		n.extra_cull_margin = 2.0
		s.add_child(n)


# ---------------------------------------------------------------- un tas de formes en un seul maillage

class Tas:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var u := PackedVector2Array()
	var w := PackedVector2Array()

	func tri(a: Vector3, b: Vector3, d: Vector3, teinte: Color, uv := Vector2.ZERO, uv2 := Vector2.ZERO) -> void:
		var nn := (d - a).cross(b - a).normalized()
		for p: Vector3 in [a, b, d]:
			v.append(p)
			n.append(nn)
			c.append(teinte)
			u.append(uv)
			w.append(uv2)

	func face(a: Vector3, b: Vector3, d: Vector3, e: Vector3, teinte: Color) -> void:
		tri(a, b, d, teinte)
		tri(a, d, e, teinte)

	func coins(p: Array, teinte: Color) -> void:
		for q: Array in [[0, 1, 3, 2], [5, 4, 6, 7], [4, 0, 2, 6], [1, 5, 7, 3], [2, 3, 7, 6], [4, 5, 1, 0]]:
			face(p[q[0]], p[q[1]], p[q[2]], p[q[3]], teinte)

	func boite(x: Transform3D, t: Vector3, teinte: Color) -> void:
		var p := []
		for i in 8:
			p.append(x * (t * 0.5 * Vector3(1.0 if i & 1 else -1.0, 1.0 if i & 2 else -1.0, 1.0 if i & 4 else -1.0)))
		# ordre : bas/haut sur le bit 2, avant/arrière sur le bit 4
		coins(p, teinte)

	## Panneau debout entre deux points du sol : il suit la pente.
	func panneau(a: Vector3, b: Vector3, bas: float, haut: float, ep: float, teinte: Color) -> void:
		var t := (b - a).cross(Vector3.UP).normalized() * ep * 0.5
		var h := Vector3.UP
		coins([a - t + h * bas, b - t + h * bas, a - t + h * haut, b - t + h * haut, a + t + h * bas, b + t + h * bas, a + t + h * haut, b + t + h * haut], teinte)

	## Biais de couleur sur les deux faces d'un panneau.
	func motif(a: Vector3, b: Vector3, bas: float, haut: float, loin: float, teinte: Color) -> void:
		var t := (b - a).cross(Vector3.UP).normalized() * loin
		var h := Vector3.UP
		for k: float in [-1.0, 1.0]:
			var p := [a.lerp(b, 0.10) + h * bas, a.lerp(b, 0.42) + h * bas, a.lerp(b, 0.62) + h * haut, a.lerp(b, 0.30) + h * haut]
			var q := [a.lerp(b, 0.52) + h * bas, a.lerp(b, 0.62) + h * bas, a.lerp(b, 0.82) + h * haut, a.lerp(b, 0.72) + h * haut]
			for z: Array in [p, q]:
				if k > 0.0:
					z.reverse()
				face(z[0] + t * k, z[1] + t * k, z[2] + t * k, z[3] + t * k, teinte)

	func biais(x: Transform3D, large: float, haut: float, pente: float, teinte: Color) -> void:
		var p := [Vector3(-large * 0.5 - pente * 0.5, -haut * 0.5, 0), Vector3(large * 0.5 - pente * 0.5, -haut * 0.5, 0), Vector3(large * 0.5 + pente * 0.5, haut * 0.5, 0), Vector3(-large * 0.5 + pente * 0.5, haut * 0.5, 0)]
		face(x * p[0], x * p[1], x * p[2], x * p[3], teinte)
		face(x * p[3], x * p[2], x * p[1], x * p[0], teinte)

	func toit(x: Transform3D, cote: float, haut: float, teinte: Color) -> void:
		var k := cote * 0.5
		var s := Vector3(0, haut, 0)
		var p := [Vector3(-k, 0, -k), Vector3(k, 0, -k), Vector3(k, 0, k), Vector3(-k, 0, k)]
		for i in 4:
			tri(x * p[i], x * p[(i + 1) % 4], x * s, teinte.darkened(0.12 * (i % 2)))

	## Voile d'oriflamme : une goutte dressée, bande claire en bas.
	func voile(x: Transform3D, large: float, haut: float, teinte: Color, clair: Color) -> void:
		boite(x.translated_local(Vector3(0, haut * 0.5, 0)), Vector3(0.05, haut + 0.6, 0.05), clair)
		var avant := [0.0, 0.0]
		for i in 7:
			var t0 := i / 7.0
			var t1 := (i + 1) / 7.0
			var a := [large * (0.92 + 0.10 * t0) * (1.0 - pow(t0, 5.0)), 0.5 + t0 * (haut - 0.5)]
			var b := [large * (0.92 + 0.10 * t1) * (1.0 - pow(t1, 5.0)), 0.5 + t1 * (haut - 0.5)]
			var t := clair if i == 1 else teinte
			var p := [Vector3(0.03, a[1], 0), Vector3(a[0], a[1], 0.05), Vector3(b[0], b[1], 0.05), Vector3(0.03, b[1], 0)]
			face(x * p[0], x * p[1], x * p[2], x * p[3], t)
			face(x * p[3], x * p[2], x * p[1], x * p[0], t)
			avant = b

	## Forme tournée à `pans` côtés : anneaux [y, rayon x, rayon z] de bas en haut.
	func tour(o: Vector3, anneaux: Array, pans: int, bras: float, matiere: float) -> void:
		var pt := func(i: int, k: int) -> Vector3:
			var a := TAU * k / pans
			return o + Vector3(sin(a) * anneaux[i][1], anneaux[i][0], cos(a) * anneaux[i][2])
		var uv := Vector2(bras, 0)
		var uv2 := Vector2(matiere, 0)
		for i in anneaux.size() - 1:
			for k in pans:
				var a: Vector3 = pt.call(i, k)
				var b: Vector3 = pt.call(i, k + 1)
				var d: Vector3 = pt.call(i + 1, k + 1)
				var e: Vector3 = pt.call(i + 1, k)
				tri(a, d, b, Color.WHITE, uv, uv2)
				tri(a, e, d, Color.WHITE, uv, uv2)
		var fin := anneaux.size() - 1
		for k in pans:
			tri(pt.call(fin, k), o + Vector3(0, anneaux[fin][0], 0), pt.call(fin, k + 1), Color.WHITE, uv, uv2)

	## Trait peint sur la neige.
	func ruban(s: Stade, a: Vector2, b: Vector2, large: float, teinte: Color) -> void:
		var k := maxi(ceili(a.distance_to(b)), 1)
		var t := (b - a).orthogonal().normalized() * large * 0.5
		var h := Vector3(0, 0.05, 0)
		for i in k:
			var p := a.lerp(b, float(i) / k)
			var q := a.lerp(b, float(i + 1) / k)
			face(s.sol(p - t) + h, s.sol(q - t) + h, s.sol(q + t) + h, s.sol(p + t) + h, teinte)
			face(s.sol(p + t) + h, s.sol(q + t) + h, s.sol(q - t) + h, s.sol(p - t) + h, teinte)

	func maillage() -> ArrayMesh:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_TEX_UV] = u
		a[Mesh.ARRAY_TEX_UV2] = w
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		return m

	func poser(parent: Node3D, matiere: Material, ombre: bool) -> void:
		var x := MeshInstance3D.new()
		x.mesh = maillage()
		x.material_override = matiere
		x.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if ombre else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		x.visibility_range_end = PORTEE
		parent.add_child(x)


# ---------------------------------------------------------------- écran géant

class Ecran extends Control:
	var haut := ""
	var grand := ""
	var lignes: Array = []            ## textes, ou [code pays, texte, valeur]
	var accent := Color.WHITE
	var pays: Array = []

	func _init() -> void:
		size = Vector2(640, 360)

	func poser(h: String, g: String, l: Array) -> bool:
		if h == haut and g == grand and l == lignes:
			return false
		haut = h
		grand = g
		lignes = l
		queue_redraw()
		return true

	func _draw() -> void:
		draw_rect(Rect2(0, 0, 640, 360), Color("0c1838"))
		draw_colored_polygon(PackedVector2Array([Vector2(430, 0), Vector2(640, 0), Vector2(640, 360), Vector2(300, 360)]), Color("152a63"))
		draw_rect(Rect2(0, 0, 640, 62), accent)
		draw_colored_polygon(PackedVector2Array([Vector2(556, 0), Vector2(580, 0), Vector2(556, 62), Vector2(532, 62)]), Color.WHITE)
		var f := UiKit.font(700)
		_ecrire(haut, Vector2(20, 44), 500, 34, Color.WHITE)
		if not pays.is_empty():
			Drapeaux.peindre(self, pays[0], Vector2(586, 15), 32.0)
		var y := 118.0
		if grand != "":
			_ecrire(grand, Vector2(20, 176), 600, 112, Color.WHITE)
			y = 228.0
		var taille := 34 if lignes.size() < 6 else 28
		for l: Variant in lignes:
			if l is Array:
				Drapeaux.peindre(self, str(l[0]), Vector2(20, y - taille * 0.78), taille * 0.8)
				draw_string(f, Vector2(78, y), Langue.t(str(l[1])), HORIZONTAL_ALIGNMENT_LEFT, 360, taille, Color.WHITE)
				draw_string(f, Vector2(440, y), str(l[2]), HORIZONTAL_ALIGNMENT_RIGHT, 180, taille, Color("ffe08a"))
			else:
				_ecrire(str(l), Vector2(20, y), 600, taille + 6, Color("dfe8ff"))
			y += taille + 12

	## Traduit, puis réduit jusqu'à tenir dans la largeur.
	func _ecrire(s: String, ou: Vector2, large: float, taille: int, c: Color) -> void:
		s = Langue.t(Langue.lieu(s))
		var w := UiKit.font(700).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, taille).x
		draw_string(UiKit.font(700), ou, s, HORIZONTAL_ALIGNMENT_LEFT, -1, int(taille * minf(1.0, large / maxf(w, 1.0))), c)
