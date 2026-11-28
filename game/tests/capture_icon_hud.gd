extends SceneTree

## Screenshots the icon-first HUD and the icon-first level-up cards, over a real
## run so the art is judged against the game and not a grey void. Run it as
##   godot --path game --resolution 1920x1080 --position 320,180 \
##         --script res://tests/capture_icon_hud.gd
## with a window (not --headless: the dummy renderer draws nothing). It is not a
## test: the name keeps it out of run_all.gd, and it writes into builds/shots.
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

## `--script` starts the loop before autoloads are added, so put the two the run
## touches in place first.
func _ensure_autoloads() -> void:
	for pair in [["Settings", "res://core/settings.gd"], ["Audio", "res://audio/audio.gd"]]:
		var key: String = pair[0]
		if root.has_node(key):
			continue
		var script: Script = load(pair[1])
		if script == null:
			continue
		var node := script.new() as Node
		node.name = key
		root.add_child(node)

func _capture() -> void:
	await _fit_window()
	await process_frame
	_ensure_autoloads()
	var arena: PackedScene = load("res://scenes/arena.tscn")
	var main: Node = arena.instantiate()
	root.add_child(main)
	await process_frame
	main._on_hero_chosen("cleric")
	await process_frame
	main.build.add_ability("mend")
	main.build.add_ability("warding_light")
	main.build.add_ranks("mace", "strength", 2)
	main.build.imbue = "Fire"
	if not main.build.abilities.is_empty():
		main.build.abilities[0]["imbue"] = "Fire"
	main._sync_abilities()
	await _settle(16)

	_save(root, "icon_hud_rest.png")
	var bar: SpellBar = main.hud.spell_bar
	if bar.slot_count() > 1:
		(bar.get_child(1) as SpellSlot).mouse_entered.emit()
		await _settle()
		_save(root, "icon_hud_hover.png")
		(bar.get_child(1) as SpellSlot).mouse_exited.emit()

	main.begin_party_pause()
	await _settle(20)
	_save(root, "icon_cards_rest.png")
	if is_instance_valid(main._card_view):
		var box: HBoxContainer = main._card_view.get_node("Offers")
		if box.get_child_count() > 1:
			(box.get_child(1) as CardView)._on_mouse_entered()
			await _settle()
			_save(root, "icon_cards_hover.png")
	main._resolve_party_pause()
	await _settle(2)
	await _capture_rarity_row()
	print("captured")
	quit(0)

## One row of every rung side by side, so the pip ladder can be judged as a set
## instead of hoping a random draft happens to deal three different rarities.
func _capture_rarity_row() -> void:
	var layer := CenterContainer.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(layer)
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	layer.add_child(box)
	for rung in CardView.NAMES.size():
		var view: CardView = load("res://ui/card_view.tscn").instantiate()
		box.add_child(view)
		view.bind({
			"kind": "stat",
			"stat": "Damage",
			"rarity": rung,
			"magnitude": 0.075,
		}, {})
	await _settle(4)
	_save(root, "icon_cards_rarity.png")
	layer.queue_free()

func _settle(frames := 6) -> void:
	for _i in frames:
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
