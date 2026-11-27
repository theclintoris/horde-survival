extends Node3D
class_name Main

signal run_finished

const ARENA_LIMIT := 42.0
const BOLT_HEIGHT := 0.85
const WIZARD_DAMAGE := 100.0
const BASE_CRIT_CHANCE := 0.05
const SLICE_XP_SCALE := 0.5

const HUD_SCENE := preload("res://ui/hud.tscn")
const PROJECTILE_SCENE := preload("res://combat/projectile.tscn")
const CARD_SCREEN_SCENE := preload("res://ui/card_screen.tscn")
const HERO_SELECT_SCENE := preload("res://ui/hero_select.tscn")
const ENEMY_SCENE := preload("res://combat/enemy.tscn")
const WIZARD_SCENE := preload("res://player/wizard.tscn")
const RIG_SCENE := preload("res://player/camera_rig.tscn")

var clock := RunClock.new()
var spawner: Spawner = null
var xp := XpPool.new(SLICE_XP_SCALE)
var build := BuildState.new()
var draft := DraftActions.new()
var player: Wizard
var kill_times: Array[float] = []
var _finished := false
var ability: Ability = null
var screen: CardScreenModel = null
var rng := RandomNumberGenerator.new()
var rig: CameraRig
var hud: Hud
var _rig_attached := false
var _pending_drafts := 0
var _card_view: CardScreen
var _kills := 0
var _debug_element_index := -1
var _class_damage := 100.0
var _class_base_health := Wizard.BASE_HEALTH
var _hero_select: HeroSelect = null
var mods: RunModifiers = null
var hooks: RunHooks = null
var blessing: Blessing = null
var events: Array = []
var scrolls: Array = []
var meta: MetaProgress = null
var kit_row := {}
var profile_path := "user://meta.json"
var _minibosses := 0
var _boss_spawned := false
var _boss_killed := false
var _last_event_at := 0.0

func _ready() -> void:
	_show_hero_select()

func _show_hero_select() -> void:
	_hero_select = HERO_SELECT_SCENE.instantiate() as HeroSelect
	add_child(_hero_select)
	_hero_select.bind(ClassRegistry.load_all("res://classes/classes.json"))
	_hero_select.hero_chosen.connect(_on_hero_chosen)

func _on_hero_chosen(class_id: String) -> void:
	if is_instance_valid(_hero_select):
		_hero_select.queue_free()
		_hero_select = null
	start_run(class_id)
	# Draft actions are per run: one of each, plus whatever the meta stats grant.
	draft.bind(1 + int(build.stat_total("Reroll")), 1 + int(build.stat_total("Banish")), 1 + int(build.stat_total("Lock")))

func start_run(class_id: String = "wizard") -> void:
	if spawner != null:
		return
	var row := ClassRegistry.get_class_row(class_id)
	if row.is_empty():
		row = ClassRegistry.load_all("res://classes/classes.json").get(class_id, {})
	_class_damage = float(row.get("class_damage", 100.0))
	_class_base_health = float(row.get("max_hp", Wizard.BASE_HEALTH))
	clock = RunClock.new()
	xp = XpPool.new(SLICE_XP_SCALE)
	build = BuildState.new()
	mods = RunModifiers.new()
	hooks = RunHooks.new(mods)
	blessing = Blessing.new()
	events = Timeline.load_events("res://run/timeline.json")
	scrolls = []
	meta = MetaProgress.new()
	meta.load_from(profile_path)
	kit_row = {}
	_last_event_at = 0.0
	_minibosses = 0
	_boss_spawned = false
	_boss_killed = false
	kill_times.clear()
	_finished = false
	_pending_drafts = 0
	_rig_attached = false
	spawner = Spawner.new()
	spawner.enemy_scene = ENEMY_SCENE
	spawner.player_relative_radius = ARENA_LIMIT + 3.0
	spawner.enemy_died.connect(on_enemy_died)
	add_child(spawner)
	player = WIZARD_SCENE.instantiate()
	player.arena_limit = ARENA_LIMIT
	player.defeated.connect(_finish.bind(false))
	add_child(player)
	player.set_max_health(_class_base_health)
	var openers: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://classes/class_openers.json"))
	build.abilities[0]["ability_id"] = str(openers.get(class_id, "arcane_bolt"))
	kit_row = ClassKit.row(class_id, str(build.abilities[0]["ability_id"]))
	rig = RIG_SCENE.instantiate()
	add_child(rig)
	ability = Ability.new()
	ability.definition = ClassKit.definition_for(class_id, str(build.abilities[0]["ability_id"]))
	ability.cast_fired.connect(resolve_cast)
	add_child(ability)
	hud = HUD_SCENE.instantiate()
	add_child(hud)
	hud.bind(clock, xp, player, build)
	hud.restart_requested.connect(_restart)
	_sync_build_stats()

func apply_scroll(row: Dictionary) -> void:
	scrolls.append(row)
	var entries: Array = row.get("entries", [])
	for entry in entries:
		if entry is Dictionary:
			mods.add_entry(str(entry.get("kind", "")), float(entry.get("value", 0.0)))
	ability.apply_modifiers(mods)

func resolve_cast(origin: Vector3, target: Vector3, damage: float) -> void:
	if _finished:
		return
	# The kit row and the AbilityDef are the same JSON row in a real run; a test
	# can hand over a different row, so the row names the emitter when present.
	var emitter := str(kit_row.get("emitter", ability.emitter_kind()))
	match emitter:
		"weapon":
			# resolve_weapon reads the cast's damage from the ability, exactly as
			# it was emitted; keep the direct call and the signal in agreement.
			ability.last_damage = damage
			var facing := target - origin
			if facing.is_zero_approx():
				facing = player.facing if player != null else Vector3.FORWARD
			CombatWiring.resolve_weapon(ability, spawner.get_children(), mods, origin, facing)
		"blessing":
			blessing.apply(str(kit_row.get("id", "")), float(kit_row.get("duration", 0.0)),
					blessing_entries(kit_row))
		_:
			cast_at(origin, target, damage)

func blessing_entries(row: Dictionary) -> Array:
	var entries: Array = []
	if row.has("damage_bonus"):
		entries.append({"kind": "damage_mult", "value": 1.0 + float(row["damage_bonus"])})
	if row.has("cast_speed_bonus"):
		entries.append({"kind": "cast_speed_mult", "value": 1.0 + float(row["cast_speed_bonus"])})
	if row.has("speed_bonus"):
		entries.append({"kind": "speed_mult", "value": 1.0 + float(row["speed_bonus"])})
	if row.has("dodge_bonus"):
		entries.append({"kind": "dodge_add", "value": float(row["dodge_bonus"])})
	return entries

func bank_gold() -> int:
	var payout := meta.run_payout(_kills, 1.0 + build.stat_total("Bounty") / 100.0,
			_minibosses, _boss_spawned, _boss_killed)
	meta.gold += payout
	meta.save_to(profile_path)
	return payout

func due_events(from_s: float, to_s: float) -> Array:
	return Timeline.events_between(events, from_s, to_s)

func _dispatch_events() -> void:
	# The upper bound nudges by the clock's epsilon so the 15:00 boss still
	# fires while the clock is clamped at RUN_END.
	var until := clock.time + RunClock.EVENT_EPSILON
	for event in due_events(_last_event_at, until):
		match str(event.get("kind", "")):
			"scroll":
				# The reliquary marker and its hold-to-open pause land with the
				# seeded probe; retiring the event is this task's whole job.
				pass
			"miniboss":
				# The summon body lands in the probe task too: no arena here.
				pass
			"boss":
				_boss_spawned = true
	_last_event_at = until

func _physics_process(delta: float) -> void:
	tick(delta)

func tick(delta: float) -> void:
	if _finished or clock.paused or player == null:
		return
	clock.advance(delta)
	_dispatch_events()
	if clock.time >= Timeline.RUN_END:
		clock.time = Timeline.RUN_END
		_finish(true)
		return

	spawner.tick(delta, kill_rate(), clock.paused, HpRamp.at(clock.time), player)
	var movement := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	player.move(movement, minf(delta, RunClock.MAX_STEP))
	if player.is_inside_tree():
		rig.global_position = player.global_position
		if not _rig_attached:
			rig.attach_to(player)
			_rig_attached = true

	ability.level = build.ability_level
	ability.origin = player.global_position if player.is_inside_tree() else player.position
	ability.tick(delta, spawner.get_children())
	blessing.tick(delta)

func _finish(survived: bool) -> void:
	if _finished:
		return
	_finished = true
	if is_instance_valid(_card_view):
		_card_view.hide()
		_card_view.queue_free()
		_card_view = null
	screen = null
	_pending_drafts = 0
	bank_gold()
	clock.pause()
	get_tree().paused = true
	hud.show_result(survived, _kills)
	run_finished.emit()

func _restart() -> void:
	var tree := get_tree()
	if tree.reload_current_scene() == OK:
		tree.paused = false

func _unhandled_key_input(event: InputEvent) -> void:
	if OS.is_debug_build() and event.is_pressed() and not event.is_echo() and event.keycode == KEY_F6:
		var elements := ImbueEffects.offered_elements(ability.definition.event_kinds)
		if elements.is_empty():
			return
		_debug_element_index = (_debug_element_index + 1) % elements.size()
		build.imbue = elements[_debug_element_index]
		get_viewport().set_input_as_handled()

func kill_rate() -> float:
	var window := 5.0
	var recent := 0
	for stamp in kill_times:
		if clock.time - stamp <= window:
			recent += 1
	return float(recent) / window

func on_enemy_died(_position: Vector3) -> void:
	if _finished:
		return
	_kills += 1
	kill_times.append(clock.time)
	grant_xp(1.0)
	kill_times.assign(kill_times.filter(func(stamp): return clock.time - stamp <= 5.0))

func grant_xp(amount: float) -> void:
	if _finished:
		return
	_pending_drafts += xp.add(amount)
	if _pending_drafts > 0 and screen == null:
		open_level_up()

func open_level_up() -> void:
	if screen != null or _pending_drafts <= 0:
		return
	_pending_drafts -= 1
	var context := build.as_context()
	screen = CardScreenModel.new()
	var locked := draft.take_locked()
	var offers: Array[Dictionary] = []
	if locked.is_empty():
		offers = _draw_offers(context)
	else:
		for card in locked:
			offers.append(card)
	screen.open(offers, context)
	screen.picked.connect(_apply_and_resume)
	screen.timed_out.connect(_apply_and_resume)
	_card_view = CARD_SCREEN_SCENE.instantiate()
	add_child(_card_view)
	_card_view.reroll_requested.connect(_on_reroll_requested)
	_card_view.banish_requested.connect(_on_banish_requested)
	_card_view.lock_requested.connect(_on_lock_requested)
	_card_view.finalise_requested.connect(_on_finalise_requested)
	_card_view.bind(screen)
	clock.pause()
	get_tree().paused = true

func _draw_offers(context: Dictionary) -> Array[Dictionary]:
	# Banished ids never come back this run; keep drawing until three land so a
	# banish costs the card, not a slot on every later screen.
	var offers: Array[Dictionary] = []
	var seen := {}
	var attempts := 0
	while offers.size() < 3 and attempts < 20:
		attempts += 1
		for card in CardDeck.offers(context, rng, ability.definition.event_kinds):
			var id := str(card.get("id", ""))
			if seen.has(id) or draft.is_banished(id):
				continue
			seen[id] = true
			offers.append(card)
			if offers.size() >= 3:
				break
	return offers

func _reroll_offers() -> void:
	var context := build.as_context()
	screen.open(_draw_offers(context), context)
	_card_view.bind(screen)

func _on_reroll_requested() -> void:
	if _finished or screen == null or not is_instance_valid(_card_view):
		return
	if not draft.spend("reroll"):
		return
	_reroll_offers()

func _on_banish_requested() -> void:
	if _finished or screen == null or not is_instance_valid(_card_view):
		return
	var index: int = _card_view.hovered_index
	if index < 0 or index >= screen.offers.size():
		return
	if not draft.spend("banish"):
		return
	draft.banish_id(str(screen.offers[index]["id"]))
	_reroll_offers()

func _on_lock_requested() -> void:
	if _finished or screen == null:
		return
	if not draft.spend("lock"):
		return
	# The current pick still happens; the next level-up re-offers these cards.
	draft.set_locked(screen.offers)

func _on_finalise_requested() -> void:
	if _finished or screen == null or not is_instance_valid(_card_view):
		return
	draft.finalise(build)
	_reroll_offers()

func _apply_and_resume(card: Dictionary) -> void:
	if _finished:
		return
	_card_view = null
	if not card.is_empty():
		build.apply(card)
		_sync_build_stats()
	screen = null
	if _pending_drafts > 0:
		open_level_up()
	else:
		clock.resume()
		get_tree().paused = false

func _sync_build_stats() -> void:
	player.speed_multiplier = 1.0 + build.stat_total("Move Speed") / 100.0
	player.set_max_health(_class_base_health * (1.0 + build.stat_total("Max HP") / 100.0))
	ability.cast_speed_multiplier = 1.0 + build.stat_total("Cast Speed") / 100.0
	ability.character_dps = DamageModel.char_dps(WIZARD_DAMAGE)
	ability.damage_bonus = build.stat_total("Damage") / 100.0
	ability.crit_chance = BASE_CRIT_CHANCE + build.stat_total("Critical Chance") / 100.0
	ability.crit_damage = build.stat_total("Critical Damage") / 100.0

func cast_at(origin: Vector3, target: Vector3, damage: float) -> void:
	if _finished:
		return
	var element := build.imbue
	var start := origin + Vector3.UP * BOLT_HEIGHT
	var aim := target + Vector3.UP * BOLT_HEIGHT
	if start.is_equal_approx(aim):
		aim += player.facing
	var projectile := _spawn_bolt(start, aim, damage, element)
	projectile.hit.connect(_on_bolt_hit.bind(damage, element))
	player.cast_at(target - origin)

func _on_bolt_hit(victim: Enemy, impact: Vector3, damage: float, element: String) -> void:
	if _finished:
		return
	var origin := victim.global_position
	_spawn_impact(impact, element)
	var result := CombatWiring.resolve_hit(victim, damage, element, "hit")
	for position: Vector3 in result.get("chain_targets", []):
		position += Vector3.UP * BOLT_HEIGHT
		_spawn_bolt(origin + Vector3.UP * BOLT_HEIGHT, position, 0.0, element)
		_spawn_impact(position, element)

func _spawn_bolt(origin: Vector3, target: Vector3, damage: float, element: String) -> Projectile:
	var projectile: Projectile = PROJECTILE_SCENE.instantiate()
	add_child(projectile)
	projectile.launch(origin, target, damage)
	projectile.tint(element)
	return projectile

func _spawn_impact(at: Vector3, element: String) -> void:
	var impact := BoltImpact.new()
	add_child(impact)
	impact.global_position = at
	impact.tint(Projectile.color_for(element))
