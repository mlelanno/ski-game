class_name Drapeaux
## Drapeaux 4:3 de flag-icons (MIT, voir docs/CREDITS_V3.md), chargés à la demande.

const DOSSIER := "res://assets/drapeaux/%s.png"
## Stations dont la fiche donne un État plus large que le pays où elles se trouvent.
const PRECIS := {"glencoe": ["gb-sct", "gb"]}

static var _pris := {}


## Par code (« jp », « gb-sct ») ou par nom français (« Japon ») ; null si inconnu.
static func texture(pays: String) -> Texture2D:
	var c := pays if Identites._lire().pays.has(pays) else code(pays)
	if not _pris.has(c):
		_pris[c] = load(DOSSIER % c) if c != "" and ResourceLoader.exists(DOSSIER % c) else null
	return _pris[c]


static func code(nom: String) -> String:
	var tout: Dictionary = Identites._lire().pays
	for c: String in tout:
		if tout[c][0] == nom.strip_edges():
			return c
	return ""


## « Suisse / Italie » -> ["ch", "it"].
static func codes(country: String) -> Array[String]:
	var out: Array[String] = []
	for n in country.split("/"):
		var c := code(n)
		if c != "":
			out.append(c)
	return out


## Drapeaux d'une station, le plus précis d'abord.
static func station(id: String, country: String) -> Array[String]:
	var out: Array[String] = []
	out.assign(PRECIS.get(id, codes(country)))
	return out


## Dessine un drapeau de hauteur `h` avec un filet, et renvoie sa largeur.
static func peindre(c: CanvasItem, pays: String, at: Vector2, h: float) -> float:
	var t := texture(pays)
	if t == null:
		return 0.0
	var r := Rect2(at, Vector2(h * 4.0 / 3.0, h))
	c.draw_texture_rect(t, r, false)
	c.draw_rect(r, Color(UiKit.INK, 0.35), false, 1.0)
	return r.size.x


## Le même en nœud, pour une boîte.
static func image(pays: String, h := 24.0) -> TextureRect:
	var n := TextureRect.new()
	n.texture = texture(pays)
	n.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	n.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	n.custom_minimum_size = Vector2(h * 4.0 / 3.0, h)
	n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return n
