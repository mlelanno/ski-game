class_name WorldMap
extends Control
## Carte du monde peinte (outils/monde.py) : une épingle par station, à sa vraie place.
## Molette, glissé, touches de déplacement, stick droit et gâchettes ; les stations proches se regroupent.

signal looked(id: String)             ## station regardée, vide : aucune
signal picked(id: String)

const DIR := "res://data/monde/"
const NEAR := 46.0                    ## deux épingles plus proches que ça, en pixels, se regroupent
const PIN := 13.0
const MAX_ZOOM := 360.0 * 280.0       ## pixels pour un tour du monde
const GROSSIT := 1.7                  ## un fond n'est jamais agrandi davantage : au-delà il devient flou
const TILES := 8                      ## fonds détaillés gardés en mémoire vidéo
const REGIONS := ["Monde", "Alpes", "Europe", "Amérique du Nord", "Amérique du Sud", "Asie", "Afrique", "Océanie"]
const ALPS := Rect2(5.0, 43.6, 11.5, 4.7)    ## degrés : ouest, sud, étendue
const SEA := Color("9db3e2")

var free := Rect2()                   ## part de l'écran laissée libre par les panneaux
var hover := ""                       ## station regardée
var current := ""                     ## station chargée
var region := "Monde"

var _spots: Array[Dictionary] = []    ## {id, at, name}
var _center := Vector2(0.5, 0.4)      ## unités : 1 = un tour du monde, en Mercator
var _zoom := 1000.0
var _top := 0.0                       ## Mercator du bord haut
var _tall := 0.66
var _map := {}
var _world: Texture2D
var _tiles: Array[Dictionary] = []    ## {file, box, from, fine, tex, used} : `fine` = pixels du fond pour un tour du monde
var _loader: Thread
var _wanted := -2                     ## -1 = le monde, sinon le numéro du massif
var _fly := {}
var _drag := false
var _moved := 0.0
var _groups: Array[Dictionary] = []   ## {at, ids}
var _over := -1                       ## groupe sous la souris
var _names: Array[Dictionary] = []
var _views := {}                      ## aperçus peints des stations
var _sheet := Control.new()
var _ink := Control.new()
var _dirty := true
var _fresh := true                    ## premier cadrage pas encore fait


static func continent(b: Dictionary) -> String:
	if b.get("continent", "") != "":
		return b.continent
	var lon := float(b.get("lon", 0.0))
	var lat := float(b.get("lat", 0.0))
	if lon < -25.0:
		return "Amérique du Nord" if lat > 12.0 else "Amérique du Sud"
	if lat < 0.0 and lon > 100.0:
		return "Océanie"
	if lat < 36.0 and lon < 45.0 and not (lon > 34.0 and lat > 30.0):
		return "Afrique"
	return "Europe" if lon < 45.0 and lat > 36.0 and not (lon > 27.0 and lat < 41.5) else "Asie"


static func _merc(lat: float) -> float:
	return log(tan(PI / 4.0 + deg_to_rad(lat) * 0.5))


func _unit(lon: float, lat: float) -> Vector2:
	return Vector2((lon + 180.0) / 360.0, (_top - _merc(lat)) / TAU)


func _box(b: Array) -> Rect2:
	var a := _unit(b[0], b[3])
	return Rect2(a, _unit(b[2], b[1]) - a)


func _init() -> void:
	theme = UiKit.theme()
	clip_contents = true
	_map = PlanData._read_json(DIR + "carte.json")
	var frame: Array = _map.monde.cadre
	_top = _merc(frame[3])
	_tall = (_top - _merc(frame[1])) / TAU
	for kind: String in ["regions", "massifs"]:      # les plus fins se peignent par-dessus
		for m: Dictionary in _map[kind]:
			var box := _box(m.cadre)
			_tiles.append({"file": m.fichier, "box": box, "from": 360.0 * (12.0 if kind == "regions" else 44.0),
				"fine": float(m.large) / box.size.x, "tex": null, "used": 0})
	for kind: String in ["massifs", "pays"]:
		for n: Array in _map.noms[kind]:
			_names.append({"text": n[0] if kind == "massifs" else (n[0] as String).to_upper(), "at": _unit(n[1], n[2]),
				"from": 1.6 + float(n[3]) * 0.55 if kind == "massifs" else float(n[3]) + 0.2, "range": kind == "massifs", "wide": 0.0})
	for id in PlanData.ids():
		var b := PlanData.brief(id)
		_spots.append({"id": id, "at": _unit(b.lon, b.lat), "name": b.short_name})
	for c: Control in [_sheet, _ink]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(UiKit.full(c))
	_sheet.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sheet.draw.connect(_paint_sheet)
	_ink.draw.connect(_paint_ink)
	_ask(-1)


func _exit_tree() -> void:
	if _loader:
		_loader.wait_to_finish()
		_loader = null


func refresh() -> void:
	_dirty = true


## Régions qui ont au moins une station, dans l'ordre des boutons.
func regions() -> Array[String]:
	var out: Array[String] = []
	for r: String in REGIONS:
		if r == "Monde" or _of(r).size() >= (3 if r == "Alpes" else 1):
			out.append(r)
	return out


func _of(r: String) -> Array[Dictionary]:
	return _spots.filter(func(s: Dictionary) -> bool:
		var b := PlanData.brief(s.id)
		if r == "Alpes":
			return ALPS.has_point(Vector2(b.lon, b.lat))
		return r == "Monde" or continent(b) == r)


# ---------------------------------------------------------------- images

func _ask(what: int) -> void:
	if _loader == null:
		_wanted = what
		_loader = Thread.new()
		_loader.start(_read.bind(DIR + (_map.monde.fichier if what < 0 else _tiles[what].file)))


static func _read(path: String) -> Image:
	var im := Image.new()
	im.load_webp_from_buffer(FileAccess.get_file_as_bytes(path))
	im.generate_mipmaps()
	return im


## Rend la mémoire vidéo quand on part skier.
func rest() -> void:
	if _loader:
		_loader.wait_to_finish()
		_loader = null
	_world = null
	_views.clear()
	for t in _tiles:
		t.tex = null


func _feed() -> void:
	if _loader:
		if _loader.is_alive():
			return
		var tex := ImageTexture.create_from_image(_loader.wait_to_finish())
		_loader = null
		if _wanted < 0:
			_world = tex
		else:
			_tiles[_wanted].tex = tex
			_tiles[_wanted].used = Time.get_ticks_msec()
			var kept := _tiles.filter(func(t: Dictionary) -> bool: return t.tex != null)
			kept.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.used > b.used)
			for i in range(TILES, kept.size()):
				kept[i].tex = null
		_dirty = true
	if _world == null:
		_ask(-1)
		return
	var view := Rect2(_unit_at(free.position), free.size / _zoom)
	for i in _tiles.size():
		if _zoom > _tiles[i].from and _tiles[i].tex == null and _wrapped(_tiles[i].box, view):
			_ask(i)
			return


func _wrapped(box: Rect2, view: Rect2) -> bool:
	for k in [-1.0, 0.0, 1.0]:
		if view.intersects(Rect2(box.position + Vector2(k, 0), box.size)):
			return true
	return false


# ---------------------------------------------------------------- cadrage

func _unit_at(px: Vector2) -> Vector2:
	return _center + (px - free.get_center()) / _zoom


## Place à l'écran, par le chemin le plus court autour du globe.
func _px(u: Vector2) -> Vector2:
	var d := u - _center
	d.x = wrapf(d.x, -0.5, 0.5)
	return free.get_center() + d * _zoom


func _least() -> float:
	return maxf(free.size.x, free.size.y / _tall)


## Zoom permis à cet endroit : celui du fond le plus fin qui s'y trouve.
func _most(u: Vector2) -> float:
	var fine: float = _map.monde.large
	for t in _tiles:
		if _wrapped((t.box as Rect2).grow((t.box as Rect2).size.y * -0.08), Rect2(u, Vector2.ZERO)):
			fine = maxf(fine, t.fine)
	return clampf(fine * GROSSIT, _least(), MAX_ZOOM)


func _settle() -> void:
	_zoom = clampf(_zoom, _least(), MAX_ZOOM if not _fly.is_empty() else _most(_center))
	var half := free.size.y * 0.5 / _zoom
	_center = Vector2(fposmod(_center.x, 1.0), clampf(_center.y, half, maxf(half, _tall - half)))
	_dirty = true


func put_free(r: Rect2) -> void:
	if r == free or r.size.x < 50.0 or r.size.y < 50.0:
		return
	free = r
	if _fresh:
		_fresh = false
		var p := _pose_of("Monde")
		_center = p.at
		_zoom = p.zoom
	_settle()


func zoom_by(at: Vector2, factor: float) -> void:
	_fly = {}
	var u := _unit_at(at)
	_zoom = clampf(_zoom * factor, _least(), _most(u) if factor > 1.0 else MAX_ZOOM)
	_center += u - _unit_at(at)
	_settle()


func pan(px: Vector2) -> void:
	_fly = {}
	_center -= px / _zoom
	_settle()


func _pose_of(r: String) -> Dictionary:
	if r == "Monde":
		var ys := _spots.map(func(s: Dictionary) -> float: return s.at.y)
		return {"at": Vector2(0.564, (ys.min() + ys.max()) * 0.5), "zoom": _least()}   # coupe le Pacifique
	return _around(_of(r).map(func(s: Dictionary) -> Vector2: return s.at))


## Cadre qui montre ces points avec de l'air autour.
func _around(at: Array) -> Dictionary:
	var box := Rect2(at[0], Vector2.ZERO)
	for p: Vector2 in at:
		box = box.expand(p)
	var room := (free.size - Vector2(170, 190)).max(Vector2(120, 120))
	var z := minf(room.x / maxf(box.size.x, 0.004), room.y / maxf(box.size.y, 0.004))
	return {"at": box.get_center() - Vector2(0, 12.0 / z), "zoom": clampf(z, _least(), MAX_ZOOM)}


func show_region(r: String) -> void:
	region = r
	_go(_pose_of(r))


func _go(pose: Dictionary) -> void:
	var way := Vector2(wrapf(pose.at.x - _center.x, -0.5, 0.5), pose.at.y - _center.y)
	if UiKit.calm():
		_center = pose.at
		_zoom = pose.zoom
		_settle()
		return
	# Un long trajet prend de la hauteur, comme un vol.
	var far := way.length() * minf(_zoom, pose.zoom) / free.size.x
	_fly = {"from": _center, "way": way, "z0": log(_zoom), "z1": log(pose.zoom), "hop": maxf(0.0, log(far)) * 0.9, "t": 0.0,
		"time": clampf(0.5 + 0.22 * absf(log(pose.zoom / _zoom)) + 0.2 * far, 0.5, 1.5)}


## Regarde une station choisie dans la liste, assez près pour que son épingle soit seule.
func aim(id: String) -> void:
	look(id)
	for s in _spots:
		if s.id != id:
			continue
		var z := maxf(_least() * 2.6, 360.0 * 14.0)
		for o in _spots:
			if o.id != id:
				z = maxf(z, NEAR * 1.35 / maxf(1e-6, (o.at - s.at).length()))
		z = minf(z, MAX_ZOOM)
		var inside := free.grow(-70.0).has_point(_px(s.at))
		if not inside or _zoom < z * 0.7:
			_go({"at": s.at, "zoom": maxf(z, _zoom if inside else z)})


func look(id: String) -> void:
	if id == hover:
		return
	hover = id
	if id != "" and not _views.has(id):
		var path := DIR + "apercu_%s.bin" % id
		_views[id] = ImageTexture.create_from_image(_read(path)) if FileAccess.file_exists(path) else null
	_dirty = true
	looked.emit(id)


## Station la plus proche du milieu de la carte.
func central() -> String:
	var best := ""
	var near := 90.0
	for s in _spots:
		var d := _px(s.at).distance_to(free.get_center())
		if d < near:
			near = d
			best = s.id
	return best


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_feed()
	if not _fly.is_empty():
		_fly.t = minf(1.0, _fly.t + delta / _fly.time)
		var k := smoothstep(0.0, 1.0, _fly.t)
		_zoom = exp(lerpf(_fly.z0, _fly.z1, k) - _fly.hop * sin(PI * k))
		_center = _fly.from + _fly.way * k
		if _fly.t >= 1.0:
			_fly = {}
		_settle()
	if _dirty:
		_dirty = false
		_gather()
		_sheet.queue_redraw()
		_ink.queue_redraw()


# ---------------------------------------------------------------- souris

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		if b.pressed and b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom_by(b.position, 1.22 if b.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.22)
		elif b.button_index == MOUSE_BUTTON_LEFT:
			if b.pressed:
				_moved = 0.0
				_fly = {}
			elif _moved < 6.0:
				_click(b.position, b.double_click)
			_drag = b.pressed
		accept_event()
	elif e is InputEventMouseMotion:
		var m := e as InputEventMouseMotion
		if _drag:
			_moved += m.relative.length()
			if _moved >= 6.0:
				pan(m.relative)
		else:
			_point(m.position)
	elif e is InputEventMagnifyGesture:
		zoom_by((e as InputEventMagnifyGesture).position, (e as InputEventMagnifyGesture).factor)


func _group_at(px: Vector2) -> int:
	for i in _groups.size():
		var p: Vector2 = _groups[i].at
		if px.distance_to(p - Vector2(0, PIN * 1.6 if _groups[i].ids.size() == 1 else 0.0)) < 22.0:
			return i
	return -1


func _point(px: Vector2) -> void:
	var g := _group_at(px)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if g >= 0 else Control.CURSOR_ARROW
	if g != _over:
		_over = g
		_dirty = true
		if g >= 0:
			Sfx.play("hover")
			look(_groups[g].ids[0] if _groups[g].ids.size() == 1 else "")


func _click(px: Vector2, _twice: bool) -> void:
	var g := _group_at(px)
	if g < 0:
		return
	Sfx.play("click")
	var ids: Array = _groups[g].ids
	if ids.size() == 1:
		picked.emit(ids[0])
	else:
		_over = -1
		_go(_around(_spots.filter(func(s: Dictionary) -> bool: return s.id in ids).map(func(s: Dictionary) -> Vector2: return s.at)))


# ---------------------------------------------------------------- dessin

## Regroupe les épingles qui se toucheraient.
func _gather() -> void:
	_groups.clear()
	for s in _spots:
		var p := _px(s.at)
		var home := {}
		if _zoom < MAX_ZOOM * 0.92:
			for g in _groups:
				if (g.at as Vector2).distance_to(p) < NEAR:
					home = g
					break
		if home.is_empty():
			_groups.append({"at": p, "ids": [s.id]})
		else:
			home.at = (home.at * home.ids.size() + p) / (home.ids.size() + 1.0)
			home.ids.append(s.id)
	_groups.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.at.y < b.at.y)


func _paint_sheet() -> void:
	_sheet.draw_rect(Rect2(Vector2.ZERO, size), SEA)
	if _world == null:
		return
	for k in range(-1, 2):
		var a := free.get_center() + (Vector2(k, 0) - _center) * _zoom
		var r := Rect2(a, Vector2(_zoom, _zoom * _tall))
		if r.end.x > 0.0 and r.position.x < size.x:
			_sheet.draw_texture_rect(_world, r, false)
	for t in _tiles:
		if t.tex == null or _zoom <= t.from:
			continue
		var show_ := smoothstep(t.from, t.from * 1.4, _zoom)
		var box: Rect2 = t.box
		var mid := _px(box.get_center())
		var r := Rect2(mid - box.size * _zoom * 0.5, box.size * _zoom)
		if r.intersects(Rect2(Vector2.ZERO, size)):
			t.used = Time.get_ticks_msec()
			_sheet.draw_texture_rect(t.tex, r, false, Color(1, 1, 1, show_))


func _paint_ink() -> void:
	var used: Array[Rect2] = []
	for g in _groups:
		var one: bool = g.ids.size() == 1
		used.append(Rect2(g.at - Vector2(20, 40 if one else 22), Vector2(40, 44)))
	var labels: Array[Dictionary] = []
	var f := UiKit.font(700)
	for g in _groups:
		if g.ids.size() > 1 or not free.grow(30.0).has_point(g.at):
			continue
		var name_: String = PlanData.brief(g.ids[0]).short_name
		var w := f.get_string_size(name_, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_SMALL).x
		for side: Vector2 in [Vector2(20, -14), Vector2(-20 - w, -14), Vector2(-w * 0.5, 24), Vector2(-w * 0.5, -46)]:
			var r := Rect2(g.at + side - Vector2(0, 18), Vector2(w, 24))
			if free.encloses(r) and not used.any(func(u: Rect2) -> bool: return u.intersects(r)):
				used.append(r)
				labels.append({"at": g.at + side, "text": name_, "hot": g.ids[0] in [hover, current]})
				break
	_paint_names(used)
	for g in _groups:
		if not free.grow(40.0).has_point(g.at):
			continue
		if g.ids.size() > 1:
			_paint_group(g, _over >= 0 and _over < _groups.size() and _groups[_over] == g)
		elif g.ids[0] != hover:
			_paint_pin(g.at, g.ids[0], false)
	for l in labels:
		_ink.draw_string_outline(f, l.at, l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_SMALL, 7, Palette.PAPER)
		_ink.draw_string(f, l.at, l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_SMALL, UiKit.INK)
	for g in _groups:
		if hover in g.ids and g.ids.size() == 1:
			_paint_pin(g.at, hover, true)
			_paint_view(g.at)
	if _over >= 0 and _over < _groups.size() and _groups[_over].ids.size() > 1:
		_paint_list(_groups[_over])


## Pays et massifs, seulement là où il reste de la place.
func _paint_names(used: Array[Rect2]) -> void:
	var level := log(_zoom / 256.0) / log(2.0)
	for n in _names:
		if level < n.from or level > n.from + (4.2 if n.range else 3.6):
			continue
		var p := _px(n.at)
		if not free.has_point(p):
			continue
		var f := UiKit.italic() if n.range else UiKit.font(600)
		var px := 20 if n.range else 17
		if n.wide == 0.0:
			n.wide = f.get_string_size(Langue.t(n.text), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var r := Rect2(p - Vector2(n.wide * 0.5, 15), Vector2(n.wide, 21))
		if not free.encloses(r) or used.any(func(u: Rect2) -> bool: return u.intersects(r)):
			continue
		used.append(r.grow(6.0))
		var at := r.position + Vector2(0, 16)
		_ink.draw_string_outline(f, at, Langue.t(n.text), HORIZONTAL_ALIGNMENT_LEFT, -1, px, 5, Color(Palette.PAPER, 0.75))
		_ink.draw_string(f, at, Langue.t(n.text), HORIZONTAL_ALIGNMENT_LEFT, -1, px, Palette.SNOW_DEEP.darkened(0.25) if n.range else Color(UiKit.INK, 0.78))


## Part des pistes nommées déjà descendues.
static func explored(id: String) -> float:
	var all := float(PlanData.facts(id).named)
	return clampf(Save.progress.get(id, {}).get("pistes", {}).size() / all, 0.0, 1.0) if all > 0.0 else 0.0


func _paint_pin(foot: Vector2, id: String, hot: bool) -> void:
	var r := PIN * (1.35 if hot else 1.0)
	_ink.draw_set_transform(foot)                  # tracé près de zéro : loin de l'écran, les polygones se dégénèrent
	foot = Vector2.ZERO
	var c := Vector2(0, r * -1.75)
	for grow: float in [3.0, 0.0]:
		var p := PackedVector2Array()
		for i in 21:
			var a := lerpf(PI * 0.86, PI * 2.14, i / 20.0)
			p.append(c + Vector2(cos(a), sin(a)) * (r + grow))
		p.append(foot + Vector2(0, grow * 1.6))
		_ink.draw_colored_polygon(p, Palette.PAPER if grow > 0.0 else (UiKit.INK if id == current else UiKit.PLAYER))
		p.append(p[0])
		_ink.draw_polyline(p, UiKit.INK if grow > 0.0 else Color(UiKit.INK, 0.0), 1.2, true)
	var done := explored(id)
	_ink.draw_circle(c, r * 0.6, UiKit.HERE if hot else Palette.PAPER, true, -1.0, true)
	if done > 0.0:                                 # le disque se remplit à mesure que la station est explorée
		_ink.draw_arc(c, r * 0.8, -PI * 0.5, -PI * 0.5 + TAU * maxf(done, 0.05), 24, UiKit.HERE, r * 0.3, true)
	var k := r / 13.0
	_ink.draw_colored_polygon(PackedVector2Array([c + Vector2(-6, 4) * k, c + Vector2(-1.5, -4.5) * k, c + Vector2(1, -0.5) * k, c + Vector2(2.6, -2.6) * k, c + Vector2(6, 4) * k]), UiKit.INK)
	_ink.draw_set_transform(Vector2.ZERO)


func _paint_group(g: Dictionary, hot: bool) -> void:
	var r := 21.0 if hot else 18.0
	_ink.draw_circle(g.at, r + 3.0, Palette.PAPER, true, -1.0, true)
	_ink.draw_circle(g.at, r, UiKit.HERE if hot else (UiKit.INK if current in g.ids else UiKit.PLAYER), true, -1.0, true)
	var s := str(g.ids.size())
	var w := UiKit.display().get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
	_ink.draw_string(UiKit.display(), g.at + Vector2(-w * 0.5, 10), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, UiKit.INK if hot else UiKit.SNOW)


## Fiche volante : l'aperçu peint de la station, avec ses vraies pistes.
func _paint_view(foot: Vector2) -> void:
	var b := PlanData.brief(hover)
	var tex: Texture2D = _views.get(hover)
	var w := 292.0 if free.size.x > 800.0 else 228.0
	var tall := w * 4.0 / 7.0 if tex else 0.0
	var r := Rect2(foot + Vector2(34, -tall * 0.5 - 50.0), Vector2(w + 12.0, tall + 68.0))
	if r.end.x > free.end.x - 8.0:
		r.position.x = foot.x - 34.0 - r.size.x
	r.position.y = clampf(r.position.y, free.position.y + 8.0, free.end.y - r.size.y - 8.0)
	_ink.draw_rect(r, UiKit.INK)
	if tex:
		_ink.draw_texture_rect(tex, Rect2(r.position + Vector2(6, 6), Vector2(w, tall)), false)
	var y := r.position.y + tall + 6.0
	_ink.draw_string(UiKit.display(), Vector2(r.position.x + 14, y + 30), b.short_name, HORIZONTAL_ALIGNMENT_LEFT, w - 16, 32, UiKit.SNOW)
	var x := r.position.x + 14.0
	for c in Drapeaux.station(hover, b.country):
		x += Drapeaux.peindre(_ink, c, Vector2(x, y + 37), 18.0) + 6.0
	_ink.draw_string(UiKit.font(500), Vector2(x, y + 52), Langue.t(b.country), HORIZONTAL_ALIGNMENT_LEFT, r.end.x - x - 8.0, 19, UiKit.SNOW_SOFT)


func _paint_list(g: Dictionary) -> void:
	var f := UiKit.font(600)
	var names: Array = g.ids.map(func(id: String) -> String: return PlanData.brief(id).short_name)
	names.sort()
	if names.size() > 9:
		var more := names.size() - 8
		names = names.slice(0, 8) + [Langue.t("et %d autres", more)]
	var w := 0.0
	for n: String in names:
		w = maxf(w, f.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_SMALL).x)
	var r := Rect2(g.at + Vector2(32, -20), Vector2(w + 32.0, names.size() * 27.0 + 18.0))
	if r.end.x > free.end.x - 8.0:
		r.position.x = g.at.x - 32.0 - r.size.x
	r.position.y = clampf(r.position.y, free.position.y + 8.0, maxf(free.position.y + 8.0, free.end.y - r.size.y - 8.0))
	_ink.draw_rect(r, UiKit.INK)
	for i in names.size():
		_ink.draw_string(f, r.position + Vector2(16, 29 + i * 27), names[i], HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.T_SMALL, UiKit.SNOW)
