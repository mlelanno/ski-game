class_name MiseAJour
extends Node
## Cherche une version plus récente dans les publications du dépôt public, la télécharge, vérifie son
## empreinte, puis passe la main à installer.ps1, qui remplace le jeu une fois fermé et le relance.

signal trouvee(version: String, notes: String, taille: int)
signal a_jour
signal prete                       ## téléchargée et vérifiée : appeler installer()
signal echec(message: String)

const FICHIER := "GrandDomaine-windows.zip"

static var adresse := "https://api.github.com/repos/mlelanno/grand-domaine/releases/latest"

var version := ""
var taille := 0
var _url := ""
var _empreinte := ""
var _zip := ""
var _http: HTTPRequest


static func actuelle() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0"))


## Compare « 3.10.0 » et « 3.9 » nombre par nombre.
static func plus_recente(a: String, b: String) -> bool:
	var x := a.trim_prefix("v").split(".")
	var y := b.trim_prefix("v").split(".")
	for i in maxi(x.size(), y.size()):
		var u := x[i].to_int() if i < x.size() else 0
		var v := y[i].to_int() if i < y.size() else 0
		if u != v:
			return u > v
	return false


## Le jeu lancé depuis l'éditeur, ou copié sans son installateur, ne se met pas à jour.
static func possible() -> bool:
	return OS.has_feature("windows") and not OS.has_feature("editor") and FileAccess.file_exists(_dossier().path_join("installer.ps1"))


static func _dossier() -> String:
	return OS.get_executable_path().get_base_dir()


func chercher() -> void:
	_fermer()
	if Save.settings.get("hors_connexion", false):
		echec.emit("Mode hors connexion : aucune recherche.")
		return
	_http = _requete(12.0)
	_http.request_completed.connect(_reponse)
	if _http.request(adresse, ["Accept: application/vnd.github+json", "User-Agent: GrandDomaine"]) != OK:
		echec.emit("Pas de connexion à Internet.")


func _reponse(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	_fermer()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		echec.emit("Mises à jour indisponibles pour le moment.")
		return
	var d: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not d is Dictionary:
		echec.emit("Réponse illisible.")
		return
	version = str(d.get("tag_name", "")).trim_prefix("v")
	if not plus_recente(version, actuelle()):
		a_jour.emit()
		return
	for f: Dictionary in d.get("assets", []):
		if f.get("name") == FICHIER:
			_url = str(f.get("browser_download_url", ""))
			taille = int(f.get("size", 0))
			_empreinte = str(f.get("digest", "")).trim_prefix("sha256:").to_lower()
	if _url == "" or _empreinte.length() != 64:
		echec.emit(Langue.t("La version %s n'est pas encore téléchargeable.", version))
		return
	trouvee.emit(version, str(d.get("body", "")), taille)


func telecharger() -> void:
	_fermer()
	if Save.settings.get("hors_connexion", false):
		echec.emit("Mode hors connexion : aucun téléchargement.")
		return
	_zip = _dossier().path_join("sauvegarde").path_join("maj.zip")
	DirAccess.make_dir_recursive_absolute(_zip.get_base_dir())
	_http = _requete(0.0)
	_http.download_file = _zip
	_http.download_chunk_size = 1 << 20
	_http.request_completed.connect(_recu)
	if _http.request(_url, ["User-Agent: GrandDomaine"]) != OK:
		echec.emit("Pas de connexion à Internet.")


## 0..1 pendant le téléchargement.
func avancement() -> float:
	return clampf(float(_http.get_downloaded_bytes()) / taille, 0.0, 1.0) if _http and taille > 0 else 0.0


func annuler() -> void:
	_fermer()
	if _zip != "":
		DirAccess.remove_absolute(_zip)


func _recu(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
	_fermer()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		annuler()
		echec.emit("Le téléchargement s'est interrompu.")
	elif FileAccess.get_sha256(_zip) != _empreinte:
		annuler()
		echec.emit("Le fichier reçu est abîmé. Réessaie.")
	else:
		prete.emit()


## Le jeu doit avoir enregistré la partie avant : il se ferme ici.
func installer() -> void:
	var script := _dossier().path_join("installer.ps1").replace("/", "\\")
	var ok := OS.create_process("powershell.exe", ["-NoProfile", "-WindowStyle", "Hidden", "-ExecutionPolicy", "Bypass",
		"-File", script, "-Zip", _zip.replace("/", "\\"), "-Attendre", str(OS.get_process_id())])
	if ok <= 0:
		echec.emit("Impossible de lancer l'installateur.")
		return
	get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)   # main.quit_game


func _requete(delai: float) -> HTTPRequest:
	var h := HTTPRequest.new()
	h.use_threads = true
	h.timeout = delai
	add_child(h)
	return h


func _fermer() -> void:
	if _http:
		_http.cancel_request()
		_http.queue_free()
		_http = null