class_name GameInput
extends RefCounted
## Actions du jeu, clavier et manette. Les déplacements suivent la position des touches (ZQSD en AZERTY).

const MOVES := {
	"steer_left": [KEY_A, KEY_LEFT], "steer_right": [KEY_D, KEY_RIGHT],
	"tuck": [KEY_W, KEY_UP], "brake": [KEY_S, KEY_DOWN],
}
const LETTERS := {
	"jump": [KEY_SPACE, JOY_BUTTON_A], "interact": [KEY_E, JOY_BUTTON_X], "skins": [KEY_F, JOY_BUTTON_Y],
	"map": [KEY_M, JOY_BUTTON_BACK], "journal": [KEY_J, JOY_BUTTON_DPAD_UP], "photo": [KEY_P, JOY_BUTTON_DPAD_RIGHT],
	"camera": [KEY_C, JOY_BUTTON_RIGHT_STICK], "respawn": [KEY_R, JOY_BUTTON_DPAD_DOWN], "pause": [KEY_ESCAPE, JOY_BUTTON_START],
	"help": [KEY_H, JOY_BUTTON_DPAD_LEFT],
}
const AXES := {
	"steer_left": [JOY_AXIS_LEFT_X, -1.0], "steer_right": [JOY_AXIS_LEFT_X, 1.0],
	"tuck": [JOY_AXIS_TRIGGER_RIGHT, 1.0], "brake": [JOY_AXIS_TRIGGER_LEFT, 1.0],
	"look_left": [JOY_AXIS_RIGHT_X, -1.0], "look_right": [JOY_AXIS_RIGHT_X, 1.0],
	"look_up": [JOY_AXIS_RIGHT_Y, -1.0], "look_down": [JOY_AXIS_RIGHT_Y, 1.0],
}

static var _shock := 0.0


static func install() -> void:
	if InputMap.has_action("tuck"):
		return
	for action: String in MOVES:
		_ensure(action)
		for i in 2:
			var e := InputEventKey.new()
			if i == 0:
				e.physical_keycode = MOVES[action][0]
			else:
				e.keycode = MOVES[action][1]
			InputMap.action_add_event(action, e)
	for action: String in LETTERS:
		_ensure(action)
		var e := InputEventKey.new()
		e.keycode = LETTERS[action][0]
		InputMap.action_add_event(action, e)
		var j := InputEventJoypadButton.new()
		j.device = -1
		j.button_index = LETTERS[action][1]
		InputMap.action_add_event(action, j)
	for action: String in AXES:
		_ensure(action)
		var a := InputEventJoypadMotion.new()
		a.device = -1
		a.axis = AXES[action][0]
		a.axis_value = AXES[action][1]
		InputMap.action_add_event(action, a)
	# Godot n'associe pas ces deux boutons aux menus par défaut.
	for pair: Array in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var b := InputEventJoypadButton.new()
		b.device = -1
		b.button_index = pair[1]
		if not InputMap.action_has_event(pair[0], b):
			InputMap.action_add_event(pair[0], b)


## Vibrations de la manette : neige dure, dérapage, réception, chute. Réglages dans tuning.gd.
static func rumble(s: Skier, delta: float) -> void:
	if Tuning.RUMBLE <= 0.0 or not float(Save.settings.camera_shake) or Input.get_connected_joypads().is_empty():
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


static func _ensure(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.18)
