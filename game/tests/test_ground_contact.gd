extends TestCase

## One enemy in a live run ended up underneath the meadow, head poking through.
## Nothing in the code keeps a body on the ground: `move_and_slide` resolves
## overlap between packed capsule colliders by pushing the lighter body out
## along an arbitrary normal, and with no floor collider and no gravity there
## is nothing that ever brings it back. The arena is flat by design, so the
## invariant is "y is zero" and it belongs in one named helper, not in a
## comment.

func test_an_enemy_that_slipped_below_the_ground_is_lifted_back_onto_it() -> void:
	var enemy := Enemy.new()
	enemy.position = Vector3(2.0, -4.0, 3.0)
	enemy.snap_to_ground()
	assert_almost_eq(enemy.position.y, 0.0, 0.001, "enemy back on the meadow")
	assert_almost_eq(enemy.position.x, 2.0, 0.001, "its lane is untouched")
	enemy.free()

func test_the_wizard_cannot_sink_either() -> void:
	var wizard := Wizard.new()
	wizard.position = Vector3(-1.0, -0.6, 5.0)
	wizard.snap_to_ground()
	assert_almost_eq(wizard.position.y, 0.0, 0.001, "wizard back on the meadow")
	assert_almost_eq(wizard.position.z, 5.0, 0.001, "its lane is untouched")
	wizard.free()
