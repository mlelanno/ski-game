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
		_invite(w)
		_foule(w)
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
	var t: Pnj.Trace = longues[0]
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
	_verifie(haut - p.s.pos.y > 60.0, "il descend de %.0f m en 40 s, %.0f km/h au plus" % [haut - p.s.pos.y, vite * 3.6])
	_verifie(tours >= 8 and penche > 0.25, "%d virages, %.0f° d'inclinaison" % [tours, rad_to_deg(penche)])
	_verifie(dedans == 0 and dessous == 0, "%d pas dans un obstacle, %d sous la neige" % [dedans, dessous])
	f.congedie("essai")
	_verifie(f._invites.is_empty(), "congédié")


## Les skieurs des pistes : du monde, personne dans un mur ni sous la neige, et un coût tenu.
func _foule(w: World) -> void:
	var f: Foule = w.foule
	w.sky.hour = 10.5
	w.sky.apply()
	var o := w.spawn()
	var dedans := 0
	var dessous := 0
	var vus := 0
	var t0 := Time.get_ticks_usec()
	for i in 60 * 30:
		f.advance(1.0 / 60.0, o)
	var ms := (Time.get_ticks_usec() - t0) / 1800.0 / 1000.0
	for i in 60 * 20:
		f.advance(1.0 / 60.0, o)
		if i % 6 == 0:
			for p in f._pnjs:
				vus += 1
				dedans += int(f.obstacle(p.s.pos, 0.15) != Vector3.ZERO)
				dessous += int(p.s.pos.y < f.sol(p.s.pos.x, p.s.pos.z) - 0.25)
	_verifie(f._pnjs.size() > 15, "%d skieurs autour du départ" % f._pnjs.size())
	_verifie(dedans * 200 < vus and dessous * 200 < vus, "%d relevés : %d dans un obstacle, %d sous la neige" % [vus, dedans, dessous])
	_verifie(ms < 1.5, "foule : %.2f ms par image" % ms)