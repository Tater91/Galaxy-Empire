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
	&"find_me": [KEY_F],
	&"use": [KEY_E],
	&"scan": [KEY_C],
	&"rotate_piece": [KEY_R],
	&"free_place": [KEY_V],
	&"remove_piece": [KEY_X],
	&"build_1": [KEY_1],
	&"build_2": [KEY_2],
	&"build_3": [KEY_3],
	&"build_4": [KEY_4],
	&"next_tool": [KEY_Q],
	&"call_fight": [KEY_G],
	&"build_5": [KEY_5],
	&"repair": [KEY_H],
	&"test_list": [KEY_T],
	&"globe": [KEY_M],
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
	_add_click(&"dig", MOUSE_BUTTON_LEFT)
	_add_click(&"turn_camera", MOUSE_BUTTON_MIDDLE)


static func _add_click(action: StringName, button: MouseButton) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	var click := InputEventMouseButton.new()
	click.button_index = button
	InputMap.action_add_event(action, click)
