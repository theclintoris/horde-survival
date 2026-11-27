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

	# The arena opens on the hero screen, so a run only exists once a hero is
	# chosen. Check the screen first, then choose and check the run.
	var picking := is_instance_valid(arena._hero_select)
	var shop := picking and arena._hero_select.get_node_or_null("Shop") == null
	arena._on_hero_chosen("wizard")
	var ok := picking and shop and arena.player != null and arena.ability != null \
		and arena.spawner != null and arena.hud != null
	print("BOOT %s hero_select=%s shop_tab_absent=%s player=%s ability=%s spawner=%s hud=%s gems=%s" % [
		"OK" if ok else "FAILED", picking, shop,
		arena.player != null, arena.ability != null, arena.spawner != null,
		arena.hud != null, is_instance_valid(arena.gem_view),
	])
	quit(0 if ok else 1)
