extends SceneTree

## Proves the element visuals exist in a real run: applies Lightning to the mace,
## stands a cluster of raiders next to the hero, swings once, and samples the fx
## pools plus a screenshot. Needs a window.
##
##   godot --path game --script res://tests/probe_visuals.gd

const OUT := "D:/Deepseek Workspaces/horde survival/builds/shots/element_fx.png"
const ENEMY_SCENE := "res://combat/enemy.tscn"

func _initialize() -> void:
	_probe.call_deferred()

func _probe() -> void:
	var status := change_scene_to_file("res://scenes/arena.tscn")
	if status != OK:
		printerr("PROBE FAILED arena: %s" % error_string(status))
		quit(1)
		return
	await scene_changed
	var arena = current_scene
	arena._on_hero_chosen("cleric")
	await process_frame
	var player: Node3D = arena.player
	player.health = 1000000.0
	player.max_health = 1000000.0
	arena.build.imbue = "Lightning"
	arena.build.abilities[0]["imbue"] = "Lightning"
	var scene: PackedScene = load(ENEMY_SCENE)
	var roster: Array[Node3D] = [player]
	for i in 3:
		var enemy = scene.instantiate()
		enemy.position = Vector3(1.4 + float(i), 0.0, -2.2)
		arena.spawner.add_child(enemy)
		enemy.health = 1000000.0
		enemy.max_health = 1000000.0
		if enemy.has_method("set_targets"):
			enemy.set_targets(roster)
	await process_frame
	arena.kit_row = ClassKit.row("cleric", "mace")
	arena.resolve_cast(player.position, Vector3(1.6, 0.0, -2.2), 9.0)
	await process_frame
	await process_frame
	var bursts: int = arena.fx.active_bursts() if arena.fx != null else -1
	var arcs: int = arena.fx.active_arcs() if arena.fx != null else -1
	print("PROBE bursts=%d arcs=%d swing=%.2f" % [bursts, arcs, player._cast_time])
	await RenderingServer.frame_post_draw
	var image := get_root().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(OUT.get_base_dir())
	image.save_png(OUT)
	print("PROBE shot=%s" % OUT)
	quit(0)
