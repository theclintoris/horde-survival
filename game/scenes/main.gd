extends Node
class_name Main

signal run_finished

const PROJECTILE_SCENE := preload("res://combat/projectile.tscn")
const CARD_SCREEN_SCENE := preload("res://ui/card_screen.tscn")
const ENEMY_SCENE := preload("res://combat/enemy.tscn")
const WIZARD_SCENE := preload("res://player/wizard.tscn")
const RIG_SCENE := preload("res://player/camera_rig.tscn")
const ABILITY_RESOURCE := preload("res://ability/arcane_bolt.tres")

var clock := RunClock.new()
var spawner: Spawner = null
var xp := XpPool.new()
var build := BuildState.new()
var player: CharacterBody3D = null
var kill_times: Array[float] = []
var _finished := false
var ability: Ability = null
var screen: CardScreenModel = null
var rng := RandomNumberGenerator.new()
var rig: Node3D = null
var _rig_attached := false
var _pending_drafts := 0

func start_run() -> void:
	if spawner != null:
		return
	clock = RunClock.new()
	xp = XpPool.new()
	build = BuildState.new()
	kill_times.clear()
	_finished = false
	_pending_drafts = 0
	_rig_attached = false
	spawner = Spawner.new()
	spawner.enemy_scene = ENEMY_SCENE
	spawner.enemy_died.connect(on_enemy_died)
	add_child(spawner)
	player = WIZARD_SCENE.instantiate()
	add_child(player)
	rig = RIG_SCENE.instantiate()
	add_child(rig)
	ability = Ability.new()
	ability.definition = ABILITY_RESOURCE
	ability.cast_fired.connect(cast_at)
	add_child(ability)

func _process(delta: float) -> void:
	tick(delta)

func tick(delta: float) -> void:
	clock.advance(delta)
	if screen != null or player == null:
		return
	if not _rig_attached and player.is_inside_tree():
		_rig_attached = true
		rig.attach_to(player)
	spawner.tick(delta, kill_rate(), clock.paused, HpRamp.at(clock.time), player)
	player.move(Vector2(cos(clock.time * 0.4), sin(clock.time * 0.4)), delta)
	ability.origin = player.global_position if player.is_inside_tree() else player.position
	ability.tick(delta, spawner.get_children())

func kill_rate() -> float:
	var window := 5.0
	var recent := 0
	for stamp in kill_times:
		if clock.time - stamp <= window:
			recent += 1
	return float(recent) / window

func on_enemy_died(_position: Vector3) -> void:
	kill_times.append(clock.time)
	grant_xp(1.0)
	kill_times.assign(kill_times.filter(func(stamp): return clock.time - stamp <= 5.0))

func grant_xp(amount: float) -> void:
	_pending_drafts += xp.add(amount)
	if _pending_drafts > 0 and screen == null:
		open_level_up()

func open_level_up() -> void:
	if screen != null or _pending_drafts <= 0:
		return
	_pending_drafts -= 1
	var context := build.as_context()
	screen = CardScreenModel.new()
	screen.open(CardDeck.offers(context, rng, ability.definition.event_kinds), context)
	screen.picked.connect(_apply_and_resume)
	screen.timed_out.connect(_apply_and_resume)
	var view: CardScreen = CARD_SCREEN_SCENE.instantiate()
	add_child(view)
	view.bind(screen)
	clock.pause()
	get_tree().paused = true

func _apply_and_resume(card: Dictionary) -> void:
	if not card.is_empty():
		build.apply(card)
	screen = null
	if _pending_drafts > 0:
		open_level_up()
	else:
		clock.resume()
		get_tree().paused = false

func cast_at(origin: Vector3, target: Vector3, damage: float) -> void:
	var projectile: Projectile = PROJECTILE_SCENE.instantiate()
	add_child(projectile)
	projectile.launch(origin + Vector3.UP, target + Vector3.UP, damage)
	# The projectile is visual. Resolve the auto-targeted hit at cast time.
	var victim := _nearest_enemy(target, 2.0)
	if victim != null:
		CombatWiring.resolve_hit(victim, damage, build.imbue, "hit")

func _nearest_enemy(where: Vector3, radius: float) -> Node:
	var best: Node = null
	var best_distance := radius
	for child in spawner.get_children():
		var foe := child as Enemy
		if foe != null and foe.health > 0.0:
			var at: Vector3 = foe.global_position if foe.is_inside_tree() else foe.position
			var distance: float = at.distance_to(where)
			if distance <= best_distance:
				best_distance = distance
				best = child
	return best
