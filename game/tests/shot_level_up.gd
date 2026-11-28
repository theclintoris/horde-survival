extends SceneTree

## Temporary manual shot (deleted after use): the four-card level-up screen.

func _initialize() -> void:
	var scene: PackedScene = load("res://scenes/arena.tscn")
	var main := scene.instantiate()
	root.add_child(main)
	await process_frame
	main._on_hero_chosen("cleric")
	await process_frame
	var build: BuildState = main.build
	build.add_ranks("mace", "strength", 2)
	for id in ["mend", "sanctuary", "consecration"]:
		build.add_ability(id)
	main._sync_abilities()
	main.begin_party_pause()
	for i in 20:
		await process_frame
	var picture := get_root().get_texture().get_image()
	var path := "D:/Deepseek Workspaces/horde survival/builds/shots/level_up.png"
	picture.save_png(path)
	print("SHOT OK %s %dx%d" % [path, picture.get_width(), picture.get_height()])
	main._resolve_party_pause()
	quit(0)
