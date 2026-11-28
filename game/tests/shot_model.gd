extends SceneTree

## Renders one actor model to a PNG so it can be looked at without launching a
## run. Not part of the suite (it needs a real window, not --headless).
##
##   godot --path game --script res://tests/shot_model.gd -- cleric
##   godot --path game --script res://tests/shot_model.gd -- all

const OUT_DIR := "D:/Deepseek Workspaces/horde survival/builds/shots"

func _initialize() -> void:
	_shoot.call_deferred()

func _shoot() -> void:
	var target := "cleric"
	var custom := OS.get_cmdline_user_args()
	if custom.size() > 0:
		target = str(custom[0])
	var close := custom.size() > 1 and str(custom[1]) == "close"

	var targets: Array = []
	if target == "all":
		targets = ActorVisual.CLASS_MODELS.keys()
	else:
		if ActorVisual.model_for_class(target) < 0:
			push_error("shot_model: unknown target '" + target + "'")
			quit(1)
			return
		targets = [target]

	DirAccess.make_dir_recursive_absolute(OUT_DIR)

	var stage := Node3D.new()
	stage.name = "Stage"
	get_root().add_child(stage)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.075, 0.10, 0.115)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.58, 0.66, 0.70)
	env.ambient_light_energy = 0.85
	var world := WorldEnvironment.new()
	world.environment = env
	stage.add_child(world)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-48.0, -38.0, 0.0)
	key.light_energy = 1.5
	stage.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-18.0, 145.0, 0.0)
	rim.light_energy = 0.9
	rim.light_color = Color(0.62, 0.78, 1.0)
	stage.add_child(rim)

	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(14.0, 14.0)
	floor_mesh.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.16, 0.22, 0.18)
	floor_mat.roughness = 1.0
	floor_mesh.material_override = floor_mat
	stage.add_child(floor_mesh)

	var body := ActorVisual.new()
	body.model = ActorVisual.model_for_class(targets[0])
	stage.add_child(body)
	body.pose(Vector3.BACK, 0.0, 0.016, 0.0)

	var camera := Camera3D.new()
	stage.add_child(camera)
	if close:
		camera.fov = 26.0
		camera.look_at_from_position(Vector3(1.5, 2.55, 2.6), Vector3(0.0, 1.55, 0.0), Vector3.UP)
	else:
		camera.fov = 34.0
		camera.look_at_from_position(Vector3(1.7, 1.1, 4.3), Vector3(0.0, 1.02, 0.0), Vector3.UP)
	camera.current = true

	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw

	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var failed := 0
	for id in targets:
		body.set_model(ActorVisual.model_for_class(id))
		body.pose(Vector3.BACK, 0.0, 0.016, 0.0)
		await process_frame
		await RenderingServer.frame_post_draw
		var image := get_root().get_texture().get_image()
		var path := "%s/%s%s.png" % [OUT_DIR, id, "_close" if close else ""]
		var status := image.save_png(path)
		print("SHOT %s %s %dx%d" % [
			"OK" if status == OK else "FAILED", path, image.get_width(), image.get_height(),
		])
		if status != OK:
			failed += 1
	quit(1 if failed > 0 else 0)
