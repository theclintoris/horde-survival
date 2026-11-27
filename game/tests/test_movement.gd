extends TestCase

func _wizard() -> Wizard:
	var scene: PackedScene = load("res://player/wizard.tscn")
	var wizard: Wizard = scene.instantiate()
	Engine.get_main_loop().root.add_child(wizard)
	return wizard

func test_wizard_moves_at_five_metres_per_second() -> void:
	var wizard := _wizard()
	for i in 30:
		wizard.move(Vector2(1, 0), 1.0 / 60.0)
		await Engine.get_main_loop().process_frame
	await Engine.get_main_loop().physics_frame
	assert_almost_eq(wizard.global_position.x, 2.5, 0.4, "5 m/s for 0.5 s")
	var earlier_step := wizard.rig._leg_left.rotation.x
	wizard.move(Vector2.RIGHT, 1.0 / 60.0)
	assert_true(not is_equal_approx(wizard.rig._leg_left.rotation.x, earlier_step), "movement advances the leg pose")
	assert_almost_eq(wizard.rig._leg_left.rotation.x, -wizard.rig._leg_right.rotation.x, 0.001, "legs alternate")
	wizard.queue_free()

	var second := _wizard()
	for i in 30:
		second.move(Vector2(1, 0), 1.0 / 30.0)
		await Engine.get_main_loop().process_frame
	await Engine.get_main_loop().physics_frame
	assert_almost_eq(second.global_position.x, 5.0, 0.4, "same distance per second at 30 fps")
	second.queue_free()

func test_diagonal_input_is_not_faster() -> void:
	var wizard := _wizard()
	for i in 60:
		wizard.move(Vector2(1, 1).normalized(), 1.0 / 60.0)
		await Engine.get_main_loop().process_frame
	await Engine.get_main_loop().physics_frame
	assert_almost_eq(Vector2(wizard.global_position.x, wizard.global_position.z).length(), 5.0, 0.6, "no diagonal boost")
	wizard.queue_free()

	var raw := _wizard()
	for i in 60:
		raw.move(Vector2(1, 1), 1.0 / 60.0)
		await Engine.get_main_loop().process_frame
	await Engine.get_main_loop().physics_frame
	assert_almost_eq(Vector2(raw.global_position.x, raw.global_position.z).length(), 5.0, 0.6, "move() normalises a raw stick vector")
	raw.queue_free()


func test_camera_offset_is_isometric() -> void:
	var offset := CameraRig.offset_for(35.0, 22.0)
	assert_almost_eq(offset.y, 12.62, 0.05, "height")
	assert_almost_eq(offset.z, 18.02, 0.05, "distance")
