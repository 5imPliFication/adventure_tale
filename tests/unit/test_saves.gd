extends TestCase

const DIR := "user://test_saves"


func _path(name: String) -> String:
	JsonIO.remove_with_backup(DIR.path_join(name))
	return DIR.path_join(name)


func test_write_then_read() -> void:
	var path := _path("a.json")
	check(JsonIO.write_atomic(path, {"version": 1, "x": 5}), "written")
	check_eq(JsonIO.read_with_backup(path).get("x"), 5, "read back")
	check(not FileAccess.file_exists(path + ".tmp"), "no tmp left behind")


func test_second_write_keeps_backup() -> void:
	var path := _path("b.json")
	JsonIO.write_atomic(path, {"n": 1})
	JsonIO.write_atomic(path, {"n": 2})
	check_eq(JsonIO.read(path)["n"], 2, "latest")
	check_eq(JsonIO.read(path + ".bak")["n"], 1, "previous kept as backup")


func test_corrupt_main_falls_back_to_backup() -> void:
	var path := _path("c.json")
	JsonIO.write_atomic(path, {"n": 1})
	JsonIO.write_atomic(path, {"n": 2})
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{ not json")
	f.close()
	check_eq(JsonIO.read_with_backup(path).get("n"), 1, "backup used")


func test_validator_rejects_and_falls_back() -> void:
	var path := _path("d.json")
	JsonIO.write_atomic(path, {"version": 1})
	JsonIO.write_atomic(path, {"version": 99})
	var only_v1 := func(d: Dictionary) -> bool: return int(d.get("version", 0)) == 1
	check_eq(JsonIO.read_with_backup(path, only_v1).get("version"), 1, "unsupported version skipped")


func test_missing_and_remove() -> void:
	var path := _path("e.json")
	check(JsonIO.read_with_backup(path).is_empty(), "missing = {}")
	JsonIO.write_atomic(path, {"n": 1})
	JsonIO.write_atomic(path, {"n": 2})
	JsonIO.remove_with_backup(path)
	check(not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak"), "both removed")


func test_run_state_round_trip() -> void:
	var db := make_db()
	var run := make_run(db)
	run.set_flag("met_wizard")
	run.mark_presented("trap", 3)
	run.turn = 7
	run.pending_next = "aftermath"
	run.last_outcome = {"text": "hi", "log": ["+1 XP"]}
	run.rng_seed = -9007199254740993  # beyond float precision on purpose
	run.rng_state = 9223372036854775807
	var back := RunState.from_dict(JSON.parse_string(JSON.stringify(run.to_dict())))
	check(back != null, "parsed")
	check_eq(back.to_dict(), run.to_dict(), "identical")
	check_eq(back.rng_seed, run.rng_seed, "64-bit seed exact")
	check_eq(back.rng_state, run.rng_state, "64-bit state exact")


func test_run_state_rejects_malformed() -> void:
	check(RunState.from_dict({}) == null, "empty")
	var run := make_run(make_db()).to_dict()
	run["phase"] = "dancing"
	check(RunState.from_dict(run) == null, "bad phase")


func test_meta_state() -> void:
	var meta := MetaState.new()
	for i: int in 5:
		meta.record_run({"name": "Hero %d" % i}, 3)
	check_eq(meta.runs_finished, 5, "counted")
	check_eq(meta.hall_of_heroes.size(), 3, "capped")
	check_eq(meta.hall_of_heroes[0]["name"], "Hero 4", "newest first")
	var back := MetaState.from_dict(JSON.parse_string(JSON.stringify(meta.to_dict())))
	check_eq(back.to_dict(), meta.to_dict(), "round trip")
	check_eq(MetaState.from_dict({"hall_of_heroes": "garbage", "runs_started": "x"}).hall_of_heroes.size(), 0, "tolerates junk")
