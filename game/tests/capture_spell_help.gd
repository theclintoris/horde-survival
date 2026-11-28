extends SceneTree

## Screenshots the `?` box on both screens. Run it as
##   godot --path game --script res://tests/capture_spell_help.gd
## with a window (not --headless: the dummy renderer draws nothing). It is not
## a test: the name keeps it out of run_all.gd, and it writes into builds/shots.

const OUT := "D:/Deepseek Workspaces/horde survival/builds/shots/"

func _initialize() -> void:
	_capture()

func _build() -> BuildState:
	var build := BuildState.new()
	build.add_ability("mend", 3)
	build.add_ability("warding_light", 6)
	build.add_ranks("arcane_bolt", "strength", 4)
	build.add_ranks("arcane_bolt", "speed", 2)
	build.add_ranks("mend", "reach", 2)
	build.imbue = "Fire"
	build.abilities[0]["imbue"] = "Fire"
	return build

func _capture() -> void:
	var build := _build()

	var hud: Hud = load("res://ui/hud.tscn").instantiate()
	root.add_child(hud)
	hud.build = build
	hud.refresh_help()
	hud.spell_help.show_help()
	await _settle()
	_save(root, "spell_help_hud.png")
	hud.free()

	var offers := CardDeck.level_up(build.as_context(), RandomNumberGenerator.new(),
			["hit"], [], "wizard", [])
	var model := CardScreenModel.new()
	model.open(offers, build.as_context(), 60.0)
	var screen: CardScreen = load("res://ui/card_screen.tscn").instantiate()
	root.add_child(screen)
	screen.bind(model)
	screen.spell_help.show_help()
	await _settle()
	_save(root, "spell_help_cards.png")
	screen.free()

	print("captured")
	quit(0)

func _settle() -> void:
	for _i in 6:
		await process_frame

func _save(node: Node, file: String) -> void:
	var window := node as Window
	if window == null:
		push_error("no window to capture")
		return
	var image := window.get_texture().get_image()
	if image == null:
		push_error("no image")
		return
	image.save_png(OUT + file)
	print("wrote ", OUT + file, " ", image.get_width(), "x", image.get_height())
