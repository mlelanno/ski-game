extends Node
## Animaux et météo réelle. godot --headless --path game res://tests/v31_faune_meteo.tscn -- <station>

## Vraie réponse d'Open-Meteo pour Zermatt, le 30/12/2026 à 15 h 45.
const REPONSE := '{"latitude":45.967503,"longitude":7.696399,"utc_offset_seconds":3600,"timezone":"Europe/Zurich","elevation":2965.0,"current":{"time":"2026-12-30T15:45","interval":900,"temperature_2m":-3.9,"cloud_cover":92,"cloud_cover_low":0,"snowfall":0.00,"snow_depth":0.91,"visibility":86900.00,"weather_code":3,"wind_speed_10m":9.07,"wind_direction_10m":212,"wind_gusts_10m":15.60}}'

class Faux extends Node:       ## tient la place de Main
	var world: World
	var skier := Skier.new()
	var hud := self
	var dits: Array[String] = []
	func toast(titre: String, texte: String, _c: Color, _essentiel := true) -> void:
		dits.append(titre + " | " + texte)

var ok := 0
var rates := 0


func check(vrai: bool, quoi: String) -> void:
	if vrai:
		ok += 1
	else:
		rates += 1
		print("  ÉCHEC : ", quoi)


func _ready() -> void:
	Save.persistent = false
	_regions()
	var main := Faux.new()
	add_child(main)
	main.world = World.build(OS.get_cmdline_user_args()[0])
	main.add_child(main.world)
	_betes(main)
	await _meteo(main)
	print("%d vérifications réussies, %d échecs" % [ok, rates])
	main.queue_free()
	await get_tree().process_frame
	get_tree().quit(1 if rates else 0)


func _regions() -> void:
	var lieux := {"jasna": [48.96, 19.59], "oukaimeden": [31.2, -7.86], "chamonix": [45.92, 6.87], "la_bresse": [48.0, 6.87], "kitzbuehel": [47.45, 12.39],
		"tourmalet": [42.9, 0.14], "are": [63.4, 13.08], "hemsedal": [60.86, 8.55], "glencoe": [56.63, -4.83], "sierra_nevada": [37.09, -3.4],
		"gudauri": [42.48, 44.48], "whistler": [50.11, -122.95], "tremblant": [46.21, -74.58], "aspen": [39.2, -106.9], "jackson": [43.59, -110.83],
		"valle_nevado": [-33.35, -70.25], "catedral": [-41.17, -71.45], "hakuba": [36.7, 137.83], "niseko": [42.85, 140.68], "yongpyong": [37.64, 128.68],
		"shymbulak": [43.13, 77.08], "cardrona": [-44.87, 168.95], "thredbo": [-36.5, 148.3], "afriski": [-28.82, 28.73], "markstein": [47.92, 7.03], "poiana": [45.58, 25.55]}
	for n: String in lieux:
		var e := Faune.especes({"lat": lieux[n][0], "lon": lieux[n][1]})
		check(e != Faune.REPLI, "%s a sa propre faune" % n)
	check(Faune.especes({}) == Faune.REPLI, "repli quand la région est inconnue")
	var noms := Modeles.noms()
	for r: Array in Faune.REGIONS + [[0, 0, 0, 0] + Faune.REPLI]:
		for k: String in r[4] + r[5]:
			check(Faune.NOMS.has(k) and StringName("ani_" + Faune.modele(k)) in noms, "nom et modèle de " + k)
			check(Faune.GARROT.has(Faune.modele(k)) == (k in r[4]), "%s : au sol ou en vol" % k)


func _betes(main: Faux) -> void:
	var w := main.world
	var f := w.props.faune
	var especes := {}
	var trop_pres := 0
	for b in f.betes:
		especes[b.kind] = int(especes.get(b.kind, 0)) + 1
		if b.has("home") and w.station.piste_distance(b.home.x, b.home.y) > -5.0:
			trop_pres += 1
	print("  %s : %s" % [w.station.id, especes])
	check(f.betes.size() > 5 and f.betes.size() < 45, "%d bêtes" % f.betes.size())
	check(trop_pres == 0, "%d bêtes près d'une piste" % trop_pres)
	check(w.station.doc.fauna_kinds == especes.keys(), "le carnet suit les espèces présentes")
	# Vie tranquille : la harde occupée ne dérive pas et ne patine pas.
	var h: Dictionary = f._hardes[0]
	var b: Dictionary = h.betes[0]
	var n: Node3D = b.node
	var loin := n.position + Vector3(150, 0, 0)
	var etats := {}
	for i in 60 * 90:
		w.props.faune.advance(1.0 / 60.0, loin, i / 60.0)
		etats[b.etat] = true
	check(etats.size() >= 3, "occupations variées : %s" % [etats.keys()])
	check(Vector2(n.position.x, n.position.z).distance_to(b.home) < 60.0, "reste dans son coin")
	# Sabot posé : même formule que le shader, il doit rester sur place dans le monde.
	b.etat = Faune.FUIT
	var ici := Vector2(n.position.x, n.position.z)
	for k in 24:   # une ligne droite sans arbre : on mesure l'allure, pas le contournement
		var cap := Vector2.from_angle(k * TAU / 24.0)
		b.but = ici + cap * 60.0
		if range(1, 60).all(func(m: int) -> bool: return w.props._praticable(ici + cap * m)):
			break
	b.attente = 60.0
	for i in 150:
		f._vivre(b, h, 1.0 / 60.0, loin)
	var avant := _sabot(b)
	var glisse := 0.0
	var pose := 0
	for i in 60:
		f._vivre(b, h, 1.0 / 60.0, loin)
		var apres := _sabot(b)
		if avant.z > 0.5 and apres.z > 0.5 and apres.w > avant.w:
			glisse = maxf(glisse, Vector2(apres.x - avant.x, apres.y - avant.y).length() * 60.0 / maxf(b.v, 0.1))
			pose += 1
		avant = apres
	check(pose > 5 and glisse < 0.12, "sabot posé : glisse de %.0f %% de la vitesse" % (glisse * 100.0))
	# Fuite : la motoneige inquiète de plus loin que le skieur.
	var d_ski := _depart(main, false)
	var d_moto := _depart(main, true)
	print("  fuite à %d m d'un skieur, à %d m d'une motoneige" % [d_ski, d_moto])
	check(d_moto > d_ski * 1.8 and d_ski > 5.0, "la motoneige fait fuir de plus loin")
	# Coût, réveillées : tout le monde à portée d'un joueur qui passe.
	var t0 := Time.get_ticks_usec()
	for i in 600:
		f.advance(1.0 / 60.0, n.position + Vector3(80, 0, i * 0.1), i / 60.0)
	var us := (Time.get_ticks_usec() - t0) / 600.0
	print("  coût : %.0f µs par image" % us)
	check(us < 400.0, "coût négligeable")


## Sabot arrière gauche dans le monde (x, z), 1 s'il est posé, part du pas.
func _sabot(b: Dictionary) -> Vector4:
	var n: Node3D = b.node
	var appui := lerpf(0.65, 0.30, b.allure)
	var a: float = lerpf(0.32, 0.46, b.allure) * b.taille * b.marche * b.echelle
	var u: float = b.pas
	var z := lerpf(-a, a, minf(u / appui, 1.0))
	return Vector4(n.position.x + sin(n.rotation.y) * z, n.position.z + cos(n.rotation.y) * z, 1.0 if u < appui else 0.0, u)


func _depart(main: Faux, moto: bool) -> float:
	var f := main.world.props.faune
	main.skier.engin = Motoneige.new() if moto else null
	var h: Dictionary = f._hardes[0]
	for b: Dictionary in h.betes:
		b.etat = Faune.BROUTE
		b.attente = 1e6
		b.v = 0.0
	var p: Vector3 = h.betes[0].node.position
	for i in 400:
		var d := 200.0 - i * 0.5
		f.advance(1.0 / 20.0, p + Vector3(d, 0, 0), i / 20.0)
		if h.betes[0].etat == Faune.FUIT:
			return d
	return 0.0


func _meteo(main: Faux) -> void:
	var r := MeteoReelle.lire(REPONSE)
	check(absf(r.degres + 3.9) < 0.01 and r.temps == SkyCycle.Weather.VOILE and absf(r.ligne[SkyCycle.WIND] - 9.07) < 0.01, "réponse enregistrée lue")
	check(r.cap.distance_to(Vector2(0.530, -0.848)) < 0.01, "vent du sud-sud-ouest : il souffle vers le nord-nord-est")
	var neige := MeteoReelle.lire(REPONSE.replace('"snowfall":0.00', '"snowfall":0.98').replace('"visibility":86900.00', '"visibility":null'))
	check(neige.temps == SkyCycle.Weather.NEIGE and absf(neige.chute - 3.92) < 0.01, "0,98 cm en 15 min = 3,9 cm/h ; visibilité absente tolérée")
	for abime: String in ["", "{", "[]", "null", "<html>erreur</html>", '{"error":true,"reason":"x"}', REPONSE.replace("-3.9", '"froid"'), REPONSE.replace("9.07", "-4"), REPONSE.left(300)]:
		check(MeteoReelle.lire(abime).is_empty(), "réponse abîmée refusée : " + abime.left(24))
	check(MeteoReelle.hors_saison(-44.9, 12) and not MeteoReelle.hors_saison(-44.9, 8) and not MeteoReelle.hors_saison(46.0, 12) and MeteoReelle.hors_saison(46.0, 7), "saisons des deux hémisphères")
	var w := main.world
	var sky := w.sky
	var climat := sky.climate
	var cap := sky.wind_axis
	var doc: Dictionary = w.station.doc
	var m := MeteoReelle.new(main)
	add_child(m)
	m.set_process(false)
	var lat: float = doc.lat
	doc.lat = 46.0
	m.appliquer(w, r, 12)
	var y := ((float(doc.alt_min) + float(doc.alt_max)) * 0.5 - float(doc.base_alt)) * float(doc.exaggeration)
	sky._now = PackedFloat32Array(sky.reel)
	check(absf(sky.temperature_at(y) + 3.9) < 0.05, "température du jeu à l'altitude du relevé : %.2f" % sky.temperature_at(y))
	check(absf(w.snow.loose - 0.3185) < 0.01, "neige au sol")
	var loose := w.snow.loose
	doc.lat = -45.0
	m.appliquer(w, neige, 12)
	check(sky.reel[SkyCycle.SNOW] == 0.0 and w.snow.loose == loose and sky.climate.temp == climat.temp and "fermée" in main.dits[-1], "sud en été : ciel et vent seulement, et c'est dit")
	doc.lat = lat
	m.rendre(sky)
	check(sky.reel.is_empty() and sky.climate == climat and sky.wind_axis == cap and sky.auto_weather, "retour au temps du jeu")
	# Réseau absent, puis un vrai appel.
	Save.settings.meteo_reelle = true
	Save.settings.heure_reelle = true
	m.adresse = "http://127.0.0.1:9/%.1f/%.1f/%d"
	main.dits.clear()
	await _attendre(m, func() -> bool: return not main.dits.is_empty())
	check(main.dits.size() == 1 and "indisponible" in main.dits[0] and sky.reel.is_empty(), "sans réseau : un petit message, météo du jeu gardée")
	m.adresse = MeteoReelle.ADRESSE
	m._refus = -1e9
	main.dits.clear()
	await _attendre(m, func() -> bool: return not sky.reel.is_empty())
	print("  vrai appel : ", main.dits, " ; ligne ", sky.reel, " ; heure %s" % sky.clock())
	check(sky.reel.size() == 8 and sky.speed == 0.0, "vrai appel appliqué, heure de la station")
	Save.settings.hors_connexion = true
	m.releves.clear()
	m._refus = -1e9
	m.suivre()
	m.suivre()
	check(m._demande == "" and m._http.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED and sky.reel.is_empty(), "hors connexion : aucune demande, météo du jeu")
	Save.settings.hors_connexion = false
	Save.settings.meteo_reelle = false
	m.suivre()
	check(sky.reel.is_empty() and sky.speed == Save.settings.day_speed, "réglage coupé : tout est rendu")
	m.queue_free()


func _attendre(m: MeteoReelle, fini: Callable) -> void:
	var t := Time.get_ticks_msec()
	while not fini.call() and Time.get_ticks_msec() - t < 15000:
		m.suivre()
		await get_tree().process_frame
