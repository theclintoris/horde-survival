extends SceneTree

var passed := 0
var failed := 0
var report: Array[String] = []

func _initialize() -> void:
	_run_all()

func _run_all() -> void:
	var files := DirAccess.get_files_at("res://tests")
	files.sort()
	for file in files:
		if not file.begins_with("test_") or not file.ends_with(".gd") or file == "test_case.gd":
			continue
		var script: Script = load("res://tests/" + file)
		var instance: Object = script.new()
		for method in instance.get_method_list():
			var name: String = method["name"]
			if not name.begins_with("test_"):
				continue
			await instance.call(name)
			if instance.failures.is_empty():
				passed += 1
			else:
				failed += 1
				for failure in instance.failures:
					report.append("%s::%s %s" % [file, name, failure])
			instance.failures.clear()
	for line in report:
		printerr("FAIL ", line)
	print("TESTS %d passed %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)
