extends TestCase

const HOVER := preload("res://ui/debuff_hover.gd")

func test_a_projected_badge_is_hoverable_and_tracks_its_actor() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var world := Node3D.new()
	tree.root.add_child(world)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 18.5
	camera.position = Vector3(0, 8, 8)
	world.add_child(camera)
	camera.look_at(Vector3.ZERO)
	var hero := Wizard.new()
	world.add_child(hero)
	hero.apply_status("burn")
	hero.apply_status("poison")
	var first := hero.rig._debuff_icons[0]
	var second := hero.rig._debuff_icons[1]
	var axes := camera.get_camera_transform().basis
	var cursor := HOVER.badge_rect(camera, second, axes).get_center()
	var badges := tree.get_nodes_in_group(IconSet.DEBUFF_BADGES)
	assert_eq(HOVER.badge_at(camera, cursor, badges), second, "points at poison, beside burn")
	assert_eq(str(second.get_meta(&"debuff")), "poison")
	assert_true(first.offset.x < second.offset.x, "separate badge positions")
	hero.position.x += 4.0
	assert_eq(HOVER.badge_at(camera, cursor, badges), null, "leaves the old position")
	cursor = HOVER.badge_rect(camera, second, axes).get_center()
	assert_eq(HOVER.badge_at(camera, cursor, badges), second, "follows the actor")
	hero.hide()
	assert_eq(HOVER.badge_at(camera, cursor, badges), null, "hidden actors cannot be inspected")
	hero.show()
	hero.statuses.clear()
	hero.sync_debuff_icons()
	assert_true(not second.is_in_group(IconSet.DEBUFF_BADGES), "expired badges leave the hit group")
	assert_eq(HOVER.badge_at(camera, cursor, badges), null, "expired badges cannot be inspected")
	world.free()

func test_every_debuff_has_its_own_title_and_explanation() -> void:
	var descriptions := {}
	for id: String in IconSet.DEBUFFS:
		var entry: Array = HOVER.TEXT.get(id, [])
		assert_eq(entry.size(), 2, id + " has a title and effect")
		if entry.size() != 2:
			continue
		assert_true(str(entry[0]).length() > 0, id + " has a readable title")
		assert_true(str(entry[1]).length() > 0, id + " explains what it does")
		descriptions[entry[1]] = true
	assert_eq(descriptions.size(), IconSet.DEBUFFS.size(), "distinct effects")
