class_name SaveFile
extends RefCounted
## Reads and writes the saved game as plain text. The last good save is always kept
## as a backup, so a crash or power cut while saving can't lose the outpost.

const VERSION: int = 1


static func write(path: String, data: Dictionary) -> Error:
	data["version"] = VERSION
	var fresh := path + ".new"
	var file := FileAccess.open(fresh, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var stored := file.store_string(JSON.stringify(data, "\t"))
	file.close()
	if not stored or _parse(fresh).is_empty():
		return ERR_FILE_CANT_WRITE
	if not _parse(path).is_empty():
		var kept := DirAccess.rename_absolute(path, path + ".backup")
		if kept != OK:
			return kept
	return DirAccess.rename_absolute(fresh, path)


## The saved game, or the backup if the save is damaged. Empty if there is neither.
static func read(path: String) -> Dictionary:
	var data := _parse(path)
	if not data.is_empty():
		return data
	if FileAccess.file_exists(path):
		push_warning("The saved game could not be read. Trying the backup.")
		DirAccess.rename_absolute(path, path + ".damaged")
	return _parse(path + ".backup")


## Puts the saved game aside so the next start is a fresh one. The newest copy is kept
## beside it with ".old" on the end.
static func set_aside(path: String) -> Error:
	for copy: String in [path + ".backup", path]:
		if FileAccess.file_exists(copy):
			var moved := DirAccess.rename_absolute(copy, path + ".old")
			if moved != OK:
				return moved
	return OK


static func number(data: Dictionary, key: String, fallback: float = 0.0) -> float:
	var value: Variant = data.get(key)
	return float(value) if (value is float or value is int) and is_finite(value) else fallback


static func whole(data: Dictionary, key: String) -> int:
	return int(number(data, key))


static func numbers(data: Dictionary, key: String) -> Array[float]:
	var result: Array[float] = []
	var value: Variant = data.get(key)
	if value is Array:
		for item: Variant in value as Array:
			if not (item is float or item is int):
				return []
			result.append(float(item))
	return result


static func _parse(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var reader := JSON.new()
	if reader.parse(FileAccess.get_file_as_string(path)) != OK or not reader.data is Dictionary:
		return {}
	var data: Dictionary = reader.data
	return data if whole(data, "version") == VERSION else {}
