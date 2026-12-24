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
