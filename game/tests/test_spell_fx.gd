extends TestCase

func _fx() -> SpellFx:
	var fx := SpellFx.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(fx)
	return fx

func test_a_beat_appears_then_expires() -> void:
	var fx := _fx()
	fx.play([{"shape": "ring", "delay": 0.0, "life": 0.2, "at": Vector3.ZERO, "size": 1.0}], Color.AQUA)
	fx.tick(0.016)
	assert_eq(fx.live_beats(), 1, "the ring is out")
	fx.tick(0.25)
	assert_eq(fx.live_beats(), 0, "and gone")
	fx.free()

func test_a_delayed_beat_waits() -> void:
	var fx := _fx()
	fx.play([{"shape": "orb", "delay": 0.3, "life": 0.2, "at": Vector3.ZERO,
			"size": 0.4, "travel": Vector3.RIGHT * 3.0, "arc": 0.5}], Color.RED)
	fx.tick(0.2)
	assert_eq(fx.live_beats(), 0, "not yet")
	fx.tick(0.2)
	assert_eq(fx.live_beats(), 1, "now")
	var moving := _live_node(fx)
	if moving != null:
		assert_almost_eq(moving.position.x, 2.625, 0.01, "the trail travels with eased motion")
		assert_almost_eq(moving.position.y, 0.5, 0.01, "mid-flight arc peaks")
		assert_eq(moving.get_instance_shader_parameter("beat_clock"), Vector2(0.1, 0.5),
				"the shader clock follows the simulated beat")
	fx.free()

func test_every_pool_is_sized_as_designed() -> void:
	var total := 0
	for shape in SpellFx.POOLS.keys():
		total += int(SpellFx.POOLS[shape])
	# 16 shards and 16 streaks: a five-arrow volley is three beats per arrow.
	assert_eq(total, 79, "the whole node budget")
	assert_eq(SpellFx.MAX_EFFECTS, 12, "and the effect budget")

func test_the_thirteenth_effect_is_refused() -> void:
	var fx := _fx()
	var beats := [{"shape": "ring", "delay": 0.0, "life": 5.0, "at": Vector3.ZERO, "size": 1.0}]
	for i in 12:
		fx.play(beats, Color.WHITE)
	assert_eq(fx.active_effects(), 12, "twelve stands")
	fx.play(beats, Color.WHITE)
	assert_eq(fx.active_effects(), 12, "the thirteenth is refused")
	fx.free()

func test_a_shape_pool_overflow_is_skipped_not_allocated() -> void:
	var fx := _fx()
	var beats := []
	for i in 40:
		beats.append({"shape": "ring", "delay": 0.0, "life": 5.0, "at": Vector3.ZERO, "size": 1.0})
	fx.play(beats, Color.WHITE)
	assert_eq(fx.live_beats(), 8, "only the pool's worth are live")
	assert_eq(fx.skipped_beats(), 32, "the rest are counted")
	fx.free()

func test_every_live_node_carries_the_tint() -> void:
	var fx := _fx()
	fx.play([{"shape": "ring", "delay": 0.0, "life": 1.0, "at": Vector3.ZERO, "size": 1.0}], Color.RED)
	fx.tick(0.016)
	var tinted := 0
	for child in fx.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).visible:
			tinted += 1
			var color: Color = (child as MeshInstance3D).get_instance_shader_parameter("glow_color")
			assert_true(color.a > 0.0 and color.r > color.b, "red glow with alpha")
	assert_eq(tinted, 1, "one visible node")
	fx.free()

func test_clear_empties_the_pools() -> void:
	var fx := _fx()
	fx.play([{"shape": "orb", "delay": 0.0, "life": 5.0, "at": Vector3.ZERO, "size": 0.3}], Color.WHITE)
	fx.clear()
	assert_eq(fx.active_effects(), 0, "no effects")
	assert_eq(fx.live_beats(), 0, "no beats")
	fx.free()

## The only node the effect is currently posing. Every other pool node is hidden.
func _live_node(fx: SpellFx) -> MeshInstance3D:
	for child in fx.get_children():
		var mesh := child as MeshInstance3D
		if mesh != null and mesh.visible:
			return mesh
	return null

func test_a_ring_scales_to_its_radius() -> void:
	var fx := _fx()
	fx.play([{"shape": "ring", "delay": 0.0, "life": 0.4, "at": Vector3.ZERO, "size": 2.0}], Color.WHITE)
	fx.tick(0.2)
	var node := _live_node(fx)
	assert_true(node != null, "the ring is out")
	if node != null:
		var scale := node.basis.get_scale()
		assert_almost_eq(scale.x, 2.0, 0.01, "the ring is 2 m across on x")
		assert_almost_eq(scale.z, 2.0, 0.01, "and on z")
	fx.free()

func test_a_beam_stretches_along_its_aim() -> void:
	var fx := _fx()
	fx.set_context({"aim": Vector3.RIGHT})
	fx.play([{"shape": "beam", "delay": 0.0, "life": 0.4, "at": Vector3.ZERO,
			"dir": "aim", "size": 14.0, "width": 0.35}], Color.WHITE)
	fx.tick(0.2)
	var node := _live_node(fx)
	assert_true(node != null, "the beam is out")
	if node != null:
		var scale := node.basis.get_scale()
		assert_almost_eq(scale.z, 14.0, 0.05, "size is the length, not the width")
		assert_true(scale.x <= 0.6 and scale.y <= 0.6, "the beam stays thin")
		var forward := node.basis.z.normalized()
		assert_true(forward.is_equal_approx(Vector3.RIGHT), "local +Z follows the aim")
	fx.free()

func test_an_unknown_shape_is_counted_not_dropped() -> void:
	var fx := _fx()
	fx.play([
		{"shape": "bogus", "delay": 0.0, "life": 0.2, "at": Vector3.ZERO, "size": 1.0},
		{"shape": "also_bogus", "delay": 0.0, "life": 0.2, "at": Vector3.ZERO, "size": 1.0},
		{"shape": "orb", "delay": 0.0, "life": 0.2, "at": Vector3.ZERO, "size": 1.0},
	], Color.WHITE)
	fx.tick(0.016)
	assert_eq(fx.skipped_beats(), 2, "one count per unknown shape")
	assert_eq(fx.live_beats(), 1, "the legal beat still plays")
	fx.free()
