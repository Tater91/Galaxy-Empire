class_name Settings
extends RefCounted
## The player's own choices, kept between sessions.

const PATH: String = "user://settings.cfg"

var mouse_sensitivity: float = 1.0
var lift_time: float = 0.9
var volume: float = 0.7


func load_from_disk() -> void:
	var file := ConfigFile.new()
	if file.load(PATH) != OK:
		return
	mouse_sensitivity = clampf(float(file.get_value("play", "mouse_sensitivity", mouse_sensitivity)), 0.2, 3.0)
	lift_time = clampf(float(file.get_value("play", "lift_time", lift_time)), 0.2, 2.5)

	volume = clampf(float(file.get_value("play", "volume", volume)), 0.0, 1.0)


func save_to_disk() -> void:
	var file := ConfigFile.new()
	file.set_value("play", "mouse_sensitivity", mouse_sensitivity)
	file.set_value("play", "lift_time", lift_time)
	file.set_value("play", "volume", volume)
	var result := file.save(PATH)
	if result != OK:
		push_warning("Could not save settings: %s" % error_string(result))
