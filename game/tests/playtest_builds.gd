extends SceneTree

## Compare equal Strength/Speed investment in an actual arena with fixed input.
## godot --headless --fixed-fps 60 --path game --script res://tests/playtest_builds.gd

const SPELLS := ["arcane_bolt", "mana_lance", "arcane_blast", "meteor"]
const SEEDS := [2711, 2712, 2713]
const LIMIT := 60.0
const FPS := 60
const ACTIONS := ["move_left", "move_right", "move_up", "move_down"]

func _initialize() -> void:
	_compare.call_deferred()

func _compare() -> void:
	for encounter in ["horde", "boss"]:
		for value in SEEDS:
			for focused in [true, false]:
				await _trial(int(value), encounter, focused)
	current_scene.queue_free()
	await process_frame
	IconSet.forget()
	quit()

func _trial(value: int, encounter: String, focused: bool) -> void:
	seed(value)
	change_scene_to_file("res://scenes/arena.tscn")
	await scene_changed
	paused = false
	var arena = current_scene
	var profile := "user://build_playtest_%d_%d_%s_%s.json" % [OS.get_process_id(), value, encounter, focused]
	arena.profile_path = profile
	arena.rng.seed = value
	arena._rng.seed = value
	arena._on_hero_chosen("wizard")
	arena.events.clear()
	# Keep the assigned ranks fixed while gems and pickups still run normally.
	arena.xp._curve_scale = 100000.0
	for id in SPELLS:
		if id != SPELLS[0]:
			arena.build.add_ability(id)
		var ranks := (8 if id == SPELLS[0] else 0) if focused else 2
		arena.build.set_ranks(id, Aspects.STRENGTH, ranks)
		arena.build.set_ranks(id, Aspects.SPEED, ranks)
	arena._sync_abilities()
	arena._sync_build_stats()
	for i in arena._local_member().abilities.size():
		arena._local_member().abilities[i]._rng.seed = value + i
	arena.clock.time = 360.0 if encounter == "horde" else 840.0
	var boss: Enemy
	if encounter == "boss":
		var defs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://run/boss_defs.json"))
		boss = arena.summon_boss(defs["boss"])
	var start: float = arena.clock.time
	var boss_killed := false
	for frame in int(LIMIT * FPS):
		if arena._finished:
			break
		var foes: Array = arena.spawner.get_children()
		if is_instance_valid(boss) and not boss.is_queued_for_deletion():
			foes.append(boss)
		if encounter == "boss" and not is_instance_valid(boss):
			boss_killed = arena._boss_killed
			break
		if frame % 6 == 0:
			_steer(arena.player.position, foes, frame)
		await physics_frame
	_release_actions()
	var boss_hp := 100.0
	if boss_killed or arena._boss_killed:
		boss_hp = 0.0
	elif is_instance_valid(boss):
		boss_hp = 100.0 * boss.health / boss.max_health
	print("BUILD seed=%d encounter=%s build=%s seconds=%.1f kills=%d hp=%.1f boss_hp=%.1f"
			% [value, encounter, "focused" if focused else "spread", arena.clock.time - start,
				arena._kills, arena.player.health, boss_hp])
	if FileAccess.file_exists(profile):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(profile))

func _steer(at: Vector3, foes: Array, frame: int) -> void:
	var nearest := Vector3.ZERO
	var distance := INF
	for foe in foes:
		if not foe is Enemy or foe.is_queued_for_deletion():
			continue
		var gap := Torus.wrap_point(foe.position - at)
		if gap.length_squared() < distance:
			distance = gap.length_squared()
			nearest = gap
	var heading := nearest.normalized()
	if distance < 3.0 * 3.0:
		heading = -heading
	elif distance < 7.0 * 7.0:
		heading = Vector3(-heading.z, 0.0, heading.x)
	elif nearest.is_zero_approx():
		heading = Vector3(cos(frame / 90.0), 0.0, sin(frame / 90.0))
	_release_actions()
	var weights := [-heading.x, heading.x, -heading.z, heading.z]
	for i in ACTIONS.size():
		if weights[i] > 0.0:
			Input.action_press(ACTIONS[i], weights[i])

func _release_actions() -> void:
	for action in ACTIONS:
		Input.action_release(action)
