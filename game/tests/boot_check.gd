extends SceneTree

## The boot check: the game opens on the title and its Play menu works,
## and the arena still comes up with a hero screen and a run.
##
## Run with:
##   godot --headless --path game --script res://tests/boot_check.gd
##
## Deliberately untyped on the scenes: this script is the compile root of a
## --script boot, before the autoloads are registered, so naming TitleScreen or
## Main here would pull in their scripts (which name Settings) too early and
## fail to compile. Node lookups and calls still find the same things at run time.

const ARENA := "res://scenes/arena.tscn"

func _initialize() -> void:
	_check.call_deferred()

func _titled() -> bool:
	var scene_path: String = ProjectSettings.get_setting("application/run/main_scene")
	var status := change_scene_to_file(scene_path)
	if status != OK:
		printerr("BOOT FAILED %s: %s" % [scene_path, error_string(status)])
		return false
	await scene_changed
	var title = current_scene
	if title == null or not title.has_method("target_scene"):
		printerr("BOOT FAILED default scene has no TitleScreen script")
		return false
	var menu := title.get_node_or_null("Menu/Items")
	var play := menu.get_node_or_null("Play") as Button
	play.pressed.emit()
	var solo := title.get_node_or_null("PlayMenu/Items/Solo")
	var coop := title.get_node_or_null("PlayMenu/Items/Coop")
	var meta := title.get_node_or_null("PlayMenu/Items/MetaUpgrades") as Button
	meta.pressed.emit()
	var shop := title.get_node_or_null("Shop") as Control
	var options := menu.get_node_or_null("Options") if menu != null else null
	var quit_button := menu.get_node_or_null("Quit") if menu != null else null
	var ok := solo != null and coop != null and options != null and quit_button != null and shop != null and shop.visible
	print("BOOT %s title=%s solo=%s coop=%s options=%s quit=%s shop=%s" % [
		"OK" if ok else "FAILED", scene_path,
		solo != null, coop != null, options != null, quit_button != null, shop != null,
	])
	return ok

func _arena() -> bool:
	var status := change_scene_to_file(ARENA)
	if status != OK:
		printerr("BOOT FAILED %s: %s" % [ARENA, error_string(status)])
		return false
	await scene_changed
	var arena = current_scene
	if arena == null or not arena.has_method("start_run"):
		printerr("BOOT FAILED arena has no Main script")
		return false
	# The arena opens on the hero screen, so a run only exists once a hero is
	# chosen. Check the screen first, then choose and check the run.
	var hero = arena.get("_hero_select")
	var picking := is_instance_valid(hero)
	arena._on_hero_chosen("wizard")
	var player = arena.get("player")
	var ability = arena.get("ability")
	var spawner = arena.get("spawner")
	var hud = arena.get("hud")
	var ok := picking and player != null and ability != null \
		and spawner != null and hud != null
	print("BOOT %s run hero_select=%s player=%s ability=%s spawner=%s hud=%s gems=%s" % [
		"OK" if ok else "FAILED", picking,
		player != null, ability != null, spawner != null,
		hud != null, is_instance_valid(arena.get("gem_view")),
	])
	return ok

func _check() -> void:
	var titled := await _titled()
	var ran := await _arena()
	quit(0 if titled and ran else 1)
