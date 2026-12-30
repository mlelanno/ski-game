class_name GameInput
extends RefCounted
## Actions du jeu, clavier et manette. Le joueur peut changer chaque touche : son choix est gardé dans
## Save.settings.keys (touche physique) et Save.settings.pad (code de manette), action par action.
## Les déplacements d'origine suivent la position des touches (ZQSD en AZERTY), les autres leur lettre.

## Dans l'ordre de la page des touches.
const ACTIONS := {
	"tuck": "Prendre de la vitesse", "brake": "Freiner", "steer_left": "Tourner à gauche", "steer_right": "Tourner à droite",
	"jump": "Sauter", "interact": "Remontée, action", "skins": "Peaux de phoque",
	"walk": "Enlever ou remettre les skis", "machine": "Motoneige, parapente", "lamp": "Lampe frontale", "airbag": "Déclencher le sac airbag", "respawn": "Revenir sur la piste",
	"camera": "Changer de vue", "map": "Plan des pistes", "journal": "Carnet", "photo": "Photo", "replay": "Revoir et filmer",
	"help": "Revoir les conseils", "pause": "Pause",
}
const MOVES := {"steer_left": KEY_A, "steer_right": KEY_D, "tuck": KEY_W, "brake": KEY_S}
const ARROWS := {"steer_left": KEY_LEFT, "steer_right": KEY_RIGHT, "tuck": KEY_UP, "brake": KEY_DOWN}
const LETTERS := {
	"jump": KEY_SPACE, "interact": KEY_E, "skins": KEY_F, "map": KEY_M, "journal": KEY_J, "photo": KEY_P,
	"camera": KEY_C, "respawn": KEY_R, "pause": KEY_ESCAPE, "help": KEY_H,
	"walk": KEY_T, "machine": KEY_G, "lamp": KEY_L, "airbag": KEY_B, "replay": KEY_V,
}
## Manette : un bouton garde son numéro, un axe vaut AXIS + 2 × axe, + 1 du côté positif.
const AXIS := 1000
const PAD := {
	"steer_left": AXIS + JOY_AXIS_LEFT_X * 2, "steer_right": AXIS + JOY_AXIS_LEFT_X * 2 + 1,
	"tuck": AXIS + JOY_AXIS_TRIGGER_RIGHT * 2 + 1, "brake": AXIS + JOY_AXIS_TRIGGER_LEFT * 2 + 1,
	"jump": JOY_BUTTON_A, "interact": JOY_BUTTON_X, "skins": JOY_BUTTON_Y, "map": JOY_BUTTON_BACK,
	"journal": JOY_BUTTON_DPAD_UP, "photo": JOY_BUTTON_DPAD_RIGHT, "camera": JOY_BUTTON_RIGHT_STICK,
	"respawn": JOY_BUTTON_DPAD_DOWN, "pause": JOY_BUTTON_START, "help": JOY_BUTTON_DPAD_LEFT,
	"walk": JOY_BUTTON_LEFT_SHOULDER, "machine": JOY_BUTTON_RIGHT_SHOULDER, "lamp": JOY_BUTTON_LEFT_STICK,
	"airbag": JOY_BUTTON_B, "replay": JOY_BUTTON_MISC1,
}
## La caméra garde la souris et le stick droit.
const LOOK := {
	"look_left": AXIS + JOY_AXIS_RIGHT_X * 2, "look_right": AXIS + JOY_AXIS_RIGHT_X * 2 + 1,
	"look_up": AXIS + JOY_AXIS_RIGHT_Y * 2, "look_down": AXIS + JOY_AXIS_RIGHT_Y * 2 + 1,
}

const KEY_NAMES := {
	KEY_SPACE: "Espace", KEY_ESCAPE: "Échap", KEY_TAB: "Tab", KEY_ENTER: "Entrée", KEY_KP_ENTER: "Entrée pavé",
	KEY_BACKSPACE: "Retour", KEY_SHIFT: "Maj", KEY_CTRL: "Ctrl", KEY_ALT: "Alt", KEY_META: "Windows", KEY_CAPSLOCK: "Verr. maj",
	KEY_LEFT: "Gauche", KEY_RIGHT: "Droite", KEY_UP: "Haut", KEY_DOWN: "Bas", KEY_DELETE: "Suppr", KEY_INSERT: "Inser",
	KEY_HOME: "Début", KEY_END: "Fin", KEY_PAGEUP: "Page haut", KEY_PAGEDOWN: "Page bas", KEY_PRINT: "Impr. écran",
	KEY_NUMLOCK: "Verr. num", KEY_SCROLLLOCK: "Arrêt défil.", KEY_PAUSE: "Pause", KEY_MENU: "Menu",
	KEY_KP_ADD: "Pavé +", KEY_KP_SUBTRACT: "Pavé -", KEY_KP_MULTIPLY: "Pavé *", KEY_KP_DIVIDE: "Pavé /", KEY_KP_PERIOD: "Pavé .",
}
const PAD_NAMES := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_BACK: "Vue", JOY_BUTTON_GUIDE: "Guide",
	JOY_BUTTON_START: "Menu", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_LEFT_SHOULDER: "LB",
	JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_DPAD_UP: "Croix haut", JOY_BUTTON_DPAD_DOWN: "Croix bas",
	JOY_BUTTON_DPAD_LEFT: "Croix gauche", JOY_BUTTON_DPAD_RIGHT: "Croix droite", JOY_BUTTON_MISC1: "Partage",
}
const SONY_NAMES := {
	JOY_BUTTON_A: "Croix", JOY_BUTTON_B: "Rond", JOY_BUTTON_X: "Carré", JOY_BUTTON_Y: "Triangle", JOY_BUTTON_BACK: "Create",
	JOY_BUTTON_START: "Options", JOY_BUTTON_LEFT_SHOULDER: "L1", JOY_BUTTON_RIGHT_SHOULDER: "R1", JOY_BUTTON_DPAD_UP: "Flèche haut",
	JOY_BUTTON_DPAD_DOWN: "Flèche bas", JOY_BUTTON_DPAD_LEFT: "Flèche gauche", JOY_BUTTON_DPAD_RIGHT: "Flèche droite", JOY_BUTTON_MISC1: "Micro",
}

static var _shock := 0.0


## Installe les actions d'après les réglages ; à rappeler après chaque changement.
static func install() -> void:
	for action: String in ACTIONS:
		_ensure(action)
		InputMap.action_erase_events(action)
		InputMap.action_add_event(action, key_event(action))
		InputMap.action_add_event(action, pad_event(pad_code(action)))
	# Les flèches doublent les déplacements, sauf celle qui a reçu un autre rôle.
	for action: String in ARROWS:
		var e := InputEventKey.new()
		e.keycode = ARROWS[action]
		if user_of_key(e) == "":
			InputMap.action_add_event(action, e)
	for action: String in LOOK:
		_ensure(action)
		InputMap.action_erase_events(action)
		InputMap.action_add_event(action, pad_event(LOOK[action]))
	# Godot n'associe pas ces deux boutons aux menus par défaut.
	for pair: Array in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var b := pad_event(pair[1])
		if not InputMap.action_has_event(pair[0], b):
			InputMap.action_add_event(pair[0], b)


static func _ensure(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.18)


# ---------------------------------------------------------------- clavier

static func key_event(action: String) -> InputEventKey:
	var own := int((Save.settings.keys as Dictionary).get(action, 0))
	return _physical(own) if own > 0 else default_key(action)


static func default_key(action: String) -> InputEventKey:
	return _physical(MOVES[action]) if MOVES.has(action) else _logical(LETTERS[action])


static func _physical(code: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code as Key
	return e


static func _logical(code: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code as Key
	return e


## Ce que porte la touche sur le clavier du joueur : deux événements égaux désignent la même touche.
static func symbol(e: InputEventKey) -> int:
	if e.physical_keycode == 0:
		return e.keycode
	if DisplayServer.get_name() == "headless":
		return e.physical_keycode
	return DisplayServer.keyboard_get_keycode_from_physical(e.physical_keycode)


## Position de la touche, la seule chose qu'on enregistre.
static func position_of(e: InputEventKey) -> int:
	if e.physical_keycode != 0 or DisplayServer.get_name() == "headless":
		return e.physical_keycode if e.physical_keycode != 0 else e.keycode
	for code in range(KEY_SPACE, KEY_ASCIITILDE + 1):
		if DisplayServer.keyboard_get_keycode_from_physical(code as Key) == e.keycode:
			return code
	return e.keycode


## Action qui utilise déjà cette touche, "" si elle est libre.
static func user_of_key(e: InputEventKey, but := "") -> String:
	for action: String in ACTIONS:
		if action != but and symbol(key_event(action)) == symbol(e):
			return action
	return ""


static func set_key(action: String, e: InputEventKey) -> void:
	var own: Dictionary = Save.settings.keys
	own.erase(action)
	if symbol(e) != symbol(default_key(action)):
		own[action] = position_of(e)
	install()


## Vrai si l'une des touches de clavier de l'action est tenue (le plan lit la manette à part).
static func held(action: String) -> float:
	for e in InputMap.action_get_events(action):
		var k := e as InputEventKey
		if k and (Input.is_physical_key_pressed(k.physical_keycode) if k.physical_keycode != 0 else Input.is_key_pressed(k.keycode)):
			return 1.0
	return 0.0


# ---------------------------------------------------------------- manette

static func pad_code(action: String) -> int:
	return int((Save.settings.pad as Dictionary).get(action, PAD[action]))


static func pad_event(code: int) -> InputEvent:
	if code >= AXIS:
		var a := InputEventJoypadMotion.new()
		a.device = -1
		a.axis = ((code - AXIS) >> 1) as JoyAxis
		a.axis_value = 1.0 if code % 2 == 1 else -1.0
		return a
	var b := InputEventJoypadButton.new()
	b.device = -1
	b.button_index = code as JoyButton
	return b


## Code du bouton ou de l'axe actionné, -1 si l'événement ne compte pas (stick droit, léger contact).
static func code_of(e: InputEvent) -> int:
	if e is InputEventJoypadButton and e.is_pressed():
		return (e as InputEventJoypadButton).button_index
	var m := e as InputEventJoypadMotion
	if m and absf(m.axis_value) > 0.65 and not m.axis in [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]:
		return AXIS + m.axis * 2 + int(m.axis_value > 0.0)
	return -1


static func user_of_pad(code: int, but := "") -> String:
	for action: String in ACTIONS:
		if action != but and pad_code(action) == code:
			return action
	return ""


static func set_pad(action: String, code: int) -> void:
	var own: Dictionary = Save.settings.pad
	own.erase(action)
	if code != PAD[action]:
		own[action] = code
	install()


# ---------------------------------------------------------------- échange et retour

static func swap(a: String, b: String, pad: bool) -> void:
	if pad:
		var code := pad_code(a)
		set_pad(a, pad_code(b))
		set_pad(b, code)
	else:
		var e := key_event(a)
		set_key(a, key_event(b))
		set_key(b, e)


static func changed(action: String) -> bool:
	return Save.settings.keys.has(action) or Save.settings.pad.has(action)


## Rend à une action ses touches d'origine. Celle qui les occupait reçoit les siennes en échange.
## Renvoie les actions échangées.
static func reset(action: String) -> PackedStringArray:
	var moved := PackedStringArray()
	var k := user_of_key(default_key(action), action)
	if k != "":
		swap(action, k, false)
		moved.append(k)
	else:
		set_key(action, default_key(action))
	var p := user_of_pad(PAD[action], action)
	if p != "":
		swap(action, p, true)
		if p != k:
			moved.append(p)
	else:
		set_pad(action, PAD[action])
	return moved


static func reset_all() -> void:
	(Save.settings.keys as Dictionary).clear()
	(Save.settings.pad as Dictionary).clear()
	install()


# ---------------------------------------------------------------- noms affichés

## Nom de la touche ou du bouton de l'action, tel qu'il est écrit sur le clavier ou la manette du joueur.
static func name_of(action: String, pad: bool) -> String:
	return pad_name(pad_code(action)) if pad else key_name(key_event(action))


static func key_name(e: InputEventKey) -> String:
	var code := int(e.keycode)
	if e.physical_keycode != 0:
		code = e.physical_keycode if DisplayServer.get_name() == "headless" else int(DisplayServer.keyboard_get_label_from_physical(e.physical_keycode))
	if KEY_NAMES.has(code):
		return KEY_NAMES[code]
	if code >= KEY_KP_0 and code <= KEY_KP_9:
		return "Pavé %d" % (code - KEY_KP_0)
	if code > 32 and code < KEY_SPECIAL:
		return String.chr(code).to_upper()
	return OS.get_keycode_string(code as Key)


static func pad_name(code: int) -> String:
	var sony := false
	for id in Input.get_connected_joypads():
		var n := Input.get_joy_name(id).to_lower()
		sony = sony or n.contains("ps4") or n.contains("ps5") or n.contains("dualsense") or n.contains("dualshock") or n.contains("sony")
	if code == AXIS + JOY_AXIS_TRIGGER_LEFT * 2 + 1:
		return "L2" if sony else "LT"
	if code == AXIS + JOY_AXIS_TRIGGER_RIGHT * 2 + 1:
		return "R2" if sony else "RT"
	if code >= AXIS:
		return {0: "Stick gauche", 1: "Stick droite", 2: "Stick haut", 3: "Stick bas"}.get(code - AXIS, "Axe %d" % ((code - AXIS) >> 1))
	return (SONY_NAMES if sony and SONY_NAMES.has(code) else PAD_NAMES).get(code, "Bouton %d" % code)


# ---------------------------------------------------------------- vibrations

## Vibrations de la manette : neige dure, dérapage, réception, chute. Réglages dans tuning.gd.
static func rumble(s: Skier, delta: float) -> void:
	if Tuning.RUMBLE <= 0.0 or not bool(Save.settings.rumble) or Input.get_connected_joypads().is_empty():
		return
	_shock = maxf(_shock - delta * 3.0, 0.0)
	if s.fall_timer > 0.0 and s.fall_age < 0.1:
		_shock = 1.0
	elif not s.airborne:
		_shock = maxf(_shock, clampf((s.load_ - 1.7) * 0.7, 0.0, 1.0))
	var v := s.speed()
	var fine := 0.0 if s.airborne else s.chatter * 0.35 + clampf(s.slip / 8.0, 0.0, 1.0) * smoothstep(1.0, 6.0, v) * 0.45
	var deep := _shock * 0.9 + (0.0 if s.airborne else s.softness() * smoothstep(4.0, 16.0, v) * absf(s.edge) * 0.25)
	for pad in Input.get_connected_joypads():
		Input.start_joy_vibration(pad, clampf(fine, 0.0, 1.0) * Tuning.RUMBLE, clampf(deep, 0.0, 1.0) * Tuning.RUMBLE, 0.12)
