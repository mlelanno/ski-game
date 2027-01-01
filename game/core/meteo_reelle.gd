class_name MeteoReelle
extends Node
## Le temps qu'il fait vraiment à la station, par Open-Meteo.com (gratuit, sans clé, CC BY 4.0). Réglages
## « meteo_reelle » et « heure_reelle ». Sans réseau ou réponse abîmée : le temps du jeu continue.

const ADRESSE := "https://api.open-meteo.com/v1/forecast?latitude=%.4f&longitude=%.4f&elevation=%d&current=temperature_2m,cloud_cover,cloud_cover_low,snowfall,snow_depth,visibility,weather_code,wind_speed_10m,wind_direction_10m,wind_gusts_10m&wind_speed_unit=ms&timezone=auto"
const CREDIT := "Données météo : Open-Meteo.com (https://open-meteo.com/), CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/), converties pour le jeu"
const FRAICHEUR := 900.0         ## le service rafraîchit ses valeurs tous les quarts d'heure
const PATIENCE := 300.0          ## avant de redemander après un échec

var main: Node
var adresse := ADRESSE           ## remplacée par les tests
var vue := ""                    ## station regardée au menu, dont on veut le temps
var releves := {}                ## station -> relevé (`lire`), avec « recu »
var _http := HTTPRequest.new()
var _demande := ""               ## station attendue
var _refus := -1e9               ## heure du dernier échec
var _applique := ""              ## station dont le temps réel est en place
var _recu := 0.0
var _climat := {}                ## ce qu'il faudra rendre au jeu
var _cap := Vector2.RIGHT
var _heure := false
var _tic := 0.0


func _init(m: Node = null) -> void:
	main = m
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_http.timeout = 8.0
	_http.body_size_limit = 65536
	add_child(_http)
	_http.request_completed.connect(_reponse)


func _process(delta: float) -> void:
	_tic -= delta
	if _tic > 0.0:
		return
	_tic = 1.0
	suivre()


## Une fois par seconde : demander, appliquer ou rendre la main.
func suivre() -> void:
	var w: World = main.get("world") if main else null
	if vue != "" and not Save.settings.get("hors_connexion", false):
		_rafraichir(vue)
	if w == null:
		return
	if _applique != "" and w.station.id != _applique:   # l'ancien monde est parti avec son ciel
		_applique = ""
		_heure = false
	var coupe := bool(Save.settings.get("hors_connexion", false))
	if coupe and _demande != "":
		_http.cancel_request()
		_demande = ""
	if coupe or not Save.settings.get("meteo_reelle", false):
		if _applique != "":
			rendre(w.sky)
		return
	var id := w.station.id
	_rafraichir(id)
	var r: Dictionary = releves.get(id, {})
	if r.is_empty():
		return
	if _applique != id or _recu != float(r.recu):
		appliquer(w, r)
		_recu = r.recu
	w.sky.auto_weather = false
	w.sky.weather = r.temps
	_horloge(w.sky, r)


func _rafraichir(id: String) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var r: Dictionary = releves.get(id, {})
	if (r.is_empty() or t - float(r.recu) > FRAICHEUR) and _demande == "" and t - _refus > PATIENCE:
		_demander(id)


## Vrai quand la dernière demande a échoué il y a peu : inutile d'attendre une réponse.
func en_panne() -> bool:
	return _demande == "" and Time.get_ticks_msec() / 1000.0 - _refus < PATIENCE


func _demander(id: String) -> void:
	_demande = id
	var d := PlanData.brief(id)
	var f := PlanData.facts(id)
	var haut := int((float(d.get("alt_min", f.low)) + float(d.get("alt_max", f.top))) * 0.5)
	if _http.request(adresse % [float(d.lat), float(d.lon), haut]) != OK:
		_echec()


func _reponse(resultat: int, code: int, _entetes: PackedStringArray, corps: PackedByteArray) -> void:
	var id := _demande
	var r := lire(corps.get_string_from_utf8()) if resultat == HTTPRequest.RESULT_SUCCESS and code == 200 else {}
	if r.is_empty():
		_echec()
		return
	_demande = ""
	r.recu = Time.get_ticks_msec() / 1000.0
	releves[id] = r


func _echec() -> void:
	_demande = ""
	_refus = Time.get_ticks_msec() / 1000.0
	if _applique == "" and Save.settings.get("meteo_reelle", false):
		_dire("Météo réelle indisponible", "La météo du jeu continue.")


func _dire(titre: String, texte: String) -> void:
	var hud: Object = main.get("hud") if main else null
	if hud and hud.has_method("toast"):
		hud.call("toast", titre, texte, Color("4a7fb5"), false)


# ---------------------------------------------------------------- conversion

## Réponse du service -> relevé, vide si elle est abîmée. Une visibilité ou une neige absentes sont tolérées.
static func lire(texte: String) -> Dictionary:
	var j := JSON.new()
	if j.parse(texte) != OK or not j.data is Dictionary:
		return {}
	var c: Variant = (j.data as Dictionary).get("current")
	if not c is Dictionary:
		return {}
	for cle: String in ["temperature_2m", "cloud_cover", "wind_speed_10m", "wind_direction_10m"]:
		if not (c as Dictionary).get(cle) is float:
			return {}
	var d := {"degres": float(c.temperature_2m), "nuages": float(c.cloud_cover) / 100.0, "vent": float(c.wind_speed_10m)}
	if absf(d.degres) > 80.0 or d.nuages < 0.0 or d.nuages > 1.0 or d.vent < 0.0 or d.vent > 120.0:
		return {}
	var code := int(_nombre(c, "weather_code", 0.0))
	var chute := _nombre(c, "snowfall", 0.0) * 3600.0 / maxf(_nombre(c, "interval", 900.0), 60.0)   # cm par intervalle -> cm/h
	var vue := _nombre(c, "visibility", 600.0 if code in [45, 48] else 20000.0)
	var rafales := maxf(_nombre(c, "wind_gusts_10m", d.vent * 1.4), d.vent)
	d.vue = vue
	d.chute = clampf(chute, 0.0, 8.0)
	d.sol = _nombre(c, "snow_depth", -1.0)
	d.decalage = _nombre(j.data, "utc_offset_seconds", 0.0)
	var a := deg_to_rad(float(c.wind_direction_10m))      # direction d'où il vient, 0 = nord
	d.cap = Vector2(-sin(a), cos(a))
	var bas := _nombre(c, "cloud_cover_low", 0.0) / 100.0
	var brume := 0.000026 if vue >= 20000.0 else clampf(3.0 / maxf(vue, 1.0), 0.000026, 0.0085)
	if d.chute > 0.0:
		brume = maxf(brume, 0.0005 * d.chute)
	if code in [45, 48]:
		brume = maxf(brume, 0.004)
	var voile := clampf(0.12 * d.chute + (0.5 if code in [45, 48] else 0.0) + (0.15 * bas if vue < 5000.0 else 0.0), 0.0, 1.0)
	# même ordre que SkyCycle.WEATHER
	d.ligne = [clampf(d.nuages, 0.04, 1.0), d.chute, brume, clampf(d.vent, 0.3, 22.0), clampf((rafales - d.vent) / (d.vent + 5.0), 0.05, 0.9), 0.0, 0.0, voile]
	d.temps = SkyCycle.Weather.CLAIR
	if code in [45, 48] or vue < 1000.0 and d.chute <= 0.0:
		d.temps = SkyCycle.Weather.BROUILLARD
	elif d.chute > 3.0 and d.vent > 10.0:
		d.temps = SkyCycle.Weather.TEMPETE
	elif d.chute > 0.05:
		d.temps = SkyCycle.Weather.NEIGE
	elif d.vent > 11.0:
		d.temps = SkyCycle.Weather.VENT
	elif d.nuages > 0.5:
		d.temps = SkyCycle.Weather.VOILE
	return d


static func _nombre(d: Dictionary, cle: String, sinon: float) -> float:
	var v: Variant = d.get(cle)
	return float(v) if v is float and is_finite(v) else sinon


## Vrai quand la vraie station est fermée : été boréal au nord, été austral au sud.
static func hors_saison(lat: float, mois: int) -> bool:
	return mois < 6 or mois > 10 if lat < 0.0 else mois > 4 and mois < 11


func appliquer(w: World, r: Dictionary, mois := 0) -> void:
	var sky := w.sky
	if _applique == "":
		_climat = sky.climate
		_cap = sky.wind_axis
	_applique = w.station.id
	var doc: Dictionary = w.station.doc
	var ferme := hors_saison(float(doc.lat), mois if mois else int(Time.get_datetime_dict_from_system(true).month))
	var ligne: Array = (r.ligne as Array).duplicate()
	var climat := _climat.duplicate()
	if ferme:       # c'est l'été là-bas : la neige et le froid restent ceux du jeu
		ligne[SkyCycle.SNOW] = 0.0
	else:
		var y := ((float(doc.alt_min) + float(doc.alt_max)) * 0.5 - float(doc.base_alt)) * float(doc.exaggeration)
		var h := heure(r) if Save.settings.get("heure_reelle", false) else sky.hour
		climat.temp = r.degres + (y - sky._mid) / float(doc.exaggeration) * 0.0065 - 3.5 * sin((h - 9.0) / 24.0 * TAU)
		if r.sol >= 0.0:     # épaisseur totale -> part encore meuble ; jamais de station sans neige
			w.snow.loose = clampf(r.sol * 0.35, 0.08, 0.7)
	sky.climate = climat
	sky.wind_axis = r.cap
	sky.reel = ligne
	sky.auto_weather = false
	sky.weather = r.temps
	var ciel := Langue.t("nuages %d %%, vent %d km/h", [roundi(r.nuages * 100.0), roundi(r.vent * 3.6)])
	if ferme:
		_dire("Météo réelle : ciel et vent", Langue.t("Été là-bas : la neige reste celle du jeu, %s.", ciel))
	else:
		_dire("Météo réelle", Langue.t("%d °C, %s, %d cm de neige au sol.", [roundi(r.degres), ciel, roundi(r.sol * 100.0)]) if r.sol >= 0.0 else Langue.t("%d °C, %s.", [roundi(r.degres), ciel]))


## Heure de la station en ce moment, 0..24.
static func heure(r: Dictionary) -> float:
	return fposmod((Time.get_unix_time_from_system() + float(r.decalage)) / 3600.0, 24.0)


func _horloge(sky: SkyCycle, r: Dictionary) -> void:
	if Save.settings.get("heure_reelle", false):
		_heure = true
		sky.speed = 0.0
		sky.hour = heure(r)
	elif _heure:
		_heure = false
		sky.speed = Save.settings.day_speed


func rendre(sky: SkyCycle) -> void:
	_applique = ""
	sky.reel = []
	sky.climate = _climat
	sky.wind_axis = _cap
	sky.auto_weather = true
	if _heure:
		_heure = false
		sky.speed = Save.settings.day_speed
