extends TestCase

## A cast's performance is a per-archetype delta blended over the walk pose.
## `attack` runs 0 -> 1 across a cast, so the authored curves are laid out
## start -> end against it, not reversed. The four-argument pose (the only call
## the game makes today) must render exactly what it always has, and a cast
## must hand its archetype and its length back to the body.

func _rig(model: int) -> ActorVisual:
	var rig := ActorVisual.new()
	rig.model = model
	(Engine.get_main_loop() as SceneTree).root.add_child(rig)
	return rig

func test_a_move_bends_the_arms_and_returns_to_walk() -> void:
	var rig := _rig(ActorVisual.Model.WIZARD)
	rig.pose(Vector3.BACK, 0.0, 0.016, -1.0, "")
	var idle: Vector3 = rig._arm_right.rotation
	rig.pose(Vector3.BACK, 0.0, 0.016, 0.5, "point")
	assert_true((rig._arm_right.rotation - idle).length() > 0.1, "the arm answers the move")
	rig.pose(Vector3.BACK, 0.0, 0.016, -1.0, "")
	assert_true((rig._arm_right.rotation - idle).length() < 0.05, "and the walk takes back over")
	rig.free()

func test_a_move_also_applies_to_an_enemy_model() -> void:
	var rig := _rig(ActorVisual.Model.BRAMBLE_HOUND)
	rig.pose(Vector3.BACK, 2.0, 0.016, 0.4, "")
	var plain: Vector3 = rig._pose_root.position
	rig.pose(Vector3.BACK, 2.0, 0.016, 0.4, "mace")
	assert_true((rig._pose_root.position - plain).length() > 0.01, "the archetype still applies")
	rig.free()

func test_a_cast_stores_its_archetype_and_length() -> void:
	var body := Wizard.new()
	body.body_model = ActorVisual.Model.CLERIC
	(Engine.get_main_loop() as SceneTree).root.add_child(body)
	body.cast_at(Vector3.FORWARD, "mace")
	assert_almost_eq(body._cast_length, 0.28, 0.001, "the mace is a quick swing")
	assert_eq(body._cast_move, "mace", "and it is remembered")
	body.free()

func test_a_default_cast_still_uses_the_old_envelope() -> void:
	var body := Wizard.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(body)
	body.cast_at(Vector3.FORWARD)
	assert_almost_eq(body._cast_length, 0.34, 0.001, "unchanged for every caller that passes no move")
	assert_eq(body._cast_move, "", "and it carries no archetype")
	body.free()

## The direction guard: point peaks at t = 0.24, so the arm at attack 0.24 must
## be clearly bigger than at 0.76. A `1 - attack` mapping would swap them.
func test_the_performance_runs_forward_with_the_cast() -> void:
	var rig := _rig(ActorVisual.Model.WIZARD)
	rig.pose(Vector3.BACK, 0.0, 0.016, 0.24, "point")
	var peak: float = rig._arm_right.rotation.length()
	rig.pose(Vector3.BACK, 0.0, 0.016, 0.76, "point")
	var tail: float = rig._arm_right.rotation.length()
	assert_true(peak > tail + 0.15,
			"point peaks early as the cast runs forward (attack 0.24 -> %.3f rad, attack 0.76 -> %.3f rad)"
			% [peak, tail])
	rig.free()
