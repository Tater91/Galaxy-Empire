class_name Hud
extends CanvasLayer
## On-screen words: what to try next, which keys work, and the pause menu.

signal resumed
signal quit_asked

const INK := Color(0.92, 0.97, 0.94)
const PANEL := Color(0.05, 0.08, 0.10, 0.72)
const FIRST_PERSON_KEYS: String = "WASD walk   |   Shift run   |   Space jump   |   Tab lift the camera   |   Esc menu"
const OVERHEAD_KEYS: String = "WASD slide   |   Wheel zoom   |   Q E turn   |   F find yourself   |   Left-click pick   |   Right-click send   |   Tab drop back in"

var _task: Label
var _keys: Label
var _status: Label
var _dot: ColorRect
var _menu: Control
var _settings: Settings


func setup(settings: Settings) -> void:
	_settings = settings
	process_mode = Node.PROCESS_MODE_ALWAYS
	_task = _words(24, Control.PRESET_CENTER_TOP, Vector2(0, 28))
	_keys = _words(17, Control.PRESET_CENTER_BOTTOM, Vector2(0, -24))
	_status = _words(19, Control.PRESET_TOP_LEFT, Vector2(28, 28))
	_dot = ColorRect.new()
	_dot.color = INK
	_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dot)
	_dot.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_dot.offset_left = -2
	_dot.offset_top = -2
	_dot.offset_right = 2
	_dot.offset_bottom = 2
	_build_menu()


func show_view(overhead: bool) -> void:
	_dot.visible = not overhead
	_keys.text = OVERHEAD_KEYS if overhead else FIRST_PERSON_KEYS


func show_task(text: String) -> void:
	_task.text = text


func show_status(text: String) -> void:
	_status.text = text


func show_menu(open: bool) -> void:
	_menu.visible = open


func _words(size: int, corner: Control.LayoutPreset, shift: Vector2) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override(&"font_size", size)
	label.add_theme_color_override(&"font_color", INK)
	var back := StyleBoxFlat.new()
	back.bg_color = PANEL
	back.set_corner_radius_all(8)
	back.content_margin_left = 16
	back.content_margin_right = 16
	back.content_margin_top = 8
	back.content_margin_bottom = 8
	label.add_theme_stylebox_override(&"normal", back)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	label.set_anchors_and_offsets_preset(corner)
	if corner == Control.PRESET_TOP_LEFT:
		label.grow_horizontal = Control.GROW_DIRECTION_END
	else:
		label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.grow_vertical = Control.GROW_DIRECTION_BEGIN if corner == Control.PRESET_CENTER_BOTTOM else Control.GROW_DIRECTION_END
	label.position += shift
	return label


func _build_menu() -> void:
	_menu = ColorRect.new()
	(_menu as ColorRect).color = Color(0.02, 0.03, 0.05, 0.65)
	add_child(_menu)
	_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var middle := CenterContainer.new()
	_menu.add_child(middle)
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(440, 0)
	column.add_theme_constant_override(&"separation", 14)
	middle.add_child(column)
	var title := Label.new()
	title.text = "Paused"
	title.add_theme_font_size_override(&"font_size", 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	_slider(column, "Mouse speed: %.1f", 0.2, 3.0, _settings.mouse_sensitivity, func(value: float) -> void: _settings.mouse_sensitivity = value)
	_slider(column, "Camera lift time: %.1f seconds", 0.2, 2.5, _settings.lift_time, func(value: float) -> void: _settings.lift_time = value)
	_button(column, "Back to the game", resumed.emit)
	_button(column, "Quit", quit_asked.emit)
	_menu.visible = false


func _slider(column: Control, text: String, low: float, high: float, value: float, on_change: Callable) -> void:
	var label := Label.new()
	label.text = text % value
	label.add_theme_font_size_override(&"font_size", 19)
	column.add_child(label)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = 0.1
	slider.value = value
	slider.custom_minimum_size.y = 26
	slider.value_changed.connect(func(new_value: float) -> void:
		label.text = text % new_value
		on_change.call(new_value))
	column.add_child(slider)


func _button(column: Control, text: String, on_press: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override(&"font_size", 21)
	button.custom_minimum_size.y = 48
	button.pressed.connect(on_press)
	column.add_child(button)
