extends TestCase

const CLASS_FILES: Array[String] = ["res://classes/wizard.json", "res://classes/cleric.json"]
const ICON_DIRS := ["abilities", "upgrades"]


func _class_rows() -> Array:
	var rows: Array = []
	for path in CLASS_FILES:
		var file := FileAccess.open(path, FileAccess.READ)
		assert_true(file != null, "open " + path)
		if file == null:
			continue
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		assert_true(parsed is Array, "array " + path)
		if parsed is Array:
			rows.append_array(parsed)
	return rows


func test_every_class_ability_has_an_icon() -> void:
	var rows := _class_rows()
	assert_eq(rows.size(), 19, "ability rows")
	for row in rows:
		var id := str(row.get("id", ""))
		assert_true(IconSet.ability_icon(id) != null, "icon for " + id)


func test_every_stat_has_an_icon() -> void:
	for stat in CardDeck.STAT_POOL:
		assert_true(IconSet.stat_icon(str(stat)) != null, "stat " + str(stat))


func test_every_aspect_has_an_icon() -> void:
	for aspect in Aspects.LABELS:
		assert_true(IconSet.aspect_icon(str(aspect)) != null, "aspect " + str(aspect))


func test_every_imbue_element_has_an_icon() -> void:
	for element in ImbueEffects.offered_elements(["hit"]):
		assert_true(IconSet.element_icon(element) != null, "element " + element)


func test_card_icon_routes_each_kind() -> void:
	assert_eq(IconSet.card_icon({"kind": "stat", "stat": "Cast Speed"}), IconSet.stat_icon("Cast Speed"))
	assert_eq(IconSet.card_icon({"kind": "aspect", "aspect": "reach"}), IconSet.aspect_icon("reach"))
	assert_eq(IconSet.card_icon({"kind": "learn", "ability_id": "meteor"}), IconSet.ability_icon("meteor"))
	assert_eq(IconSet.card_icon({"kind": "replace", "ability_id": "ward"}), IconSet.ability_icon("ward"))
	assert_eq(IconSet.card_icon({"kind": "imbue", "element": "Ice"}), IconSet.element_icon("Ice"))


func test_slug_matches_file_names() -> void:
	assert_eq(IconSet.slug("Critical Damage"), "critical_damage")
	assert_eq(IconSet.slug("Max HP"), "max_hp")
	assert_eq(IconSet.slug("Fire"), "fire")


func test_unknown_icon_is_null_not_a_crash() -> void:
	assert_eq(IconSet.ability_icon("does_not_exist"), null, "unknown ability")
	assert_eq(IconSet.stat_icon(""), null, "empty stat")


## The PNGs are only usable once Godot has imported them, and a half-written
## import is invisible to every other test. Count the imported files so a
## missing icon fails here instead of rendering a blank card.
func test_every_shipped_icon_imports() -> void:
	var counts := {}
	for folder: String in ICON_DIRS:
		var dir: String = "res://ui/icons/" + folder
		counts[folder] = 0
		for file in DirAccess.get_files_at(dir):
			if not file.ends_with(".png.import"):
				continue
			counts[folder] = int(counts[folder]) + 1
			var path: String = dir + "/" + file.trim_suffix(".import")
			assert_true(ResourceLoader.exists(path), "imported " + path)
	assert_eq(counts["abilities"], 19, "ability pngs")
	assert_eq(counts["upgrades"], 21, "upgrade pngs")
