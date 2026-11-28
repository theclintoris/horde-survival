extends SceneTree

## Measures frame time with a fixed crowd on the real arena. Needs a window.
##
##   godot --path game --script res://tests/bench_swarm.gd -- 240
##
## The player and the crowd are made unkillable so the count stays fixed for the
## whole sample: this measures AI, collision and rendering, not balance.

const ENEMY_SCENE := "res://combat/enemy.tscn"
const WARMUP := 1.5
const SAMPLE := 5.0

func _initialize() -> void:
	var custom := OS.get_cmdline_user_args()
	var count := int(custom[0]) if custom.size() > 0 else 120
	_run.call_deferred(count)

func _run(count: int) -> void:
	_watchdog()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var status := change_scene_to_file("res://scenes/arena.tscn")
	if status != OK:
		printerr("BENCH FAILED arena: %s" % error_string(status))
		quit(1)
		return
	await scene_changed
	var arena = current_scene
	arena._on_hero_chosen("cleric")
	await process_frame
	var player: Node3D = arena.player
	player.max_health = 1000000.0
	player.health = 1000000.0
	var scene: PackedScene = load(ENEMY_SCENE)
	var ring := 18.0
	for i in count:
		var enemy = scene.instantiate()
		var angle := TAU * float(i) / float(maxi(count, 1))
		enemy.position = Vector3(cos(angle) * ring, 0.0, sin(angle) * ring)
		arena.spawner.add_child(enemy)
		enemy.health = 1000000.0
		enemy.max_health = 1000000.0
		var roster: Array[Node3D] = [player]
		if enemy.has_method("set_targets"):
			enemy.set_targets(roster)
		elif "target" in enemy:
			enemy.target = player
	await _wait(WARMUP)
	var frames := 0
	var frames_ms: Array[float] = []
	var started := Time.get_ticks_usec()
	var last := started
	while true:
		await process_frame
		var now := Time.get_ticks_usec()
		frames += 1
		frames_ms.append(float(now - last) / 1000.0)
		last = now
		if float(now - started) >= SAMPLE * 1000000.0:
			break
	var elapsed := float(Time.get_ticks_usec() - started) / 1000000.0
	var total := 0.0
	for ms in frames_ms:
		total += ms
	var avg_ms := total / float(maxi(frames, 1))
	var sorted: Array = frames_ms.duplicate()
	sorted.sort()
	var last_index: int = maxi(sorted.size() - 1, 0)
	var p99: float = float(sorted[mini(last_index, int(float(sorted.size()) * 0.99))])
	var worst: float = float(sorted[last_index])
	var bodies: int = int(arena.spawner.get_child_count())
	print("BENCH count=%d alive=%d frames=%d avg_fps=%.1f avg_ms=%.2f p99_ms=%.2f worst_ms=%.2f" % [
		count, bodies, frames, float(frames) / maxf(elapsed, 0.001), avg_ms, p99, worst
	])
	quit(0)

func _wait(seconds: float) -> void:
	var until := Time.get_ticks_usec() + int(seconds * 1000000.0)
	while Time.get_ticks_usec() < until:
		await process_frame

func _watchdog() -> void:
	await create_timer(45.0).timeout
	printerr("BENCH TIMEOUT")
	quit(2)