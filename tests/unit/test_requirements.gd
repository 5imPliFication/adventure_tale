extends TestCase


func test_empty_requirements_pass() -> void:
	var db := make_db()
	check(Requirements.is_met({}, make_run(db), db), "empty")


func test_each_key() -> void:
	var db := make_db()
	var run := make_run(db)  # fighter, level 1, STR 15, 10 gold, sword, tough
	var cases := [
		[{"class": "fighter"}, true], [{"class": ["rogue", "fighter"]}, true], [{"class": "rogue"}, false],
		[{"min_level": 1}, true], [{"min_level": 2}, false],
		[{"max_level": 1}, true], [{"max_level": 0}, false],
		[{"stats": {"STR": 15}}, true], [{"stats": {"STR": 16}}, false],
		[{"gold": 10}, true], [{"gold": 11}, false],
		[{"items": "sword"}, true], [{"items": ["sword", "charm"]}, false],
		[{"no_items": "charm"}, true], [{"no_items": "sword"}, false],
		[{"traits": "tough"}, true], [{"traits": "limp"}, false],
		[{"no_traits": "limp"}, true], [{"no_traits": "tough"}, false],
		[{"flags": "k"}, false], [{"no_flags": "k"}, true],
		[{"turn_min": 0}, true], [{"turn_min": 1}, false],
		[{"turn_max": 0}, true],
	]
	for c: Array in cases:
		check_eq(Requirements.is_met(c[0], run, db), c[1], str(c[0]))
	run.set_flag("k")
	check(Requirements.is_met({"flags": "k"}, run, db), "flag set")
	check(not Requirements.is_met({"no_flags": ["k"]}, run, db), "no_flags with flag set")


func test_all_keys_must_pass() -> void:
	var db := make_db()
	check(not Requirements.is_met({"gold": 1, "class": "rogue"}, make_run(db), db), "AND")


func test_any() -> void:
	var db := make_db()
	var run := make_run(db)
	check(Requirements.is_met({"any": [{"class": "rogue"}, {"gold": 5}]}, run, db), "second option passes")
	check(not Requirements.is_met({"any": [{"class": "rogue"}, {"gold": 500}]}, run, db), "none pass")
	check_eq(Requirements.failure_reason({"any": [{"class": "rogue"}, {"gold": 500}]}, run, db), "Requires Rogue", "reports first reason")


func test_reasons_are_readable() -> void:
	var db := make_db()
	var run := make_run(db)
	check_eq(Requirements.failure_reason({"gold": 50}, run, db), "Requires 50 gold", "gold")
	check_eq(Requirements.failure_reason({"items": "charm"}, run, db), "Requires Charm", "item uses display name")
	check_eq(Requirements.failure_reason({"flags": "secret"}, run, db), "Locked", "flags don't spoil")


func test_unknown_key_fails_closed() -> void:
	var db := make_db()
	check(not Requirements.is_met({"golld": 1}, make_run(db), db), "typo fails rather than silently passing")
