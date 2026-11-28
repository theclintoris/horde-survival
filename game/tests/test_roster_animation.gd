extends TestCase

const STYLES := ["cast", "swing", "overhead", "thrust", "stab", "draw", "incant"]
const IDS := ["wizard", "cleric", "paladin", "knight", "rogue", "assassin",
	"ranger", "sorcerer", "necromancer", "warlock"]

func test_every_class_model_has_a_complete_profile() -> void:
	for id in IDS:
		var p := ActorVisual._profile(ActorVisual.model_for_class(id))
		for key in ["stride", "arm_swing", "arm_lift", "lean", "attack", "weapon_arm"]:
			assert_true(p.has(key), id + " profile missing " + key)
		assert_true(p["attack"] in STYLES, id + " style " + str(p["attack"]))
		assert_true(p["weapon_arm"] in ["left", "right"], id)
		assert_true(float(p["stride"]) > 0.0, id)

func test_enemy_models_keep_their_own_motion() -> void:
	for model in [ActorVisual.Model.BONE_RAIDER, ActorVisual.Model.BRAMBLE_HOUND, ActorVisual.Model.BRIAR_GUARD]:
		assert_true(ActorVisual._profile(model).is_empty(), str(model))

func test_each_style_moves_an_arm_at_the_strike_and_rests_after() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for id in IDS:
		var rig := ActorVisual.new()
		rig.model = ActorVisual.model_for_class(id)
		tree.root.add_child(rig)
		var arms: Array[Node3D] = [rig._arm_left, rig._arm_right]
		var rest: Array = []
		rig.pose(Vector3.BACK, 0.0, 0.016, 0.0)
		for arm in arms:
			rest.append(arm.rotation)
		rig.pose(Vector3.BACK, 0.0, 0.016, 0.5)
		var moved := false
		for i in arms.size():
			if arms[i].rotation.distance_to(rest[i]) > deg_to_rad(10.0):
				moved = true
		assert_true(moved, id + " strike moves neither arm")
		rig.pose(Vector3.BACK, 0.0, 0.016, 0.0)
		for i in arms.size():
			assert_almost_eq(arms[i].rotation.x, rest[i].x, 0.02, id + " arm did not settle")
		tree.root.remove_child(rig)
		rig.free()
