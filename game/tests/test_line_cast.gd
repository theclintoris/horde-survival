extends TestCase

## Mana Lance is a corridor, not a burst: one flat (XZ) line from the cast's
## origin along its aim, `line_width` wide, out to the spell's reach.
## These pin the shape, then pin that the `line` emitter actually burns the
## bodies inside it instead of falling through to the default bolt.

func _foe(at: Vector3) -> Enemy:
	var foe := Enemy.new()
	foe.position = at
	track(foe)
	return foe

func test_a_body_in_the_corridor_is_hit() -> void:
	var foe := _foe(Vector3(0.5, 0.0, -10.0))
	var found := LineCast.hits(Vector3.ZERO, Vector3.FORWARD, 14.0, 0.6, [foe])
	assert_eq(found.size(), 1, "half a metre off the axis is inside 0.6")

func test_a_body_outside_the_width_is_missed() -> void:
	var foe := _foe(Vector3(0.9, 0.0, -10.0))
	var found := LineCast.hits(Vector3.ZERO, Vector3.FORWARD, 14.0, 0.6, [foe])
	assert_eq(found.size(), 0, "0.9 m off the axis is outside 0.6")

func test_a_body_behind_or_beyond_is_missed() -> void:
	var behind := _foe(Vector3(0.0, 0.0, 2.0))
	var beyond := _foe(Vector3(0.0, 0.0, -20.0))
	var found := LineCast.hits(Vector3.ZERO, Vector3.FORWARD, 14.0, 0.6, [behind, beyond])
	assert_eq(found.size(), 0, "the corridor runs forward only, to 14 m")

func test_the_height_is_ignored() -> void:
	var high := _foe(Vector3(0.0, 40.0, -10.0))
	var found := LineCast.hits(Vector3.ZERO, Vector3.FORWARD, 14.0, 0.6, [high])
	assert_eq(found.size(), 1, "the test is on the ground plane")

func test_the_mana_lance_row_sets_the_corridor_width() -> void:
	var def := ClassKit.definition_for("wizard", "mana_lance")
	assert_almost_eq(def.line_width, 1.2, 0.001, "the row's radius is the corridor width")
	# 1.2 is also the field's default, so prove the mapping is live with a row
	# whose radius is not: the opener authors a 2.5 m burst radius.
	var wider := ClassKit.definition_for("wizard", "arcane_bolt")
	assert_almost_eq(wider.line_width, 2.5, 0.001, "the row's radius always sets it")

func test_mana_lance_burns_a_body_in_line() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_lance.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	# The rig and the effect pools are built on entering the tree, so the run
	# has to be tree-bound, as `test_cast_effects.gd` does.
	Engine.get_main_loop().root.add_child(main)
	main.start_run("wizard")
	# Slot 0 keeps the wizard opener's AbilityDef; the row names the spell being
	# cast, and that is what the emitter switch reads. (Clearing `abilities`
	# would make `resolve_cast` return without casting at all.)
	main.kit_row = ClassKit.row("wizard", "mana_lance")
	var in_line := _foe(Vector3(0.3, 0.0, -10.0))
	# 0.8 m off the axis is inside the opener's 1.25 m half-width but outside
	# Mana Lance's 0.6 m, so reading the width from the wrong definition fails.
	var off_line := _foe(Vector3(0.8, 0.0, -10.0))
	main.spawner.add_child(in_line)
	main.spawner.add_child(off_line)
	var before := in_line.health
	main.resolve_cast(Vector3.ZERO, Vector3(0.0, 0.0, -10.0), 34.0)
	assert_true(in_line.health < before, "the lance burns the body in the corridor")
	assert_almost_eq(off_line.health, off_line.max_health, 0.001, "and spares the one beside it")
	assert_true(main.spell_fx.active_effects() >= 1, "the lance still draws its beam")
	main.free()
