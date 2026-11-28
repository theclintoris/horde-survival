extends SceneTree
## One representative cast per roster class, rendered in the real arena so the
## eighty recipes can be compared side by side with their class tints.
##   godot --path game --resolution 1920x1080 --position 320,180 \
##         --script res://tests/capture_roster_casts.gd

const OUT := "D:/Deepseek Workspaces/horde-spell-art/builds/shots"
const LOOKS := [
	["knight", "longsword"],
	["paladin", "hammerfall"],
	["rogue", "fan_of_knives"],
	["assassin", "thousand_cuts"],
	["sorcerer", "discharge"],
	["warlock", "imp_pack"],
	["necromancer", "bone_colossus"],
]


func _initialize() -> void:
	_go.call_deferred()


func _ensure_autoloads() -> void:
	for entry in [["Settings", "res://core/settings.gd"], ["Audio", "res://audio/audio.gd"]]:
		var name: String = entry[0]
		if root.get_node_or_null(name) != null:
			continue
		var script: Script = load(str(entry[1]))
		if script == null:
			continue
		var node := Node.new()
		node.name = name
		node.set_script(script)
		root.add_child(node)


func _go() -> void:
	_ensure_autoloads()
	var arena: Node = load("res://scenes/arena.tscn").instantiate()
	root.add_child(arena)
	for i in 4:
		await process_frame
	arena._on_hero_chosen("wizard")
	for i in 90:
		await process_frame
	var player = arena.player
	var fx = arena.spell_fx
	if player == null or fx == null:
		print("NO ARENA")
		quit(1)
		return
	var feet: Vector3 = player.global_position
	for look in LOOKS:
		var class_id := str(look[0])
		var id := str(look[1])
		var row := ClassKit.row(class_id, id)
		if row.is_empty():
			print("NO ROW %s" % id)
			continue
		var reach := float(row.get("range", 8.0))
		var ctx := {
			"id": id,
			"emitter": str(row.get("emitter", "projectile")),
			"origin": feet,
			"aim": Vector3.FORWARD,
			"target": feet + Vector3.FORWARD * minf(reach, 4.0),
			"radius": float(row.get("radius", 3.0)),
			"reach": reach,
			"duration": float(row.get("duration", 0.0)),
			"delay": float(row.get("delay", 0.8)),
			"element": "",
			"base_tint": SpellRecipes.CLASS_TINTS[class_id],
		}
		fx.set_context(ctx)
		fx.play(SpellRecipes.build(id, ctx), SpellRecipes.tint_for(ctx))
		for i in 7:
			await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var path := "%s/roster_%s_%s.png" % [OUT, class_id, id]
		image.save_png(path)
		print("SHOT %s" % path)
		for i in 70:
			await process_frame
	print("DONE")
	quit(0)
