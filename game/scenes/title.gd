extends Control
class_name TitleScreen

## The game's front door and its only root. It owns the options panel, and it is
## the one place a run is launched from: the mode goes into `Settings`, and the
## scene change happens here.
##
## `navigate` exists so tests can pin the routing decision without tearing the
## running scene down: with it off, `choose` records the same state and the same
## target but does not move the tree.

const ARENA := "res://scenes/arena.tscn"
const MENU_SCENE := "res://scenes/title.tscn"

const HISTORY_SCENE := preload("res://ui/history_screen.tscn")
const SHOP_SCENE := preload("res://ui/shop.tscn")

static var open_play_on_ready := false
static var arrival_notice := ""

var _shop: Shop
var _history_screen: HistoryScreen
var navigate := true
var next_scene := ""
var progress_path := "user://meta.json"

func _ready() -> void:
	next_scene = ARENA
	Settings.load_settings()
	_apply_window_mode()
	_apply_audio()
	_wire()
	# The bed starts here and never restarts: the autoload outlives every scene
	# change, so a run inherits the stream that was already playing.
	_start_music()
	if open_play_on_ready:
		open_play_on_ready = false
		show_play()
	else:
		$Menu/Items/Play.grab_focus()
	if not arrival_notice.is_empty():
		var notice := AcceptDialog.new()
		notice.title = "Arena locked"
		notice.dialog_text = arrival_notice
		arrival_notice = ""
		add_child(notice)
		notice.confirmed.connect(notice.queue_free)
		notice.canceled.connect(notice.queue_free)
		notice.popup_centered()

func _start_music() -> void:
	var audio := get_node_or_null("/root/Audio")
	if audio != null:
		audio.start_music()
		audio.set_music_duck(0.0)

func target_scene() -> String:
	return ARENA

func choose(next: String) -> void:
	match next:
		"solo":
			Settings.mode = "solo"
			_go()
		"coop":
			Settings.mode = "coop"
			_go()
		"play":
			show_play()
		"meta":
			open_meta_upgrades()
		"play_back":
			hide_play()
		"history":
			open_history()
		"options":
			show_options()
		"quit":
			if navigate and is_inside_tree():
				get_tree().quit()
		"back":
			hide_options()

func _go() -> void:
	next_scene = ARENA
	if navigate and is_inside_tree():
		get_tree().change_scene_to_file(ARENA)

func _wire() -> void:
	for row in [
		["Menu/Items/Play", "play"], ["Menu/Items/History", "history"], ["Menu/Items/Options", "options"], ["Menu/Items/Quit", "quit"],
		["PlayMenu/Items/Solo", "solo"], ["PlayMenu/Items/Coop", "coop"],
		["PlayMenu/Items/MetaUpgrades", "meta"], ["PlayMenu/Items/Back", "play_back"],
	]:
		var button := get_node(row[0]) as Button
		button.pressed.connect(choose.bind(row[1]))
	var back := get_node_or_null("Options/Rows/BackRow/Back") as Button
	if back != null and not back.pressed.is_connected(hide_options):
		back.pressed.connect(hide_options)
	var mode_box := get_node_or_null("Options/Rows/WindowRow/WindowMode") as OptionButton
	if mode_box != null and mode_box.item_selected.get_connections().is_empty():
		mode_box.item_selected.connect(on_window_mode)
	var music := get_node_or_null("Options/Rows/MusicRow/Music") as HSlider
	if music != null and music.value_changed.get_connections().is_empty():
		music.value_changed.connect(on_music)
	var sound := get_node_or_null("Options/Rows/SoundRow/Sound") as HSlider
	if sound != null and sound.value_changed.get_connections().is_empty():
		sound.value_changed.connect(on_sound)
	var numbers := get_node_or_null("Options/Rows/NumbersRow/DamageNumbers") as CheckButton
	if numbers != null and numbers.toggled.get_connections().is_empty():
		numbers.toggled.connect(on_numbers)
	var reset := get_node_or_null("Options/Rows/ResetRow/Reset") as Button
	if reset != null and reset.pressed.get_connections().is_empty():
		reset.pressed.connect(on_reset)

## The audio autoload arrives in its own task; reaching for it by node keeps the
## title screen loadable before it exists (and in tests that never boot a run).
func _apply_audio() -> void:
	var audio := get_node_or_null("/root/Audio")
	if audio != null:
		audio.apply_settings()

func show_play() -> void:
	$Menu.hide()
	$PlayMenu.show()
	if is_inside_tree():
		$PlayMenu/Items/Solo.grab_focus()

func hide_play() -> void:
	$PlayMenu.hide()
	$Menu.show()
	if is_inside_tree():
		$Menu/Items/Play.grab_focus()

func open_meta_upgrades() -> void:
	if is_instance_valid(_shop):
		return
	var profile := MetaProgress.new()
	profile.load_from(progress_path)
	_shop = SHOP_SCENE.instantiate() as Shop
	add_child(_shop)
	_shop.bind(profile)
	_shop.bought.connect(_save_purchase)
	_shop.closed.connect(_close_meta_upgrades)
	$PlayMenu.hide()
	if is_inside_tree():
		_shop.get_node("Back").grab_focus()

func _save_purchase(_stat: String) -> void:
	_shop.meta.save_to(progress_path)

func _close_meta_upgrades() -> void:
	_shop.hide()
	_shop.queue_free()
	_shop = null
	show_play()
	if is_inside_tree():
		$PlayMenu/Items/MetaUpgrades.grab_focus()

func open_history() -> void:
	if is_instance_valid(_history_screen):
		return
	var profile := MetaProgress.new()
	profile.load_from(progress_path)
	_history_screen = HISTORY_SCENE.instantiate() as HistoryScreen
	add_child(_history_screen)
	_history_screen.bind(profile.history, ClassRegistry.load_all("res://classes/classes.json"))
	_history_screen.closed.connect(_close_history)
	$Menu.hide()

func _close_history() -> void:
	_history_screen.hide()
	_history_screen.queue_free()
	_history_screen = null
	$Menu.show()
	if is_inside_tree():
		$Menu/Items/History.grab_focus()

# --- options ---------------------------------------------------------------

func show_options() -> void:
	$Menu.visible = false
	$PlayMenu.hide()
	$Options.visible = true
	_sync_options()

func hide_options() -> void:
	$Options.visible = false
	$Menu.visible = true

func options_visible() -> bool:
	return $Options.visible

func _sync_options() -> void:
	var mode_box := get_node_or_null("Options/Rows/WindowRow/WindowMode") as OptionButton
	if mode_box != null:
		mode_box.selected = 0 if Settings.window_mode == "windowed" else 1
	var music := get_node_or_null("Options/Rows/MusicRow/Music") as HSlider
	if music != null:
		music.value = Settings.music_volume * 100.0
	var sound := get_node_or_null("Options/Rows/SoundRow/Sound") as HSlider
	if sound != null:
		sound.value = Settings.sfx_volume * 100.0
	var numbers := get_node_or_null("Options/Rows/NumbersRow/DamageNumbers") as CheckButton
	if numbers != null:
		numbers.button_pressed = Settings.damage_numbers

func _apply_window_mode() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if Settings.window_mode == "fullscreen" else DisplayServer.WINDOW_MODE_WINDOWED
	DisplayServer.window_set_mode(want)

func on_window_mode(index: int) -> void:
	Settings.window_mode = "fullscreen" if index == 1 else "windowed"
	Settings.save()
	_apply_window_mode()

func on_music(value: float) -> void:
	Settings.set_volume("music_volume", value / 100.0)
	Settings.save()
	_apply_audio()

func on_sound(value: float) -> void:
	Settings.set_volume("sfx_volume", value / 100.0)
	Settings.save()
	_apply_audio()

func on_numbers(on: bool) -> void:
	Settings.damage_numbers = on
	Settings.save()

## The reset button is armed once it has been pressed: the second press erases.
func reset_armed() -> bool:
	var button := get_node_or_null("Options/Rows/ResetRow/Reset") as Button
	return button != null and button.text.begins_with("Erase")

## Two presses, so a misclick never erases a career. The first press arms the
## button and renames it; `confirm_reset` is the second press.
func on_reset() -> void:
	var button := get_node_or_null("Options/Rows/ResetRow/Reset") as Button
	if button == null:
		return
	if button.text.begins_with("Erase"):
		confirm_reset()
		button.text = "Reset progress"
	else:
		button.text = "Erase all progress?"

func confirm_reset() -> void:
	if FileAccess.file_exists(progress_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(progress_path))
	var label := get_node_or_null("Options/Rows/ResetRow/Status") as Label
	if label != null:
		label.text = "Progress erased."
