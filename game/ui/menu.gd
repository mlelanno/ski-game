class_name Menu
extends Control
## Accueil : le domaine choisi tourne en direct derrière la liste des stations.

signal chosen(id: String)
signal play

var _cards := {}
var _main: Node
var _name := UiKit.text("", 46, 900)
var _place := UiKit.text("", 24, 700, UiKit.INK_SOFT)
var _tag := UiKit.wrapped("", 24, UiKit.INK)
var _facts := UiKit.hbox(34)
var _progress := UiKit.text("", 21, 700, UiKit.INK_SOFT)
var _go: Button
var current := ""


func _init(main: Node) -> void:
	_main = main
	theme = UiKit.theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	UiKit.full(self)
	var left := PanelContainer.new()
	left.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE, Control.PRESET_MODE_MINSIZE, 36)
	left.custom_minimum_size.x = 500
	add_child(left)
	var v := UiKit.vbox(12)
	left.add_child(v)
	v.add_child(UiKit.text("Grand Domaine", 58, 900))
	v.add_child(UiKit.wrapped("De vraies montagnes, sans chrono.", 24))
	var gap := Control.new()
	gap.custom_minimum_size.y = 10
	v.add_child(gap)
	for id in StationData.list_ids():
		var h := StationData.read_header(id)
		var b := UiKit.button("", func() -> void: select(id))
		b.custom_minimum_size.y = 84
		b.toggle_mode = true
		b.add_theme_stylebox_override("pressed", UiKit.flat(Color("ffd9c0"), 18, Vector2(22, 10)))
		b.add_theme_stylebox_override("hover_pressed", UiKit.flat(Color("ffd9c0"), 18, Vector2(22, 10)))
		var row := UiKit.vbox(-4)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 12)
		row.offset_left = 24
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(UiKit.text(h.short_name, 27, 800))
		row.add_child(UiKit.text(h.country, 19, 600, UiKit.INK_SOFT))
		b.add_child(row)
		_cards[id] = {"button": b, "header": h}
		v.add_child(b)
	v.add_child(UiKit.spacer())
	var foot := UiKit.hbox(10)
	v.add_child(foot)
	for a: Array in [["Réglages", _main.open_settings], ["Crédits", _main.open_credits], ["Quitter", _main.quit_game]]:
		var b := UiKit.button(a[0], a[1])
		b.add_theme_font_size_override("font_size", 20)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		foot.add_child(b)

	var card := PanelContainer.new()
	card.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 36)
	card.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	card.custom_minimum_size.x = 740
	add_child(card)
	var c := UiKit.vbox(10)
	card.add_child(c)
	c.add_child(_name)
	c.add_child(_place)
	c.add_child(_tag)
	c.add_child(_facts)
	var bottom := UiKit.hbox(20)
	c.add_child(bottom)
	_progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bottom.add_child(_progress)
	_go = UiKit.button("Chausser les skis", func() -> void: play.emit(), true)
	bottom.add_child(_go)
	c.add_child(UiKit.wrapped(Screens.DISCLAIMER, 18))


func select(id: String) -> void:
	if not _cards.has(id):
		return
	for k: String in _cards:
		(_cards[k].button as Button).set_pressed_no_signal(k == id)
	if id == current:
		return
	current = id
	var h: Dictionary = _cards[id].header
	_name.text = h.name
	_place.text = "%s, %s" % [h.region, h.country]
	_tag.text = h.tagline
	for c in _facts.get_children():
		c.queue_free()
	var tracked := 0
	var top := 0.0
	var low := 1e9
	for p: Dictionary in h.pistes:
		tracked += int(p.tracked)
	for l: Dictionary in h.lifts:
		top = maxf(top, l.top_m)
		low = minf(low, l.bottom_m)
	for f: Array in [["%d m" % int(top - low), "de dénivelé"], [str(tracked), "pistes"], [str((h.lifts as Array).size()), "remontées"], ["%d m" % int(top), "au plus haut"]]:
		var box := UiKit.vbox(-6)
		box.add_child(UiKit.text(f[0], 34, 900))
		box.add_child(UiKit.text(f[1], 19, 600, UiKit.INK_SOFT))
		_facts.add_child(box)
	chosen.emit(id)


func set_state(loading: bool, percent: float) -> void:
	_go.disabled = loading
	_go.text = "Chargement" if loading else "Chausser les skis"
	_progress.text = "" if loading else ("Pas encore exploré" if percent < 0.5 else "Exploré à %d %%" % roundi(percent))
	if not loading:
		_go.grab_focus()
