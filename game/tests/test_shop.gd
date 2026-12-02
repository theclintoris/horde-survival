extends TestCase

func _meta(gold: int) -> MetaProgress:
	var meta := MetaProgress.new()
	meta.gold = gold
	return meta

func _shop(gold: int) -> Shop:
	var shop: Shop = preload("res://ui/shop.tscn").instantiate()
	shop.bind(_meta(gold))
	return shop

func test_there_are_twenty_tiles_and_fourteen_are_buyable() -> void:
	var shop := _shop(1000)
	var rows: Array = shop.rows()
	assert_eq(rows.size(), 20, "twenty rows")
	var buyable := 0
	for row in rows:
		if bool(row["purchasable"]):
			buyable += 1
	assert_eq(buyable, 14, "fourteen live upgrades")
	shop.free()

func test_planned_upgrades_are_named_and_labelled() -> void:
	var shop := _shop(1000)
	var locked: Array[String] = []
	for row in shop.rows():
		if not bool(row["purchasable"]):
			locked.append(str(row["stat"]))
			assert_true(str(row["label"]) != "", "%s explains itself" % row["stat"])
			assert_eq(int(row["cost"]), 0, "%s costs nothing" % row["stat"])
	assert_eq(locked, ["Ability Size", "Exp Gain", "Dodge", "Revive Speed", "Revive Charges", "Revive AoE"], "planned upgrades")
	shop.free()

func test_a_locked_row_cannot_be_bought() -> void:
	var shop := _shop(1000)
	var index := 14
	assert_eq(str(shop.rows()[index]["stat"]), "Ability Size", "first planned upgrade")
	assert_true(not shop.purchase(index), "refused")
	assert_eq(shop.meta.gold, 1000, "nothing spent")
	shop.free()

func test_a_purchase_deducts_the_row_cost() -> void:
	var shop := _shop(1000)
	var row: Dictionary = shop.rows()[0]
	assert_eq(str(row["stat"]), "Damage", "first live row")
	assert_true(shop.purchase(0), "bought")
	assert_eq(shop.meta.level("Damage"), 1, "levelled")
	assert_eq(shop.meta.gold, 1000 - int(row["cost"]), "paid the shown cost")
	assert_true(int(shop.rows()[0]["level"]) == 1, "rows refreshed")
	shop.free()

func test_a_purchase_announces_itself_and_the_back_button_leaves() -> void:
	var shop := _shop(1000)
	var bought: Array[String] = []
	var left := [0]
	shop.bought.connect(func(stat: String) -> void: bought.append(stat))
	shop.closed.connect(func() -> void: left[0] += 1)
	assert_true(shop.purchase(0), "bought")
	assert_eq(bought, ["Damage"], "the screen names what it bought")
	var back := shop.get_node("Back") as Button
	back.pressed.emit()
	assert_eq(left[0], 1, "back leaves the shop")
	shop.free()

func test_a_purchase_is_persisted_before_the_shop_moves_on() -> void:
	var path := "user://test_shop_persist.json"
	var meta := MetaProgress.new()
	meta.gold = 900
	assert_true(meta.save_to(path))
	var main := Main.new()
	main.profile_path = path
	main.open_shop()
	var shop: Shop = main._shop
	assert_true(shop.purchase(0), "bought from the run's shop")
	var reread := MetaProgress.new()
	assert_true(reread.load_from(path), "profile still parses")
	assert_eq(reread.gold, 900 - 130, "the spend is on disk")
	assert_eq(reread.level("Damage"), 1, "and so is the level")
	main.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func test_tiles_show_art_tooltips_and_the_higher_next_price() -> void:
	var shop := _shop(1000)
	var grid := shop.get_node("Scroll/Rows") as GridContainer
	assert_eq(grid.columns, 4, "the tiles form a grid")
	var reroll: Button
	var banish: Button
	for i in grid.get_child_count():
		var tile := grid.get_child(i) as Button
		var stat := str(shop.rows()[i]["stat"])
		assert_true(tile.icon != null, "%s has art" % stat)
		assert_true(tile.tooltip_text.contains(Shop.DESCRIPTIONS[stat]), "%s has a hover description" % stat)
		if stat == "Reroll":
			reroll = tile
		if stat == "Banish":
			banish = tile
	var screen: CardScreen = preload("res://ui/card_screen.tscn").instantiate()
	screen._connect_actions()
	assert_eq(screen.get_node("Actions/Reroll").icon, reroll.icon, "draft uses the shop Reroll icon")
	assert_eq(screen.get_node("Actions/Banish").icon, banish.icon, "draft uses the shop Banish icon")
	var damage := grid.get_child(0) as Button
	assert_true(damage.text.contains("130 Gold"), "first rank costs 130")
	damage.pressed.emit()
	assert_true(damage.text.contains("195 Gold"), "second rank costs 195")
	screen.free()
	shop.free()
