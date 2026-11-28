extends TestCase

const HUD_SCENE := preload("res://ui/hud.tscn")

func _ability(display_name: String, level: int, emitter := "weapon") -> Ability:
	var def := AbilityDef.new()
	def.display_name = display_name
	def.id = IconSet.slug(display_name)
	def.emitter = emitter
	def.cadence = 1.2
	var ability: Ability = track(Ability.new())
	ability.definition = def
	ability.level = level
	return ability

## A HUD outside the tree: no `@onready` labels exist yet, which is exactly the
## shape a guest HUD has for the first frame.
func test_the_bar_is_built_on_first_push() -> void:
	var hud := Hud.new()
	hud.set_abilities([])
	assert_true(hud.spell_bar != null, "the bar exists")
	assert_eq(hud.spell_bar.slot_count(), 0, "and draws nothing yet")
	hud.free()

func test_the_pushed_abilities_reach_the_bar() -> void:
	var hud := Hud.new()
	var mace := _ability("Mace", 2)
	hud.set_abilities([mace], "Fire")
	assert_eq(hud.spell_bar.slot_count(), 1, "one slot")
	assert_eq(hud.spell_bar.slot_id(0), "mace", "the art follows the push")
	assert_eq(hud.spell_bar.slot_level(0), 2, "and its level")
	assert_eq(hud.spell_bar.slot_imbue(0), "Fire", "and the weapon element")
	mace.free()
	hud.free()

## `_process` drives the meters, and a HUD in the tree renders the retired line
## without error even though the label is hidden.
func test_the_hud_ticks_its_bar_and_keeps_the_hidden_label_writable() -> void:
	var hud := HUD_SCENE.instantiate() as Hud
	(Engine.get_main_loop() as SceneTree).root.add_child(hud)
	var player := Wizard.new()
	hud.bind(RunClock.new(), XpPool.new(), player, BuildState.new())
	var mace := _ability("Mace", 1)
	mace._cooldown = 0.6
	mace._rearm = 1.2
	hud.set_abilities([mace])
	hud.ability_text = "Mace 1"
	hud._process(0.0)
	assert_almost_eq(hud.spell_bar.slot_fraction(0), 0.5, 0.01, "half re-armed")
	assert_true(not hud.ability_label.visible, "the stats line is retired")
	assert_eq(hud.ability_label.text, "Mace 1", "but still carries the pushed text")
	mace.free()
	hud.free()
	player.free()

func test_a_real_run_pushes_its_build_to_the_bar() -> void:
	var main := Main.new()
	main.profile_path = "user://test_meta_hud_bar.json"
	if FileAccess.file_exists(main.profile_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(main.profile_path))
	main.start_run("cleric")
	assert_eq(main.hud.spell_bar.slot_count(), 1, "the mace slot")
	assert_eq(main.hud.spell_bar.slot_id(0), "mace", "the weapon is drawn")
	assert_eq(main.hud.spell_bar.slot_level(0), 1, "at level one")
	main.build.add_ability("mend")
	main._sync_abilities()
	assert_eq(main.hud.spell_bar.slot_count(), 2, "a drafted spell joins the bar")
	assert_eq(main.hud.spell_bar.slot_id(1), "mend", "in slot order")
	main.free()
