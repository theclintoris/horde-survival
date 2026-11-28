extends SceneTree
## Renders the hero select grid and its detail panel as the owner will see them,
## so the ten-class layout can be reviewed without opening the title screen.
##   godot --path game --script res://tests/shot_hero_select.gd [index]

const OUT := "D:/Deepseek Workspaces/horde survival/builds/shots"


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var index := 0
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		index = int(args[0])
	var screen: Control = load("res://ui/hero_select.tscn").instantiate()
	root.add_child(screen)
	screen.bind(ClassRegistry.load_all("res://classes/classes.json"))
	screen.choose(index)
	for i in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := "%s/hero_select_%d.png" % [OUT, index]
	image.save_png(path)
	print("SHOT OK %s %dx%d" % [path, image.get_width(), image.get_height()])
	quit(0)
