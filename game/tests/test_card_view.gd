extends TestCase

const CARD := preload("res://ui/card_view.tscn")

## Every card this case builds, so a test that forgets its own free() cannot
## leave a node behind for Godot to report as leaked at exit.
var _live: Array[CardView] = []

func cleanup() -> void:
	for view in _live:
		if is_instance_valid(view):
			if view.is_inside_tree():
				view.get_parent().remove_child(view)
			view.free()
	_live.clear()

func _card(rarity: int, extra := {}) -> Dictionary:
	var card := {"kind": "stat", "stat": "Damage", "rarity": rarity, "base": 0.075}
	card.merge(extra, true)
	return card

func _view(card: Dictionary, context := {}) -> CardView:
	var view := CARD.instantiate() as CardView
	view.bind(card, context)
	_live.append(view)
	return view

func test_a_card_is_its_art_and_nothing_else() -> void:
	var view := _view(_card(0))
	assert_true(view.get_node("Name").visible == false, "no name until asked")
	assert_true(view.get_node("Rarity").visible == false, "no rarity word either")
	assert_true(view.get_node("Detail").visible == false, "no numbers")
	assert_true(view.get_node_or_null("Plate") == null, "and nothing behind the art")
	assert_true(view.get_node("Icon").texture != null, "but the art is showing")
	view.free()

func test_the_art_is_the_card_s_own_icon() -> void:
	var stat := _view(_card(2))
	assert_true(stat.get_node("Icon").texture == IconSet.stat_icon("Damage"), "stat art")
	stat.free()
	var aspect := _view({"kind": "aspect", "ability_id": "mace", "aspect": "reach", "rarity": 1})
	assert_true(aspect.get_node("Icon").texture == IconSet.ability_icon("mace"), "aspect art is the spell")
	assert_true(aspect.aspect_mark() == IconSet.aspect_icon("reach"), "aspect badge")
	assert_true(_view({"kind": "stat", "stat": "Damage", "rarity": 0}).aspect_mark() == null, "no badge on a stat")
	aspect.free()
	var imbue := _view({"kind": "imbue", "element": "Ice", "rarity": 1})
	assert_true(imbue.get_node("Icon").texture == IconSet.element_icon("Ice"), "element art")
	imbue.free()
	var learn := _view({"kind": "learn", "ability_id": "meteor", "rarity": 3})
	assert_true(learn.get_node("Icon").texture == IconSet.ability_icon("meteor"), "the new spell's art")
	learn.free()

## Rarity rides on the word, in its own tone, and on one pip per rung.
func test_rarity_is_written_and_pipped() -> void:
	var common := _view(_card(0))
	var mythic := _view(_card(4))
	assert_true(common.rarity_colour() != mythic.rarity_colour(), "two rungs, two tones")
	var label: Label = common.get_node("Rarity")
	assert_true(label.text == "Common", "the rung is spelled out")
	assert_true(label.get_theme_color("font_color") == common.rarity_colour(), "and coloured to match")
	assert_eq(common.pip_count(), 1, "Common wears one pip")
	assert_eq(mythic.pip_count(), 5, "Mythic wears five")
	common.free()
	mythic.free()

func test_hovering_reveals_the_words() -> void:
	var view := _view(_card(0))
	view._on_mouse_entered()
	assert_true(view.get_node("Name").visible, "the name arrives")
	assert_true(view.get_node("Rarity").visible, "with its rung")
	assert_true(view.get_node("Detail").visible, "and what it does")
	assert_true((view.get_node("Name") as Label).text.contains("Damage"), "the face text")
	view._on_mouse_exited()
	assert_true(not view.get_node("Name").visible, "and leaves again")
	view.free()

## The tile must not draw a face: no plate, no scrim, no border of its own.
func test_the_card_is_only_art() -> void:
	var view := _view(_card(1))
	assert_true(view.get_node_or_null("Plate") == null, "no plate")
	assert_true(view.get_node("Icon").texture != null, "just the art")
	view.free()

func test_a_click_is_the_pick() -> void:
	var view := _view(_card(1))
	var picked := {"count": 0}
	view.pressed.connect(func() -> void: picked["count"] += 1)
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	view._gui_input(click)
	assert_eq(picked["count"], 1, "one press, one pick")
	view.free()
