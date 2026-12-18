class_name FaceData
extends RefCounted
## Loads the shared face part tables (data/faces/face_parts.json) once and caches them.
## The same JSON file drives the Python reference renderer, so both draw identical faces.

const DATA_PATH := "res://data/faces/face_parts.json"

static var _data: Dictionary = {}


static func get_data() -> Dictionary:
	if _data.is_empty():
		var file := FileAccess.open(DATA_PATH, FileAccess.READ)
		if file == null:
			push_error("FaceData: cannot open %s" % DATA_PATH)
			return {}
		var parsed = JSON.parse_string(file.get_as_text())
		if parsed is Dictionary:
			_data = parsed
		else:
			push_error("FaceData: %s is not valid JSON" % DATA_PATH)
	return _data


## Names of every option in a part table, in file order (e.g. "hairstyles", "eyes").
static func names(table: String) -> Array:
	var d: Dictionary = get_data().get(table, {})
	return d.keys()


static func color_from(c) -> int:
	return (int(c[0]) << 16) | (int(c[1]) << 8) | int(c[2])
