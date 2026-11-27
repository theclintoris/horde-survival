extends TestCase

func _meta(gold: int) -> MetaProgress:
	var meta := MetaProgress.new()
	meta.gold = gold
	return meta

func _shop(gold: int) -> Shop:
	var shop: Shop = preload("res://ui/shop.tscn").instantiate()
	shop.bind(_meta(gold))
	return shop

func test_there_are_twenty_rows_and_sixteen_are_buyable() -> void:
	var shop := _shop(1000)
	var rows: Array = shop.rows()
	assert_eq(rows.size(), 20, "twenty rows")
	var buyable := 0
	for row in rows:
		if bool(row["purchasable"]):
			buyable += 1
	assert_eq(buyable, 16, "sixteen live rows")
	shop.free()

func test_the_four_locked_rows_are_named_and_labelled() -> void:
	var shop := _shop(1000)
	var locked: Array[String] = []
	for row in shop.rows():
		if not bool(row["purchasable"]):
			locked.append(str(row["stat"]))
			assert_true(str(row["label"]) != "", "%s explains itself" % row["stat"])
			assert_eq(int(row["cost"]), 0, "%s costs nothing" % row["stat"])
	assert_eq(locked, ["Pickup Range", "Revive Speed", "Revive Charges", "Revive AoE"], "the four locked rows")
	shop.free()

func test_a_locked_row_cannot_be_bought() -> void:
	var shop := _shop(1000)
	var index := 16
	assert_eq(str(shop.rows()[index]["stat"]), "Pickup Range", "first locked row")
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
