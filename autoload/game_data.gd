extends Node
## Loads and validates all content at startup. Everything reads content through `GameData.db`.

var db: GameDB


func _ready() -> void:
	db = GameDB.load_from_dir(Config.DATA_DIR)
	var result := ContentValidator.run(db)
	for e: String in result.errors:
		push_error("Content: " + e)
	for w: String in result.warnings:
		push_warning("Content: " + w)
	print("GameData: %d classes, %d items, %d traits, %d events (%d errors, %d warnings)" % [
		db.classes.size(), db.items.size(), db.traits.size(), db.events.size(),
		result.errors.size(), result.warnings.size()])
