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
	fx.play([{"shape": "orb", "delay": 0.3, "life": 0.2, "at": Vector3.ZERO, "size": 0.4}], Color.RED)
	fx.tick(0.2)
	assert_eq(fx.live_beats(), 0, "not yet")
	fx.tick(0.2)
	assert_eq(fx.live_beats(), 1, "now")
	fx.free()

func test_every_pool_is_sized_as_designed() -> void:
	var total := 0
	for shape in SpellFx.POOLS.keys():
		total += int(SpellFx.POOLS[shape])
	assert_eq(total, 67, "the whole node budget")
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
