extends SceneTree
## Renders the host lobby as the owner will see it on this machine (no UPnP
## gateway), so the wording and the share field can be reviewed without playing.
##   godot --path game --script res://tests/shot_lobby.gd

const OUT := "D:/Deepseek Workspaces/horde survival/builds/shots"


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	var arena: Node = load("res://scenes/arena.tscn").instantiate()
	root.add_child(arena)
	current_scene = arena
	await process_frame
	await process_frame
	arena._on_host_requested("cleric")
	for i in 30:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png("%s/lobby_host.png" % OUT)
	print("SHOT OK %s/lobby_host.png %dx%d" % [OUT, image.get_width(), image.get_height()])
	quit(0)
