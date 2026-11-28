extends SceneTree

## Boots the real arena with the cleric and saves what the player's camera shows.
## Needs a window (not --headless).
##
##   godot --path game --script res://tests/shot_run.gd

const OUT := "D:/Deepseek Workspaces/horde survival/builds/shots/cleric_run.png"

func _initialize() -> void:
	_shoot.call_deferred()

func _shoot() -> void:
	DirAccess.make_dir_recursive_absolute(OUT.get_base_dir())
	var status := change_scene_to_file("res://scenes/arena.tscn")
	if status != OK:
		printerr("SHOT FAILED arena: %s" % error_string(status))
		quit(1)
		return
	await scene_changed
	var arena = current_scene
	arena._on_hero_chosen("cleric")
	for i in 40:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := get_root().get_texture().get_image()
	var saved := image.save_png(OUT)
	print("SHOT %s %s %dx%d" % ["OK" if saved == OK else "FAILED", OUT, image.get_width(), image.get_height()])
	quit(0 if saved == OK else 1)
