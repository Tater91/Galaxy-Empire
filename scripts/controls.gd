class_name Controls
extends RefCounted
## Default keys. Physical keys are used so other keyboard layouts still work.

const KEYS: Dictionary[StringName, Array] = {
	&"move_forward": [KEY_W, KEY_UP],
	&"move_back": [KEY_S, KEY_DOWN],
	&"move_left": [KEY_A, KEY_LEFT],
	&"move_right": [KEY_D, KEY_RIGHT],
	&"jump": [KEY_SPACE],
	&"sprint": [KEY_SHIFT],
	&"switch_view": [KEY_TAB],
	&"turn_left": [KEY_Q],
	&"turn_right": [KEY_E],
	&"find_me": [KEY_F],
	&"use": [KEY_E],
	&"rotate_piece": [KEY_R],
	&"remove_piece": [KEY_X],
	&"build_1": [KEY_1],
	&"build_2": [KEY_2],
	&"build_3": [KEY_3],
	&"build_4": [KEY_4],
	&"next_tool": [KEY_Q],
	&"call_fight": [KEY_G],
	&"menu": [KEY_ESCAPE],
}


static func register() -> void:
	for action: StringName in KEYS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key: Key in KEYS[action]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			InputMap.action_add_event(action, event)
	if not InputMap.has_action(&"dig"):
		InputMap.add_action(&"dig")
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event(&"dig", click)
