class_name JsonIO
extends RefCounted
## Crash-safe JSON files: write to .tmp, keep the previous file as .bak, then swap.
## Reading falls back to .bak when the main file is missing or invalid.


static func write_atomic(path: String, data: Dictionary) -> bool:
	var dir := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir) and DirAccess.make_dir_recursive_absolute(dir) != OK:
		push_error("JsonIO: can't create %s" % dir)
		return false
	var tmp := path + ".tmp"
	var bak := path + ".bak"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("JsonIO: can't write %s (%s)" % [tmp, error_string(FileAccess.get_open_error())])
		return false
	f.store_string(JSON.stringify(data, "\t"))
	var write_error := f.get_error()
	f.close()
	if write_error != OK:
		push_error("JsonIO: write failed for %s (%s)" % [tmp, error_string(write_error)])
		return false
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(bak):
			DirAccess.remove_absolute(bak)
		DirAccess.rename_absolute(path, bak)
	var err := DirAccess.rename_absolute(tmp, path)
	if err != OK:
		push_error("JsonIO: can't move %s into place (%s)" % [tmp, error_string(err)])
		return false
	return true


## Returns the parsed object, or null if the file is missing or not a JSON object.
static func read(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else null


## Reads `path`, falling back to its .bak. `is_valid` (Dictionary -> bool) can reject bad data.
## Returns {} if neither file is usable.
static func read_with_backup(path: String, is_valid: Callable = Callable()) -> Dictionary:
	for candidate: String in [path, path + ".bak"]:
		var data: Variant = read(candidate)
		if data == null:
			continue
		if is_valid.is_valid() and not is_valid.call(data):
			push_warning("JsonIO: ignoring invalid save %s" % candidate)
			continue
		return data
	return {}


static func remove_with_backup(path: String) -> void:
	for candidate: String in [path, path + ".bak", path + ".tmp"]:
		if FileAccess.file_exists(candidate):
			DirAccess.remove_absolute(candidate)
