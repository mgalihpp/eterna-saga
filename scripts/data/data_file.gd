class_name DataFile
## Reads one JSON game data file (res://data/*.json). Broken data is a content bug,
## so it fails loudly with the file and line instead of limping on.
## JSON is not a Godot resource: an export preset needs "*.json" in its non-resource filter.


static func read(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("DataFile: cannot read %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return {}
	var json := JSON.new()
	if json.parse(text) != OK:
		push_error("DataFile: %s line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return {}
	if not json.data is Dictionary:
		push_error("DataFile: %s must hold a JSON object at the top" % path)
		return {}
	return json.data


## JSON numbers arrive as floats; game stats are ints.
static func ints(values: Array) -> Array[int]:
	var out: Array[int] = []
	for v in values:
		out.append(int(v))
	return out
