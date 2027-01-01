class_name Wardrobe
extends Control
## Vestiaire : à gauche les pièces par catégorie, à droite le skieur en grand, qu'on tourne et qu'on
## approche. Un appui et la pièce est portée. Le matériel vient de data/materiel.json ; les pièces 3D
## et leur assemblage viennent de SkierModel (`wear`, `piece`, `pose_idle`).

const FILE := "res://data/materiel.json"
const USAGES := {"piste": "Piste", "freeride": "Freeride", "freestyle": "Freestyle", "randonnee": "Randonnée"}
## Clé de "dimensions" -> nom, unité.
const SIZES := {
	"longueur": ["longueur", "cm"], "spatule": ["spatule", "mm"], "patin": ["patin", "mm"], "talon": ["talon", "mm"],
	"rayon": ["rayon", "m"], "hauteur": ["hauteur", "cm"], "largeur": ["largeur", "cm"], "epaisseur": ["épaisseur", "cm"],
	"rondelle": ["rondelle", "mm"], "entraxe": ["entraxe", "mm"],
}
const ICONS := {"tenue": "carnet", "ski": "materiel"}

static var _stock := {}

var _main: Main
var _family := ""
var _families: Array = []         ## [{id, nom, articles}], les ensembles d'abord
var _rail := {}                   ## id de famille -> ligne
var _grid := GridContainer.new()
var _panel := PanelContainer.new()
var _scroll: ScrollContainer
var _tint: UiKit.Dial
var _tint_box := UiKit.vbox(0)
var _back: Button
var _champ: LineEdit             ## nom de la tenue, dans « Mes tenues »
var _stage: Stage
var _booth := Booth.new()
var _brand := UiKit.soft("", UiKit.T_BODY)
var _name := UiKit.title("", UiKit.T_TITLE)
var _detail := UiKit.wrapped("", UiKit.T_BODY)
var _facts := HFlowContainer.new()
var _effects := Effects.new()
var _keys := HFlowContainer.new()
var _shown := {}                  ## article décrit par la fiche
var _alone := false
var _was_pad := false


# ---------------------------------------------------------------- données

static func stock() -> Dictionary:
	if _stock.is_empty():
		_stock = {"familles": [], "tenues": []}
		if FileAccess.file_exists(FILE):
			var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))
			_stock.familles = (d.familles as Array).filter(func(f: Dictionary) -> bool: return bool(f.get("portable", false)))
			_stock.tenues = d.get("tenues", [])
	return _stock


## Article d'un choix « article » ou « article/coloris », vide s'il n'existe plus.
static func article(family: String, choice: String) -> Dictionary:
	for f: Dictionary in stock().familles:
		if f.id == family:
			for a: Dictionary in f.articles:
				if a.id == choice.get_slice("/", 0):
					return a
	return {}


## Ce que porte le skieur, pièce par pièce : l'ensemble choisi, puis les écarts du joueur.
static func look(outfit := -1) -> Dictionary:
	var sets: Array = stock().tenues
	if sets.is_empty():
		return {}
	var out: Dictionary = (sets[clampi(outfit if outfit >= 0 else int(Save.settings.outfit), 0, sets.size() - 1)].choix as Dictionary).duplicate()
	if outfit < 0:
		var own: Dictionary = Save.settings.wear
		for f: String in own:
			if not article(f, own[f]).is_empty():
				out[f] = own[f]
	return out


static func label_of(a: Dictionary) -> String:
	return ("%s %s" % [Langue.t(a.get("marque", "")), Langue.t(a.get("modele", ""))]).strip_edges()


static func tints(a: Dictionary) -> Array:
	return a.get("coloris", [])


## Couleurs d'un choix : celles du coloris, sinon celles de l'article.
static func colors(a: Dictionary, choice: String) -> Array:
	for t: Dictionary in tints(a):
		if t.id == choice.get_slice("/", 1):
			return t.couleurs
	return a.get("couleurs", [])


# ---------------------------------------------------------------- page

func _init(main: Main) -> void:
	_main = main
	theme = UiKit.theme()


func _ready() -> void:
	UiKit.full(self)
	_families = [{"id": "tenue", "nom": "Ensembles", "articles": _outfits()}]
	_families.append({"id": "mes", "nom": "Mes tenues", "articles": []})
	_families.append_array(stock().familles)

	_stage = Stage.new()
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_stage)
	add_child(_booth)
	_booth.ready_.connect(func(key: String) -> void:
		for c: Card in _grid.get_children():
			if c.key == key:
				c.queue_redraw())

	_panel.add_theme_stylebox_override("panel", UiKit.flat(UiKit.INK, 0, Vector2(UiKit.S5, UiKit.S4)))
	_panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	add_child(_panel)
	var all := UiKit.vbox(UiKit.S3)
	_panel.add_child(all)
	all.add_child(UiKit.title("Vestiaire", UiKit.T_SCREEN))
	var cols := UiKit.hbox(UiKit.S5)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	all.add_child(cols)

	var rail := UiKit.vbox(0)
	var rail_scroll := Screens._scroller(rail)
	rail_scroll.size_flags_horizontal = Control.SIZE_FILL
	rail_scroll.custom_minimum_size.x = 226
	cols.add_child(rail_scroll)
	for f: Dictionary in _families:
		var b := Rung.new(f.nom)
		b.focus_entered.connect(show_family.bind(f.id))
		b.pressed.connect(func() -> void:
			if _grid.get_child_count() > 0:
				_worn_card().grab_focus()
			elif _champ:
				_champ.grab_focus())
		_rail[f.id] = b
		rail.add_child(b)

	var right := UiKit.vbox(UiKit.S2)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", UiKit.S2)
	_grid.add_theme_constant_override("v_separation", UiKit.S2)
	_scroll = Screens._scroller(_grid)
	right.add_child(_scroll)
	right.add_child(_tint_box)

	var foot := UiKit.hbox(UiKit.S4)
	all.add_child(foot)
	_back = UiKit.button("Retour", _main.back, true)
	foot.add_child(_back)
	foot.add_child(UiKit.button("Mon skieur", _main.open_identite, false, "voyageur"))
	visibility_changed.connect(func() -> void:       # retour de « Mon skieur »
		if is_visible_in_tree():
			get_tree().root.disable_3d = true
			_stage.dress(_family))

	_make_sheet()
	resized.connect(_fit)
	_fit()
	_stage.dress(_family)
	get_tree().root.disable_3d = true       # la montagne est cachée : elle attend
	show_family("tenue")


func _exit_tree() -> void:
	Booth.shots.clear()
	_main.regler_3d()


## Fiche de la pièce, en bas à droite.
func _make_sheet() -> void:
	var p := PanelContainer.new()
	p.name = "Fiche"
	p.add_theme_stylebox_override("panel", UiKit.flat(UiKit.PLATE, UiKit.RADIUS, Vector2(UiKit.S5, UiKit.S4)))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(p)
	var v := UiKit.vbox(UiKit.S1)
	p.add_child(v)
	v.add_child(_brand)
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_name)
	v.add_child(_detail)
	_facts.add_theme_constant_override("h_separation", UiKit.S5)
	v.add_child(_facts)
	v.add_child(_effects)
	v.add_child(UiKit.rule())
	_keys.add_theme_constant_override("h_separation", UiKit.S4)
	v.add_child(_keys)


func _fit() -> void:
	var w := clampf(size.x * 0.5, 620.0, 860.0)
	_panel.custom_minimum_size.x = w
	_panel.offset_right = w
	_stage.offset_left = w
	_grid.columns = 3 if w > 780.0 else 2
	_link()
	var p: Control = get_node("Fiche")
	p.offset_left = w + UiKit.S5
	p.offset_right = -UiKit.S5
	p.offset_bottom = -UiKit.S5
	p.offset_top = -UiKit.S5


func _outfits() -> Array:
	var list := []
	for i in SkierModel.OUTFITS.size():
		var o: Dictionary = SkierModel.OUTFITS[i]
		list.append({"id": str(i), "marque": "", "modele": o.name, "couleurs": [o.hat, o.coat, o.pants]})
	return list


# ---------------------------------------------------------------- choix

func _choice(family: String) -> String:
	return str(int(Save.settings.outfit)) if family == "tenue" else str(look().get(family, ""))


func show_family(id: String) -> void:
	for k: String in _rail:
		(_rail[k] as Rung).mark(k == id)
	if id == _family:
		return
	_family = id
	_scroll.scroll_vertical = 0
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	if id == "mes":
		_montrer_tenues()
		return
	_champ = null
	var worn := _choice(id).get_slice("/", 0)
	for a: Dictionary in (_families.filter(func(f: Dictionary) -> bool: return f.id == id)[0] as Dictionary).articles:
		var mine: bool = a.id == worn
		var c := Card.new(id, a, _choice(id) if mine else str(a.id), mine)
		c.focus_entered.connect(_describe.bind(a))
		c.pressed.connect(_put_on.bind(c))
		_grid.add_child(c)
		_booth.ask(c.key, id, c.choice)
		if mine:
			_describe(a)
	_stage.dress(id)
	_stage.frame(id)
	_refresh_alone()
	_write_tints()


## Chemin des flèches : la catégorie, ses vignettes, le coloris, Retour. Sans ces liens, une flèche au
## bord des vignettes sauterait dans une autre catégorie.
func _link() -> void:
	var n := _grid.get_child_count()
	if _family == "":
		return
	var rung: Rung = _rail[_family]
	var below: Control = _tint if _tint else (_champ if _champ else _back)
	if _champ:
		_aim(_champ, SIDE_TOP, _grid.get_child(n - 1) if n > 0 else rung)
	if n == 0:
		if _champ:
			_aim(rung, SIDE_RIGHT, _champ)
		return
	_aim(rung, SIDE_RIGHT, _worn_card())
	for i in n:
		var c: Card = _grid.get_child(i)
		var col := i % _grid.columns
		_aim(c, SIDE_LEFT, rung if col == 0 else _grid.get_child(i - 1))
		_aim(c, SIDE_RIGHT, _grid.get_child(i + 1) if col < _grid.columns - 1 and i + 1 < n else c)
		_aim(c, SIDE_TOP, _grid.get_child(i - _grid.columns) if i >= _grid.columns else c)
		var last_row := i - col + _grid.columns >= n
		_aim(c, SIDE_BOTTOM, below if last_row else _grid.get_child(mini(i + _grid.columns, n - 1)))
	if _tint:
		_aim(_tint, SIDE_TOP, _grid.get_child(n - 1))
		_aim(_tint, SIDE_BOTTOM, _back)
	_aim(_back, SIDE_TOP, rung)


static func _aim(from: Control, side: Side, to: Control) -> void:
	from.set_focus_neighbor(side, from.get_path_to(to))


func focus_family() -> void:
	(_rail[_family] as Control).grab_focus()


func _worn_card() -> Card:
	for c: Card in _grid.get_children():
		if c.on:
			return c
	return _grid.get_child(0)


func _put_on(card: Card) -> void:
	if _family == "tenue":
		_main.set_gear(Save.settings.gear, int(card.article.id))
	elif _family == "mes":
		_charger(card.choice)
	else:
		_store(card.choice)
	for c: Card in _grid.get_children():
		c.choose(c == card)
	_stage.dress(_family)
	if _family == "mes":
		return
	_refresh_alone()
	_write_tints()


# ---------------------------------------------------------------- mes tenues

## Tenue portée, telle qu'elle est gardée.
static func portee() -> Dictionary:
	return {"outfit": int(Save.settings.outfit), "gear": Save.settings.gear, "wear": (Save.settings.wear as Dictionary).duplicate()}


static func _pareilles(a: Dictionary, b: Dictionary) -> bool:
	return int(a.outfit) == int(b.outfit) and a.gear == b.gear and a.wear == b.wear


## Pièces d'une tenue gardée : son ensemble, puis ses écarts.
static func pieces(p: Dictionary) -> Dictionary:
	var out := look(int(p.outfit))
	for f: String in p.wear:
		if not article(f, p.wear[f]).is_empty():
			out[f] = p.wear[f]
	return out


func _charger(nom: String) -> void:
	var p: Dictionary = Save.settings.presets[nom]
	_main.set_gear(p.gear, int(p.outfit))
	Save.settings.wear = (p.wear as Dictionary).duplicate()
	_main._wear_all()
	Save.store()


func _montrer_tenues(garde := "") -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	var noms: Array = Save.settings.presets.keys()
	noms.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	for nom: String in noms:
		var p: Dictionary = Save.settings.presets[nom]
		var porte := pieces(p)
		var teintes := []
		for f: String in ["casque", "veste", "pantalon"]:
			teintes.append(colors(article(f, porte[f]), porte[f])[0])
		var a := {"id": nom, "marque": "Snowboard" if p.gear == "snowboard" else "Skis", "modele": nom, "couleurs": teintes,
			"detail": "%s, %s" % [label_of(article("veste", porte.veste)), label_of(article(p.gear, porte[p.gear]))]}
		var c := Card.new("mes", a, nom, _pareilles(p, portee()))
		c.key = "mes:%s:%d" % [nom, p.hash()]
		c.focus_entered.connect(func() -> void:
			_describe(a)
			_champ.text = nom
			_champ.text_changed.emit(nom))
		c.pressed.connect(_put_on.bind(c))
		_grid.add_child(c)
		_booth.ask(c.key, "mes", nom)
	_stage.dress("")
	_stage.frame("tenue")
	_alone = false
	_stage.isolate("", "")

	for c in _tint_box.get_children():
		_tint_box.remove_child(c)
		c.queue_free()
	_tint = null
	if noms.is_empty():
		_tint_box.add_child(UiKit.wrapped("Garde ici la tenue que tu portes : écris son nom, puis « Enregistrer ». Tu la retrouveras d'un appui.", UiKit.T_BODY))
	_tint_box.add_child(UiKit.rule())
	var libre := 1
	while Save.settings.presets.has(Langue.t("Tenue %d", libre)):
		libre += 1
	_champ = UiKit.champ(garde if garde != "" else Langue.t("Tenue %d", libre), "Nom de la tenue", 20)
	_tint_box.add_child(_champ)
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", UiKit.S2)
	_tint_box.add_child(h)
	var garder := UiKit.button("Enregistrer", func() -> void:
		var nom := _champ.text.strip_edges()
		if nom != "":
			Save.settings.presets[nom] = portee()
			Save.store()
			_montrer_tenues(nom)
			_champ.grab_focus())
	var oter := UiKit.button("Supprimer", Callable())
	var sur := [false]
	for l in oter.pressed.get_connections():
		oter.pressed.disconnect(l.callable)
	oter.pressed.connect(func() -> void:
		Sfx.play("click")
		if not sur[0]:
			sur[0] = true
			oter.text = "Appuie encore pour supprimer"
			return
		Save.settings.presets.erase(_champ.text.strip_edges())
		Save.store()
		_montrer_tenues()
		_champ.grab_focus())
	h.add_child(garder)
	h.add_child(oter)
	var relire := func(t: String) -> void:
		var existe: bool = Save.settings.presets.has(t.strip_edges())
		garder.text = "Remplacer par la tenue portée" if existe else "Enregistrer"
		garder.disabled = t.strip_edges() == ""
		oter.visible = existe
		oter.text = "Supprimer"
		sur[0] = false
	_champ.text_changed.connect(relire)
	_champ.text_submitted.connect(func(_t: String) -> void: garder.grab_focus())
	relire.call(_champ.text)
	_aim(_champ, SIDE_BOTTOM, garder)
	for b: Button in [garder, oter]:
		_aim(b, SIDE_TOP, _champ)
		_aim(b, SIDE_BOTTOM, _back)
	if noms.is_empty() or not _worn_card().on:
		_describe({"modele": "Mes tenues", "detail": "La tenue que tu portes en ce moment."})
	else:
		_describe(_worn_card().article)
	_link()


## Barres des effets sur la glisse : la pièce regardée, un trait pour celle qu'on porte, et le vrai chiffre.
class Effects extends Control:
	const ROW := 34.0
	var _new := {}
	var _old := {}
	var _same := true

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func show_piece(family: String, a: Dictionary, worn: Dictionary) -> void:
		_new = GearStats.effets(family, a)
		_old = GearStats.effets(family, worn)
		_same = a.get("id", "") == worn.get("id", "")
		visible = not _new.is_empty()
		custom_minimum_size.y = ROW * _new.size() + (0.0 if _same else 26.0)
		queue_redraw()

	func _draw() -> void:
		var f := UiKit.font(600)
		var a := size.x * 0.30
		var b := size.x * 0.64
		var y := 0.0
		for k: String in _new:
			var mid := y + ROW * 0.5
			UiKit.draw_fit(self, f, Vector2(0, mid + 7), Langue.t(GearStats.NOMS[k]), a - 8.0, UiKit.T_SMALL, UiKit.SNOW)
			var now := _at(_new[k][0])
			draw_line(Vector2(a, mid), Vector2(b, mid), UiKit.WELL, 10.0)
			draw_line(Vector2(a, mid), Vector2(lerpf(a, b, now), mid), UiKit.SNOW, 10.0)
			if not _same and _old.has(k):
				var was := _at(_old[k][0])
				if absf(was - now) > 0.01:         # ce qu'on gagne en jaune, ce qu'on perd en creux
					draw_line(Vector2(lerpf(a, b, was), mid), Vector2(lerpf(a, b, now), mid), UiKit.HERE if now > was else Color(UiKit.SNOW, 0.35), 10.0)
				draw_line(Vector2(lerpf(a, b, was), mid - 11), Vector2(lerpf(a, b, was), mid + 11), UiKit.HERE, 3.0)
			UiKit.draw_fit(self, f, Vector2(b + 14, mid + 7), Langue.t(_new[k][1]), size.x - b - 14.0, UiKit.T_SMALL, UiKit.SNOW_SOFT)
			y += ROW
		if not _same:
			UiKit.draw_fit(self, UiKit.font(500), Vector2(0, y + 20), Langue.t("Trait jaune : ce que tu portes."), size.x, UiKit.T_SMALL, UiKit.SNOW_SOFT)

	static func _at(x: float) -> float:
		return clampf((x - 0.8) / 0.4, 0.04, 1.0)


func _store(choice: String) -> void:
	# Prendre des skis ou un snowboard, c'est aussi les chausser.
	if _family in ["ski", "snowboard"] and Save.settings.gear != _family:
		_main.set_gear(_family, int(Save.settings.outfit))
	_main.wear(_family, "" if choice == str(look(int(Save.settings.outfit)).get(_family, "")) else choice)


## Coloris vendus de la pièce portée.
func _write_tints() -> void:
	for c in _tint_box.get_children():
		_tint_box.remove_child(c)
		c.queue_free()
	_tint = null
	var card := _worn_card() if _grid.get_child_count() > 0 else null
	var list := tints(card.article) if card and card.on else []
	if list.size() < 2:
		_link()
		return
	var at := 0
	for i in list.size():
		if list[i].id == card.choice.get_slice("/", 1):
			at = i
	_tint = UiKit.Dial.new("Coloris", at, list.map(func(t: Dictionary) -> String: return t.nom))
	_tint.changed.connect(func(x: float) -> void:
		card.choice = "%s/%s" % [card.article.id, list[int(x)].id]
		card.key = Booth.key_of(_family, card.choice)
		_booth.ask(card.key, _family, card.choice)
		card.queue_redraw()
		_store(card.choice)
		_stage.dress(_family)
		_refresh_alone())
	_tint_box.add_child(UiKit.rule())
	_tint_box.add_child(_tint)
	_link()


func _describe(a: Dictionary) -> void:
	_shown = a
	_brand.text = a.get("marque", "")
	_brand.visible = _brand.text != ""
	_name.text = a.get("modele", "")
	var words := PackedStringArray()
	if a.has("usage"):
		words.append(Langue.t(USAGES.get(a.usage, a.usage)))
	if a.has("detail"):
		words.append(Langue.t(a.detail))
	if _choice(_family).get_slice("/", 0) == a.get("id", "") and not a.is_empty():
		for t: Dictionary in tints(a):
			if t.get("jeu", false) and t.id == _choice(_family).get_slice("/", 1):
				words.append(Langue.t("Couleur propre au jeu"))
	if a.has("annee"):
		words.append(Langue.t("Collection %s", [a.annee]))
	_detail.text = ". ".join(words)
	_detail.visible = _detail.text != ""
	for c in _facts.get_children():
		_facts.remove_child(c)
		c.queue_free()
	var d: Dictionary = a.get("dimensions", {})
	for k: String in d:
		var s: Array = SIZES.get(k, [k, ""])
		_facts.add_child(UiKit.figure(("%s\u00a0%s" % [Langue.decimal(float(d[k]), 1).trim_suffix(Langue.decimal(0.0, 1).substr(1)), s[1]]).strip_edges(), s[0], 34))
	var tuned := _family in ["ski", "snowboard", "fixation", "baton"]
	_facts.visible = not d.is_empty() and not tuned and size.y > 700.0
	_effects.show_piece(_family if tuned else "", a, _worn())
	_write_keys()


# ---------------------------------------------------------------- pièce seule et commandes

func _can_isolate() -> bool:
	return not _family in ["tenue", "mes"] and not (_worn().get("couleurs", []) as Array).is_empty()


## Fiche de la pièce portée dans la catégorie ouverte.
func _worn() -> Dictionary:
	return article(_family, _choice(_family))


func _refresh_alone() -> void:
	_alone = _alone and _can_isolate()
	_stage.isolate(_family if _alone else "", _choice(_family))
	_write_keys()


func _write_keys() -> void:
	_was_pad = _main._pad
	for c in _keys.get_children():
		_keys.remove_child(c)
		c.queue_free()
	var pad := _was_pad
	var list := [["Stick D" if pad else "Glisser", "Faire tourner"], ["LT RT" if pad else "Molette", "Approcher"]]
	if _can_isolate():
		list.append([UiKit.key_name("skins", pad), "Voir sur le skieur" if _alone else "Voir la pièce seule"])
	for p: Array in list:
		_keys.add_child(UiKit.key_row([p], pad))


func _unhandled_input(e: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var b := e as InputEventJoypadButton
	var way: int = {JOY_BUTTON_LEFT_SHOULDER: -1, JOY_BUTTON_RIGHT_SHOULDER: 1}.get(b.button_index, 0) if b and b.pressed else 0
	if way != 0:
		var ids := _rail.keys()
		(_rail[ids[posmod(ids.find(_family) + way, ids.size())]] as Control).grab_focus()
	elif e.is_action_pressed("skins") and _can_isolate():
		_alone = not _alone
		Sfx.play("click")
		_refresh_alone()
	else:
		return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _was_pad != _main._pad:
		_write_keys()
	var turn := GameInput.held("steer_right") - GameInput.held("steer_left")
	var near := GameInput.held("tuck") - GameInput.held("brake")
	for arrow: Array in [[KEY_LEFT, 0, 1.0], [KEY_RIGHT, 0, -1.0], [KEY_UP, 1, -1.0], [KEY_DOWN, 1, 1.0]]:
		if Input.is_key_pressed(arrow[0]):        # les flèches servent au menu
			if arrow[1] == 0:
				turn += arrow[2]
			else:
				near += arrow[2]
	for pad in Input.get_connected_joypads():
		var x := Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X)
		turn += x if absf(x) > 0.15 else 0.0
		near += Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_LEFT)
	_stage.free = clampf((get_node("Fiche") as Control).position.y / size.y, 0.4, 1.0)
	if absf(turn) > 0.05:
		_stage.turn(turn * delta * 2.4)
	if absf(near) > 0.05:
		_stage.zoom(exp(-near * delta * 1.2))


# ---------------------------------------------------------------- scène

## Lumières de studio, communes à la scène et aux vignettes.
static func light_up(root: Node, shadows: bool) -> void:
	for l: Array in [[Vector3(-38, 150, 0), Color("fff1dc"), 1.25, shadows], [Vector3(-12, -128, 0), Color("a9c2ee"), 0.55, false], [Vector3(-24, 12, 0), Color("ffffff"), 0.5, false]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_color = l[1]
		d.light_energy = l[2]
		d.shadow_enabled = l[3]
		d.directional_shadow_max_distance = 12.0
		d.shadow_blur = 1.6
		root.add_child(d)


static func ambience(clear: bool) -> WorldEnvironment:
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color("6f8cc0")
	sky.sky_horizon_color = Color("d9e4f5")
	sky.ground_bottom_color = Color("aebfdf")
	sky.ground_horizon_color = Color("d9e4f5")
	sky.sun_angle_max = 0.0
	var e := Environment.new()
	e.sky = Sky.new()
	e.sky.sky_material = sky
	e.background_mode = Environment.BG_CLEAR_COLOR if clear else Environment.BG_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.75
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_white = 1.6
	if not clear:
		e.fog_enabled = true
		e.fog_light_color = Color("c3d0e8")
		e.fog_mode = Environment.FOG_MODE_DEPTH      # derrière le skieur seulement
		e.fog_density = 1.0
		e.fog_depth_begin = 11.0
		e.fog_depth_end = 45.0
		e.fog_sky_affect = 1.0
	var w := WorldEnvironment.new()
	w.environment = e
	return w


## Boîte englobante de tout ce qui se voit sous un nœud, dans son repère.
static func box_of(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false) + ([n] if n is MeshInstance3D else []):
		var t := Transform3D()
		var p: Node = m
		while p != n:
			t = (p as Node3D).transform * t if p is Node3D else t
			p = p.get_parent()
		var b := t * m.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out


## Le skieur en grand, ou une pièce seule. La caméra se cadre sur la pièce choisie.
class Stage extends SubViewportContainer:
	const FOV := 26.0
	## Hauteur visée, hauteur montrée (m), angle de départ (0 = de face).
	const VIEWS := {
		"tenue": [0.88, 2.1, 0.45], "ski": [0.22, 1.0, 0.95], "fixation": [0.14, 0.5, 1.2], "baton": [0.8, 1.7, 0.7],
		"snowboard": [0.22, 1.0, 0.95], "casque": [1.59, 0.62, 0.55], "masque": [1.58, 0.52, 0.2], "veste": [1.12, 1.05, 0.35],
		"pantalon": [0.55, 1.15, 0.45], "chaussure": [0.18, 0.5, 1.1], "gant": [1.0, 0.7, 0.5], "sac": [1.1, 1.0, 2.7], "nuque": [1.56, 0.6, 2.5],
	}
	const LONG := ["ski", "snowboard", "baton"]     ## pièces longues, dressées pour voir dessus et semelle

	var model := SkierModel.new()
	var _view := SubViewport.new()
	var _cam := Camera3D.new()
	var _piece: Node3D
	var _yaw := 0.45
	var _yaw_to := 0.45
	var _at := 0.92
	var _at_to := 0.92
	var _span := 2.5
	var _span_to := 2.5
	var _drag := false
	var free := 1.0                                 ## part de la hauteur que la fiche laisse libre

	func _init() -> void:
		stretch = true
		_view.own_world_3d = true
		_view.msaa_3d = Viewport.MSAA_4X
		_view.gui_disable_input = true
		add_child(_view)
		_view.add_child(Wardrobe.ambience(false))
		Wardrobe.light_up(_view, true)
		_view.add_child(model)
		var floor_ := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 60.0
		disc.bottom_radius = 60.0
		disc.height = 0.1
		floor_.mesh = disc
		floor_.position.y = -0.05
		var snow := StandardMaterial3D.new()
		snow.albedo_color = Color("a9b9d6")
		snow.roughness = 0.9
		floor_.material_override = snow
		_view.add_child(floor_)
		_cam.fov = FOV
		_view.add_child(_cam)

	## Feuilleter les skis ou les snowboards les montre aux pieds, sans changer le matériel du joueur.
	func dress(family := "") -> void:
		model.dress(int(Save.settings.outfit), family == "snowboard" or (Save.settings.gear == "snowboard" and not family in ["ski", "fixation", "baton"]))
		habiller()

	func habiller() -> void:
		if model._worn.is_empty():
			model.dress(int(Save.settings.outfit), Save.settings.gear == "snowboard")
		model.wear(Wardrobe.look())
		SkierGear.corps(model, Identites.joueur())

	func frame(family: String) -> void:
		var v: Array = VIEWS.get(family, VIEWS.tenue)
		_at_to = v[0]
		_span_to = v[1]
		_yaw_to = v[2] + TAU * roundf((_yaw - v[2]) / TAU)

	## Montre une pièce seule ; famille vide : le skieur revient.
	func isolate(family: String, choice: String) -> void:
		var had := _piece != null
		if _piece:
			_piece.queue_free()
			_piece = null
		model.visible = family == ""
		if family == "":
			if had:
				frame(get_parent()._family)
			return
		_piece = Node3D.new()
		var p := SkierModel.piece(family, choice)
		if family in LONG:
			p.transform = Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, PI * 0.5) if family != "baton" else Basis(), Vector3.ZERO) * p.transform
		_piece.add_child(p)
		var b := Wardrobe.box_of(_piece)
		p.position -= Vector3(b.get_center().x, b.position.y - 0.03, b.get_center().z)
		_view.add_child(_piece)
		_at_to = b.size.y * 0.5 + 0.03
		_span_to = maxf(b.size.y, maxf(b.size.x, b.size.z) * 0.8) * 1.9
		if not had:
			_yaw_to = 0.35 + TAU * roundf((_yaw - 0.35) / TAU)

	func turn(a: float) -> void:
		_yaw_to += a

	func zoom(k: float) -> void:
		_span_to = clampf(_span_to * k, 0.35, 3.4)

	func _gui_input(e: InputEvent) -> void:
		var b := e as InputEventMouseButton
		if b and b.button_index == MOUSE_BUTTON_LEFT:
			_drag = b.pressed
		elif b and b.pressed and b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom(0.88 if b.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.88)
			accept_event()
		elif e is InputEventMouseMotion and _drag:
			var r := (e as InputEventMouseMotion).relative
			turn(-r.x * 0.009)
			_at_to = clampf(_at_to + r.y * _span * 0.0012, 0.05, 1.8)

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		model.pose_idle(delta)
		var k := 1.0 if UiKit.calm() else 1.0 - exp(-delta * 7.0)
		_yaw = lerpf(_yaw, _yaw_to, k)
		_at = lerpf(_at, _at_to, k)
		_span = lerpf(_span, _span_to, k)
		var shown := _span / free
		var far := shown * 0.5 / tan(deg_to_rad(FOV * 0.5))
		var pitch := 0.12 + 0.2 * smoothstep(1.0, 0.1, _at)
		# Le sujet se centre dans la place laissée libre par la fiche.
		var mid := Vector3(0, _at - shown * (1.0 - free) * 0.5, 0)
		_cam.position = mid + Vector3(sin(_yaw) * cos(pitch), sin(pitch), -cos(_yaw) * cos(pitch)) * far
		_cam.look_at(mid)


## Cabine photo : fait les vignettes depuis les vrais modèles, une par image, et les garde.
class Booth extends SubViewport:
	signal ready_(key: String)

	static var shots := {}
	var _queue: Array[Array] = []
	var _cam := Camera3D.new()
	var _doll: SkierModel
	var _busy := false

	static func key_of(family: String, choice: String) -> String:
		return "%s:%s" % [family, choice]

	func _init() -> void:
		size = Vector2i(400, 260)
		own_world_3d = true
		transparent_bg = true
		msaa_3d = Viewport.MSAA_4X
		render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(Wardrobe.ambience(true))
		Wardrobe.light_up(self, false)
		_cam.fov = 20.0
		add_child(_cam)

	func ask(key: String, family: String, choice: String) -> void:
		if shots.has(key):
			return
		_queue.append([key, family, choice])

	func _process(_delta: float) -> void:
		if not _busy and not _queue.is_empty():
			_busy = true
			await _shoot(_queue.pop_back())
			_busy = false

	func _shoot(job: Array) -> void:
		var n: Node3D
		var angle := Vector3(0.55, 0.32, -1.0)
		if job[1] in ["tenue", "mes"]:
			if job[1] == "mes" and not Save.settings.presets.has(job[2]):      # supprimée entre-temps
				return
			var tenue: Dictionary = Save.settings.presets[job[2]] if job[1] == "mes" else {"outfit": int(job[2]), "wear": {}}
			if _doll == null:
				_doll = SkierModel.new()
				add_child(_doll)
			_doll.visible = true
			_doll.dress(int(tenue.outfit), false)
			_doll.wear(Wardrobe.pieces(tenue))
			_doll.pose_idle(0.02)
			n = _doll
			_aim(AABB(Vector3(-0.3, 0.82, -0.05), Vector3(0.6, 0.84, 0.1)), Vector3(0.5, 0.12, -1.0))
		else:
			n = SkierModel.piece(job[1], job[2])
			if n.get_child_count() == 0:       # « Sans sac »
				n.free()
				return
			var holder := Node3D.new()
			holder.add_child(n)
			if job[1] in ["ski", "snowboard"]:
				# Couchée en travers de la vignette, le dessus vers nous.
				n.transform = Transform3D(Basis(Vector3.FORWARD, -0.12) * Basis(Vector3.UP, PI * 0.5) , Vector3.ZERO) * n.transform
				angle = Vector3(0.0, 0.9, -0.5)
			elif job[1] == "baton":
				n.transform = Transform3D(Basis(Vector3.FORWARD, 1.25), Vector3.ZERO) * n.transform
				angle = Vector3(0.1, 0.1, -1.0)
			elif job[1] == "sac":
				angle = Vector3(0.6, 0.25, 1.0)
			add_child(holder)
			n = holder
			_aim(Wardrobe.box_of(holder), angle)
		render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		if not is_inside_tree():
			return
		shots[job[0]] = ImageTexture.create_from_image(get_texture().get_image())
		if n == _doll:
			_doll.visible = false
		else:
			n.queue_free()
		ready_.emit(job[0])

	## Recule juste assez pour que la boîte tienne dans la vignette.
	func _aim(b: AABB, way: Vector3) -> void:
		var mid := b.get_center()
		_cam.position = mid + way.normalized()
		_cam.look_at(mid)
		var inv := _cam.global_transform.affine_inverse()
		var half := Vector2.ZERO
		for i in 8:
			var p := inv * b.get_endpoint(i)
			half = half.max(Vector2(absf(p.x), absf(p.y)))
		var t := tan(deg_to_rad(_cam.fov * 0.5))
		var far := maxf(half.y / t, half.x / (t * size.x / size.y)) * 1.1 + b.size.length() * 0.3
		_cam.position = mid + way.normalized() * far


# ---------------------------------------------------------------- éléments

## Une catégorie de la colonne de gauche.
class Rung extends Button:
	var _on := false

	func _init(content: String) -> void:
		text = content
		custom_minimum_size.y = UiKit.TARGET
		alignment = HORIZONTAL_ALIGNMENT_LEFT
		clip_text = true
		add_theme_font_size_override("font_size", UiKit.T_BODY)
		mouse_entered.connect(func() -> void: queue_redraw())
		focus_entered.connect(func() -> void: Sfx.play("hover"))

	func mark(on: bool) -> void:
		_on = on
		queue_redraw()

	func _draw() -> void:
		if _on:
			draw_rect(Rect2(0, 8, 4, size.y - 16), UiKit.HERE if has_focus() else UiKit.SNOW)


## Une pièce : sa vignette, sa marque, son modèle. Cochée si elle est portée.
class Card extends Button:
	var article: Dictionary
	var choice := ""
	var key := ""
	var on := false
	var _family := ""

	func _init(family: String, a: Dictionary, choice_: String, worn: bool) -> void:
		_family = family
		article = a
		choice = choice_
		on = worn
		key = Booth.key_of(family, choice)
		custom_minimum_size = Vector2(150, 204)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tooltip_text = Wardrobe.label_of(a)
		mouse_entered.connect(grab_focus)
		focus_entered.connect(func() -> void: Sfx.play("hover"))
		pressed.connect(func() -> void: Sfx.play("click"))
		for s: String in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			add_theme_stylebox_override(s, StyleBoxEmpty.new())

	func choose(yes: bool) -> void:
		on = yes
		queue_redraw()

	func _draw() -> void:
		var hot := has_focus()
		var ink := UiKit.INK if hot else UiKit.SNOW
		draw_style_box(UiKit.flat(UiKit.HERE if hot else UiKit.WELL, UiKit.RADIUS), Rect2(Vector2.ZERO, size))
		var area := Rect2(6, 6, size.x - 12, size.y - 70)
		draw_rect(area, Color("c9d6ec"))
		var shot: Texture2D = Booth.shots.get(key)
		if shot:
			# Un ensemble remplit la vignette ; une pièce y tient entière.
			var ratio := area.size / shot.get_size()
			if _family in ["tenue", "mes"]:
				var part := area.size / maxf(ratio.x, ratio.y)
				draw_texture_rect_region(shot, area, Rect2((shot.get_size() - part) * 0.5, part))
			else:
				var s := shot.get_size() * minf(ratio.x, ratio.y)
				draw_texture_rect(shot, Rect2(area.get_center() - s * 0.5, s), false)
		var tints_ := Wardrobe.colors(article, choice)
		var w := 20.0 if shot else minf(44.0, (area.size.x - 20.0) / maxf(tints_.size(), 1.0))
		var at := area.position + (Vector2(6, area.size.y - 22) if shot else (area.size - Vector2(w * tints_.size(), 44)) * 0.5)
		for c: Variant in tints_:
			draw_rect(Rect2(at, Vector2(w, 16.0 if shot else 44.0)), c if c is Color else Color(str(c)))
			at.x += w
		if on:
			draw_rect(Rect2(area.end.x - 34, area.position.y, 34, 34), UiKit.INK)
			UiKit.draw_icon(self, "fait", Vector2(area.end.x - 29, area.position.y + 5), 24, UiKit.SNOW)
		var brand: String = article.get("marque", "")
		if brand != "":
			_line(brand, UiKit.font(500), UiKit.T_SMALL - 2, size.y - 56.0, Color(ink, 0.85))
		_line(article.get("modele", ""), UiKit.font(700), UiKit.T_SMALL + 1, size.y - (34.0 if brand != "" else 48.0), ink)

	func _line(content: String, f: Font, px: int, y: float, ink: Color) -> void:
		var l := TextLine.new()
		l.add_string(Langue.t(content), f, px)
		l.width = size.x - 20.0
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.draw(get_canvas_item(), Vector2(10, y), ink)
