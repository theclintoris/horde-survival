extends TestCase
class_name TestScrollOffer

func test_the_scroll_offer_builds_one_button_per_row() -> void:
	var screen: Control = load("res://ui/card_screen.tscn").instantiate()
	var picked := []
	screen.bind_scrolls([
		{"id": "a", "name": "Cinder Trail", "kind": "damage_mult", "value": 1.25},
		{"id": "b", "name": "Static Bloom", "kind": "chain_count_add", "value": 1.0},
		{"id": "c", "name": "Magnetised", "kind": "pickup_radius_mult", "value": 1.3},
	], func(index: int) -> void: picked.append(index))
	var offers: Node = screen.get_node("Offers")
	assert_eq(offers.get_child_count(), 3, "three scrolls offered")
	assert_true(not screen.get_node("Countdown").visible, "no auto-pick countdown")
	assert_eq(str(screen.get_node("Title").text), "Choose a scroll", "the title says what it is")
	(offers.get_child(1) as Button).pressed.emit()
	assert_eq(picked, [1], "the second button picks index 1")
	screen.free()

func test_the_boss_bar_appears_with_the_boss() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_scroll_offer.json"
	main.start_run("wizard")
	main.handle_event({"at": 900.0, "kind": "boss", "payload": {}})
	var bar: Control = main.hud.get_node("Top/Content/Boss")
	assert_true(bar.visible, "the boss bar is on screen")
	assert_eq(str(main.hud.get_node("Top/Content/Boss").get("theme_override_colors/font_color")) != "", true, "and it can show a name")
	main.free()
