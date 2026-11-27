extends SceneTree

## A seeded, headless fifteen-minute run with a naive bot: walk at the nearest
## thing worth walking at, take the first offer every time. It proves the loop
## holds together over a whole run — timeline, drafts, scrolls, bosses, payout —
## which no unit test does, and it prints the numbers a playtester would want.
##
## Run it with:
##   godot --headless --path game --script res://tests/run_probe.gd

const SEED := 20261127
const STEP := 0.1

func _initialize() -> void:
	_probe.call_deferred()

func _probe() -> void:
	var arena: Node = load("res://scenes/arena.tscn").instantiate()
	root.add_child(arena)
	await process_frame
	var main := arena as Main
	main.profile_path = "user://probe_meta.json"
	main._on_hero_chosen("wizard")
	await process_frame
	main.rng.seed = SEED
	main._rng.seed = SEED

	var steps := int(Timeline.RUN_END / STEP)
	var picks := 0
	var scrolls := 0
	for step in steps:
		if main._finished:
			break
		_walk(main)
		# Projectiles and enemy steering live in `_physics_process`, so the frame
		# has to be pumped or nothing ever lands and the probe measures nothing.
		await physics_frame
		main.tick(STEP)
		# The two screens pause the game and wait for a pick; the bot always
		# takes the first offer, which is the safe choice by design.
		if main.screen != null:
			var screen: CardScreenModel = main.screen
			var taken: Dictionary = screen.offers[0]
			screen.choose(0)
			main._apply_and_resume(taken)
			picks += 1
		elif not main._offers.is_empty():
			main._on_scroll_picked(0)
			scrolls += 1

	var survived: bool = main._boss_killed or not main._finished
	print("PROBE seed=%d time=%.1f finished=%s survived=%s kills=%d level=%d picks=%d scrolls=%d"
			% [SEED, main.clock.time, main._finished, survived, main._kills,
				main.build.ability_level, picks, scrolls])
	print("PROBE boss_spawned=%s boss_killed=%s minibosses=%d gold_banked=%d hp=%.0f"
			% [main._boss_spawned, main._boss_killed, main._minibosses,
				main.meta.gold, main.player.health])
	print("PROBE abilities=%s scrolls=%s" % [_ids(main.build.abilities),
			_ids(main.scrolls)])
	quit(0 if main._boss_spawned else 1)

## Walks at the nearest scroll, or failing that the nearest enemy. The player is
## moved directly because `tick` reads input devices, and a headless run has none.
func _walk(main: Main) -> void:
	var target := main.nearest_scroll()
	var goal: Vector3
	if target != null:
		goal = target.position
	else:
		var foe := _nearest_enemy(main)
		if foe == null:
			return
		goal = foe.position
	var to := Torus.wrap_point(goal - main.player.position)
	if to.length() < 0.6:
		return
	var speed: float = Wizard.SPEED * main.player.speed_multiplier
	var advance: Vector3 = to.normalized() * speed * STEP
	main.player.position += advance

func _nearest_enemy(main: Main) -> Node3D:
	var best: Node3D = null
	var best_gap := INF
	for body in main.spawner.get_children():
		if not body is Node3D:
			continue
		var gap := Torus.wrap_point((body as Node3D).position - main.player.position).length()
		if gap < best_gap:
			best_gap = gap
			best = body as Node3D
	return best

func _ids(rows: Array) -> Array:
	var out: Array = []
	for row in rows:
		if row is Dictionary:
			out.append(str(row.get("id", row.get("ability_id", "?"))))
	return out
