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
		# A parse error or a missing base class makes load() return null or an
		# uninstantiable script. Without this guard script.new() errors and
		# quit() is never reached, so the headless process hangs instead of
		# reporting a failure.
		if script == null or not script.can_instantiate():
			failed += 1
			report.append("%s failed to load" % file)
			continue
		var instance: Object = script.new()
		for method in instance.get_method_list():
			var name: String = method["name"]
			if not name.begins_with("test_"):
				continue
			await instance.call(name)
			# A runtime error aborts the test body but returns here normally
			# with an empty failure list. A test that executed no assertion
			# therefore proves nothing and must not count as passed.
			if instance.failures.is_empty() and instance.assert_count == 0:
				failed += 1
				report.append("%s::%s ran no assertions" % [file, name])
			elif instance.failures.is_empty():
				passed += 1
			else:
				failed += 1
				for failure in instance.failures:
					report.append("%s::%s %s" % [file, name, failure])
			instance.failures.clear()
			instance.assert_count = 0
		# Hand-built nodes (Ability, Wizard, Main) are outside the tree, so the
		# test's own bookkeeping has to release them or Godot reports them as
		# leaked at exit and fails the process verdict.
		if instance.has_method("cleanup"):
			instance.call("cleanup")
	var audio := root.get_node_or_null("Audio")
	if audio != null and audio.has_method("shutdown"):
		audio.call("shutdown")
	_silence_audio(root)
	# The icon cache is static, so its textures outlive every test and would be
	# reported as leaked resources at exit.
	IconSet.forget()
	# A stopped player releases its playback on the next audio mix, not on stop().
	await process_frame
	await process_frame
	for line in report:
		printerr("FAIL ", line)
	print("TESTS %d passed %d failed" % [passed, failed])
	quit(0 if failed == 0 else 1)


## Stops every player in the tree and drops its stream. A playback object that
## is still running at quit keeps its AudioStream (and the WAV behind it) alive,
## which Godot reports as leaked.
func _silence_audio(node: Node) -> void:
	for child in node.get_children():
		if child is AudioStreamPlayer:
			var player := child as AudioStreamPlayer
			player.stop()
			player.stream = null
		_silence_audio(child)