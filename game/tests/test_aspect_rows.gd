extends TestCase

func _rows() -> Array:
	var all: Array = []
	for class_id in ClassRegistry.load_all("res://classes/classes.json").keys():
		for row in ClassKit.rows_for(class_id):
			all.append(row)
	return all

func _authored(row: Dictionary) -> Array[String]:
	var listed: Array[String] = []
	for id in row.get("aspects", []):
		listed.append(str(id))
	return listed

func test_every_row_lists_aspects() -> void:
	for class_id in ClassRegistry.load_all("res://classes/classes.json").keys():
		for row in ClassKit.rows_for(class_id):
			var id := str(row.get("id", ""))
			assert_true(row.has("aspects"), "%s is authored" % id)
			if row.get("emitter") == "piper":
				assert_eq(_authored(row), [Aspects.REACH], "Pied Piper keeps its duration and cooldown fixed")
			else:
				assert_true((row.get("aspects", []) as Array).size() >= 2, "%s offers at least two" % id)
			var def := ClassKit.definition_for(class_id, id)
			assert_eq(def.aspects, _authored(row), "%s projects the authored list" % id)

func test_no_row_lists_an_aspect_it_cannot_express() -> void:
	for row in _rows():
		for aspect in Aspects.list_for(row):
			assert_true(Aspects.expressible(aspect, row), "%s can express %s" % [str(row.get("id", "")), aspect])

func test_multicast_is_only_on_repeatable_rows() -> void:
	for row in _rows():
		var emitter := str(row.get("emitter", "projectile"))
		if Aspects.list_for(row).has(Aspects.MULTICAST):
			assert_true(emitter in ["projectile", "weapon", "nova", "aura", "placed_rune"], "%s emits" % str(row.get("id", "")))
