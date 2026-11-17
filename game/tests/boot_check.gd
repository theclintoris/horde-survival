extends SceneTree

func _initialize() -> void:
	_check.call_deferred()

func _check() -> void:
	var scene_path: String = ProjectSettings.get_setting("application/run/main_scene")
	var status := change_scene_to_file(scene_path)
	if status != OK:
		printerr("BOOT FAILED %s: %s" % [scene_path, error_string(status)])
		quit(1)
		return
	await scene_changed
	var arena := current_scene as Main
	if arena == null:
		printerr("BOOT FAILED default scene has no Main script")
		quit(1)
		return

	var ok := arena.player != null and arena.ability != null and arena.spawner != null and arena.hud != null
	print("BOOT %s player=%s ability=%s spawner=%s hud=%s" % [
		"OK" if ok else "FAILED", arena.player != null, arena.ability != null, arena.spawner != null, arena.hud != null,
	])
	quit(0 if ok else 1)
