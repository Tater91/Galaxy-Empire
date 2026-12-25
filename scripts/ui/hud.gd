class_name Hud
extends CanvasLayer
## On-screen words: what to try next, which keys work, and the pause menu.

signal resumed
signal quit_asked
signal start_over_asked

const INK := Color(0.92, 0.97, 0.94)
const PANEL := Color(0.05, 0.08, 0.10, 0.72)
const FIRST_PERSON_KEYS: String = "WASD walk   |   Shift run   |   Space jump   |   Hold click dig or shoot   |   Q swap tool   |   C scan   |   E use   |   1-5 build   |   X take down   |   H repair   |   G fight   |   Tab camera   |   T tests"
const OVERHEAD_KEYS: String = "WASD slide   |   Wheel zoom   |   Hold wheel to turn   |   C scan   |   F find yourself   |   Left-click pick   |   Right-click send   |   1-5 build   |   X take down   |   Tab drop in   |   T tests"
const BUILDING_KEYS: String = "Left-click put it down   |   R turn it   |   V %s   |   Right-click to stop   |   Tab switch view"
const DRAGGING_KEYS: String = "Let go to build it   |   R lock a corner here   |   Right-click to cancel"
const NOTE_TIME: float = 2.5

var _task: Label
var _keys: Label
var _status: Label
var _dot: ColorRect
var _menu: Control
var _settings: Settings
var _prompt: Label
## Follows the pointer from above, with the price of the run you are dragging out.
var _tag: Label
var _note: Label
var _note_left: float = 0.0
var _overhead: bool = false
var _building: bool = false
var _free: bool = false
## The piece in hand can be dragged out into a run.
var _dragging: bool = false
var _runs: bool = false
var _start_over: Button
var _fight_warning: Label
var _cards: Dictionary[Blueprint, Label] = {}
## The row of wall pieces, shown while one of them is picked.
var _shapes: HBoxContainer
var _shape_cards: Dictionary[Blueprint, Label] = {}


func setup(settings: Settings, blueprints: Array[Blueprint]) -> void:
	_settings = settings
	process_mode = Node.PROCESS_MODE_ALWAYS
	_task = _words(24, Control.PRESET_CENTER_TOP, Vector2(0, 28))
	_keys = _words(17, Control.PRESET_CENTER_BOTTOM, Vector2(0, -24))
	_status = _words(19, Control.PRESET_TOP_LEFT, Vector2(28, 92))
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_prompt = _words(20, Control.PRESET_CENTER, Vector2(0, 70))
	_note = _words(20, Control.PRESET_CENTER_TOP, Vector2(0, 92))
	_note.visible = false
	_tag = _words(20, Control.PRESET_TOP_LEFT, Vector2.ZERO)
	_tag.visible = false
	show_prompt("")
	_build_cards(blueprints)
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


func _process(delta: float) -> void:
	_note_left -= delta
	_note.visible = _note_left > 0.0 and not _note.text.is_empty()


func show_view(overhead: bool) -> void:
	_overhead = overhead
	_dot.visible = not overhead
	_update_keys()


## Lights up the piece being placed and grays out what you can't pay for yet.
func show_choice(chosen: Blueprint, state: OutpostState, free: bool, dragging: bool = false) -> void:
	_dragging = dragging
	_building = chosen != null
	_free = free
	_runs = chosen != null and chosen.kind == Blueprint.WALL
	_shapes.visible = chosen != null and _shape_cards.has(chosen)
	_update_keys()
	for blueprint: Blueprint in _cards:
		var card := _cards[blueprint]
		var picked := chosen != null and (chosen == blueprint or chosen in blueprint.shapes)
		card.modulate.a = 1.0 if state.can_afford(blueprint) else 0.45
		card.add_theme_color_override(&"font_color", Color(1.0, 0.78, 0.35) if picked else INK)
	for shape: Blueprint in _shape_cards:
		_shape_cards[shape].modulate.a = 1.0 if state.can_afford(shape) else 0.45
		_shape_cards[shape].add_theme_color_override(&"font_color", Color(1.0, 0.78, 0.35) if shape == chosen else INK)


## What the thing in front of you does. Empty hides it.
func show_prompt(text: String) -> void:
	_prompt.visible = not text.is_empty()
	if _prompt.text != text:
		_prompt.text = text


## Words beside a spot on the screen. Empty hides them.
func show_tag(text: String, spot: Vector2) -> void:
	_tag.visible = not text.is_empty()
	if _tag.text != text:
		_tag.text = text
		_tag.reset_size()
	var room := _tag.get_viewport_rect().size - _tag.size - Vector2(8, 8)
	_tag.position = (spot + Vector2(28, 28)).min(room)


## A short message that goes away by itself. Empty clears the last one.
func show_note(text: String, seconds: float = NOTE_TIME) -> void:
	# A short nudge must not wipe out a warning you are still reading.
	if text.is_empty() and _note_left > NOTE_TIME:
		return
	_note.text = text
	_note_left = seconds


func _update_keys() -> void:
	var building := BUILDING_KEYS % ("back to the grid" if _free else "place freely")
	if _dragging:
		building = DRAGGING_KEYS
	elif _runs:
		building = building.replace("put it down", "or drag a run")
	if _shapes.visible and _overhead and not _dragging:
		building += "   |   Ctrl + wheel zoom"
	_keys.text = building if _building else (OVERHEAD_KEYS if _overhead else FIRST_PERSON_KEYS)


func show_task(text: String) -> void:
	_task.text = text


func show_status(text: String) -> void:
	_status.text = text


func show_menu(open: bool, fighting: bool) -> void:
	_menu.visible = open
	_fight_warning.visible = fighting
	_start_over.text = "Start over"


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
	_slider(column, "Sound: %.1f", 0.0, 1.0, _settings.volume, func(value: float) -> void:
		_settings.volume = value
		Sounds.set_volume(value))
	_button(column, "Back to the game", resumed.emit)
	_start_over = _button(column, "Start over", _ask_start_over)
	_button(column, "Save and quit", quit_asked.emit)
	_fight_warning = Label.new()
	_fight_warning.text = "Quit during a fight and you come back to just before it."
	_fight_warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_fight_warning)
	_menu.visible = false


## The first press only asks, so one stray click can't wipe the outpost.
func _ask_start_over() -> void:
	if _start_over.text == "Start over":
		_start_over.text = "Click again to clear your outpost"
	else:
		start_over_asked.emit()


func _build_cards(blueprints: Array[Blueprint]) -> void:
	var row := _card_row(76)
	_shapes = _card_row(156)
	for blueprint: Blueprint in blueprints:
		_cards[blueprint] = _card(row, "%d  %s\n%s" % [_cards.size() + 1, blueprint.title, blueprint.price()])
		if blueprint.shapes.is_empty():
			continue
		_card(_shapes, "Mouse wheel")
		for shape: Blueprint in blueprint.shapes:
			var title := "Straight" if shape == blueprint else shape.title
			_shape_cards[shape] = _card(_shapes, title if shape.plates == blueprint.plates else "%s, %s" % [title, shape.price()])


func _card_row(up: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	row.position.y -= up
	return row


func _card(row: HBoxContainer, text: String) -> Label:
	var card := _words(18, Control.PRESET_TOP_LEFT, Vector2.ZERO)
	card.text = text
	card.reparent(row, false)
	return card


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


func _button(column: Control, text: String, on_press: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override(&"font_size", 21)
	button.custom_minimum_size.y = 48
	button.pressed.connect(on_press)
	column.add_child(button)
	return button
