extends Node
## Reads and writes the run save (one adventurer in progress) and the meta save (across runs).
## Files are versioned; older versions are migrated before use.


func has_run() -> bool:
	return not load_run_data().is_empty()


func save_run(data: Dictionary) -> bool:
	var payload := data.duplicate(true)
	payload["version"] = Config.SAVE_VERSION
	return JsonIO.write_atomic(Config.run_save_path, payload)


## Returns {} if there is no usable save.
func load_run_data() -> Dictionary:
	return _migrate(JsonIO.read_with_backup(Config.run_save_path, _is_supported_run))


func clear_run() -> void:
	JsonIO.remove_with_backup(Config.run_save_path)


func save_meta(meta: MetaState) -> bool:
	var payload := meta.to_dict()
	payload["version"] = Config.SAVE_VERSION
	return JsonIO.write_atomic(Config.meta_save_path, payload)


func load_meta() -> MetaState:
	return MetaState.from_dict(_migrate(JsonIO.read_with_backup(Config.meta_save_path, _is_supported)))


func _is_supported_run(data: Dictionary) -> bool:
	return _is_supported(data) and int(data.get("version", 0)) >= Config.MIN_RUN_SAVE_VERSION


func _is_supported(data: Dictionary) -> bool:
	var version := int(data.get("version", 0))
	return version >= 1 and version <= Config.SAVE_VERSION


## Upgrades old save layouts step by step. Add `if version == N: ...; version = N + 1` blocks here.
func _migrate(data: Dictionary) -> Dictionary:
	return data
