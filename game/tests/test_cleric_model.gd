extends TestCase
## The cleric must not be the wizard wearing another colour: he needs his own body
## in the shared outline style, and the class pick must install it.

func _verts(mesh: ArrayMesh) -> int:
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()

func test_the_cleric_has_a_body_of_his_own() -> void:
	var cleric := ActorModels.cleric()
	var wizard := ActorModels.wizard()
	assert_eq(cleric.size(), wizard.size(), "same part set")
	for id in [&"body", &"head", &"arm_left", &"arm_right", &"leg_left", &"leg_right"]:
		assert_true(cleric.has(id), "cleric has %s" % id)
	var cleric_head: ArrayMesh = cleric[&"head"]["mesh"]
	var wizard_head: ArrayMesh = wizard[&"head"]["mesh"]
	assert_true(_verts(cleric_head) != _verts(wizard_head), "a different silhouette")
	assert_true(_verts(cleric_head) > 0, "head has geometry")

func test_the_rig_builds_and_swaps_bodies() -> void:
	var rig := ActorVisual.new()
	rig.model = ActorVisual.Model.CLERIC
	rig._ready()
	assert_true(rig.get_child_count() > 0, "built something")
	rig.set_model(ActorVisual.Model.WIZARD)
	assert_eq(rig.model, ActorVisual.Model.WIZARD, "swapped")
	assert_true(rig.get_child_count() > 0, "rebuilt")
	rig.free()

## The body a class pick installs. `Wizard._ready` used to hardcode the wizard
## rig, and the only place that asked for the cleric targeted the previous run's
## player (null on a fresh scene, and `_restart` reloads the scene), so a cleric
## run rendered the wizard. This drives the real path: a tree-bound `Main` and
## `start_run("cleric")`.
func _run_of(class_id: String) -> Main:
	var tree := Engine.get_main_loop() as SceneTree
	var main := Main.new()
	main.profile_path = "user://test_meta_cleric_model.json"
	tree.root.add_child(main)
	main.start_run(class_id)
	await tree.process_frame
	return main

func _drop(main: Main) -> void:
	var tree := main.get_tree()
	if tree != null:
		tree.root.remove_child(main)
	main.free()

func test_a_cleric_run_installs_the_cleric_body() -> void:
	var main := await _run_of("cleric")
	assert_true(main.player.rig != null, "the body has a rig")
	assert_eq(main.player.rig.model, ActorVisual.Model.CLERIC,
		"picking the cleric installs his body")
	_drop(main)

func test_a_wizard_run_keeps_the_wizard_body() -> void:
	var main := await _run_of("wizard")
	assert_eq(main.player.rig.model, ActorVisual.Model.WIZARD,
		"picking the wizard keeps his body")
	_drop(main)
