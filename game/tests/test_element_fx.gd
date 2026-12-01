extends TestCase

## Every element leaves a readable mark: a colour burst where the hit landed, an
## arc for each body a Lightning chain jumps to, and a ring at the feet of a body
## carrying a status.

func test_a_burst_uses_the_element_colour_and_expires() -> void:
	var fx := ElementFx.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(fx)
	fx.burst(Vector3.ZERO, "Fire")
	assert_eq(fx.active_bursts(), 1, "one burst on screen")
	var fire := fx._bursts[0]
	var initial_scale := fire.scale.x
	fx.burst(Vector3.ZERO, "Ice")
	assert_true(fire.mesh != fx._bursts[1].mesh, "Fire and Ice use different meshes")
	fx.tick(0.09)
	assert_true(fire.scale.y > fire.scale.x and fire.scale.x > initial_scale,
			"Fire expands and lifts faster than it spreads")
	fx.tick(ElementFx.BURST_LIFE + 0.01)
	assert_eq(fx.active_bursts(), 0, "the burst is gone")
	fx.free()

func test_two_elements_get_different_colours() -> void:
	assert_true(ElementFx.color("Fire") != ElementFx.color("Ice"), "fire is not ice")
	assert_true(ElementFx.color("Lightning").b > 0.8, "lightning reads pale blue")
	assert_eq(ElementFx.color("Bogus"), ElementFx.color(""), "an unknown element is neutral")

func test_an_arc_is_drawn_between_two_points() -> void:
	var fx := ElementFx.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(fx)
	fx.arc(Vector3.ZERO, Vector3(3.0, 0.0, 0.0))
	assert_true(fx.active_arcs() >= 2, "the chain is drawn as a jagged bolt")
	fx.tick(ElementFx.ARC_LIFE + 0.01)
	assert_eq(fx.active_arcs(), 0, "the chain fades")
	fx.free()

func test_a_zero_length_arc_is_skipped() -> void:
	var fx := ElementFx.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(fx)
	fx.arc(Vector3.ZERO, Vector3.ZERO)
	assert_eq(fx.active_arcs(), 0, "no segment for a point")
	fx.free()
