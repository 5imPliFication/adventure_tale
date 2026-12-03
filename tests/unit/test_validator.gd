extends TestCase


func _errors_for(db: GameDB) -> String:
	return "\n".join(PackedStringArray(ContentValidator.run(db).errors))


func test_fixture_db_is_clean() -> void:
	var v := ContentValidator.run(make_db())
	check(v.is_ok(), "fixture errors:\n" + v.report())


func test_real_content_is_clean() -> void:
	var v := ContentValidator.run(GameDB.load_from_dir("res://data"))
	check(v.is_ok(), "res://data errors:\n" + v.report())
	check(v.warnings.is_empty(), "res://data warnings:\n" + v.report())


func test_catches_typos_and_dangling_links() -> void:
	var db := make_db()
	var trap: Dictionary = db.events["trap"]
	trap["choices"][0]["failure"]["next"] = "nowhere"
	trap["choices"][0]["check"]["stat"] = "STRENGTH"
	trap["choices"][3]["outcome"]["effects"]["golds"] = 5
	trap["choices"][1]["requires"]["golld"] = 1
	trap["choices"][1]["labl"] = "x"
	var errors := _errors_for(db)
	check(errors.contains("unknown event 'nowhere'"), "dangling next")
	check(errors.contains("'STRENGTH' is not an ability"), "bad stat")
	check(errors.contains("unknown effect 'golds'"), "effect typo")
	check(errors.contains("unknown requirement 'golld'"), "requirement typo")
	check(errors.contains("unknown key 'labl'"), "choice key typo")


func test_catches_stuck_events() -> void:
	var db := make_db()
	db.events["single"]["choices"][0]["requires"] = {"gold": 999}
	check(_errors_for(db).contains("player can get stuck"), "all choices gated")


func test_catches_bad_amounts_and_dc() -> void:
	var db := make_db()
	var trap: Dictionary = db.events["trap"]
	trap["choices"][0]["success"]["effects"]["hp"] = "a lot"
	trap["choices"][0]["check"]["dc"] = 75
	var errors := _errors_for(db)
	check(errors.contains("must be a whole number or dice"), "bad amount")
	check(errors.contains("'dc' must be a number from 1 to 60"), "bad dc")


func test_catches_bad_ids_and_end_reasons() -> void:
	var db := make_db()
	db.events["trap"]["choices"][3]["outcome"]["effects"]["end_run"] = "ascended"
	db.events["trap"]["choices"][3]["outcome"]["effects"]["add_items"] = ["excalibur"]
	db.classes["rogue"]["starting_traits"] = ["ghost"]
	var errors := _errors_for(db)
	check(errors.contains("'ascended' is not in rules.end_reasons"), "end reason")
	check(errors.contains("unknown item 'excalibur'"), "item id")
	check(errors.contains("unknown trait 'ghost'"), "trait id")


func test_catches_check_shape_mistakes() -> void:
	var db := make_db()
	var trap: Dictionary = db.events["trap"]
	trap["choices"][0].erase("failure")
	trap["choices"][3]["success"] = {"text": "?"}
	var errors := _errors_for(db)
	check(errors.contains("needs a 'failure' object"), "missing failure")
	check(errors.contains("has 'success'/'failure' but no 'check'"), "success without check")


func test_catches_bad_rules() -> void:
	var db := make_db()
	db.rules["standard_array"] = [15, 14]
	db.rules["xp_thresholds"] = [0, 100, 50]
	db.rules["fallback_event"] = "single"  # 'once' fallback could run out
	db.classes["rogue"]["stat_priority"] = ["DEX", "DEX", "CHA", "CON", "WIS", "STR"]
	var errors := _errors_for(db)
	check(errors.contains("standard_array"), "array size")
	check(errors.contains("strictly increasing"), "xp order")
	check(errors.contains("fallback event must not be 'once'"), "fallback once")
	check(errors.contains("every ability exactly once"), "priority")


func test_warns_on_unreachable_and_unset_flags() -> void:
	var db := make_db()
	db.events["orphan"] = {"id": "orphan", "title": "O", "text": "O", "chain_only": true,
		"choices": [{"label": "Ok", "outcome": {"text": "Ok."}}]}
	db.event_ids.append("orphan")
	var v := ContentValidator.run(db)
	var warnings := "\n".join(PackedStringArray(v.warnings))
	check(warnings.contains("event orphan: 'chain_only' but no outcome leads to it"), "unreachable")
	check(warnings.contains("requires flag 'key', which nothing sets"), "flag never set")


func test_reports_load_errors() -> void:
	var db := GameDB.load_from_dir("res://tests/does_not_exist")
	check(not ContentValidator.run(db).is_ok(), "missing files are errors")
