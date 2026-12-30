extends Node
## Vie de la station : godot --headless --path game res://tests/v3_vie.tscn -- [station,…]
## Les invités descendent, sans jamais entrer dans un mur ni passer sous la neige.

var _fautes := 0


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	Save.persistent = false
	seed(5)
	for id: String in (a[0].split(",") if a.size() > 0 else PackedStringArray(["tignes_val_disere", "niseko"])):
		var w := World.build(id)
		add_child(w)
		if a.size() > 1:
			_temps(w)
			get_tree().quit()
			return
		_invite(w)
		_foule(w)
		_pas(w)
		_routes(w)
		_nuit(w)
		remove_child(w)
		w.free()
	print("V3 VIE : %s" % ("OK" if _fautes == 0 else "%d fautes" % _fautes))
	get_tree().quit(mini(_fautes, 1))


func _verifie(vrai: bool, quoi: String) -> void:
	print(("  ok     " if vrai else "  FAUTE  ") + quoi)
	_fautes += int(not vrai)


func _invite(w: World) -> void:
	var f: Foule = w.foule
	var longues := f.traces.filter(func(e: Pnj.Trace) -> bool: return e.niveau in ["rouge", "noire"] and e.reste(0) > 700.0)
	var raides := longues.filter(func(e: Pnj.Trace) -> bool:     # un départ qui descend : certaines pistes montent d'abord
		return w.station.ground(e.pts[0].x, e.pts[0].y).y - w.station.ground(e.pts[35].x, e.pts[35].y).y > 55.0)
	var t: Pnj.Trace = (raides if not raides.is_empty() else longues)[0]
	var d := t.sens(0)
	var n := f.invite("essai", {"niveau": 0.95, "style": "freestyle", "tenue": SkierModel.OUTFITS[1].choix},
		w.station.ground(t.pts[0].x, t.pts[0].y), Vector3(d.x, 0, d.y))
	_verifie(n != null, "%s : invité sur %s" % [w.station.id, t.nom])
	var p: Pnj = f._invites["essai"]
	var haut := p.s.pos.y
	var dedans := 0
	var dessous := 0
	var tours := 0
	var cote := 0.0
	var penche := 0.0
	var vite := 0.0
	for i in 60 * 40:
		f.advance(1.0 / 60.0, Vector3(1e5, 0, 1e5))
		dedans += int(f.obstacle(p.s.pos, 0.2) != Vector3.ZERO)
		dessous += int(p.s.pos.y < f.sol(p.s.pos.x, p.s.pos.z) - 0.05)
		vite = maxf(vite, p.v)
		penche = maxf(penche, absf(p.s.lean))
		if absf(p.s.turn) > 0.15 and signf(p.s.turn) != cote:
			cote = signf(p.s.turn)
			tours += 1
	_verifie(haut - p.s.pos.y > 40.0, "il descend de %.0f m en 40 s, %.0f km/h au plus" % [haut - p.s.pos.y, vite * 3.6])
	_verifie(tours >= 8 and penche > 0.25, "%d virages, %.0f° d'inclinaison" % [tours, rad_to_deg(penche)])
	_verifie(dedans == 0 and dessous == 0, "%d pas dans un obstacle, %d sous la neige" % [dedans, dessous])
	f.congedie("essai")
	_verifie(f._invites.is_empty(), "congédié")


## Les gens de la station : allures par niveau, nombre par lieu, personne dans un mur ni sous la neige, coût tenu.
func _foule(w: World) -> void:
	var f: Foule = w.foule
	w.sky.hour = 10.5
	w.sky.apply()
	var allures := [[], [], []]
	for lieu: String in ["piste", "noire", "village", "remontee"]:
		var o := _lieu(w, lieu)
		var dedans := 0
		var dessous := 0
		var releves := 0
		var saut := 0.0                 # à moins de 90 m
		var loin := 0.0                 # au-delà, où l'on calcule moins souvent
		var murs := {}
		f.advance(1.0 / 60.0, o)
		for i in 60 * 20:
			w.lifts.advance(1.0 / 60.0, o)
			f.advance(1.0 / 60.0, o)
		var t0 := Time.get_ticks_usec()
		for i in 60 * 15:
			f.advance(1.0 / 60.0, o)
		var ms := (Time.get_ticks_usec() - t0) / 900.0 / 1000.0
		var places := {}
		for i in 60 * 20:
			w.lifts.advance(1.0 / 60.0, o)
			f.advance(1.0 / 60.0, o)
			for p in f._pnjs + f.files.gens:
				if places.has(p):
					var bond: float = (p.s.pos + p.s.vel * p.retard + Vector3(0, p.elan(), 0)).distance_to(places[p])
					if p.s.pos.distance_to(o) < 90.0:
						saut = maxf(saut, bond)
					else:
						loin = maxf(loin, bond)
				places[p] = p.s.pos + p.s.vel * p.retard + Vector3(0, p.elan(), 0)
			if i % 6 > 0:
				continue
			for p in f._pnjs + f.pietons.gens:
				releves += 1
				if f.obstacle(p.s.pos, 0.15) != Vector3.ZERO:
					var h := w.solids.touch(p.s.pos, 0.15, 1.8)
					var quoi := h.solid.label if h else "Un arbre"
					if quoi != "Quelqu'un":          # le corps des gens eux-mêmes, près du joueur
						dedans += 1
						murs[quoi] = murs.get(quoi, 0) + 1
				dessous += int(p.s.pos.y < f.sol(p.s.pos.x, p.s.pos.z) - 0.25)
				if not p is Pieton and p.v > 1.5 and not p.trace.chemin and p.suivi == null:
					(allures[0 if p.niveau < 0.25 else (1 if p.niveau < 0.7 else 2)] as Array).append(p.v * 3.6)
		var tous := f._tous()
		var proches := tous.filter(func(p: Pnj) -> bool: return p.s.pos.distance_to(o) < 150.0).size()
		var devant := 0
		for a in 8:                      # moyenne des regards tout autour
			var vue := Transform3D(Basis(Vector3.UP, a * TAU / 8.0), o + Vector3(0, 3, 0)).affine_inverse()
			devant += tous.filter(func(p: Pnj) -> bool:
				var l := vue * p.s.pos
				return l.z < 0.0 and absf(l.x) < -l.z * 1.1).size()
		print("  %s %s : %d personnes (%d skieurs, %d remontées, %d piétons), %d à moins de 150 m, %.1f dans le champ, %.2f ms" % [w.station.id, lieu,
			tous.size(), f._pnjs.size(), f.files.gens.size(), f.pietons.gens.size(), proches, devant / 8.0, ms])
		_verifie(tous.size() <= Foule.PLAFOND, "%s : plafond tenu" % lieu)
		_verifie(dedans * 200 <= releves and dessous * 200 <= releves, "%d relevés : %d dans un obstacle %s, %d sous la neige" % [releves, dedans, murs if dedans else "", dessous])
		_verifie(ms < 2.0 and saut < 0.9 and loin < 1.5, "%.2f ms par image, plus grand déplacement par image : %.2f m de près, %.2f m au-delà de 90 m" % [ms, saut, loin])
	for i in 3:
		var l: Array = allures[i]
		l.sort()
		if l.size() > 20:
			print("  %s : %.0f à %.0f km/h, médiane %.0f" % [["débutants", "moyens", "experts"][i], l[l.size() / 10], l[l.size() * 9 / 10], l[l.size() / 2]])


func _lieu(w: World, quoi: String) -> Vector3:
	var f: Foule = w.foule
	if quoi == "village":
		var mieux := 0
		var ou := Vector2.ZERO
		for l in f.pietons._lignes:
			for k in range(0, l.size(), 20):
				var n := f.pietons._autour(l[k], 60.0).size()
				if n > mieux:
					mieux = n
					ou = l[k]
		return w.station.ground(ou.x, ou.y)
	if quoi == "remontee":
		for l: Lift in w.lifts._loops:
			if l.kind == "telesiege":
				var q := f.files._ouvrir(l)
				if q.places.size() > 5:
					return l.bottom - q.sens * 20.0
	for t in f.traces:
		if t.reste(0) > 700.0 and (t.niveau == "noire") == (quoi == "noire") and t.niveau in ["bleue", "rouge", "noire"]:
			return w.station.ground(t.pts[20].x, t.pts[20].y)
	return w.spawn()


## Un piéton marche tout droit puis tourne : ses pieds posés ne bougent pas.
func _pas(w: World) -> void:
	var f: Foule = w.foule
	var o := _lieu(w, "village")
	for i in 120:
		f.advance(1.0 / 60.0, o)
	var pire := 0.0
	var poses := 0
	var vite := 0.0
	var avant := {}
	for i in 60 * 20:
		f.advance(1.0 / 60.0, o)
		for p in f.pietons.gens:
			vite = maxf(vite, p.v)
			for pied in p.s.gait.feet:
				if pied.at == Vector3.ZERO:       # il vient d'arriver, pas encore posé
					continue
				if pied.down and avant.has(pied):
					pire = maxf(pire, Vector2(pied.at.x - avant[pied].x, pied.at.z - avant[pied].z).length())
				if pied.down and not avant.has(pied):
					poses += 1
				if pied.down:
					avant[pied] = pied.at
				else:
					avant.erase(pied)
	_verifie(poses > 20 and pire < 0.01, "%d pas, un pied posé bouge de %.1f mm au plus, %.1f m/s au plus" % [poses, pire * 1000.0, vite])


## Où part le temps : -- <station> temps
func _temps(w: World) -> void:
	var f: Foule = w.foule
	w.sky.hour = 10.5
	for lieu: String in ["village", "remontee"]:
		var o := _lieu(w, lieu)
		for i in 600:
			w.lifts.advance(1.0 / 60.0, o)
			f.advance(1.0 / 60.0, o)
		var t := [0, 0, 0, 0, 0]
		for i in 600:
			var a := Time.get_ticks_usec()
			f.files.advance(1.0 / 60.0)
			var b := Time.get_ticks_usec()
			for p in f._pnjs:
				p.avancer(1.0 / 60.0, o)
			var c := Time.get_ticks_usec()
			for p in f.pietons.gens:
				p.avancer(1.0 / 60.0, o)
			var d := Time.get_ticks_usec()
			var n := 0
			for p in f._tous():
				if p.model:
					p.montrer(1.0 / 60.0)
					n += 1
			var e := Time.get_ticks_usec()
			t[0] += b - a
			t[1] += c - b
			t[2] += d - c
			t[3] += e - d
			t[4] = n
		print("  %s, µs par image : files %d, %d skieurs %d, %d piétons %d, %d poses %d" % [lieu, t[0] / 600, f._pnjs.size(), t[1] / 600, f.pietons.gens.size(), t[2] / 600, t[4], t[3] / 600])


## Routes : les voitures restent sur la chaussée, hors des murs, et s'arrêtent devant un piéton.
func _routes(w: World) -> void:
	var t := w.trafic
	w.sky.hour = 11.0
	w.sky.apply()
	var dans := 0
	for x in t.garees:
		dans += int(w.station.piste_distance(x.origin.x, x.origin.z) > 0.0)
	_verifie(dans == 0, "%d voitures garées, %d sur une piste" % [t.garees.size(), dans])
	var o := _lieu(w, "village")
	var vues := {}
	var dedans := 0
	var ecart := 0.0
	var releves := 0
	var murs := {}
	var vite := 0.0
	var us := 0
	for i in 60 * 60:
		w.foule.advance(1.0 / 60.0, o)
		var t0 := Time.get_ticks_usec()
		t.advance(1.0 / 60.0, o)
		us += Time.get_ticks_usec() - t0 if i > 60 else 0
		if i % 10 > 0:
			continue
		for s in t._corps:                       # sans leur propre corps
			w.solids.retire(s)
		t._corps.clear()
		for a in t.voitures:
			vues[a] = true
			releves += 1
			vite = maxf(vite, a.v * 3.6)
			var ici := t._voie(a.t, a.sens, a.s)
			ecart = maxf(ecart, absf((a.p - ici[0]).cross(ici[1])))      # de côté
			for k: float in [-0.35, 0.35]:
				var h := w.solids.touch(a.xf * Vector3(0, 0.3, k * float(Trafic.COTES[String(a.nom)][0])), 0.6, 1.2)
				if h and h.solid.label != "Quelqu'un":
					dedans += 1
					murs[h.solid.label] = murs.get(h.solid.label, 0) + 1
	_verifie(vues.size() > 0 and vite > (5.0 if w.station.id == "zermatt" else 8.0), "%d voitures passées près du village, %.0f km/h au plus, %.3f ms" % [vues.size(), vite, us / 3540.0 / 1000.0])
	_verifie(dedans * 100 <= releves and ecart < 2.5, "%d relevés : %d dans un obstacle %s, %.1f m de sa voie au plus" % [releves, dedans, murs if dedans else "", ecart])
	# quelqu'un se tient sur la voie, 30 m devant
	var prets: Array = []
	for i in 60 * 60:
		prets = t.voitures.filter(func(x: Trafic.Voiture) -> bool: return x.v > minf(3.0, x.t.v * 0.5) and x.t.long - x.s > 32.0)
		if not prets.is_empty():
			break
		t.advance(1.0 / 60.0, o)
	_verifie(not prets.is_empty(), "une voiture lancée pour l'essai de freinage")
	for a: Trafic.Voiture in prets:
		var q: Vector2 = t._devant(a, 30.0)[0]
		t.voitures = [a] as Array[Trafic.Voiture]
		var p := w.station.ground(q.x, q.y)
		var pres := 99.0
		var v0 := a.v * 3.6
		for i in 60 * 12:
			t._joueur = p
			t._conduire(a, 1.0 / 60.0)
			pres = minf(pres, a.p.distance_to(q) - float(Trafic.COTES[String(a.nom)][0]) * 0.5)
		_verifie(a.v < 0.1 and pres > 1.0, "de %.0f à 0 km/h devant un piéton, à %.1f m de lui" % [v0, pres])
		break


## Nuit : les lampes proches s'allument, s'éteignent le jour ; la frontale suit l'interrupteur.
func _nuit(w: World) -> void:
	var e := w.eclairage
	var allumees := func() -> int: return e._lampes.filter(func(l: Light3D) -> bool: return l.visible).size()
	var o := _lieu(w, "village")
	for h: float in [19.0, 12.0]:
		w.sky.hour = h
		w.sky.apply()
		for i in 60:
			e.advance(0.1, o, w.sky)
		var n: int = allumees.call()
		_verifie((n > 0) == (h > 18.0), "%d h : %d lampes allumées près du village, sur %d" % [h, n, e.sources])
	var dessus := e.masts.filter(func(x: Transform3D) -> bool: return w.station.piste_distance(x.origin.x, x.origin.z) > 0.0).size()
	var eclairees := w.foule.traces.filter(func(x: Pnj.Trace) -> bool: return x.eclairee).size()
	_verifie(dessus == 0, "%d mâts, %d sur la piste, %d pistes éclairées, ski du soir %s" % [e.masts.size(), dessus, eclairees, e.ski])
