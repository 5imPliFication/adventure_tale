extends SceneTree
## Checks res://data for content mistakes. Exit code 1 on errors.
##   godot --headless --path . -s tools/validate_content.gd


func _init() -> void:
	var db := GameDB.load_from_dir("res://data")
	var v := ContentValidator.run(db)
	print("%d classes, %d items, %d traits, %d events" % [db.classes.size(), db.items.size(), db.traits.size(), db.events.size()])
	if not v.report().is_empty():
		print(v.report())
	print("%d errors, %d warnings" % [v.errors.size(), v.warnings.size()])
	quit(0 if v.is_ok() else 1)
