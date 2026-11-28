extends SceneTree

## Screenshots the `?` box on both screens. Run it as
##   godot --path game --resolution 1920x1080 --position 320,180 \
##         --script res://tests/capture_spell_help.gd
## with a window (not --headless: the dummy renderer draws nothing). It is not
## a test: the name keeps it out of run_all.gd, and it writes into builds/shots.
## The position is the caller's job: Godot's own screen coordinates disagree with
## the Windows desktop on this machine, so asking the engine to centre the window
## put it half off the right edge.

const OUT := "D:/Deepseek Workspaces/horde survival-hud-icons/builds/shots/"

func _initialize() -> void:
	_capture.call_deferred()

## A capture run is also a thing a human watches, so make sure the window fits
## on the display it was told to open on.
func _fit_window() -> void:
	# _initialize runs before the OS window exists, so wait a frame first.
	await process_frame
	var screen := DisplayServer.get_primary_screen()
	var area := Rect2i(DisplayServer.screen_get_position(screen), DisplayServer.screen_get_size(screen))
	if root.size.x > area.size.x or root.size.y > area.size.y:
		root.size = Vector2i(mini(root.size.x, area.size.x), mini(root.size.y, area.size.y))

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
	await _fit_window()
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
