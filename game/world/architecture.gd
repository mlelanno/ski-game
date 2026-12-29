class_name Architecture
extends RefCounted
## Compose un bâtiment réel (emprise, hauteur) avec les modules de sa station.
## Un bâtiment = volumes (blocs, ailes, pignons) ; un volume = murs, travées, balcons, toit, abords.

const ETAGE := 2.9
const COINS := [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
const COINS_ANGLE := [0.0, -PI / 2, PI, PI / 2]
## Pièces trop petites pour être vues à plus de 60 m.
const FINS := {&"zer_angle": 1, &"jac_angle": 1, &"nis_angle": 1, &"glacons_0": 1, &"glacons_1": 1, &"bois_0": 1, &"bois_1": 1,
	&"ratelier": 1, &"enseigne": 1, &"nis_escalier": 1, &"poi_angle": 1, &"tig_angle": 1, &"mar_angle": 1}
const PROFILS := {
	&"pignon": [[-0.5, 0.0], [0.0, 1.0], [0.5, 0.0]],
	&"croupe": [[-0.5, 0.0], [0.0, 1.0], [0.5, 0.0]],
	&"quatre_pans": [[-0.5, 0.0], [0.0, 1.0], [0.5, 0.0]],
	&"mansarde": [[-0.5, 0.0], [-0.36, 0.62], [0.0, 1.0], [0.36, 0.62], [0.5, 0.0]],
	&"mono": [[-0.5, 0.0], [0.5, 1.0]],
	&"papillon": [[-0.5, 1.0], [0.12, 0.0], [0.5, 0.72]],
	&"plat": [[-0.5, 0.0], [0.5, 0.0]],
}

## Réglages par station. fen : façade ; petite : pignons et arrières ; baie : derrière un balcon ;
## bois : motif des murs de bois ; deb : débord du toit ; bas_pierre, tout_bois : proportions.
const STYLES := {
	"zermatt": {"fen": [&"zer_fen_a", &"zer_fen_a", &"zer_fen_b"], "petite": [&"zer_fen_c"], "baie": [&"zer_baie"], "porte": &"zer_porte",
		"balcon": [&"zer_balcon", &"zer_balcon", &"zer_balcon_b"], "joue": &"zer_joue", "angle": &"zer_angle", "angle_bas": &"tig_angle",
		"bois": 1, "pente": [0.38, 0.5], "deb": 1.35, "toits": [&"pignon"], "couv": ["lauze"], "chem": [&"chem_pierre", &"chem_enduit"],
		"lucarne": &"lucarne_rampante", "bas_pierre": 0.35, "tout_bois": 0.25, "enduit": 0.25},
	"tignes_val_disere": {"fen": [&"tig_fen_c", &"tig_fen_a", &"tig_fen_b"], "petite": [&"tig_fen_a", &"tig_fen_b"], "baie": [&"zer_baie"], "porte": &"zer_porte",
		"balcon": [&"tig_balcon_1", &"tig_balcon_0", &"zer_balcon"], "joue": &"zer_joue", "angle": &"", "angle_bas": &"tig_angle",
		"bois": 2, "pente": [0.34, 0.46], "deb": 1.2, "toits": [&"pignon", &"pignon", &"pignon", &"mono"], "couv": ["lauze"], "chem": [&"chem_pierre", &"chem_tole"],
		"lucarne": &"lucarne_rampante", "bas_pierre": 0.65, "tout_bois": 0.0, "enduit": 0.3},
	"jackson_hole": {"fen": [&"jac_fen_a", &"jac_fen_b", &"jac_fen_c"], "petite": [&"jac_fen_c"], "baie": [&"jac_baie"], "porte": &"jac_porte",
		"balcon": [&"jac_balcon"], "joue": &"jac_joue", "angle": &"jac_angle", "angle_bas": &"tig_angle",
		"bois": 1, "pente": [0.5, 0.72], "deb": 1.0, "toits": [&"pignon"], "couv": ["lauze", "tole"], "chem": [&"chem_pierre"],
		"lucarne": &"lucarne_bois", "bas_pierre": 0.9, "tout_bois": 0.45, "enduit": 0.12},
	"poiana_brasov": {"fen": [&"poi_fen_a", &"poi_fen_b", &"poi_fen_c"], "petite": [&"poi_fen_c"], "baie": [&"poi_fen_b", &"poi_baie"], "porte": &"poi_porte",
		"balcon": [&"poi_balcon", &"poi_balcon_b"], "joue": &"poi_joue", "angle": &"", "angle_bas": &"poi_angle",
		"bois": 2, "pente": [0.8, 1.05], "deb": 0.8, "toits": [&"pignon", &"croupe", &"croupe", &"quatre_pans"], "couv": ["tole", "lauze"], "chem": [&"chem_enduit"],
		"lucarne": &"lucarne_bois", "bas_pierre": 0.6, "tout_bois": 0.1, "enduit": 0.35},
	"niseko": {"fen": [&"nis_fen_a", &"nis_fen_b", &"nis_fen_c", &"nis_fen_c"], "petite": [&"nis_fen_c", &"nis_fen_b"], "baie": [&"nis_baie"], "porte": &"nis_porte",
		"balcon": [&"nis_balcon", &"nis_balcon_b"], "joue": &"nis_joue", "angle": &"nis_angle", "angle_bas": &"",
		"bois": 2, "pente": [0.42, 0.7], "deb": 0.3, "toits": [&"pignon", &"mansarde", &"mansarde", &"pignon", &"mono", &"plat"], "couv": ["tole", "epais"], "chem": [&"chem_tole"],
		"lucarne": &"lucarne_tole", "bas_pierre": 0.0, "tout_bois": 0.35, "enduit": 0.3},
	"markstein": {"fen": [&"mar_fen_a", &"mar_fen_a", &"mar_fen_c"], "petite": [&"mar_fen_b"], "baie": [&"mar_fen_c"], "porte": &"mar_porte",
		"balcon": [&"mar_balcon"], "joue": &"mar_joue", "angle": &"", "angle_bas": &"mar_angle",
		"bois": 2, "pente": [0.55, 0.75], "deb": 0.9, "toits": [&"croupe", &"pignon", &"croupe"], "couv": ["lauze"], "chem": [&"chem_chapeau"],
		"lucarne": &"lucarne_rampante", "bas_pierre": 0.5, "tout_bois": 0.0, "enduit": 0.0},
}

var data: StationData
var style: Dictionary
var id := ""
var fumees: Array[Vector4] = []   ## x, y, z, graine ; rempli avec les silhouettes


func _init(station: StationData) -> void:
	data = station
	id = station.id
	style = STYLES.get(id, STYLES["tignes_val_disere"])


## Deux gammes de huit : murs (0-3 bois, 4-6 enduits, 7 pierre) puis 0-3 volets, 4-7 toits.
static func gammes(station: String) -> Array:
	var vieux := Palette.WOOD_OLD
	var neuf := Palette.WOOD_NEW
	var papier := Palette.PAPER
	var vert := Palette.SPRUCE.lerp(Palette.SPRUCE_LIT, 0.5)
	var rouge := Palette.VERMILION.lerp(vieux, 0.35)
	var bleu := Palette.SNOW_DEEP
	var acier := Palette.STEEL
	match station:
		"zermatt":
			return [[vieux.darkened(0.42), vieux.darkened(0.18), vieux.lerp(neuf, 0.28), vieux.lerp(Palette.INK, 0.35),
				papier, papier.lerp(Palette.YELLOW, 0.14), papier.lerp(neuf, 0.16), Palette.STONE],
				[rouge, vert, papier.darkened(0.08), rouge.darkened(0.25), acier.darkened(0.4), acier, vieux, acier.darkened(0.2)]]
		"jackson_hole":
			return [[neuf.lerp(Palette.YELLOW, 0.16), neuf.lerp(vieux, 0.35), vieux.lerp(neuf, 0.2), Palette.STONE.lerp(neuf, 0.45),
				papier.lerp(neuf, 0.32), Palette.SPRUCE.lerp(Palette.STONE, 0.45), rouge.lerp(vieux, 0.35), Palette.STONE.lerp(neuf, 0.15)],
				[Palette.SPRUCE, rouge.darkened(0.2), vieux, acier.darkened(0.4), Palette.SPRUCE.darkened(0.1), rouge.lerp(vieux, 0.6), acier.darkened(0.35), vieux.darkened(0.2)]]
		"poiana_brasov":
			return [[vieux.lerp(neuf, 0.5), neuf.lerp(vieux, 0.25), vieux, neuf.lerp(Palette.YELLOW, 0.1),
				papier, papier.lerp(Palette.YELLOW, 0.26), papier.lerp(Palette.VERMILION, 0.16), Palette.STONE.lightened(0.15)],
				[vert, vieux.lerp(neuf, 0.4), rouge, papier, rouge.lerp(vieux, 0.25), Palette.VERMILION.lerp(vieux, 0.2), rouge.lerp(vieux, 0.6), vert.darkened(0.25)]]
		"niseko":
			var cedre := neuf.lerp(Palette.STONE, 0.6)
			return [[cedre, cedre.darkened(0.35), Palette.INK.lerp(Palette.STONE, 0.3), neuf.lerp(Palette.STONE, 0.25),
				papier.darkened(0.05), papier.lerp(Palette.YELLOW, 0.13), papier.lerp(bleu, 0.22), Palette.STONE],
				[acier, bleu, vieux, papier, Palette.VERMILION.lerp(vieux, 0.12), bleu.lerp(acier, 0.15), vert, acier.lerp(Palette.INK, 0.5)]]
		"markstein":
			var gres := Palette.VERMILION.lerp(papier, 0.6)
			return [[vieux.lerp(neuf, 0.25), vieux, vieux.lerp(Palette.STONE, 0.35), vieux.lerp(neuf, 0.5),
				papier, papier.lerp(Palette.YELLOW, 0.22), papier.lerp(gres, 0.4), Palette.STONE.lerp(neuf, 0.12)],
				[vert, rouge, bleu.lerp(acier, 0.4), vieux.lerp(neuf, 0.4), vieux, rouge, acier, vieux]]
	return [[vieux.lerp(neuf, 0.4), vieux.lerp(neuf, 0.12), neuf.lerp(vieux, 0.2), vieux.darkened(0.15),
		papier, papier.lerp(neuf, 0.14), papier.darkened(0.08), Palette.STONE.lerp(neuf, 0.1)],
		[vieux.lerp(neuf, 0.3), rouge, vert, Palette.VERMILION, acier.darkened(0.3), acier.lerp(neuf, 0.35), acier, acier.lerp(Palette.INK, 0.45)]]


# --- découpe en volumes -------------------------------------------------------

## Fiche d'un bâtiment, la même pour l'aspect proche et pour la silhouette.
func fiche(b: Array) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = hash(Vector2i(roundi(float(b[0]) * 10.0), roundi(float(b[1]) * 10.0)))
	var l := float(b[2])
	var w := float(b[3])
	var usage := int(b[6]) if b.size() > 6 else 0
	var base := Basis(Vector3.UP, -float(b[4]))
	var bas := 1e9
	var haut := -1e9
	for i in 9:
		var c := base * Vector3((i % 3 - 1) * 0.5 * l, 0, (i / 3 - 1) * 0.5 * w)
		var h := data.height_at(float(b[0]) + c.x, float(b[1]) + c.z)
		bas = minf(bas, h)
		haut = maxf(haut, h)
	var sol := minf(haut + 0.22, bas + 1.9)
	var f := {"xf": Transform3D(base, Vector3(b[0], sol, b[1])), "centre": Vector2(b[0], b[1]), "bas": bas - sol - 1.6, "haut": haut - sol,
		"r": r, "graine": r.randf() * 97.0, "volumes": []}
	var n := clampi(roundi((float(b[5]) - 1.0) / ETAGE), 1, 13)
	f.mur_haut = [r.randi_range(0, 3), int(style.bois)]
	f.mur_bas = [7, 3] if r.randf() < float(style.bas_pierre) else [r.randi_range(4, 6), 0]
	if r.randf() < float(style.tout_bois):
		f.mur_bas = f.mur_haut
	f.volet = r.randi_range(0, 3)
	f.couverture = r.randi_range(4, 7)
	for cle: String in ["fen", "petite", "balcon", "couv", "baie"]:
		f[cle] = style[cle][r.randi() % style[cle].size()]
	f.pente = r.randf_range(style.pente[0], style.pente[1])
	f.petit = l * w < 46.0 or usage == 3
	f.grand = maxf(l, w) > 30.0 or l * w > 420.0
	f.clocher = usage == 4
	if r.randf() < float(style.enduit):
		f.mur_haut = [r.randi_range(4, 6), 0]
	if id == "niseko":  # maisons d'une seule matière
		if r.randf() < 0.6 and not f.grand:
			f.mur_bas = f.mur_haut
	elif id == "markstein":
		f.mur_haut = f.mur_bas
	var genre: StringName = style.toits[r.randi() % style.toits.size()]
	if usage == 5 and minf(l, w) > 18.0:
		genre = &"plat"
	if f.petit:
		f.mur_haut = [r.randi_range(0, 3), int(style.bois)]
		f.mur_bas = f.mur_haut
		_volume(f, Vector3.ZERO, 0.0 if l >= w else PI / 2, maxf(l, w), minf(l, w), 1 if n < 3 else 2, &"pignon")
	elif f.grand and id == "tignes_val_disere":
		_barre(f, l, w, n)
	elif f.grand:
		_hotel(f, l, w, n, genre)
	else:
		_chalet(f, l, w, n, genre)
	return f


## `clos` : faces accolées à un autre volume (0 avant, 1 droite, 2 arrière, 3 gauche).
func _volume(f: Dictionary, o: Vector3, angle: float, l: float, w: float, n: int, genre: StringName, clos := [], barre := false) -> void:
	f.volumes.append({"o": o if barre else Basis(Vector3.UP, angle) * o, "angle": angle, "l": l, "w": w, "n": n, "genre": genre, "clos": clos, "barre": barre})


func _chalet(f: Dictionary, l: float, w: float, n: int, genre: StringName) -> void:
	var r: RandomNumberGenerator = f.r
	var long := l >= w
	if maxf(l, w) / minf(l, w) < 1.3 and r.randf() < 0.45:
		long = not long
	var a := 0.0 if long else PI / 2
	var gl := l if long else w
	var gw := w if long else l
	if gw > 17.0:  # deux nefs accolées
		_volume(f, Vector3(0, 0, -gw * 0.25), a, gl, gw * 0.5, n, genre, [0])
		_volume(f, Vector3(-gl * 0.04, 0, gw * 0.25), a, gl * 0.92, gw * 0.5, maxi(n - r.randi_range(0, 1), 1), genre, [2])
	elif gl > 13.0 and gl / gw > 1.25 and r.randf() < 0.6:  # corps principal et aile plus basse
		var k := r.randf_range(0.58, 0.7)
		var s := 1.0 if r.randf() < 0.5 else -1.0
		_volume(f, Vector3(-s * gl * (1.0 - k) * 0.5, 0, 0), a, gl * k, gw, n, genre)
		_volume(f, Vector3(s * gl * k * 0.5, 0, -gw * 0.07), a, gl * (1.0 - k), gw * 0.84, maxi(n - 1, 1), genre, [3 if s > 0.0 else 1])
	else:
		_volume(f, Vector3.ZERO, a, gl, gw, n, genre)


## Hôtel : long corps à deux pans et pignons transversaux.
func _hotel(f: Dictionary, l: float, w: float, n: int, genre: StringName) -> void:
	var r: RandomNumberGenerator = f.r
	var a := 0.0 if l >= w else PI / 2
	var gl := maxf(l, w)
	var gw := minf(l, w)
	f.pente = minf(f.pente, 0.8)
	if genre == &"mono" or genre == &"mansarde":
		genre = &"pignon"
	if genre == &"plat" or gw > 34.0:
		_volume(f, Vector3.ZERO, a, gl, gw, n, &"plat")
		return
	var nefs := maxi(ceili(gw / 17.0), 1)
	for i in nefs:
		var clos := []
		if i > 0:
			clos.append(2)
		if i < nefs - 1:
			clos.append(0)
		_volume(f, Vector3(0, 0, (float(i) + 0.5) / nefs * gw - gw * 0.5), a, gl * (1.0 if i % 2 == 0 else 0.94), gw / nefs, n, genre, clos)
	var travers := clampi(int(gl / 22.0), 1, 4)
	for i in travers:
		var x := (float(i) + 0.5) / travers * gl - gl * 0.5 + r.randf_range(-1.0, 1.0)
		var o := Basis(Vector3.UP, -PI / 2) * Vector3(x, 0, 0)
		_volume(f, o, a + PI / 2, gw + 1.8, clampf(gw * 0.7, 7.0, 12.0), n, &"pignon" if genre == &"quatre_pans" else genre)


## Grand ensemble savoyard : tranches en gradins, chacune sous son pan de toit.
func _barre(f: Dictionary, l: float, w: float, n: int) -> void:
	var r: RandomNumberGenerator = f.r
	var a := 0.0 if l >= w else PI / 2
	var gl := maxf(l, w)
	var gw := minf(l, w)
	f.mur_haut = [r.randi_range(4, 6), 0]
	f.mur_bas = [7, 3]
	var k := r.randi() % 3
	f.loggia = [&"tig_loggia_0", &"tig_loggia_1", &"tig_loggia_2"][k]
	f.balcon = [[&"tig_balcon_0", &"tig_balcon_3"], [&"tig_balcon_1", &"tig_balcon_0"], [&"tig_balcon_2", &"tig_balcon_1"]][k][r.randi() % 2]
	f.fen = &"tig_fen_a" if r.randf() < 0.5 else &"tig_fen_b"
	if gw > 30.0:
		_volume(f, Vector3.ZERO, a, gl, gw, n, &"plat", [], true)
		return
	var blocs := clampi(roundi(gl / 15.0), 1, 9)
	var genres := [&"mono", &"papillon", &"mono", &"pignon"] if n > 3 else [&"pignon", &"mono"]
	var sommet := r.randi_range(0, blocs - 1)
	for i in blocs:
		var clos := []
		if i > 0:
			clos.append(3)
		if i < blocs - 1:
			clos.append(1)
		var pair := i % 2 == 0
		var o := Basis(Vector3.UP, a) * Vector3((float(i) + 0.5) / blocs * gl - gl * 0.5, 0, 0.0 if pair else -gw * 0.05)
		_volume(f, o, a, gl / blocs, gw * (1.0 if pair else 0.9), maxi(n - (absi(i - sommet) if n > 3 else 0), maxi(n - 4, 1)),
			genres[r.randi() % genres.size()], clos, true)


# --- pose -----------------------------------------------------------------------

static func hauteur(genre: StringName, z: float) -> float:
	var p: Array = PROFILS[genre]
	for i in p.size() - 1:
		if z <= p[i + 1][0]:
			return lerpf(p[i][1], p[i + 1][1], (z - p[i][0]) / (p[i + 1][0] - p[i][0]))
	return p[-1][1]


func _pente(f: Dictionary, genre: StringName) -> float:
	match genre:
		&"mono": return minf(f.pente, 0.24)
		&"mansarde": return 1.15
		&"papillon": return 0.22
	return f.pente


## Pose un bâtiment. `detail` : 2 tous les modules, 1 modules allégés, 0 silhouette aux fenêtres peintes.
func construire(lot: Modeles.Lot, b: Array, detail: int) -> void:
	var f := fiche(b)
	var proche := detail > 0
	f.fin = detail == 2
	if f.petit and id == "zermatt":
		_raccard(lot, f, proche)
		return
	for i in f.volumes.size():
		_monter(lot, f, f.volumes[i], i, proche)
	if f.clocher:
		_pose(lot, f, &"clocher", (f.xf as Transform3D) * Transform3D(Basis(), Vector3(-float(b[2]) * 0.5 - 1.0, 0, 0)), Modeles.teintes(4, 0))


func _pose(lot: Modeles.Lot, f: Dictionary, nom: StringName, xf: Transform3D, t := 0.0) -> void:
	if not f.fin:
		if FINS.has(nom):
			return
		var leger := StringName(nom + "_m")
		if Modeles.mesh(leger):
			nom = leger
	lot.pose(nom, xf, f.centre, fposmod(f.graine + xf.origin.x * 3.7 + xf.origin.y * 5.3 + xf.origin.z * 2.9, 97.0), t)


static func _bloc(x: float, y: float, z: float, o: Vector3) -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3(x, y, z)), o)


func _monter(lot: Modeles.Lot, f: Dictionary, v: Dictionary, rang: int, proche: bool) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash([f.graine, rang])
	var l: float = v.l
	var w: float = v.w
	var n: int = v.n
	var genre: StringName = v.genre
	var barre: bool = v.barre
	var xf: Transform3D = f.xf * Transform3D(Basis(Vector3.UP, v.angle), v.o)
	var mb: Array = f.mur_bas
	var mh: Array = f.mur_haut
	var tb := Modeles.teintes(mb[0], f.volet, mb[1])
	var th := Modeles.teintes(mh[0], f.volet, mh[1], not proche and not f.petit and n > 1)
	var mur := &"corps" if proche else &"corps_loin"
	var bas: float = f.bas
	_pose(lot, f, &"socle_beton" if id == "niseko" else &"socle", xf * _bloc(l, 0.35 - bas, w, Vector3(0, bas, 0)))
	# rez-de-chaussée d'une matière, étages d'une autre, en léger surplomb
	var bois_des := 1 if barre or (n > 1 and mb != mh) else 0
	var h := n * ETAGE
	var h_bas := bois_des * ETAGE
	if bois_des > 0:
		_pose(lot, f, mur, xf * _bloc(l, h_bas, w, Vector3.ZERO), tb)
	var saillie := 0.24 if bois_des > 0 and not barre else 0.0
	var lm := l + saillie
	var wm := w + saillie
	if n > bois_des:
		_pose(lot, f, mur, xf * _bloc(lm, h - h_bas, wm, Vector3(0, h_bas, 0)), th)
	# --- toit
	var deb: float = 0.45 if barre else (0.35 if genre == &"mansarde" else float(style.deb))
	var pente := _pente(f, genre)
	var wt := wm + deb * 2.0
	var lt := lm + (deb if v.clos.is_empty() or not barre else 0.2) * 2.0
	var rise: float = wt * pente * {&"mono": 1.0, &"papillon": 0.62, &"plat": 0.0}.get(genre, 0.5)
	var bord := hauteur(genre, -0.5 + deb / wt) if genre != &"papillon" else 0.0
	var y0 := h - bord * rise + 0.2
	var t_toit := Modeles.teintes(0, f.couverture)
	var k_toit := wm / wt
	if genre == &"plat":
		_pose(lot, f, &"terrasson", xf * _bloc(lm, 1, wm, Vector3(0, h, 0)), t_toit)
	else:
		_pose(lot, f, StringName("toit_%s_%s" % [genre, f.couv if proche else "loin"]), xf * _bloc(lt, rise, wt, Vector3(0, y0, 0)), t_toit)
		var tp := th if mh[1] != 0 or barre else Modeles.teintes(int(f.graine) % 4, f.volet, 2)
		if id == "markstein":
			tp = Modeles.teintes(int(f.graine) % 4, f.volet, 2)
		for s: float in [-1.0, 1.0]:
			_pose(lot, f, StringName("pointe_%s" % genre), xf * _bloc(1, rise * k_toit, wm, Vector3(s * lm * 0.5, h, 0)), tp)
		if genre == &"papillon":
			_pose(lot, f, mur, xf * _bloc(l, rise * k_toit, 0.3, Vector3(0, h, 0.15 - w * 0.5)), th)
		if genre == &"papillon" or genre == &"mono":
			_pose(lot, f, mur, xf * _bloc(l, rise * k_toit * (1.0 if genre == &"mono" else 0.72), 0.3, Vector3(0, h, w * 0.5 - 0.15)), th)
	# --- cheminées et édicules
	var foyers := 1 if not f.grand else 1 + int(l / 18.0)
	if f.petit or (rang > 0 and r.randf() < 0.5):
		foyers = 0
	for i in foyers:
		var zc := r.randf_range(0.1, 0.2) * (1.0 if r.randf() < 0.5 else -1.0)
		var pc := Vector3(((i + 0.5) / foyers - 0.5) * l * 0.7 + l * 0.12, y0 + rise * hauteur(genre, zc) + 0.5, zc * wt)
		var cx := xf * Transform3D(Basis(Vector3.UP, 0.0 if r.randf() < 0.5 else PI / 2), pc)
		var nom: StringName = &"technique" if genre == &"plat" and i % 2 == 0 else style.chem[r.randi() % style.chem.size()]
		_pose(lot, f, nom, cx, tb if mb[0] > 3 and mb[1] == 0 else Modeles.teintes(4, f.volet))
		var fume := r.randf() < 0.45 and nom != &"technique"
		if not proche and fume:
			fumees.append(Vector4(cx.origin.x, cx.origin.y + 1.9, cx.origin.z, r.randf()))
	if not proche:
		return
	for k in 4:
		if not k in v.clos:
			var tour := Basis(Vector3.UP, k * PI / 2)
			var face := xf * Transform3D(tour, tour * Vector3(0, 0, (w if k % 2 == 0 else l) * 0.5))
			_facade(lot, f, v, face, k, l if k % 2 == 0 else w, bois_des, saillie * 0.5, tb, th, deb, r)
	# --- lucarnes
	if genre in [&"pignon", &"croupe", &"mansarde"] and not barre and not f.petit and w > 7.0 and l > 8.0 and r.randf() < (0.7 if pente > 0.6 else 0.25):
		var nb := clampi(int(l / 6.5), 1, 6)
		for s: float in [-1.0, 1.0]:
			for i in nb:
				var z := 0.40 if genre == &"mansarde" else 0.27
				var y := y0 + rise * hauteur(genre, z)
				_pose(lot, f, style.lucarne, xf * Transform3D(Basis(Vector3.UP, 0.0 if s > 0.0 else PI), Vector3(((i + 0.5) / nb - 0.5) * l * 0.86, y + 0.1, s * z * wt)), t_toit)
	# --- angles
	for c in 4:
		var s: Vector2 = COINS[c]
		if (1 if s.x > 0 else 3) in v.clos or (0 if s.y > 0 else 2) in v.clos:
			continue
		for e in n:
			var m: Array = mh if e >= bois_des else mb
			var nom: StringName = style.angle if m[0] < 4 else (style.angle_bas if e < bois_des or not barre else &"")
			if nom != &"":
				var d := saillie * 0.5 if e >= bois_des else 0.0
				_pose(lot, f, nom, xf * Transform3D(Basis(Vector3.UP, COINS_ANGLE[c]), Vector3(s.x * (l * 0.5 + d), e * ETAGE, s.y * (w * 0.5 + d))))


func _facade(lot: Modeles.Lot, f: Dictionary, v: Dictionary, face: Transform3D, k: int, large: float, bois_des: int, saillie: float, tb: float, th: float, deb: float, r: RandomNumberGenerator) -> void:
	var n: int = v.n
	var genre: StringName = v.genre
	var barre: bool = v.barre
	var pignon := k % 2 == 1
	var travees := maxi(roundi(large / 3.1), 1)
	var lt := large / travees
	var devant := face * Vector3(0, 0, 1.5)
	var dehors := data.height_at(devant.x, devant.z) - face.origin.y
	# la belle façade regarde l'aval ; l'entrée est là où le sol affleure
	var belle: bool = barre and k == 0 or not barre and not f.petit and (dehors < f.haut - 0.6 or k == int(f.graine) % 2)
	var affleure := dehors > -0.9 and dehors < 0.6
	var entree := -1
	if affleure and (k == int(f.graine) % 4 or pignon or f.grand):
		entree = travees / 2 if f.grand else r.randi() % travees
	for e in n:
		var haut_ := e >= bois_des
		var t := th if haut_ else tb
		var rangee: bool = belle and e > 0
		var b0 := 0
		var b1 := travees - 1
		if rangee and travees > 3 and not pignon:
			b0 = r.randi_range(0, 1)
			b1 -= r.randi_range(0, 1)
		for i in travees:
			var fixe := face * Transform3D(Basis(), Vector3((i + 0.5) * lt - large * 0.5, e * ETAGE, saillie if haut_ else 0.0))
			var pos := fixe * Transform3D(Basis.from_scale(Vector3(lt, 1, 1)), Vector3.ZERO)
			if e == 0:
				var g := fixe * Vector3(0, 0, 0.6)
				g.y = data.height_at(g.x, g.z)
				if i == entree:
					_pose(lot, f, &"hall" if f.grand and (barre or r.randf() < 0.5) else style.porte, fixe, t)
					if r.randf() < 0.4 and i + 1 < travees:
						_pose(lot, f, &"ratelier", Transform3D(fixe.basis, g + fixe.basis.x * lt + fixe.basis.z * 0.3))
					continue
				var ga := fixe * Vector3(-lt * 0.5, 0, 0.6)
				var gb := fixe * Vector3(lt * 0.5, 0, 0.6)
				var pied := Vector3(lt * 1.02, 0, 0) * fixe.basis.inverse()
				pied.y = data.height_at(gb.x, gb.z) - data.height_at(ga.x, ga.z)
				_pose(lot, f, StringName("congere_%d" % (r.randi() % 3)), Transform3D(Basis(pied, Vector3.UP, fixe.basis.z), Vector3(fixe.origin.x, g.y, fixe.origin.z)))
				if g.y > face.origin.y + 0.8 and i != entree:
					continue
				if f.grand and belle and affleure and r.randf() < 0.55:
					_pose(lot, f, &"vitrine", fixe, Modeles.teintes(0, r.randi_range(0, 3)))
					continue
				if not f.grand and not belle and absf(g.y - face.origin.y) < 0.9 and r.randf() < 0.18:
					_pose(lot, f, &"nis_escalier" if id == "niseko" else StringName("bois_%d" % (r.randi() % 2)), Transform3D(fixe.basis, Vector3(fixe.origin.x, g.y, fixe.origin.z)))
					continue
				if id == "markstein" and i == 0 and not pignon and not f.grand and affleure:
					_pose(lot, f, &"mar_grange", fixe, t)
					continue
			if barre and k == 0 and e > 0:
				_pose(lot, f, f.loggia, pos, t)
				_pose(lot, f, f.balcon, pos, t)
				continue
			if barre and e == n - 1 and n > 3:
				_pose(lot, f, &"tig_couronne", pos, Modeles.teintes(4, f.couverture))
				continue
			if rangee and i >= b0 and i <= b1:
				_pose(lot, f, f.balcon, pos, t)
				if i == b0:
					_pose(lot, f, style.joue, fixe.translated_local(Vector3(-lt * 0.5, 0, 0)))
				if i == b1:
					_pose(lot, f, style.joue, fixe.translated_local(Vector3(lt * 0.5, 0, 0)))
				if (i + e) % 2 == 0 or f.grand:
					_pose(lot, f, f.baie, fixe, t)
					continue
			if (not belle and r.randf() < 0.18) or (f.petit and i != travees / 2):
				continue
			_pose(lot, f, f.fen if belle or not pignon and not f.petit else f.petite, fixe, t)
	var egout := n * ETAGE - deb * _pente(f, genre) - 0.02
	if not pignon and not barre and genre in [&"pignon", &"croupe", &"quatre_pans"]:
		for i in travees:
			if r.randf() < 0.45:
				_pose(lot, f, StringName("glacons_%d" % (i % 2)), face * _bloc(lt, 1, 1, Vector3((i + 0.5) * lt - large * 0.5, egout, deb + saillie)))
	if pignon and genre in [&"pignon", &"croupe", &"mansarde"]:
		var rise := large * 0.5 * _pente(f, genre)
		if rise > 2.5 and not f.petit:
			_pose(lot, f, f.petite, face * _bloc(0.95, 0.95, 1, Vector3(0, n * ETAGE - 0.25, saillie)), th)
		if id == "jackson_hole" and genre == &"pignon":
			_pose(lot, f, &"jac_ferme", face * Transform3D(Basis(Vector3(0, 0, 1), Vector3(0, rise, 0), Vector3(-large, 0, 0)), Vector3(0, n * ETAGE, saillie)))
	if entree >= 0 and f.grand:
		_pose(lot, f, &"enseigne", face * Transform3D(Basis(), Vector3(large * 0.32, 2.7, saillie)), Modeles.teintes(0, r.randi_range(0, 3)))


## Raccard ou mazot : grenier de madriers perché sur ses pierres plates.
func _raccard(lot: Modeles.Lot, f: Dictionary, proche: bool) -> void:
	var v: Dictionary = f.volumes[0]
	var l := maxf(v.l * 0.86, 2.8)
	var w := maxf(v.w * 0.86, 2.6)
	var xf: Transform3D = f.xf * Transform3D(Basis(Vector3.UP, v.angle), Vector3.ZERO)
	var th := Modeles.teintes([0, 1, 3][int(f.graine) % 3], f.volet, 1)
	var h: float = ETAGE * 0.92 * v.n
	var bas: float = f.bas
	var pente: float = f.pente
	_pose(lot, f, &"socle", xf * _bloc(l, 0.1 - bas, w, Vector3(0, bas, 0)))
	if proche:
		_pose(lot, f, &"zer_pilotis", xf * _bloc(l, 1, w, Vector3(0, 0.1, 0)), th)
	_pose(lot, f, &"corps" if proche else &"corps_loin", xf * _bloc(l, h, w, Vector3(0, 1.45, 0)), th)
	var wt := w + 1.7
	var rise := wt * 0.5 * pente
	_pose(lot, f, &"toit_pignon_lauze" if proche else &"toit_pignon_loin", xf * _bloc(l + 1.7, rise, wt, Vector3(0, 1.65 + h - 0.85 * pente, 0)))
	for s: float in [-1.0, 1.0]:
		_pose(lot, f, &"pointe_pignon", xf * _bloc(1, rise * w / wt, w, Vector3(s * l * 0.5, 1.45 + h, 0)), th)
	if not proche:
		return
	_pose(lot, f, &"zer_raccard_porte", xf * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(l * 0.5, 1.45, 0)), th)
	if int(f.graine * 7.0) % 2 == 0:
		_pose(lot, f, &"zer_fen_c", xf * Transform3D(Basis(), Vector3(0, 1.45, w * 0.5)), th)
	for c in 4:
		var s: Vector2 = COINS[c]
		for e: int in v.n:
			_pose(lot, f, &"zer_angle", xf * Transform3D(Basis(Vector3.UP, COINS_ANGLE[c]).scaled(Vector3(1, 0.92, 1)), Vector3(s.x * l * 0.5, 1.45 + e * ETAGE * 0.92, s.y * w * 0.5)))
