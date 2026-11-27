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
