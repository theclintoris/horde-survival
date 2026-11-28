extends SceneTree
## Renders one ranger cast per emitter in the real arena, so the eighty roster
## recipes can be reviewed without playing each class.
##   godot --path game --resolution 1920x1080 --position 320,180 \
##         --script res://tests/capture_ranger_spells.gd

const OUT := "D:/Deepseek Workspaces/horde-spell-art/builds/shots"
const SPELLS := [
	"longbow", "aimed_shot", "volley", "piercing_shot", "rain_of_arrows",
	"snare_trap", "barbed_net", "backstep", "camouflage", "hunting_grounds",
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
	arena._on_hero_chosen("ranger")
	for i in 90:
		await process_frame
	var player = arena.player
	if player == null:
		print("NO PLAYER")
		quit(1)
		return
	var fx = arena.spell_fx
	if fx == null:
		print("NO SPELLFX")
		quit(1)
		return
	var feet: Vector3 = player.global_position
	for id in SPELLS:
		var row := ClassKit.row("ranger", str(id))
		if row.is_empty():
			print("NO ROW %s" % id)
			continue
		var reach := float(row.get("range", 12.0))
		if reach <= 0.0:
			reach = 12.0
		# Aim a few metres ahead, the way a player does, so the shot stays in
		# frame; casting at max range puts every effect off screen.
		var ahead := minf(reach, 4.0)
		var ctx := {
			"id": str(id),
			"emitter": str(row.get("emitter", "projectile")),
			"origin": feet,
			"aim": Vector3.FORWARD,
			"target": feet + Vector3.FORWARD * ahead,
			"radius": float(row.get("radius", 3.0)),
			"reach": reach,
			"duration": float(row.get("duration", 0.0)),
			"delay": float(row.get("delay", 0.8 if str(row.get("emitter", "")) == "delayed_strike" else 0.0)),
			"element": "",
			"base_tint": SpellRecipes.CLASS_TINTS["ranger"],
		}
		fx.set_context(ctx)
		fx.play(SpellRecipes.build(str(id), ctx), SpellRecipes.tint_for(ctx))
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var path := "%s/ranger_%s.png" % [OUT, id]
		image.save_png(path)
		print("SHOT %s %dx%d" % [path, image.get_width(), image.get_height()])
		for i in 24:
			await process_frame
	print("DONE")
	quit(0)
