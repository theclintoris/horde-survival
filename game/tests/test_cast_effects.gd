extends TestCase

func _main(class_id := "cleric") -> Main:
	var main := Main.new()
	main.profile_path = "user://test_meta_cast_fx.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	# The halo lives on the body's rig, and a rig is built when the body enters
	# the tree, so the run has to be tree-bound. `test_cleric_model.gd` and
	# `test_hit_geometry.gd` do the same for the same reason.
	Engine.get_main_loop().root.add_child(main)
	main.start_run(class_id)
	return main

func test_every_emitter_moves_the_caster() -> void:
	for spell in ["arcane_bolt", "arcane_blast", "ward", "sigil", "blink", "mace", "zeal", "mend"]:
		var cls := "cleric" if spell in ["mace", "zeal", "mend"] else "wizard"
		var main := _main(cls)
		main.kit_row = ClassKit.row(cls, spell)
		main.resolve_cast(Vector3.ZERO, Vector3(0.0, 0.0, -3.0), 10.0)
		assert_true(main.player._cast_time > 0.0, "%s moves the body" % spell)
		assert_true(main.spell_fx.active_effects() >= 1, "%s draws" % spell)
		main.free()

func test_a_cast_leaves_an_effect_and_it_expires() -> void:
	var main := _main("wizard")
	main.kit_row = ClassKit.row("wizard", "arcane_bolt")
	main.resolve_cast(Vector3.ZERO, Vector3(0.0, 0.0, -3.0), 10.0)
	assert_true(main.spell_fx.active_effects() >= 1, "the cast draws")
	for i in int(round(2.0 / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)
	assert_eq(main.spell_fx.active_effects(), 0, "and cleans up")
	main.free()

func test_zeal_lights_a_gold_halo_that_expires() -> void:
	var main := _main()
	main.kit_row = ClassKit.row("cleric", "zeal")
	main.resolve_cast(Vector3.ZERO, Vector3(0.0, 0.0, -3.0), 0.0)
	assert_true(main.player.rig.halo_visible(), "the blessing is visible on the body")
	assert_eq(main.player.rig.halo_color(), Main.HALO_TINTS["zeal"], "gold")
	for i in int(round(6.2 / RunClock.MAX_STEP)):
		main.tick(RunClock.MAX_STEP)
	assert_true(not main.player.rig.halo_visible(), "and gone with the blessing")
	main.free()

func test_a_cast_with_no_caster_is_silent() -> void:
	var main := _main("wizard")
	main.kit_row = ClassKit.row("wizard", "arcane_bolt")
	main.spell_fx.clear()
	main._play_cast(null, main.abilities[0], main.kit_row, Vector3.ZERO, Vector3.BACK, Vector3.INF)
	assert_eq(main.spell_fx.active_effects(), 0, "no body, no effect")
	assert_true(not main.player.rig.halo_visible(), "and no halo")
	main.free()
