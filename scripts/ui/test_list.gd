class_name TestList
extends PanelContainer
## The "what to test" list for this build. Open or close it while you play.

const FILE: String = "res://data/what_to_test.txt"
const HEADING := Color(1.0, 0.78, 0.35)


func setup() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := StyleBoxFlat.new()
	back.bg_color = Color(Hud.PANEL, 0.85)
	back.set_corner_radius_all(8)
	back.set_content_margin_all(16)
	add_theme_stylebox_override(&"panel", back)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override(&"separation", 2)
	add_child(lines)
	_line(lines, "What to test   (T closes this)", 19, Hud.INK)
	for text: String in FileAccess.get_file_as_string(FILE).split("\n"):
		var line := text.strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		if line.begins_with("- "):
			_line(lines, line, 16, Hud.INK)
		else:
			_line(lines, line, 17, HEADING)
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	# Beside the mini map.
	offset_right = -270
	offset_left = -270
	offset_top = 92


func _line(into: Control, words: String, size_of_words: int, color: Color) -> void:
	var label := Label.new()
	label.text = words
	label.custom_minimum_size.x = 400
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", size_of_words)
	label.add_theme_color_override(&"font_color", color)
	into.add_child(label)
