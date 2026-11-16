extends TestCase

func test_ramp_endpoints_and_interpolation() -> void:
	assert_almost_eq(HpRamp.at(0.0), 1.0, 0.001, "start")
	assert_almost_eq(HpRamp.at(300.0), 2.2, 0.001, "5 min")
	assert_almost_eq(HpRamp.at(240.0), 1.9, 0.01, "4 min interpolates 1.6→2.2")
	assert_almost_eq(HpRamp.at(900.0), 11.0, 0.001, "15 min")
	assert_almost_eq(HpRamp.at(1200.0), 11.0, 0.001, "clamped past the end")
