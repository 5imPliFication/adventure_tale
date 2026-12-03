class_name GameDB
extends RefCounted
## Read-only content database, loaded once from JSON in a data directory.
## Problems found while loading go into `load_errors`; ContentValidator checks the rest.

var rules: Dictionary = {}
var classes: Dictionary = {}
var items: Dictionary = {}
var traits: Dictionary = {}
var events: Dictionary = {}
var enemies: Dictionary = {}
## Combat actions (attacks, spells, heals) that classes list in "combat_actions".
var actions: Dictionary = {}
var shops: Dictionary = {}
var statuses: Dictionary = {}
var races: Dictionary = {}
var companions: Dictionary = {}
var journal: Dictionary = {}
## Race ids in file order (for menus).
var race_order: Array[String] = []
## Class ids in file order (for menus).
var class_order: Array[String] = []
## Event ids sorted alphabetically, so event selection never depends on file load order.
var event_ids: Array[String] = []
var load_errors: Array[String] = []


static func load_from_dir(dir: String) -> GameDB:
	var db := GameDB.new()
	var rules_data: Variant = db._read_json(dir.path_join("rules.json"))
	if rules_data is Dictionary:
		db.rules = rules_data
	elif rules_data != null:
		db.load_errors.append("rules.json: expected an object")
	db._load_list(dir.path_join("classes.json"), db.classes, db.class_order)
	db._load_list(dir.path_join("items.json"), db.items, [])
	db._load_list(dir.path_join("traits.json"), db.traits, [])
	db._load_list(dir.path_join("enemies.json"), db.enemies, [])
	db._load_list(dir.path_join("actions.json"), db.actions, [])
	db._load_list(dir.path_join("shops.json"), db.shops, [])
	db._load_list(dir.path_join("statuses.json"), db.statuses, [])
	db._load_list(dir.path_join("races.json"), db.races, db.race_order)
	db._load_list(dir.path_join("companions.json"), db.companions, [])
	db._load_list(dir.path_join("journal.json"), db.journal, [])
	var events_dir := dir.path_join("events")
	if not DirAccess.dir_exists_absolute(events_dir):
		db.load_errors.append("Missing events folder: %s" % events_dir)
		return db
	var files := Array(DirAccess.get_files_at(events_dir))
	files.sort()
	for file: String in files:
		if file.get_extension() == "json":
			db._load_list(events_dir.path_join(file), db.events, [])
	db.event_ids.assign(db.events.keys())
	db.event_ids.sort()
	return db


func rule(key: String, default: Variant = null) -> Variant:
	return rules.get(key, default)


func abilities() -> Array[String]:
	var out: Array[String] = []
	out.assign(rules.get("abilities", []))
	return out


func ability_name(stat: String) -> String:
	return str(rules.get("ability_names", {}).get(stat, stat))


func class_def(id: String) -> Dictionary:
	return classes.get(id, {})


func item_def(id: String) -> Dictionary:
	return items.get(id, {})


func trait_def(id: String) -> Dictionary:
	return traits.get(id, {})


func event_def(id: String) -> Dictionary:
	return events.get(id, {})


func enemy_def(id: String) -> Dictionary:
	return enemies.get(id, {})


func action_def(id: String) -> Dictionary:
	return actions.get(id, {})


func shop_def(id: String) -> Dictionary:
	return shops.get(id, {})


func status_def(id: String) -> Dictionary:
	return statuses.get(id, {})


func race_def(id: String) -> Dictionary:
	return races.get(id, {})


func companion_def(id: String) -> Dictionary:
	return companions.get(id, {})


func status_name(id: String, level: int = 1) -> String:
	var name := str(status_def(id).get("name", id))
	return name if level <= 1 else "%s %s" % [name, Passives.roman(level)]


func class_display_name(id: String) -> String:
	return str(class_def(id).get("name", id))


func item_name(id: String) -> String:
	return str(item_def(id).get("name", id))


func trait_name(id: String) -> String:
	return str(trait_def(id).get("name", id))


func _load_list(path: String, into: Dictionary, order: Array) -> void:
	var data: Variant = _read_json(path)
	if data == null:
		return
	if not data is Array:
		load_errors.append("%s: expected an array of objects" % path.get_file())
		return
	for entry: Variant in data:
		if not entry is Dictionary or not entry.get("id") is String or str(entry["id"]).is_empty():
			load_errors.append("%s: every entry needs a non-empty string 'id'" % path.get_file())
			continue
		var id: String = entry["id"]
		if into.has(id):
			load_errors.append("%s: duplicate id '%s'" % [path.get_file(), id])
			continue
		entry["_source"] = path.get_file()
		into[id] = entry
		order.append(id)


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		load_errors.append("Missing data file: %s" % path)
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		load_errors.append("%s:%d: %s" % [path.get_file(), json.get_error_line(), json.get_error_message()])
		return null
	return json.data
