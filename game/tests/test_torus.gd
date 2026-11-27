extends TestCase

func test_wrap_point_folds_both_edges() -> void:
	assert_almost_eq(Torus.wrap_point(Vector3(181.0, 3.0, 0.0)).x, -179.0, 0.001, "east edge")
	assert_almost_eq(Torus.wrap_point(Vector3(-181.0, 3.0, 0.0)).x, 179.0, 0.001, "west edge")
	assert_almost_eq(Torus.wrap_point(Vector3(0.0, 7.5, 190.0)).z, -170.0, 0.001, "south edge")
	assert_almost_eq(Torus.wrap_point(Vector3(0.0, 7.5, 190.0)).y, 7.5, 0.001, "height is not a wrap axis")

func test_a_lap_returns_the_same_point() -> void:
	var here := Vector3(12.0, 0.0, -38.0)
	var after := Torus.wrap_point(here + Vector3(Torus.SPAN, 0.0, -Torus.SPAN))
	assert_almost_eq(after.x, here.x, 0.001, "one span east is back")
	assert_almost_eq(after.z, here.z, 0.001, "one span south is back")
	assert_almost_eq(after.x, Torus.wrap_point(Torus.wrap_point(here + Vector3(Torus.SPAN, 0.0, 0.0))).x, 0.001, "wrapping twice is idempotent")

func test_cell_coordinates_wrap_into_a_lap() -> void:
	assert_eq(Torus.cells_per_lap(), 6, "six cells per lap")
	assert_eq(Torus.wrap_cell(Vector2i(-1, 0)), Vector2i(5, 0), "west of the seam")
	assert_eq(Torus.wrap_cell(Vector2i(6, 7)), Vector2i(0, 1), "past the seam")
	assert_eq(Torus.cell_of(Vector3(-61.0, 0.0, 0.0)), Vector2i(-2, 0), "cell of a point west of the origin")

func test_the_same_cell_comes_back_after_a_lap() -> void:
	var cell := Vector2i(0, 0)
	var lap := Vector2i(Torus.cells_per_lap(), 0)
	assert_eq(Torus.cell_seed(cell), Torus.cell_seed(lap), "the meadow you left is the meadow you return to")
	assert_eq(Torus.cell_seed(Vector2i(1, 2)), Torus.cell_seed(Vector2i(7, 2)), "every column repeats")

func test_the_gap_between_bodies_survives_the_seam() -> void:
	# A player one step past the east edge and an enemy 6 m further out: after
	# wrapping both, they are still 6 m apart, on the far side of the map.
	var player := Vector3(180.5, 0.0, 0.0)
	var enemy := Vector3(186.5, 0.0, 0.0)
	var gap := enemy - player
	var wrapped_player := Torus.wrap_point(player)
	var wrapped_enemy := Torus.wrap_point(enemy)
	assert_almost_eq((wrapped_enemy - wrapped_player).x, gap.x, 0.001, "the seam is invisible")
