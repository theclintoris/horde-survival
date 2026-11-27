extends TestCase

func test_an_offscreen_scroll_lands_on_the_frame_edge() -> void:
	var size := Vector2(1920.0, 1080.0)
	var right: Dictionary = Hud.edge_point(Vector2(1.0, 0.0), size, 34.0)
	assert_almost_eq(right["position"].x, 1886.0, 0.001, "on the right edge")
	assert_almost_eq(right["position"].y, 540.0, 0.001, "kept level with the screen")
	var up: Dictionary = Hud.edge_point(Vector2(0.0, -1.0), size, 34.0)
	assert_almost_eq(up["position"].y, 34.0, 0.001, "on the top edge")
	assert_almost_eq(up["rotation"], -PI * 0.5, 0.001, "pointing up")
	var diagonal: Dictionary = Hud.edge_point(Vector2(1.0, 1.0), size, 34.0)
	assert_true(diagonal["position"].x >= 34.0 and diagonal["position"].x <= size.x - 34.0,
		"a diagonal target stays inside the frame")
	assert_true(diagonal["position"].y >= 34.0 and diagonal["position"].y <= size.y - 34.0,
		"both axes stay inside the frame")

func test_the_arrow_reads_out_the_distance_in_whole_metres() -> void:
	assert_eq(Hud.distance_text(0.0), "0 m", "standing on it")
	assert_eq(Hud.distance_text(33.6), "34 m", "rounded to a metre")
	assert_eq(Hud.distance_text(120.4), "120 m", "no decimals")
