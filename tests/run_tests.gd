extends SceneTree
## Headless test runner:
##   godot --headless --path . -s tests/run_tests.gd
## Runs every test_* method in tests/unit/test_*.gd. Exits with code 1 on any failure.

const TEST_DIR := "res://tests/unit"


func _init() -> void:
	var passed := 0
	var failed := 0
	var files := Array(DirAccess.get_files_at(TEST_DIR))
	files.sort()
	for file: String in files:
		if not (file.begins_with("test_") and file.ends_with(".gd")):
			continue
		var script: GDScript = load(TEST_DIR.path_join(file))
		for method: Dictionary in script.get_script_method_list():
			var name: String = method["name"]
			if not name.begins_with("test_"):
				continue
			var test: TestCase = script.new()
			test.call(name)
			if test.failures.is_empty():
				passed += 1
			else:
				failed += 1
				print("FAIL %s::%s" % [file, name])
				for f: String in test.failures:
					print("    " + f)
	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
