extends Node3D
class_name Main

signal run_finished

## The meadow is a torus of `Torus.SPAN` metres, so the player is never boxed
## in; enemies still arrive in a ring this far from the player's back.
const SPAWN_RING := 45.0
const BOLT_HEIGHT := 0.85
const WIZARD_DAMAGE := 100.0
const BASE_CRIT_CHANCE := 0.05
const SLICE_XP_SCALE := 0.5
const XP_PER_KILL := 1.0
const BASE_PICKUP := 2.2
## A peer's summary is a hint, not a bank: the host never applies one, and a
## guest clamps a well-typed one to these bounds before touching its profile.
const MAX_SUMMARY_GOLD := 1_000_000_000
const MAX_SUMMARY_KILLS := 1_000_000

const HUD_SCENE := preload("res://ui/hud.tscn")
const PROJECTILE_SCENE := preload("res://combat/projectile.tscn")
const CARD_SCREEN_SCENE := preload("res://ui/card_screen.tscn")
## The one node allowed to run while the tree is paused, so the party deadline
## keeps real time without letting the world process.
const PAUSE_TICKER := preload("res://ui/pause_ticker.gd")
const SHOP_SCENE := preload("res://ui/shop.tscn")
const HERO_SELECT_SCENE := preload("res://ui/hero_select.tscn")
const LOBBY_SCENE := preload("res://ui/lobby.tscn")
const TITLE_SCENE := "res://scenes/title.tscn"
const ENEMY_SCENE := preload("res://combat/enemy.tscn")
const WIZARD_SCENE := preload("res://player/wizard.tscn")
const RIG_SCENE := preload("res://player/camera_rig.tscn")
const HOLLOW_KING_SCENE := preload("res://combat/hollow_king.tscn")
const BOSS_DEFS_PATH := "res://run/boss_defs.json"
## The blessing ids that light a halo on the body, and the colour each reads as.
## The halo is a body cue, not a shield: Zeal burns gold, Swiftness runs teal.
const HALO_TINTS := {"zeal": Color(1.0, 0.86, 0.45), "swiftness": Color(0.45, 0.95, 0.85)}

var clock := RunClock.new()
var spawner: Spawner = null
var xp := XpPool.new(SLICE_XP_SCALE)
var gems := GemField.new()
var gem_view: GemView = null
var build := BuildState.new()
var draft := DraftActions.new()
var player: Wizard
## True on a guest: it renders the host's state, sends its own input, and never
## advances a clock, spawner, ability or XP pool of its own.
var remote := false
## The replicated half of a remote run. It is attached by the session once the
## transport knows the local id.
var guest: CoopGuest = null
## The players sharing this run. Player 1 is the local hero: `player`, `build`,
## `draft`, `abilities` and `kit_row` stay aliases for that member, which is what
## keeps every solo seam exactly where it was.
var party: Party = null
## The card-vote model for the run. It exists before the first level-up so a
## co-op draft can be filled without the run waiting on a screen it never made.
var session: SessionModel = null
var kill_times: Array[float] = []
var _finished := false
## How many casts this machine has echoed to its guests. It only grows within a
## run and resets with the run, so a guest never sees the numbering restart in
## the middle of one and never mistakes a new run's first cast for the last
## run's.
var cast_seq := 0
var class_id := "wizard"
## One live instance per build slot, in slot order. `ability` stays the alias
## for slot 0, which is what every single-ability seam in the run still reads.
var abilities: Array[Ability] = []
var ability: Ability = null
var screen: CardScreenModel = null
## A party pause waits this many real seconds for every picker before forcing a
## pick for anyone still idle. The run clock is stopped for the whole pause, so
## this is real time, not run time.
var pick_seconds := 20.0
## Why the run is paused, as the snapshot tells a guest. A scroll says
## "scroll"; an empty string means nothing on the guest's side has to change.
var pause_reason := ""
## One offer set per picker for the current party pause, keyed by member id.
## The set stays readable after the pause resolves so a late timer or screen
## cannot index an empty set; the next pause replaces it.
var _offers_by_member: Dictionary = {}
var _pick_time_left := 0.0
## The host's streamer, when this run is hosted. A forced pick is echoed to the
## guests through it so their screens close on the same card the host took.
var coop_host: CoopHost = null
## The transport `_on_peer_left` was connected to, so the first tick after a
## host is attached wires the disconnect seam exactly once.
var _wired_transport: Transport = null
## Seconds banked toward the guest's next input frame. `_remote_tick` runs at
## the display rate, the host reads input at a fixed 20 Hz, and this accumulator
## is the only thing that ties the two together.
var _input_accum := 0.0
var rng := RandomNumberGenerator.new()
var rig: CameraRig
var hud: Hud
## The floating combat text for this machine's own hits and hurts. A guest runs
## one too, for its hits and hurts as well as shared damage over time.
var numbers: DamageNumbers
var fx: ElementFx
## Every cast's own effect. One node for the whole run: a cast hands it a recipe
## and a tint, and it recycles its pool instead of allocating per frame.
var spell_fx: SpellFx
## Timed ground fields (Gravity Well's pull today, Task 9's slow field later).
## One node owns every zone so a field is a record, not a scene subtree per cast.
var spell_zones: SpellZones
var _rig_attached := false
var _pending_drafts := 0
## The last alive count the enemy roster was refreshed for, so a death is one
## retarget event rather than a per-frame walk over the horde.
var _last_alive := -1
var _card_view: CardScreen
## Alive only for the duration of a party pause; drives `tick_pick_timer` while
## the tree is paused.
var _pause_ticker: Node = null
var _kills := 0
var run_score := RunScore.new()
var _banked_gold := -1
var _debug_element_index := -1
var _class_damage := 100.0
var _class_base_health := Wizard.BASE_HEALTH
## The heal-side multiplier the class's own `heal_upgrade_mult` innate grants:
## 1.0 for a class with no heal affinity, 1.2 for the cleric.
var _class_heal_affinity := 1.0
## Hit points per second the hero restores while the run is live. Zero until a
## class row or a meta stat supplies a rate.
var _regen := 0.0
## Seconds left on each body's barrier, keyed by party member id. Warding Light
## sets a member's entry from the row's duration; at zero that member's shield
## is spent. The clock is per body so a guest's barrier cannot outlive its own
## timer on the host's clock.
var _shield_times: Dictionary = {}
## Live auras, one record per ability id. The record carries the circle, its
## clock, its reduction and the heal one pulse lands for the ability's level.
var auras: Dictionary = {}
var bard_music := BardMusic.new()
## Runes on the ground. One node each; Main resolves the hits they catch and
## frees them when their own clock runs out.
var runes: Array[PlacedRune] = []
## Where the last nova detonated. Multicast resolves one nova per target, so
## the test seam can prove the second one landed at the second body.
var _nova_origin := Vector3.ZERO
var _hero_select: HeroSelect = null
## The co-op attempt that led to this run, or null for a solo run. It owns the
## socket, the host's streamer or the guest's replica for the whole run.
var coop: CoopSession = null
var _lobby: Lobby = null
var _shop: Shop = null
## Whether leaving a run changes the scene. A test switches it off so the choice
## is pinned without replacing the running scene.
var navigate := true
## The scene a leave chose, kept so a test can read the decision. It clears when
## the title is actually reached.
var next_scene := ""
## The "leave this run?" panel, built in code so the run scene needs no new node.
var leave_confirm: LeaveConfirm = null
## True only while the confirm panel owns the paused tree, so cancelling unpauses
## exactly what the panel paused and never a card screen or a result screen.
var _leave_paused := false
var mods: RunModifiers = null
var hooks: RunHooks = null
var blessing: Blessing = null
var events: Array = []
## Wire events produced since the last snapshot. `events` above is the run's
## timeline definition and is never consumed; this queue is drained by the host.
var net_events: Array = []
var _net_shots: Array = []
var scrolls: Array = []
var meta: MetaProgress = null
var kit_row := {}
## Every ability the hero may be offered, in kit order. The draft falls back to
## the single starting id when this stays empty, which is why a wizard used to
## only ever see upgrades of Arcane Bolt.
var ability_pool: Array = []
var profile_path := "user://meta.json"
var _minibosses := 0
var _boss_spawned := false
var _boss_killed := false
var _last_event_at := 0.0
var boss_defs: Dictionary = {}
var _catalogue: Dictionary = {}
var _offers: Array = []
var _rng := RandomNumberGenerator.new()
var _boss: Node3D = null
## The streamed meadow and the ground under it. Both follow the player, which is
## why the floor shader reads world coordinates.
var world: WorldStream = null
## Scrolls lying in the meadow. A run's scroll is not handed out at the minute
## mark any more: it lands on the ground and the player has to walk to it.
var scroll_pickups: Array = []
const SCROLL_DROP_MIN := 28.0
const SCROLL_DROP_MAX := 40.0
var field: MeshInstance3D = null
var map_id := ArenaCatalog.Map.MEADOW
var map_time := 0.0
var arena_span := Torus.SPAN
var _floor_material: ShaderMaterial
var _vent_hits: Dictionary = {}

func _ready() -> void:
	world = get_node_or_null("World") as WorldStream
	field = get_node_or_null("Field") as MeshInstance3D
	set_arena(map_id)
	_show_hero_select()

func _show_hero_select() -> void:
	_hero_select = HERO_SELECT_SCENE.instantiate() as HeroSelect
	add_child(_hero_select)
	var profile := MetaProgress.new()
	profile.load_from(profile_path)
	_hero_select.bind(ClassRegistry.load_all(ClassRegistry.ROSTER_PATH), profile)
	_hero_select.select_arena(map_id)
	_hero_select.arena_selected.connect(_preview_arena)
	_hero_select.hero_chosen.connect(_on_hero_chosen)
	_hero_select.host_requested.connect(_on_host_requested)
	_hero_select.join_requested.connect(_on_join_requested)
	_hero_select.back_requested.connect(_on_hero_back)
	_hero_select.unlock_requested.connect(_unlock_hero)
	_hero_select.set_mode(Settings.mode)
	_preview_arena(map_id)

func _preview_arena(id: int) -> void:
	set_arena(id)
	var preview := get_node_or_null("PreviewCamera") as Camera3D
	if preview == null:
		return
	var target: Vector3 = ArenaCatalog.PREVIEW_LOOK_AT[map_id]
	world.update(target)
	field.position = target
	preview.look_at_from_position(target + Vector3(12.0, 15.0, 19.0), target, Vector3.UP)

func _unlock_hero(hero_id: String) -> void:
	if not is_instance_valid(_hero_select):
		return
	var profile := MetaProgress.new()
	profile.load_from(profile_path)
	if profile.buy_hero(hero_id) and not profile.save_to(profile_path):
		_hero_select.show_unlock_error()
		return
	_hero_select.set_profile(profile)

## Opens the between-runs shop over the hero screen. Purchases write the profile
## immediately, so a crash after a purchase cannot lose the gold.
func open_shop() -> void:
	if is_instance_valid(_shop):
		return
	if meta == null:
		# The screen can be reached before a run has ever started.
		meta = MetaProgress.new()
		meta.load_from(profile_path)
	_shop = SHOP_SCENE.instantiate() as Shop
	add_child(_shop)
	_shop.bind(meta)
	_shop.closed.connect(_close_shop)
	_shop.bought.connect(_on_shop_bought)

func _on_shop_bought(_stat: String) -> void:
	# The profile is the only copy of gold, so a purchase is persisted at once.
	meta.save_to(profile_path)

func _close_shop() -> void:
	if is_instance_valid(_shop):
		_shop.queue_free()
		_shop = null

func _on_hero_chosen(class_id: String) -> void:
	if is_instance_valid(_hero_select):
		_hero_select.queue_free()
		_hero_select = null
	start_run(class_id)
	# Draft actions are per run: one of each, plus whatever the meta stats grant.
	draft.bind(1 + int(build.stat_total("Reroll")), 1 + int(build.stat_total("Banish")), 1 + int(build.stat_total("Lock")))

func _on_host_requested(class_id: String) -> void:
	_open_lobby("host", class_id)

func _on_join_requested(class_id: String) -> void:
	_open_lobby("guest", class_id)

## Opens the lobby over the hero screen. The session owns the socket and the
## router call; the lobby only shows what the session reports.
func _on_hero_back() -> void:
	if is_instance_valid(_hero_select):
		_hero_select.queue_free()
		_hero_select = null
	get_tree().change_scene_to_file(TITLE_SCENE)

func _open_lobby(mode: String, class_id: String) -> void:
	if is_instance_valid(_hero_select):
		_hero_select.queue_free()
		_hero_select = null
	if coop != null:
		coop.stop()
		coop.queue_free()
		coop = null
	coop = CoopSession.new()
	coop.local_class = class_id
	add_child(coop)
	coop.run_ready.connect(_on_coop_ready)
	coop.left.connect(_on_coop_left)
	_lobby = LOBBY_SCENE.instantiate() as Lobby
	add_child(_lobby)
	_lobby.bind(coop, mode, class_id)
	_lobby.closed.connect(_on_lobby_closed)

func _free_lobby() -> void:
	if is_instance_valid(_lobby):
		_lobby.queue_free()
	_lobby = null

func _on_lobby_closed() -> void:
	_free_lobby()
	if coop != null:
		coop.stop()
		coop.queue_free()
		coop = null
	if _hero_select == null:
		_show_hero_select()

## The player committed to a role. Attach before starting the run: a guest's
## `start_run` must already know the run is remote.
func _on_coop_ready(_host_class: String, _guest_class: String) -> void:
	if coop == null or spawner != null:
		return
	_free_lobby()
	coop.attach_run(self)
	# Both ends read the wire here: a guest acts on offers/forced/summary, a host
	# on the guest's input and pick. The session handles `hello` itself so a
	# class chosen before the host's run starts is not lost.
	if coop.transport != null and not coop.transport.received.is_connected(_on_coop_message):
		coop.transport.received.connect(_on_coop_message)
	if remote:
		set_arena(ArenaCatalog.Map.MEADOW)
	start_run(coop.local_class)
	# A guest knows its own id (2) before it knows the host's body. The host slot
	# is seeded here so the party is exactly [1, 2] from the first frame; the
	# first state row supplies the host's real class and rebuilds that slot.
	if guest != null:
		guest.ensure_host_member()
	draft.bind(1 + int(build.stat_total("Reroll")), 1 + int(build.stat_total("Banish")), 1 + int(build.stat_total("Lock")))
	coop.ensure_guest_body()
	coop.started.emit()

## Routes one wire message to the half that owns it. The host's authority is the
## boundary: input and pick only ever reach `CoopHost`, which re-checks the peer,
## and a guest never mutates a member from a message the host did not send.
func _on_coop_message(peer_id: int, bytes: PackedByteArray) -> void:
	if remote and (peer_id != 1 or (coop != null and coop.seat_id == 0)):
		return
	var decoded := CoopProtocol.decode(bytes)
	if not bool(decoded.get("ok", false)):
		return
	var msg: Dictionary = decoded.get("state", {})
	match CoopProtocol.kind_of(msg):
		CoopProtocol.KIND_SUMMARY:
			# Only the host owns a run's payout. A guest accepting a summary from
			# anyone would let a peer bank arbitrary gold on this profile.
			if remote:
				_on_summary(msg)
		CoopProtocol.KIND_INPUT, CoopProtocol.KIND_PICK:
			if coop_host != null:
				coop_host.on_message(self, peer_id, msg)
		CoopProtocol.KIND_OFFERS:
			if remote and guest != null:
				guest.on_offers(self, msg)
		CoopProtocol.KIND_FORCED:
			if remote and guest != null and coop == null:
				guest.on_forced(self, msg)
		CoopProtocol.KIND_DRAFT_DONE:
			if remote:
				_close_guest_offers()
		CoopProtocol.KIND_BUILD:
			# The host owns every build; a guest only ever receives its own.
			if remote and guest != null:
				guest.on_build(self, msg)
		CoopProtocol.KIND_CAST:
			# A cast is the host's picture of its own play, drawn on this machine
			# and resolved nowhere. Only a guest replays it.
			if remote and guest != null:
				guest.on_cast(self, msg)
		CoopProtocol.KIND_STATE:
			# The host's next unpaused frame is the resume signal for a pause the
			# guest opened from an offers message.
			if remote and coop == null and msg.get("paused", false) == false:
				_close_guest_offers()

## The host left; the run's numbers live on that machine, so nothing can be
## resumed. Both machines walk the same road back to the title.
func _on_coop_left(_reason: String) -> void:
	_free_lobby()
	_leave_to_title()

## Escape asks before it throws a run away. A finished run, an open card pause or
## a machine with no run at all has nothing to leave, so the ask is refused.
func ask_leave() -> bool:
	if _finished or screen != null or spawner == null:
		return false
	var panel := _ensure_leave_confirm()
	if panel.visible:
		return false
	panel.open()
	_leave_paused = true
	if is_inside_tree():
		get_tree().paused = true
	return true

func cancel_leave() -> void:
	if is_instance_valid(leave_confirm):
		leave_confirm.visible = false
	if _leave_paused:
		_leave_paused = false
		if is_inside_tree():
			get_tree().paused = false

func confirm_leave() -> void:
	if is_instance_valid(leave_confirm):
		leave_confirm.visible = false
	_leave_paused = false
	if is_inside_tree():
		get_tree().paused = false
	_leave_to_title()

func leave_confirm_visible() -> bool:
	return is_instance_valid(leave_confirm) and leave_confirm.visible

## The scene this machine means to show next. A test reads it while `navigate`
## is off; a live run clears it the moment the swap happens.
func target_scene() -> String:
	return next_scene

## Lands this machine on the title. A host drops the socket on the way out.
func _leave_to_title() -> void:
	next_scene = TITLE_SCENE
	if coop != null:
		coop.stop()
		coop = null
	if not navigate or not is_inside_tree() or get_tree() == null:
		return
	next_scene = ""
	get_tree().change_scene_to_file(TITLE_SCENE)

func _ensure_leave_confirm() -> LeaveConfirm:
	if is_instance_valid(leave_confirm):
		return leave_confirm
	var panel := LeaveConfirm.new()
	panel.name = "LeaveConfirm"
	panel.visible = false
	panel.leave_requested.connect(confirm_leave)
	panel.stay_requested.connect(cancel_leave)
	add_child(panel)
	leave_confirm = panel
	return panel

func allow_guest_arena(id: int) -> bool:
	if coop == null or meta == null or meta.arena_unlocked(id):
		return true
	if not _finished:
		_finished = true
		_reject_locked_arena.call_deferred(id)
	return false

func _reject_locked_arena(id: int) -> void:
	TitleScreen.arrival_notice = ArenaCatalog.unlock_hint(id)
	if is_inside_tree():
		get_tree().paused = false
	_leave_to_title()

func _record_arena_victory(id: int, won: bool) -> String:
	if won and meta.clear_arena(id) and ArenaCatalog.valid(id + 1):
		return ArenaCatalog.NAMES[id + 1]
	return ""

## Applies the host's payout to this profile and shows the same result screen.
## The host owns whether the run survived, so the guest stops its own clock and
## any open card pause here instead of deciding a result locally. Every field is
## checked first: a malformed summary changes nothing, and a well-typed one is
## clamped so a hostile host cannot mint gold on this profile.
func _on_summary(msg: Dictionary) -> void:
	if _finished:
		return
	# Only the guest applies a host's summary. The host's own payout is banked in
	# `_finish`; letting a direct call pay it again would double the profile.
	if not remote:
		return
	if CoopProtocol.kind_of(msg) != CoopProtocol.KIND_SUMMARY:
		return
	var survived_row: Variant = msg.get("survived")
	var gold_row: Variant = msg.get("gold")
	var kills_row: Variant = msg.get("kills")
	if (
		not (survived_row is bool)
		or not CoopProtocol.is_number(gold_row)
		or not CoopProtocol.is_number(kills_row)
	):
		return
	var gold := clampi(int(clampf(float(gold_row), 0.0, float(MAX_SUMMARY_GOLD))),
			0, MAX_SUMMARY_GOLD)
	var kills := clampi(int(clampf(float(kills_row), 0.0, float(MAX_SUMMARY_KILLS))),
			0, MAX_SUMMARY_KILLS)
	var elapsed: Variant = msg.get("clock", msg.get("tick"))
	if CoopProtocol.is_number(elapsed):
		clock.time = clampf(float(elapsed), 0.0, RunClock.RUN_LENGTH)
	var scores: Variant = msg.get("scores")
	var id := _score_owner()
	var personal := RunScore.validated(scores.get(id) if scores is Dictionary else null)
	var combat_time: Variant = msg.get("elapsed")
	var seconds := clock.time
	if CoopProtocol.is_number(combat_time):
		seconds = maxf(seconds, clampf(float(combat_time), 0.0, 86400.0))
	var level_row: Variant = msg.get("level")
	var final_level := xp.level if xp != null else 1
	if CoopProtocol.is_number(level_row):
		final_level = int(clampf(float(level_row), 1.0, 10000.0))
	if meta == null:
		meta = MetaProgress.new()
		meta.load_from(profile_path)
	var result_arena: Variant = msg.get("arena", map_id)
	var arena_id := int(result_arena) if result_arena is int and ArenaCatalog.valid(result_arena) else map_id
	if not allow_guest_arena(arena_id):
		return
	var unlocked_arena := _record_arena_victory(arena_id, bool(survived_row))
	meta.gold += gold
	meta.history.record(class_id, bool(survived_row), seconds, final_level, gold, personal)
	meta.save_to(profile_path)
	if remote:
		_close_guest_offers()
		_finished = true
		clock.pause()
		pause_reason = ""
		if is_instance_valid(_card_view):
			_card_view.hide()
			_card_view.queue_free()
		_card_view = null
		screen = null
		if is_inside_tree():
			get_tree().paused = true
			process_mode = Node.PROCESS_MODE_INHERIT
	# A free-standing Main has a HUD that never ran `_ready`; its labels are null.
	if is_instance_valid(hud) and hud.is_inside_tree():
		hud.show_result(bool(survived_row), kills, personal, gold, seconds, unlocked_arena)

func set_arena(id: int) -> void:
	if not ArenaCatalog.valid(id):
		return
	map_id = id as ArenaCatalog.Map
	arena_span = ArenaCatalog.span_for(id)
	if is_instance_valid(spell_zones):
		spell_zones.arena_span = arena_span
	if world != null:
		world.configure(map_id)
	if field != null:
		if _floor_material == null:
			_floor_material = field.mesh.surface_get_material(0).duplicate() as ShaderMaterial
			field.material_override = _floor_material
		_floor_material.set_shader_parameter("map_id", map_id)
		_floor_material.set_shader_parameter("cell_size", Torus.CELL)
		_floor_material.set_shader_parameter("world_span", arena_span)
		_floor_material.set_shader_parameter("fen_pool", ArenaCatalog.FEN_POOL)
		_floor_material.set_shader_parameter("fen_radii", ArenaCatalog.FEN_RADII)
		_floor_material.set_shader_parameter("vent", ArenaCatalog.VENT)
		_floor_material.set_shader_parameter("vent_radius", ArenaCatalog.VENT_RADIUS)
		_floor_material.set_shader_parameter("vent_period", ArenaCatalog.VENT_PERIOD)
		_floor_material.set_shader_parameter("vent_warning", ArenaCatalog.VENT_WARNING)
		_floor_material.set_shader_parameter("vent_eruption", ArenaCatalog.VENT_ERUPTION)
		_floor_material.set_shader_parameter("vent_end", ArenaCatalog.VENT_END)
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun != null:
		sun.light_color = [Color("#fff2d6"), Color("#c9e7f0"), Color("#ffd0aa")][map_id]
	if is_instance_valid(hud) and hud.has_node("MapName"):
		hud.get_node("MapName").text = ArenaCatalog.NAMES[map_id]

func move_hero(body: Wizard, direction: Vector2, step: float) -> void:
	body.move(direction.limit_length() * ArenaCatalog.movement_scale(map_id, body.position), step)
	if player != null and body != player:
		body.position = Torus.near(body.position, player.position, arena_span)

func _tick_arena(step: float) -> void:
	map_time += step
	_update_arena_floor()
	if map_id != ArenaCatalog.Map.CALDERA:
		return
	var cycle := int(map_time / ArenaCatalog.VENT_PERIOD)
	for member in party.members:
		if not member.is_alive() or not is_instance_valid(member.wizard):
			continue
		if _vent_hits.get(member.id, -1) == cycle:
			continue
		if ArenaCatalog.vent_active(member.wizard.position, map_time):
			_vent_hits[member.id] = cycle
			member.wizard.take_damage(14.0)

func _update_arena_floor() -> void:
	if _floor_material != null and map_id != ArenaCatalog.Map.MEADOW:
		_floor_material.set_shader_parameter("map_time", map_time)

func start_run(hero_id: String = "wizard") -> void:
	if spawner != null:
		return
	_start_music()
	run_score = RunScore.new()
	bard_music = BardMusic.new()
	_banked_gold = -1
	map_time = 0.0
	_vent_hits.clear()
	clock = RunClock.new()
	xp = XpPool.new(SLICE_XP_SCALE)
	gems = GemField.new()
	gem_view = GemView.new()
	add_child(gem_view)
	gem_view.sync(gems.gems)
	mods = RunModifiers.new()
	hooks = RunHooks.new(mods)
	blessing = Blessing.new()
	# A guest has no timeline or bosses of its own: both are host authority, and
	# loading them here would let the guest fire events the host never sent.
	if not remote:
		events = Timeline.load_events("res://run/timeline.json")
	scrolls = []
	meta = MetaProgress.new()
	meta.load_from(profile_path)
	var row := ClassRegistry.get_class_row(hero_id)
	if row.is_empty():
		row = ClassRegistry.load_all("res://classes/classes.json").get(hero_id, {})
	# Regen is HP per second and both sources are already in that unit, so the
	# two are added directly rather than multiplied.
	_regen = float(row.get("regen", 0.0)) + meta.bonus("Regen")
	_catalogue = RunModifiers.load_catalogue(RunModifiers.CATALOGUE_PATH)
	if not remote:
		boss_defs = _load_boss_defs()
	_rng.randomize()
	_offers = []
	_boss = null
	kit_row = {}
	_last_event_at = 0.0
	_minibosses = 0
	_boss_spawned = false
	_boss_killed = false
	kill_times.clear()
	_finished = false
	cast_seq = 0
	# The guest's dedup counter belongs to one run. A reused Main must not drop
	# the new run's first casts because they are lower than the last run's.
	if guest != null:
		guest.reset_casts()
	_pending_drafts = 0
	_pick_time_left = 0.0
	_input_accum = 0.0
	_offers_by_member.clear()
	# A run reset (or a reused Main) must not inherit its predecessor's fields.
	# Restart is a scene reload that frees this tree, so this is the reset seam
	# the old auras/runes would have used.
	if is_instance_valid(spell_zones):
		spell_zones.clear()
	pause_reason = ""
	_rig_attached = false
	_last_alive = -1
	spawner = Spawner.new()
	spawner.enemy_scene = ENEMY_SCENE
	spawner.map_id = map_id
	spawner._roster_rng.seed = 1049 + map_id * 7919
	spawner.player_relative_radius = SPAWN_RING
	spawner.enemy_died.connect(on_enemy_died)
	spawner.status_damage.connect(_report_status_damage)
	spawner.projectile_launched.connect(_report_enemy_shot)
	add_child(spawner)
	# One roster for the whole run. On the host player 1 is built exactly like a
	# guest; on a guest the local body is the host's member 2. The fields below
	# are its aliases, so everything that reads `player`, `build`, `draft`,
	# `abilities` or `kit_row` still means the local hero.
	party = Party.new()
	session = SessionModel.new()
	var local_id := _local_seat()
	var member := _build_member(local_id, hero_id)
	party.add(member)
	# The vote only waits for players the session has been told about; without
	# this line `resolved()` is trivially true and no pause would ever wait.
	session.add_player(member.id)
	player = member.wizard
	# A death is the party's business now, not the run's: the member goes down,
	# and only the verdict that nobody is left standing ends the run.
	player.defeated.connect(_on_member_defeated.bind(member.id))
	player.damaged.connect(_on_body_damaged)
	add_child(player)
	build = member.build
	draft = member.draft
	class_id = member.class_id
	_class_damage = member.damage
	_class_base_health = member.base_health
	_class_heal_affinity = member.heal_mult
	player.set_max_health(_class_base_health)
	ability_pool = []
	for entry in ClassKit.rows_for(class_id):
		if entry is Dictionary and str(entry.get("id", "")) != "":
			ability_pool.append(str(entry["id"]))
	rig = RIG_SCENE.instantiate()
	add_child(rig)
	var preview := get_node_or_null("PreviewCamera") as Camera3D
	if preview != null:
		field.position = Vector3.ZERO
		world.update(Vector3.ZERO)
		rig.attach_to(player)
		_rig_attached = true
		(rig.get_node("Camera3D") as Camera3D).make_current()
	numbers = DamageNumbers.new()
	add_child(numbers)
	fx = ElementFx.new()
	add_child(fx)
	spell_fx = SpellFx.new()
	add_child(spell_fx)
	spell_zones = SpellZones.new()
	add_child(spell_zones)
	spell_zones.area_hit.connect(_on_zone_area_hit)
	_sync_abilities()
	hud = HUD_SCENE.instantiate()
	add_child(hud)
	hud.bind(clock, xp, player, build)
	set_arena(map_id)
	_push_ability_line()
	hud.restart_requested.connect(_restart)
	hud.play_menu_requested.connect(_return_to_play)
	_sync_build_stats()
	_last_alive = members_alive()

## Builds one player's body, class numbers and starting build. The caller owns
## adding the body to the scene and registering the member: `start_run` does that
## for the host and `spawn_guest_body` for a second player.
func _local_seat() -> int:
	if not remote:
		return CoopSession.HOST_MEMBER_ID
	return guest.local_id if is_instance_valid(guest) and guest.local_id > 0 else CoopSession.GUEST_MEMBER_ID

func _build_member(id: int, member_class: String) -> PartyMember:
	var row := ClassRegistry.get_class_row(member_class)
	if row.is_empty():
		row = ClassRegistry.load_all("res://classes/classes.json").get(member_class, {})
	var member := PartyMember.new()
	member.id = id
	member.class_id = member_class
	member.damage = float(row.get("class_damage", 100.0))
	member.base_health = float(row.get("max_hp", Wizard.BASE_HEALTH))
	# The affinity is the class's own innate, not a meta stat, so each member
	# reads it from the same row that supplies the health and the damage.
	for innate in row.get("innates", []):
		if innate is Dictionary and str(innate.get("effect", "")) == "heal_upgrade_mult":
			member.heal_mult = float(innate.get("value", 1.0))
	member.build = BuildState.new()
	member.draft = DraftActions.new()
	var openers: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://classes/class_openers.json"))
	member.build.abilities[0]["ability_id"] = str(openers.get(member_class, "arcane_bolt"))
	# Meta purchases belong to the person at this machine: the host's player 1
	# and the guest's own member 2 carry the profile; a body replicated from the
	# other machine runs on its class baseline.
	var local_id := _local_seat()
	if id == local_id and meta != null:
		for stat in meta.levels:
			if stat == "Armour" and member_class in ["assassin", "sorcerer"]:
				continue
			member.build.stats[stat] = meta.bonus(stat)
		member.build.luck = int(member.build.stat_total("Luck"))
	# The class baseline is seeded after the profile so a saved level in one of
	# these stats adds to it, and for every member, because the host simulates a
	# guest body as well as its own.
	var stats: Dictionary = member.build.stats
	stats["Armour"] = float(stats.get("Armour", 0.0)) + float(row.get("armour", 0.0))
	stats["Move Speed"] = float(stats.get("Move Speed", 0.0)) + float(row.get("move_speed", 100.0)) - 100.0
	stats["Cast Speed"] = float(stats.get("Cast Speed", 0.0)) + float(row.get("cast_speed", 100.0)) - 100.0
	stats["Critical Chance"] = float(stats.get("Critical Chance", 0.0)) + float(row.get("crit_chance", 5.0)) - 5.0
	member.wizard = WIZARD_SCENE.instantiate()
	if not remote:
		member.wizard.damaged.connect(_score_damage_received.bind(id))
		member.wizard.healed.connect(_score_healing.bind(id))
	# The class owns the silhouette, and the rig is built when the body enters the
	# tree, so the model is chosen here rather than by a swap on a live body.
	member.wizard.body_model = ActorVisual.model_for_class(member_class)
	# The torus does the bounding; a hard wall here would stop the lap short.
	member.wizard.arena_limit = 1000000.0
	return member

## The public builder the interface promises. It does not add or register the
## body, so a caller that only wants a member (a future remote join) can use it.
func make_member(id: int, member_class: String) -> PartyMember:
	return _build_member(id, member_class)

## Adds a second player's body just beside the host and registers it. The
## meadow is flat, so the body is snapped to the ground plane.
func _guest_offset(id: int) -> Vector3:
	var angle := TAU * float(id - CoopSession.GUEST_MEMBER_ID) / float(CoopSession.PARTY_SIZE - 1)
	return Vector3(cos(angle) * 1.5, 0.0, sin(angle) * 1.5)

func spawn_guest_body(id: int, member_class: String) -> Wizard:
	if party == null:
		return null
	var existing := party.member(id)
	if existing != null:
		return existing.wizard
	var member := make_member(id, member_class)
	if member == null or member.wizard == null:
		return null
	var guest := member.wizard
	add_child(guest)
	# The guest dies into the party exactly like the host: a downed body can be
	# picked back up, and three deaths take it out of the run.
	guest.defeated.connect(_on_member_defeated.bind(member.id))
	# A free-standing Main (tests) is not in a tree, where global coordinates
	# refuse to answer; the local transform means the same thing there.
	var host_at := player.global_position if player.is_inside_tree() else player.position
	var at := host_at + _guest_offset(id)
	if guest.is_inside_tree():
		guest.global_position = at
	else:
		guest.position = at
	party.add(member)
	if session != null and not session.is_pending():
		session.add_player(member.id)
	_sync_member(member)
	_sync_build_stats_for(member)
	_refresh_enemy_targets()
	_send_member_build(member)
	return guest

## A peer that drops and comes back keeps its member slot: the body is brought
## back at full health beside the host instead of staying a hidden corpse the
## reconnected guest can never steer. Deaths are not refunded.
func rejoin_guest_body(id: int) -> Wizard:
	if party == null:
		return null
	if coop_host != null:
		coop_host.reset_input(id)
	var member := party.member(id)
	if member == null or not is_instance_valid(member.wizard):
		return spawn_guest_body(id, "cleric")
	member.state = Party.State.ALIVE
	member.revive_progress = 0.0
	var body := member.wizard
	body.health = body.max_health
	body.visible = true
	body.collision_layer = 1
	body.collision_mask = 2
	_set_member_casts(member, true)
	var host_at := player.global_position if player.is_inside_tree() else player.position
	var at := host_at + _guest_offset(id)
	if body.is_inside_tree():
		body.global_position = at
	else:
		body.position = at
	_sync_member(member)
	if session != null and not session.is_pending():
		session.add_player(member.id)
	_refresh_enemy_targets()
	_send_member_build(member)
	return body

## Replaces a guest body that joined before its chosen class was known. A body
## already built as the right class is reused; anything else is retired (its
## deaths, cards and abilities belong to the old class) and spawned fresh.
func respawn_guest_body(id: int, member_class: String, fresh_slot := false) -> Wizard:
	if party == null:
		return null
	var old := party.member(id)
	if old != null:
		if old.class_id == member_class and not fresh_slot:
			return old.wizard
		if is_instance_valid(old.wizard):
			old.wizard.visible = false
			old.wizard.queue_free()
		for slot in old.abilities:
			if is_instance_valid(slot):
				slot.queue_free()
		party.members.erase(old)
		_shield_times.erase(id)
		if fresh_slot:
			run_score.forget_member(id)
			if coop_host != null:
				coop_host.reset_input(id)
			for refreshed in bard_music.remove_member(id, party):
				_sync_build_stats_for(refreshed)
	return spawn_guest_body(id, member_class)

func members_alive() -> int:
	if party == null:
		return 0
	return party.alive_count()

## Rebuilds the host's live ability instances. Kept no-argument because every
## solo seam calls it that way; any other member goes through `_sync_member`.
func _sync_abilities() -> void:
	if party == null or party.members.is_empty():
		return
	_sync_member(party.members[0])

## Rebuilds one player's live ability instances from their build. An instance
## whose id did not change is reused, so its cooldown and cast count survive a
## resync; a slot that was replaced gets a fresh instance. The local player also
## feeds the run's slot-0 aliases, because the solo seams still read those.
func _sync_member(member: PartyMember) -> void:
	if member == null or member.wizard == null or member.build == null:
		return
	var next: Array[Ability] = []
	for i in member.build.abilities.size():
		var entry: Dictionary = member.build.abilities[i]
		var def := ClassKit.definition_for(member.class_id, str(entry.get("ability_id", "")))
		var who: Ability = null
		if i < member.abilities.size() and is_instance_valid(member.abilities[i]):
			var held := member.abilities[i] as Ability
			if held.definition != null and held.definition.id == def.id:
				who = held
			else:
				held.queue_free()
		if who == null:
			who = Ability.new()
			add_child(who)
		who.definition = def
		# The build entry owns the ranks; the instance gets a snapshot, replaced
		# wholesale on every sync. A copy (not the build's own dictionary) keeps
		# the ability from writing through, and the wholesale replace is what
		# makes a spent rank or a swapped spell stop affecting the next cast.
		var aspects: Dictionary = entry.get("aspects", {})
		who.ranks = aspects.duplicate()
		who.level = maxi(1, member.build.level_of(str(entry.get("ability_id", ""))))
		who.slot = i
		who.origin = member.wizard.global_position if member.wizard.is_inside_tree() else member.wizard.position
		# A reused instance keeps its one listener; a new one gets its own.
		if who.cast_fired.get_connections().is_empty():
			who.cast_fired.connect(_on_ability_cast.bind(who))
		next.append(who)
	for i in range(member.build.abilities.size(), member.abilities.size()):
		if is_instance_valid(member.abilities[i]):
			(member.abilities[i] as Ability).queue_free()
	member.abilities = next
	# The run's slot aliases belong to this machine's own body, whichever party
	# id the host gave it (1 on the host, 2 on a guest).
	if member != _local_member():
		return
	abilities = next
	ability = abilities[0] if not abilities.is_empty() else null
	kit_row = ClassKit.row(member.class_id, ability.definition.id) if ability != null else {}
	# The HUD label follows the build, not the opener: a slot swapped by a card
	# or a later ability added must refresh the line on the same sync.
	_push_ability_line()

## Pushes the equipped list to the hud when the run has one. A run built before
## the hud exists (`start_run` syncs first) simply skips this.
func _push_ability_line() -> void:
	if is_instance_valid(hud):
		hud.ability_text = _ability_line()
		hud.set_abilities(abilities, str(build.imbue) if build != null else "")

## Tells a remote member's peer what its build now is. Called once per landed
## card and once on join; the guest renders from it, so it goes reliably.
func _send_member_build(member: PartyMember) -> void:
	if member == null or member.build == null:
		return
	if coop_host == null or coop_host.transport == null:
		return
	if member == _local_member():
		return
	var message := CoopProtocol.build_message(member.id, member.build.ability_rows(), clock.time)
	_send_to_member(member.id, message)

## Loads a peer-owned build into this machine's member and rebuilds its live
## spells. Only the local member may be replaced: a host that accepted a build
## for someone else would render another player's kit on its own body.
func _load_member_build(id: int, rows: Array) -> bool:
	if party == null or rows.is_empty():
		return false
	var member := party.member(id)
	if member == null or member.build == null or member != _local_member():
		return false
	if not member.build.load_abilities(rows):
		return false
	_sync_member(member)
	return true

## The hud's one-line kit summary: display names and levels, in slot order, with
## the slot-0 imbues appended in the shape the old hardcoded label printed:
## "Mace 1 · Mend 2  /  Fire", and "…  /  Fire / Light" once the level-15 second
## imbue is there.
func _ability_line() -> String:
	var parts := PackedStringArray()
	for who in abilities:
		if who.definition != null:
			parts.append("%s %d" % [who.definition.display_name, who.level])
	var line := " · ".join(parts)
	var elements := PackedStringArray()
	if build != null:
		if build.imbue != "":
			elements.append(build.imbue)
		if not build.abilities.is_empty():
			var second := str(build.abilities[0].get("second_imbue", ""))
			if second != "":
				elements.append(second)
	if not elements.is_empty():
		line += "  /  " + " / ".join(elements)
	return line

## Advances the floating numbers by one clamped step. A run built without a view
## (an off-tree test) simply has none.
func _tick_numbers(delta: float) -> void:
	if is_instance_valid(numbers):
		numbers.tick(delta)
	if is_instance_valid(fx):
		fx.tick(delta)
	# This path also runs while a party pause holds the world, so the spell effect
	# stops with it; only the numbers keep rising above the frozen bodies, because
	# a paused card screen must not leave the last hit hanging. A halo's clock
	# rides its body's own `pose`, so it holds with the bodies too.
	if clock.paused:
		return
	if is_instance_valid(spell_fx):
		spell_fx.tick(delta)
	if party != null:
		for member in party.members:
			var body := member.wizard
			if is_instance_valid(body) and body.rig != null:
				body.rig.tick_rally_lift(delta)

## What this player's spells are imbued with; a weapon swing or a nova takes the
## same element a projectile does, so Lightning chains off a mace too.
func _imbue_of(member: PartyMember) -> String:
	if member != null and member.build != null:
		return str(member.build.imbue)
	return str(build.imbue) if build != null else ""

## A chain jumped between two bodies: draw the jump (the chain damage is instant).
func _report_arc(from: Vector3, to: Vector3) -> void:
	if is_instance_valid(fx):
		fx.arc(from + Vector3.UP * BOLT_HEIGHT, to + Vector3.UP * BOLT_HEIGHT)

## A hit landed: show the element's colour at the point of impact.
func _report_burst(at: Vector3, element: String) -> void:
	if is_instance_valid(fx):
		fx.burst(at + Vector3.UP * BOLT_HEIGHT, element)

## Where a landed hit prints. Only this machine's own blows come through here,
## which is why a guest never sees the host's numbers on its screen.
## The audio director, if this machine booted one. Null in a bare test harness, so
## every cue call is optional rather than a hard dependency of the run.
func audio_director() -> AudioDirector:
	var loop := Engine.get_main_loop() as SceneTree
	if loop == null:
		return null
	return loop.root.get_node_or_null("Audio") as AudioDirector

func _cue(id: String, gap: float = 0.0, pitch: float = 1.0) -> void:
	var director := audio_director()
	if director != null:
		director.play_cue(id, gap, pitch)

func _start_music() -> void:
	var director := audio_director()
	if director != null:
		director.start_music()
		director.set_music_duck(0.0)

func _duck_music(db: float) -> void:
	var director := audio_director()
	if director != null:
		director.set_music_duck(db)

func _report_enemy_shot(origin: Vector3, aim: Vector3, style: String) -> void:
	if coop_host != null and coop_host.transport != null and _net_shots.size() < Boulder.MAX_SHOT_EVENTS:
		_net_shots.append(["enemy_shot", origin, aim, style])

func _report_status_damage(at: Vector3, amount: float, status: String) -> void:
	_show_status_damage(at, amount, status)
	if coop_host != null and coop_host.transport != null and net_events.size() < DamageNumbers.DOT_LIMIT:
		net_events.append(["dot", at.x, at.z, amount, status])

func _show_status_damage(at: Vector3, amount: float, status: String) -> void:
	if is_instance_valid(numbers) and Settings.damage_numbers:
		numbers.show_status_hit(at, amount, status)

func _score_owner(member: PartyMember = null) -> int:
	var owner := member if member != null else _local_member()
	return owner.id if owner != null else 0

func _score_damage_dealt(amount: float, lethal: bool, id: int, ability_id := "") -> void:
	if not _finished:
		run_score.add_damage(id, ability_id, amount, lethal)

func score_for_member(member: PartyMember) -> Dictionary:
	var row := run_score.row_for(member.id)
	var damage: Dictionary = row["abilities"]
	for equipped in member.abilities:
		if equipped.definition != null and not damage.has(equipped.definition.id):
			damage[equipped.definition.id] = 0.0
	return row

func score_elapsed() -> float:
	return maxf(clock.time, map_time)

func _score_damage_received(lost: float, _absorbed: float, id: int) -> void:
	if not _finished:
		run_score.add(id, &"damage_received", lost)

func _score_healing(restored: float, source_id: int, recipient_id: int) -> void:
	if not _finished:
		run_score.add(recipient_id, &"healing_received", restored)
		run_score.add(source_id, &"healing_given", restored)

func _report_dealt(at: Vector3, amount: float, crit: bool) -> void:
	if is_instance_valid(numbers):
		numbers.show_hit(at, amount, crit)
	if amount > 0.0:
		_cue("crit" if crit else "hit", 0.045)

## The local body lost health or fed its shield. The number is printed over the
## body that took it, in red for health and blue for what the shield absorbed.
func _on_body_damaged(lost: float, absorbed: float) -> void:
	if not is_instance_valid(numbers) or player == null:
		return
	var at := player.global_position if player.is_inside_tree() else player.position
	numbers.show_taken(at, lost, absorbed)
	_cue("player_hurt")

func apply_scroll(row: Dictionary) -> void:
	scrolls.append(row)
	var entries: Array = row.get("entries", [])
	if not entries.is_empty():
		for entry in entries:
			if entry is Dictionary:
				mods.add_entry(str(entry.get("kind", "")), float(entry.get("value", 0.0)))
	else:
		# A catalogue scroll carries its own kind and value, and `add` keeps its
		# id too, which is what the run asks `has()` when it wants to know that
		# a pick landed.
		mods.add(str(row.get("id", "")))
	ability.apply_modifiers(effective_mods())

## `at` is the emission's own landing point from `Ability.tick`. The connection
## binds the emitting instance, so this resolves *that* ability directly instead
## of looking its slot up again: while several instances cast, a resync between
## the emission and this handler can no longer redirect the cast through slot 0.
## `resolve_cast` stays the slot-0 seam for a solo/no-party emission.
func _on_ability_cast(origin: Vector3, target: Vector3, damage: float, at: Vector3, who: Ability) -> void:
	if party != null:
		for member in party.members:
			if not member.abilities.has(who):
				continue
			resolve_cast_for(member, who, origin, target, damage, at)
			return
	# No member holds this instance (a hand-built ability in a test, or a run
	# that already tore its slots down): the old slot-0 fallback still applies.
	resolve_cast(origin, target, damage, maxi(abilities.find(who), 0), at)

## The host's cast entry point. The meaning is unchanged: slot `index` of the
## local hero resolves through `kit_row` when it is slot 0.
func resolve_cast(origin: Vector3, target: Vector3, damage: float, index: int = 0,
		at := Vector3.INF) -> void:
	if _finished or abilities.is_empty():
		return
	var who: Ability = abilities[index] if index >= 0 and index < abilities.size() else ability
	resolve_cast_for(_local_member(), who, origin, target, damage, at)

func _local_member() -> PartyMember:
	if party == null or party.members.is_empty():
		return null
	return party.members[0]

## Resolves one player's cast. The emitter switch is the only part that ever
## needed to know who cast: the kit row, the barrier, the nova's heal and the
## projectile's caster all follow `member`.
func resolve_cast_for(member: PartyMember, who: Ability, origin: Vector3, target: Vector3,
		damage: float, at := Vector3.INF) -> void:
	if _finished or member == null or who == null or who.definition == null:
		return
	# The kit row and the AbilityDef are the same JSON row in a real run; a test
	# can hand over a different row, so the row names the emitter when present.
	# Slot 0 of player 1 keeps using `kit_row`; every other cast reads its own.
	var local := member.id == 1 and who == ability
	var row := kit_row if local else ClassKit.row(member.class_id, who.definition.id)
	var emitter := str(row.get("emitter", who.emitter_kind()))
	if emitter == "song":
		_cue("bard_song", 0.18)
	elif emitter != "revive":
		_cue(who.definition.id, 0.04)
	match emitter:
		"song":
			_perform_song(member, who, origin)
		"piper":
			var caught := bard_music.nearby_enemies(spawner.get_children(), origin, who.cast_area(), arena_span)
			bard_music.play_piper(member.wizard, caught, origin, arena_span, who.definition.duration)
		"revive":
			var downed := _rally_target(member, origin, who.cast_area())
			if downed == null:
				return
			at = downed.wizard.global_position if downed.wizard.is_inside_tree() else downed.wizard.position
			_revive_member(downed)
			_refresh_enemy_targets()
		"weapon":
			# resolve_weapon reads the cast's damage from the ability, exactly as
			# it was emitted; keep the direct call and the signal in agreement.
			# A multicast swing faces its own emission's point, so the second arc
			# lands on the second body instead of re-sweeping the first.
			who.last_damage = damage
			var aim := at if at.is_finite() else target
			var facing := aim - origin
			var caster := _body_of(member)
			if facing.is_zero_approx():
				facing = caster.facing if caster != null else Vector3.FORWARD
			CombatWiring.resolve_weapon(who, spawner.get_children(), mods, origin, facing,
					_report_dealt, _report_arc, _report_burst, _imbue_of(member), _score_damage_dealt.bind(member.id, who.definition.id))
		"blessing":
			# The row names the spell being cast; a live cast of that same spell
			# owns the grown duration. The local slot-0 seam can pair a row with
			# another ability, so only trust `who` when it is this spell.
			var duration := float(row.get("duration", 0.0))
			if who != null and who.definition != null and who.definition.id == str(row.get("id", "")):
				duration = who.effect_duration()
			blessing.apply(str(row.get("id", "")), duration, blessing_entries(row))
		"barrier":
			# Warding Light is a self-cast: the shield lands on the casting hero
			# and the firing spell owns how strong and how long it is.
			_cast_barrier(who.definition, member, who)
		"aura":
			# Hymn of Renewal and Sanctuary stand where the cast happened. The
			# firing spell's Strength, Multicast and grown radius/lifetime ride
			# along so a later pulse matches the cast.
			_apply_aura(who.definition, origin, who.rank(Aspects.STRENGTH),
					who.rank(Aspects.MULTICAST), who, member.id)
		"placed_rune":
			# Consecration is a ground effect: the cast's own damage rides along
			# and a targetless self-cast emits 0, which `_place_rune` fills in
			# with the cast's aspect-scaled base. Its Multicast ranks repeat the
			# pulse rather than place more runes.
			_place_rune(who.definition, origin, damage, who.rank(Aspects.STRENGTH),
					who.last_crit, who.rank(Aspects.MULTICAST), who, member.id)
		"nova":
			# The burst lands where this emission was aimed. A tick emits its own
			# point; a direct call must not fall back to the last one.
			who.origin = origin
			_nova(who, damage, member, at, _imbue_of(member))
		"line":
			# Mana Lance pierces: one corridor from the emission's origin along
			# its aim, out to the spell's reach. The width is the casting row's
			# radius (the ability's own `line_width` only when the row is
			# silent), not the Reach-grown `cast_area()`: Reach lengthens the
			# lance, it does not fatten it. Every caught body takes one hit; a
			# multicast emission resolves its own corridor at its own `at`, so a
			# second sweep is the caster's choice rather than a double hit.
			var aim := at if at.is_finite() else target
			var facing := Vector3(aim.x - origin.x, 0.0, aim.z - origin.z)
			var body := _body_of(member)
			if facing.is_zero_approx():
				facing = body.facing if body != null else Vector3.FORWARD
			if facing.is_zero_approx():
				facing = Vector3.FORWARD
			# The row names the spell being cast, and `who` need not be the same
			# spell (the slot-0 seam pairs them freely), so the row's radius is
			# the width's truth.
			var width := float(row.get("radius", who.definition.line_width))
			for caught in LineCast.hits(origin, facing, who.cast_range(),
					width * 0.5, spawner.get_children()):
				# `LineCast` already skips non-3D bodies; this check is for the
				# damage entry point's own type, so only foes take a hit.
				var foe := caught as Enemy
				if foe == null:
					continue
				CombatWiring.resolve_hit(foe, damage, _imbue_of(member), "hit",
						who.last_crit, _report_dealt, _report_arc, _report_burst, _score_damage_dealt.bind(member.id, who.definition.id))
		"mobility":
			# Blink: the caster's body travels along this emission's aim and the
			# nova lands where it arrives. The row names the spell — at the
			# slot-0 seam `who` is the opener — so the row's distance is the
			# truth, never `who.definition.distance`. A body that did not move
			# (no caster, no distance) lands no nova.
			var caster := _body_of(member)
			if caster != null:
				var aim := Vector3(target.x - origin.x, 0.0, target.z - origin.z)
				if aim.is_zero_approx() and at.is_finite():
					aim = Vector3(at.x - origin.x, 0.0, at.z - origin.z)
				if aim.is_zero_approx():
					aim = Vector3(caster.facing.x, 0.0, caster.facing.z)
				if aim.is_zero_approx():
					aim = Vector3.BACK
				var distance := float(row.get("distance", who.definition.distance))
				if distance > 0.0:
					var arrival := blink_to(caster, aim, distance)
					_nova(who, damage, member, arrival, _imbue_of(member))
		"pull_zone":
			spell_zones.add("pull", {
				"center": at if at.is_finite() else origin,
				"radius": float(row.get("radius", who.cast_area())),
				"time_left": float(row.get("duration", who.effect_duration())),
				"pull": float(row.get("pull_strength", who.definition.pull)),
				"element": _imbue_of(member),
				"tint": SpellRecipes.tint_for({
					"element": _imbue_of(member),
					"base_tint": SpellRecipes.CLASS_TINTS.get(member.class_id,
							SpellRecipes.CLASS_TINTS["wizard"]),
				}),
				"member": member,
			})
		"slow_field":
			# Time Warp stands where the cast happened and costs every body the
			# row's share of its walk. The row names the spell, so its radius,
			# duration and slow are the truth at this seam.
			spell_zones.add("slow", {
				"center": at if at.is_finite() else origin,
				"radius": float(row.get("radius", who.cast_area())),
				"time_left": float(row.get("duration", who.effect_duration())),
				"slow": float(row.get("slow", who.definition.slow)),
				"element": _imbue_of(member),
				"tint": SpellRecipes.tint_for({
					"element": _imbue_of(member),
					"base_tint": SpellRecipes.CLASS_TINTS.get(member.class_id,
							SpellRecipes.CLASS_TINTS["wizard"]),
				}),
				"member": member,
			})
		"orbit":
			# Arcane Orbit circles the caster: the record follows the body and
			# burns everything flat inside the ring every half second. The cast's
			# own damage rides along, so the zone burns the number this emission
			# actually carried.
			spell_zones.add("orbit", {
				"follower": _body_of(member),
				"radius": float(row.get("radius", who.cast_area())),
				"time_left": float(row.get("duration", who.effect_duration())),
				"damage": damage,
				"element": _imbue_of(member),
				"member": member,
				"crit": who.last_crit,
				"ability_id": who.definition.id,
				"tint": SpellRecipes.CLASS_TINTS.get(member.class_id,
						SpellRecipes.CLASS_TINTS["wizard"]),
			})
		"delayed_strike":
			# Meteor is a promise: the telegraph stands on the point this
			# emission named and the one hit lands there when the row's delay
			# runs out. The row's radius and delay are the truth, the damage is
			# the number this cast carried, and the zone owns the delayed land.
			spell_zones.add("delayed", {
				"center": at if at.is_finite() else origin,
				"radius": float(row.get("radius", who.cast_area())),
				"time_left": float(row.get("delay", who.definition.delay)),
				"damage": damage,
				"element": _imbue_of(member),
				"member": member,
				"crit": who.last_crit,
				"ability_id": who.definition.id,
				"tint": SpellRecipes.CLASS_TINTS.get(member.class_id,
						SpellRecipes.CLASS_TINTS["wizard"]),
			})
		_:
			cast_at(origin, target, damage, _body_of(member), who.last_crit, who.definition.id)
	# Every emitter gets the body's performance and one spell effect after its
	# payload resolves. One call site, so no new emitter can forget either.
	_play_cast(member, who, row, origin, target, at)

func _perform_song(member: PartyMember, who: Ability, origin: Vector3) -> void:
	for ally in bard_music.recipients(party, member, origin, who.cast_area(), arena_span, who.definition):
		bard_music.apply_song(who, member, ally)
		if who.definition.shield > 0.0:
			ally.wizard.shield = maxf(ally.wizard.shield, who.shield_value())
			_shield_times[ally.id] = maxf(float(_shield_times.get(ally.id, 0.0)), who.effect_duration())
		_sync_build_stats_for(ally)
		ally.wizard.damage_scale = 1.0 - _reduction(ally)

func _bard_cast_target(member: PartyMember, who: Ability) -> Vector3:
	if who.emitter_kind() == "piper":
		var near := bard_music.nearby_enemies(spawner.get_children(), who.origin, who.cast_area(), arena_span)
		return who.origin if not near.is_empty() else Vector3.INF
	var allies := bard_music.recipients(party, member, who.origin, who.cast_area(), arena_span, who.definition)
	return allies[0].wizard.position if not allies.is_empty() else Vector3.INF

## Plays one cast on the body and in the world: the caster's performance, one
## `SpellFx` recipe scaled by the spell's numbers, and the blessing halo when the
## row is a body blessing. Called once per emission, after the payload resolved.
##
## The row names the spell: in a real run the kit row and the `AbilityDef` are the
## same JSON, but the slot-0 seam and a test can pair a row with another ability,
## and the row is what the run reads as "what is being cast".
func _play_cast(member: PartyMember, who: Ability, row: Dictionary, origin: Vector3,
		target: Vector3, at: Vector3) -> void:
	if _finished or member == null or who == null or who.definition == null:
		return
	var caster := _body_of(member)
	if caster == null:
		return
	var id := str(row.get("id", who.definition.id))
	var aim := at if at.is_finite() else target
	var facing := Vector3(aim.x - origin.x, 0.0, aim.z - origin.z)
	if facing.is_zero_approx():
		facing = caster.facing
	if facing.is_zero_approx():
		facing = Vector3.FORWARD
	var ctx := {
		"origin": origin,
		"aim": facing,
		"target": aim,
		"radius": who.cast_area(),
		"reach": who.cast_range(),
		"duration": who.effect_duration(),
		"delay": who.definition.delay,
		"element": "" if id == "rally" else _imbue_of(member),
		"base_tint": SpellRecipes.CLASS_TINTS.get(member.class_id,
				SpellRecipes.CLASS_TINTS["wizard"]),
	}
	# Match the blessing arm's clock: the row's duration unless this ability is
	# the spell the row names, in which case its grown duration is the truth.
	var halo_seconds := -1.0
	if HALO_TINTS.has(id):
		halo_seconds = float(row.get("duration", 0.0))
		if who.definition.id == id:
			halo_seconds = who.effect_duration()
	_play_recipe(id, caster, ctx, halo_seconds)
	# The echo belongs to the play, not to the halo: a spell with no halo still
	# has to reach the guests, and a recipe the visuals could not stage has
	# nothing to replay.
	if is_instance_valid(spell_fx):
		_echo_cast(member, id, ctx)

## Stages one spell on a body: the caster's performance, one `SpellFx` recipe
## scaled by `ctx`, and the halo a body blessing leaves behind. `halo_seconds` is
## how long that halo lasts: a positive countdown, `0.0` for none, or `-1.0` to
## never expire. A non-halo id ignores it. The caller owns the number because only
## it knows the row and the ability the cast came from; the rig owns the fade.
##
## The guest's replay goes through this same seam and nothing else, so both
## machines draw a cast identically while only the host resolves it.
func _play_recipe(id: String, caster: Wizard, ctx: Dictionary, halo_seconds := -1.0) -> void:
	if caster == null:
		return
	caster.cast_at(ctx["aim"], id)
	if id == "rally":
		_cue("mend", 0.04)
		# The only other member in two-player co-op received Rally. On a
		# guest the cast echo may arrive before the revived state snapshot.
		if party != null:
			for member in party.members:
				var recipient := member.wizard
				if is_instance_valid(recipient) and recipient != caster and recipient.rig != null:
					recipient.rig.start_rally_lift()
					break
	if is_instance_valid(spell_fx):
		spell_fx.set_context(ctx, caster)
		spell_fx.play(SpellRecipes.build(id, ctx) if SpellRecipes.has(id)
				else SpellRecipes.build_weapon(ctx), SpellRecipes.tint_for(ctx))
	if not HALO_TINTS.has(id):
		return
	var tint: Color = HALO_TINTS[id]
	if caster.rig != null:
		caster.rig.set_halo(tint, halo_seconds)

## Draws a cast that happened on the other machine. The host already resolved
## the damage, the cooldown and the blessing, so nothing here touches the run:
## this is the picture and only the picture. An unknown id is dropped rather
## than approximated, because a weapon fallback would draw a swing the host
## never made.
##
## Returns true only when the recipe played; a row this machine cannot draw yet
## leaves the caller's replay cursor where it was.
func _replay_cast(member: PartyMember, id: String, origin: Vector3, aim: Vector3,
		target: Vector3, radius: float, reach: float, duration: float, delay: float,
		element: String) -> bool:
	if _finished or member == null:
		return false
	var caster := _body_of(member)
	if caster == null:
		return false
	if not is_instance_valid(spell_fx):
		return false
	if not SpellRecipes.has(id):
		return false
	var ctx := {
		"origin": origin,
		"aim": aim,
		"target": target,
		"radius": radius,
		"reach": reach,
		"duration": duration,
		"delay": delay,
		"element": element,
		"base_tint": SpellRecipes.CLASS_TINTS.get(member.class_id,
				SpellRecipes.CLASS_TINTS["wizard"]),
	}
	_play_recipe(id, caster, ctx, duration)
	if member.class_id == "bard":
		_cue("pied_piper" if id == "pied_piper" else "bard_song", 0.18)
	return true

## Tells the guests what this machine just staged, once per played cast. The
## message is a picture, not a result: the guest replays the recipe and never
## resolves it, so the host stays the one simulation. A run with no guests, a
## transport that has not attached yet, a finished run, or a cast whose numbers
## would be refused by `CoopProtocol.cast_row` all cost nothing.
func _echo_cast(member: PartyMember, id: String, ctx: Dictionary) -> void:
	if member == null:
		return
	if coop_host == null or coop_host.transport == null:
		return
	if _finished:
		return
	# A message the validator would drop is not worth a seq. The encoder writes raw
	# floats, so a non-finite number would frame fine and only die in `cast_row` on
	# arrival: the guest would replay nothing, and the seq spent here would be a
	# gap it cannot place. The echo is complete or it is silent.
	var origin: Vector3 = ctx["origin"]
	var aim: Vector3 = ctx["aim"]
	var target: Vector3 = ctx["target"]
	if not (origin.is_finite() and aim.is_finite() and target.is_finite()):
		return
	var radius := float(ctx["radius"])
	var reach := float(ctx["reach"])
	var duration := float(ctx["duration"])
	var delay := float(ctx["delay"])
	if not (is_finite(radius) and is_finite(reach) and is_finite(duration)
			and is_finite(delay)):
		return
	cast_seq += 1
	coop_host.transport.send(0, CoopProtocol.encode(CoopProtocol.cast_message(
			cast_seq,
			member.id,
			id,
			origin,
			aim,
			target,
			radius,
			reach,
			duration,
			delay,
			str(ctx["element"]),
			clock.time)))

## Moves `body` `distance` metres along the planar `aim` and returns the arrival
## point. The landing is clamped exactly to `body.arena_limit` when the body has
## one (the walk's own ring), then snapped back to the meadow.
##
## No body and no distance move nothing: a null body returns `Vector3.ZERO`, a
## non-positive or non-finite distance returns the body's current position. A
## zero/non-finite aim falls back to where the body faces, then to `Vector3.BACK`,
## so a blink is never a division by a zero length. `Wizard.move()` is
## deliberately not used: it is delta-driven and applies the walking `SPEED`.
func blink_to(body: Wizard, aim: Vector3, distance: float) -> Vector3:
	if body == null:
		return Vector3.ZERO
	if not is_finite(distance) or distance <= 0.0:
		return body.position
	var planar := Vector3(aim.x, 0.0, aim.z)
	if not planar.is_finite() or planar.is_zero_approx():
		planar = Vector3(body.facing.x, 0.0, body.facing.z)
	if not planar.is_finite() or planar.is_zero_approx():
		planar = Vector3.BACK
	var step := planar.normalized()
	var arrival := body.position + step * distance
	if body.arena_limit > 0.0:
		# Clamp the landing to the ring itself rather than merely refusing an
		# arrival past it: an eight-metre blink in a five-metre arena lands on
		# the five-metre edge.
		var clamped := Vector2(arrival.x, arrival.z).limit_length(body.arena_limit)
		arrival = Vector3(clamped.x, arrival.y, clamped.y)
	body.position = arrival
	body.snap_to_ground()
	body.facing = step
	return body.position

## The body a member acts through. A null member means the local hero, which is
## what every no-argument seam passes.
func _body_of(member: PartyMember) -> Wizard:
	if member == null:
		return player
	return member.wizard

## The bodies the horde may chase: only players still standing. A downed body
## stays in the party (it can be revived) but is not a legal target, and it no
## longer pulls the spawn ring toward a corpse.
func _living_bodies() -> Array[Node3D]:
	var bodies: Array[Node3D] = []
	if party == null:
		return bodies
	for member in party.members:
		if member.is_alive() and member.wizard != null:
			bodies.append(member.wizard)
	return bodies

## Hands the current roster to every live enemy. Called when a member's alive
## state changes rather than every frame, because an enemy only needs to look
## again when the set of legal targets changed.
func _refresh_enemy_targets() -> void:
	if spawner == null:
		return
	var bodies := _living_bodies()
	for child in spawner.get_children():
		if child is Enemy:
			(child as Enemy).set_targets(bodies)

## The last place a nova detonated, so a test can prove a Multicast emission
## resolved at its own point without reading a private field.
func nova_origin_for_test() -> Vector3:
	return _nova_origin

## A nova is a burst around one point on the ground: one hit on everything
## inside its radius, then whatever its kit row heals or cleanses. `at` is this
## emission's own point (the second body for a Multicast firing); a direct call
## that passes none falls back to the cast's origin, which is what the
## single-ability seams expect. `damage` is the number `cast_fired` carried, so a
## targetless heal cast arrives as 0 and never wounds anyone.
func _nova(ability: Ability, damage: float, member: PartyMember = null,
		at := Vector3.INF, element := "") -> void:
	if ability == null or ability.definition == null:
		return
	var def := ability.definition
	var center := at if at.is_finite() else ability.origin
	_nova_origin = center
	if damage > 0.0 and spawner != null:
		var caught := MeleeArc.hits(center, Vector3.RIGHT, ability.area(), 360.0,
				spawner.get_children())
		for body in caught:
			if body is Enemy:
				CombatWiring.resolve_area(body, damage, element, "hit", effective_mods(),
						ability.last_crit, _report_dealt, _report_arc, _report_burst,
						_score_damage_dealt.bind(_score_owner(member), def.id))
	var caster := _body_of(member)
	if caster == null:
		return
	if def.base_heal > 0.0:
		# One landing per firing: the caster first, then each extra firing finds
		# another wounded body near the nova, and falls back to the caster when
		# there is none. Every landing re-reads missing health, so a heal never
		# overheals and a deep Multicast stack is not one giant heal.
		var wounded := _nova_wounded(center, ability.area(), caster)
		var extra := 0
		for firing in ability.multicast_targets():
			var body := caster
			if firing > 0 and not wounded.is_empty():
				body = wounded[extra % wounded.size()]
				extra += 1
			body.heal(HealMath.landing(def, heal_mult(ability.rank(Aspects.STRENGTH), member),
					body.max_health - body.health, _in_own_zone(member), 0), _score_owner(member))
	if not def.cleanse.is_empty():
		caster.statuses.assign(Healing.cleanses(caster.statuses))
		caster.sync_debuff_icons()

## One orbit pulse. `SpellZones` owns the ring and its clock; the party's damage
## seam lives here, so the zone hands over the centre and the cast's numbers and
## this resolves them exactly like a nova's burst around that point.
func _on_zone_area_hit(center: Vector3, radius: float, damage: float, element: String,
		member, crit: bool, ability_id := "") -> void:
	if damage <= 0.0 or spawner == null:
		return
	for body in MeleeArc.hits(center, Vector3.RIGHT, radius, 360.0, spawner.get_children()):
		if body is Enemy:
			CombatWiring.resolve_area(body, damage, element, "hit", effective_mods(),
					crit, _report_dealt, _report_arc, _report_burst, _score_damage_dealt.bind(_score_owner(member), ability_id))

## The party bodies other than the caster standing inside a nova with health
## missing, most wounded first. A Multicast heal nova lands its extra firings
## here before it falls back to the caster. Only the living are candidates: a
## downed body keeps its 0 health until a revive, so a landing on it would be
## wasted (and would leave a pre-healed corpse for the revive to top up).
func _nova_wounded(center: Vector3, radius: float, caster: Wizard) -> Array[Wizard]:
	var found: Array[Wizard] = []
	if party == null:
		return found
	var ranked: Array = []
	for member in party.living():
		var body := member.wizard
		if body == null or body == caster or body.health >= body.max_health:
			continue
		if Torus.wrap_point(body.position - center, arena_span).length() > radius:
			continue
		ranked.append([body.max_health - body.health, member.id, body])
	# Missing health first, then the stable member id, so equal wounds resolve to
	# the same body on every machine instead of following array order.
	ranked.sort_custom(func(a: Array, b: Array) -> bool:
		if a[0] != b[0]:
			return a[0] > b[0]
		return a[1] < b[1]
	)
	for entry in ranked:
		found.append(entry[2])
	return found

## Warding Light's shield: the stronger of what the hero already holds and the
## spell's grown value, never a sum. A second cast refreshes the clock and
## re-tops the shield, so two overlapping barriers are one barrier. The firing
## spell owns both numbers; a direct call that hands no ability falls back to
## the row, which is the seam the barrier tests use.
func _cast_barrier(def: AbilityDef, member: PartyMember = null, who: Ability = null) -> void:
	var caster := _body_of(member)
	if def == null or caster == null:
		return
	var shield := who.shield_value() if who != null else def.shield
	var clock := who.effect_duration() if who != null else def.duration
	caster.shield = maxf(caster.shield, shield)
	var owner := member if member != null else _local_member()
	_shield_times[owner.id if owner != null else 0] = clock

## Aura records: one per ability id, so a re-cast refreshes the timer and the
## centre rather than stacking. The record keeps the cast's Strength ranks
## because every pulse scales its heal off them, its Multicast ranks because a
## pulse repeats for each, and its own `Aura` owns the pulse rhythm. The grown
## radius and lifetime are stored rather than the row's, so the record and the
## zero-cadence re-arm agree on how long the effect lives.
func _apply_aura(def: AbilityDef, at: Vector3, strength := 0, multicast := 0,
		who: Ability = null, source_id := 0) -> void:
	if def == null:
		return
	var radius := who.cast_area() if who != null else def.area
	var duration := who.effect_duration() if who != null else def.duration
	var pulse := Aura.new()
	pulse.configure(radius, 1.0)
	auras[def.id] = {
		"id": def.id,
		"source_id": source_id if source_id > 0 else _score_owner(),
		"center": at,
		"radius": radius,
		"time_left": duration,
		"duration": duration,
		"interval": 1.0,
		"heal": def.base_heal,
		"reduction": who.reduction_value() if who != null else def.reduction,
		"strength": strength,
		"multicast": multicast,
		"def": def,
		"aura": pulse,
	}

## One clamped step for every aura: its timer, its pulse and the heal that pulse
## lands on the hero while they stand inside. `Aura` owns the pulse rhythm, but
## its target filter measures the flat world offset and misses a hero across the
## seam, so the list is left empty and containment is the run's torus test.
## An expired record is erased before it can pulse, so a duration of N seconds
## really is N seconds of pulses.
func _tick_auras(step: float) -> void:
	for id in auras.keys():
		var record: Dictionary = auras[id]
		record["time_left"] = float(record["time_left"]) - step
		if float(record["time_left"]) <= 0.0:
			auras.erase(id)
			continue
		var pulse: Aura = record.get("aura")
		if pulse == null:
			continue
		var center: Vector3 = record.get("center", Vector3.ZERO)
		var seen := pulse.pulses()
		pulse.tick(step, center, [])
		if pulse.pulses() == seen:
			continue
		if player == null:
			continue
		var def: AbilityDef = record.get("def")
		if def == null or float(record.get("heal", 0.0)) <= 0.0:
			continue
		if Torus.wrap_point(player.position - center, arena_span).length() > float(record.get("radius", 0.0)):
			continue
		# One pulse, one heal per firing: a Multicast rank repeats the pulse
		# rather than placing a second aura. Each landing re-reads missing
		# health, so a deep stack cannot overheal into wasted healing.
		for _firing in 1 + int(record.get("multicast", 0)):
			player.heal(HealMath.landing(def, heal_mult(int(record.get("strength", 0))),
					player.max_health - player.health, true, 0), int(record.get("source_id", 0)))

## Consecration's rune: a ground circle that burns for the cast and restores the
## owner in full on each pulse while they stand in it. A direct caller passes the
## damage it means; a targetless cast emits 0 and the spell's aspect-scaled base
## fills in. `strength` is the casting spell's Strength ranks, carried so the
## pulse heal uses the same curve the cast had. `multicast` repeats each pulse,
## and the firing spell's grown circle/lifetime are stored so the rune and its
## re-arm agree.
func _place_rune(def: AbilityDef, at: Vector3, damage := 0.0, strength := 0, crit := false,
		multicast := 0, who: Ability = null, source_id := 0) -> void:
	if def == null:
		return
	var radius := who.cast_area() if who != null else def.area
	var duration := who.effect_duration() if who != null else def.duration
	var rune := PlacedRune.new()
	rune.crit = crit
	rune.owner_id = source_id if source_id > 0 else _score_owner()
	var burn := damage
	if burn <= 0.0:
		burn = def.base_1 * (1.0 + Aspects.per_rank(Aspects.STRENGTH) * float(maxi(strength, 0)))
	rune.setup(radius, duration, burn, def.base_heal)
	rune.definition = def
	rune.strength_ranks = strength
	rune.multicast_ranks = multicast
	rune.position = at
	rune.arena_span = arena_span
	add_child(rune)
	# The rune's body is the ring it leaves on the ground; it is parented to the
	# rune, so the ring sits at the cast position and dies with the effect.
	rune.add_child(ActorVisual.make_ground_ring(rune.radius))
	runes.append(rune)

## Runes tick on the same clamped step as auras. Damage goes through
## `CombatWiring` so a rune and a weapon hit obey the same rules, including the
## run's damage modifiers. The owner's heal is landed here, per pulse, so the
## run's current heal scaling and missing health apply; a rune whose clock has
## emptied is removed and freed.
func _tick_runes(step: float) -> void:
	for i in range(runes.size() - 1, -1, -1):
		var rune := runes[i]
		if not is_instance_valid(rune):
			runes.remove_at(i)
			continue
		var reported := rune.tick(step, spawner.get_children(), player)
		# One pulse, one burn and one heal per firing: Multicast repeats what the
		# pulse does rather than placing a second rune.
		for _firing in 1 + rune.multicast_ranks:
			for body in reported.get("damaged", []):
				if body is Enemy:
					CombatWiring.resolve_area(body, rune.damage, "", "hit", effective_mods(),
							rune.crit, _report_dealt, _report_arc, _report_burst, _score_damage_dealt.bind(rune.owner_id, rune.definition.id))
			if bool(reported.get("owner_inside", false)) and rune.definition != null:
				player.heal(HealMath.landing(rune.definition, heal_mult(rune.strength_ranks),
						player.max_health - player.health, true, 0), rune.owner_id)
		if rune.expired():
			runes.remove_at(i)
			rune.queue_free()

## The run owns the numbers, the rig owns the shapes. Every body shows the aura
## dome it is standing in and its own barrier shell, so a guest's shield is
## visible on the guest rather than only on the host.
func _sync_effect_visuals() -> void:
	if party != null:
		for member in party.members:
			var body := member.wizard
			if body == null or body.rig == null:
				continue
			_show_effects(body)
		return
	# A run torn down outside the scene tree never ran the hero's `_ready`, so
	# there is no rig to draw on and nothing to do.
	if player == null or player.rig == null:
		return
	_show_effects(player)

func _show_effects(body: Wizard) -> void:
	var radius := 0.0
	var fraction := 0.0
	for id in auras:
		var aura: Dictionary = auras[id]
		var life := float(aura.get("time_left", 0.0))
		if life <= 0.0:
			continue
		var center: Vector3 = aura.get("center", Vector3.ZERO)
		if Torus.wrap_point(body.position - center, arena_span).length() > float(aura.get("radius", 0.0)):
			continue
		var def: AbilityDef = aura.get("def")
		# The record stores the firing spell's grown lifetime, so the dome's fill
		# reads the same clock the aura expires on.
		var total := float(aura.get("duration", float(def.duration) if def != null else 1.0))
		if float(aura.get("radius", 0.0)) > radius:
			radius = float(aura.get("radius", 0.0))
			fraction = clampf(life / maxf(total, 0.001), 0.0, 1.0)
	body.rig.set_aura(radius, fraction)
	body.rig.set_barrier(body.shield > 0.0)

## Incoming damage is reduced by every live aura the hero stands in, clamped so
## overlapping ground can never make the hero untouchable.
func _reduction(member: PartyMember = null) -> float:
	var body := _body_of(member)
	if body == null:
		return 0.0
	var total := bard_music.amount_for(_score_owner(member), "Reduction")
	for id in auras:
		var aura: Dictionary = auras[id]
		if float(aura.get("time_left", 0.0)) <= 0.0:
			continue
		var center: Vector3 = aura.get("center", Vector3.ZERO)
		if Torus.wrap_point(body.position - center, arena_span).length() > float(aura.get("radius", 0.0)):
			continue
		total += float(aura.get("reduction", 0.0))
	return clampf(total, 0.0, 0.5)

## The one seam every hit on the hero should come through: reduction first, then
## `Wizard.take_damage` soaks the shield before health. The reduction is written
## onto the body as `damage_scale`, the very field an enemy's own hit reads, so
## the two callers can never stack the same aura twice.
func _damage_taken(amount: float) -> void:
	if player == null:
		return
	player.damage_scale = 1.0 - _reduction()
	player.take_damage(amount)

## A member's body ran out of health. The party decides what that means: downed
## (revivable), out (three deaths, no longer drafting) or the end of the run.
func _on_member_defeated(id: int) -> void:
	if _finished or party == null:
		return
	var member := party.member(id)
	if member == null:
		return
	apply_death(member)

## Applies one death to the party and to the body, and returns the party's
## verdict: "downed", "out" or "run_end". A body that is already out is a
## duplicate signal and must not count a fourth death.
func apply_death(member: PartyMember) -> String:
	if member == null or member.wizard == null or party == null:
		return ""
	if member.is_out():
		return "out"
	var verdict := party.on_defeated(member.id)
	if verdict == "downed" or verdict == "out":
		var body := member.wizard
		# Health zero is what every targeting rule reads, and a downed body is
		# neither drawn nor solid: it is a body to be picked up, not an obstacle.
		body.health = 0.0
		body.visible = false
		body.collision_layer = 0
		_set_member_casts(member, false)
		if verdict == "out":
			# Three deaths: this player will never pick again, so an open vote
			# must stop waiting on them instead of sticking for 20 seconds.
			on_member_left(member.id)
		return verdict
	if verdict == "run_end":
		_finish(false)
	return verdict

## Silences or restores a member's ability nodes. A downed body must not keep
## auto-casting on its own, and a revive has to hand the slots back.
func _set_member_casts(member: PartyMember, enabled: bool) -> void:
	for slot in member.abilities:
		var who := slot as Ability
		if who != null:
			who.set_process(enabled)

## Ticks the revive each downed member is owed. A living player inside the
## downed body's pickup reach for `Party.REVIVE_SECONDS` brings it back at half
## health; walking away resets the bar.
func _tick_revives(step: float) -> void:
	if party == null or party.members.size() < 2:
		return
	var revived := party.tick_revives(step, func(_member: PartyMember) -> float: return pickup_radius())
	if revived.is_empty():
		return
	for id in revived:
		_revive_member(party.member(int(id)))
	# A body that just stood back up is a legal target again this frame.
	_refresh_enemy_targets()

## Puts a revived member's body back on its feet: half health, drawn, solid and
## casting again. The party half of the revive (state and the half-health
## fraction) already happened inside `Party.tick_revives`.
func _revive_member(member: PartyMember) -> void:
	if member == null or member.wizard == null:
		return
	member.revive()
	var body := member.wizard
	body.health = body.max_health * member.revive_fraction
	body.visible = true
	body.collision_layer = 1
	_set_member_casts(member, true)

## Selects a downed teammate on the host. The five-second revive and Rally
## share the body restoration path and the previously recorded death count.
func _rally_target(member: PartyMember, origin: Vector3, radius: float) -> PartyMember:
	if remote or party == null or session == null or member.class_id != "cleric" \
			or not member.is_alive() or not session.players.has(member.id):
		return null
	var nearest: PartyMember = null
	var best_distance := radius * radius
	for candidate in party.members:
		if candidate == member or candidate.state != Party.State.DOWNED \
				or not session.players.has(candidate.id) or not is_instance_valid(candidate.wizard):
			continue
		var body := candidate.wizard
		var at := body.global_position if body.is_inside_tree() else body.position
		var distance := Vector2(at.x - origin.x, at.z - origin.z).length_squared()
		if distance <= best_distance:
			best_distance = distance
			nearest = candidate
	return nearest

## How far along a downed member's revive is, in seconds on the run clock. An
## unknown id reads zero.
func revive_progress_of(id: int) -> float:
	if party == null:
		return 0.0
	var member := party.member(id)
	return member.revive_progress if member != null else 0.0

func _push_partner_line() -> void:
	if not is_instance_valid(hud) or party == null:
		return
	var teammates: Array[PartyMember] = []
	for member in party.members:
		if is_instance_valid(member.wizard) and member.wizard != player:
			teammates.append(member)
	teammates.sort_custom(func(a: PartyMember, b: PartyMember) -> bool: return a.id < b.id)
	hud.show_party(teammates)

## Connects the host's transport the first time one is attached, so a guest who
## drops out of the session stops a party pause waiting on them.
func _sync_coop_transport() -> void:
	if coop_host == null or coop_host.transport == null:
		return
	if _wired_transport == coop_host.transport:
		return
	_wired_transport = coop_host.transport
	if not _wired_transport.peer_left.is_connected(_on_peer_left):
		_wired_transport.peer_left.connect(_on_peer_left)

## A guest left mid-run. Peer ids are the transport's and the body is the
## party's, so the session's mapping comes first; a body the host never saw join
## has no member to drop.
func _on_peer_left(peer_id: int) -> void:
	if party == null:
		return
	var id := coop.member_id_for_peer(peer_id) if coop != null else peer_id
	var member := party.member(id)
	if member == null:
		return
	# A disconnect is not a death: the body leaves the field so it stops being a
	# target, but the party's death tally is untouched and no revivable ghost is
	# left behind. Dropping it from the vote also releases a pause waiting on it.
	member.state = PartyMember.State.OUT
	member.revive_progress = 0.0
	if is_instance_valid(member.wizard):
		member.wizard.health = 0.0
		member.wizard.visible = false
		member.wizard.collision_layer = 0
	_set_member_casts(member, false)
	on_member_left(id)

## Whether the hero stands in a friendly aura or rune. A zone heal lands in
## full; a targeted heal outside one takes the solo 50% rate (or misses when an
## ally is present). Containment is the same flat torus test `_reduction()` uses.
func _in_own_zone(member: PartyMember = null) -> bool:
	var body := _body_of(member)
	if body == null:
		return false
	for id in auras:
		var aura: Dictionary = auras[id]
		if float(aura.get("time_left", 0.0)) <= 0.0:
			continue
		var center: Vector3 = aura.get("center", Vector3.ZERO)
		if Torus.wrap_point(body.position - center, arena_span).length() <= float(aura.get("radius", 0.0)):
			return true
	for rune in runes:
		if not is_instance_valid(rune) or rune.expired():
			continue
		if Torus.wrap_point(body.position - rune.position, arena_span).length() <= rune.radius:
			return true
	return false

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

func bank_gold(save := true) -> int:
	if _banked_gold >= 0:
		return _banked_gold
	_banked_gold = meta.run_payout(_kills, 1.0 + build.stat_total("Bounty") / 100.0,
			_minibosses, _boss_spawned, _boss_killed, clock.time)
	meta.gold += _banked_gold
	if save:
		meta.save_to(profile_path)
	return _banked_gold

func due_events(from_s: float, to_s: float) -> Array:
	return Timeline.events_between(events, from_s, to_s)

## Copies the pending wire events and clears the queue, so the caller owns them.
func take_net_events() -> Array:
	var taken := _net_shots + net_events
	_net_shots.clear()
	net_events.clear()
	return taken

## The experience bar as a 0..1 fraction, guarded for a zero threshold.
func xp_fraction() -> float:
	var threshold := xp.next_threshold()
	if threshold <= 0.0:
		return 0.0
	return clampf(xp.experience / threshold, 0.0, 1.0)

func effective_mods() -> RunModifiers:
	# Scrolls and live blessings are separate stacks; every modifier read in the
	# run goes through one merged view of both.
	if mods == null:
		return RunModifiers.new()
	if blessing == null:
		return mods
	return mods.merge(blessing.mods())

## The heal-side curve in one number: the class's affinity, the firing spell's
## Strength ranks and every live heal scroll. `HealMath` owns the arithmetic;
## this only feeds it. The member defaults to the local hero, so every
## no-argument solo seam keeps its old number; a guest passes their own
## affinity.
func heal_mult(strength_ranks: int, member: PartyMember = null) -> float:
	var affinity := _class_heal_affinity
	if member != null:
		affinity = member.heal_mult
	return HealMath.mult(affinity, strength_ranks, effective_mods())

func handle_event(event: Dictionary) -> void:
	match str(event.get("kind", "")):
		"scroll":
			var payload: Dictionary = event.get("payload", {})
			spawn_scroll_pickup(int(payload.get("tier", 1)))
		"miniboss":
			_boss_spawned = true
			summon_boss(_miniboss_row(event))
		"boss":
			_boss_spawned = true
			var row: Dictionary = boss_defs.get("boss", {})
			summon_boss(row)

func _miniboss_row(event: Dictionary) -> Dictionary:
	# The defs are a flat map and a miniboss id names the minute it stands at,
	# so the 5:00 event calls up `miniboss_5` and the 10:00 one `miniboss_10`.
	var key := "miniboss_%d" % int(roundf(float(event.get("at", 0.0)) / 60.0))
	if boss_defs.has(key):
		var named: Dictionary = boss_defs[key]
		return named
	# A def with no minute in its id still has to summon something.
	for id in boss_defs.keys():
		var row: Dictionary = boss_defs[id]
		if not bool(row.get("boss", false)):
			return row
	return {}

## Drops a scroll somewhere in the ring outside the fight. Where it lands is
## randomised but deterministic per run: the rng is the run's own.
func spawn_scroll_pickup(tier: int, at: Variant = null) -> ScrollPickup:
	var where: Vector3
	if at is Vector3:
		where = at
	else:
		var angle := _rng.randf() * TAU
		var reach := _rng.randf_range(SCROLL_DROP_MIN, SCROLL_DROP_MAX)
		where = player.position + Vector3(cos(angle) * reach, 0.0, sin(angle) * reach)
	var pickup := ScrollPickup.new()
	pickup.setup(tier, where)
	add_child(pickup)
	scroll_pickups.append(pickup)
	return pickup

## The nearest scroll on the torus, or null: the arrow and the pickup check both
## ask this, so they can never disagree about which scroll is "the" scroll.
func nearest_scroll() -> ScrollPickup:
	var best: ScrollPickup = null
	var best_gap := INF
	for pickup in scroll_pickups:
		if not is_instance_valid(pickup):
			continue
		var gap := Torus.wrap_point(pickup.position - player.position, arena_span).length()
		if gap < best_gap:
			best_gap = gap
			best = pickup
	return best

func _collect_scrolls(delta: float) -> void:
	var radius := pickup_radius()
	var seconds := clock.time
	for i in range(scroll_pickups.size() - 1, -1, -1):
		var pickup: ScrollPickup = scroll_pickups[i]
		if not is_instance_valid(pickup):
			scroll_pickups.remove_at(i)
			continue
		pickup.position = Torus.near(pickup.position, player.position, arena_span)
		pickup.animate(seconds)
		if pickup.position.distance_to(player.position) <= radius:
			scroll_pickups.remove_at(i)
			pickup.queue_free()
			offer_scroll(pickup.tier)
			_show_scroll_offer()
	if hud != null:
		var camera := rig.get_node_or_null("Camera3D") as Camera3D
		hud.show_scroll_arrow(nearest_scroll(), camera, player.position, arena_span)

func offer_scroll(tier: int) -> void:
	if _catalogue.is_empty():
		_catalogue = RunModifiers.load_catalogue(RunModifiers.CATALOGUE_PATH)
	var taken: Array = []
	for row in scrolls:
		taken.append(str(row.get("id", "")))
	_offers = []
	for id in ScrollPool.offers(_catalogue, taken, build.imbue, _rng, tier, 3):
		var row: Dictionary = _catalogue.get(str(id), {})
		if row.is_empty():
			continue
		# The catalogue row is keyed by its id in the file, not in its body, so
		# the id is put back on the copy the pick carries.
		var offer := row.duplicate(true)
		offer["id"] = str(id)
		_offers.append(offer)

func pick_scroll(index: int) -> bool:
	if index < 0 or index >= _offers.size():
		return false
	var row: Dictionary = _offers[index]
	apply_scroll(row)
	_offers = []
	return true

func _show_scroll_offer() -> void:
	# The card screen's own process mode is 3 (ALWAYS), so it keeps drawing while
	# the tree is paused; this node stays INHERIT either way. A run torn down
	# outside the scene tree (a test driving Main directly) has no tree to pause,
	# so the presence of the tree is checked, not assumed.
	if _finished or _offers.is_empty() or not is_inside_tree():
		return
	if is_instance_valid(_card_view):
		_card_view.queue_free()
	_card_view = CARD_SCREEN_SCENE.instantiate()
	add_child(_card_view)
	_card_view.bind_scrolls(_offers, _on_scroll_picked)
	pause_reason = "scroll"
	clock.pause()
	get_tree().paused = true

func _on_scroll_picked(index: int) -> void:
	pick_scroll(index)
	if is_instance_valid(_card_view):
		_card_view.queue_free()
		_card_view = null
	pause_reason = ""
	clock.resume()
	if is_inside_tree():
		get_tree().paused = false

func summon_boss(row: Dictionary) -> Node3D:
	if spawner == null or row.is_empty():
		return null
	_cue("boss_spawn")
	var final := bool(row.get("boss", false))
	var encounter := str(row.get("encounter", ""))
	var dedicated := map_id == ArenaCatalog.Map.MEADOW and final and encounter == HollowKing.ENCOUNTER
	var scene := HOLLOW_KING_SCENE if dedicated else ENEMY_SCENE
	var boss := scene.instantiate() as Enemy
	if boss == null:
		return null
	if boss is HollowKing:
		boss.configure_fight(row, _living_bodies().size())
		for foe in spawner.get_children():
			spawner.remove_child(foe)
			foe.queue_free()
		boss.wave_called.connect(_summon_royal_guard)
	else:
		boss.make_boss(str(row.get("name", "")), float(row.get("hp_multiplier", 1.0)), str(row.get("element", "")))
	boss.map_id = map_id
	boss.target = player
	boss.set_targets(_living_bodies())
	spawner.add_child(boss)
	if player != null:
		# A boss dropped at the arena centre is a straggler by the spawner's own
		# rule and can be culled the moment the horde is at its cap; it arrives
		# on the ring the horde uses instead.
		boss.position = player.position + Vector3(0, 0, -9.8) if dedicated else spawner._spawn_position(spawner._position_of(player))
	boss.died.connect(_on_boss_died.bind(boss, final))
	boss.status_damage.connect(_report_status_damage)
	_boss = boss
	# The bar belongs to the final boss; a miniboss is summoned by the same
	# node but is not the run's ending, so it gets no bar of its own.
	if bool(row.get("boss", false)) and is_instance_valid(hud):
		hud.show_boss(str(row.get("name", "")), 1.0)
	return boss

func _summon_royal_guard(center: Vector3) -> void:
	spawner.summon_boss_wave(center, _living_bodies())

func _on_boss_died(_position: Vector3, who: Node3D, is_final: bool) -> void:
	# Only the tracked boss untracks itself: a surviving 5:00 miniboss must not
	# clear the 15:00 boss out from under the ending.
	if who == _boss:
		_boss = null
	if is_final:
		_boss_killed = true
		if is_instance_valid(hud):
			hud.hide_boss()
		_finish(true)
	else:
		_minibosses += 1
		# The miniboss's reward is the better scroll, left where it fell.
		spawn_scroll_pickup(2, _position)

func _load_boss_defs() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(BOSS_DEFS_PATH))
	if parsed is Dictionary:
		return parsed
	# A missing or broken file only costs the summon, never the run.
	return {}

func _dispatch_events() -> void:
	# The upper bound nudges by the clock's epsilon so the 15:00 boss still
	# fires while the clock is clamped at RUN_END.
	var until := clock.time + RunClock.EVENT_EPSILON
	for event in due_events(_last_event_at, until):
		handle_event(event)
	_last_event_at = until

func _physics_process(delta: float) -> void:
	tick(delta)

func tick(delta: float) -> void:
	if _finished or player == null:
		return
	if remote:
		_remote_tick(delta)
		return
	_sync_coop_transport()
	if clock.paused:
		# A party pause is real time: the card screen's own timer covers the
		# local pick while the tree is paused, and this seam lets a caller (or
		# an in-tree process that still ticks) drive the party-wide deadline.
		tick_pick_timer(delta)
		# Numbers keep rising while the world holds: a paused card screen must not
		# leave the last hit hanging over a frozen body.
		_tick_numbers(delta)
		return
	# Reduction rides on each living body, refreshed every frame: an enemy's own
	# hit then needs no knowledge of whose aura it stepped into, and Sanctuary
	# applies exactly once because `take_damage` is the only place it multiplies.
	if party != null:
		for member in party.members:
			if member.is_alive() and member.wizard != null:
				member.wizard.damage_scale = 1.0 - _reduction(member)
	clock.advance(delta)
	# The host's one send point: state is built from the run the clock just
	# advanced, so every frame a guest sees is a moment this machine owned.
	if coop_host != null:
		coop_host.tick(self, delta)
	_dispatch_events()
	if clock.time >= Timeline.RUN_END:
		clock.time = Timeline.RUN_END
		# The clock is spent. A boss on the field still owns the ending; with
		# nothing left standing there is nothing to simulate either.
		if _boss == null:
			return

	# The horde stops once the boss is alive. The fight is the boss's, and with
	# spawning off the spawner's straggler cull cannot reach it either.
	# The ring still follows the living party, and a death changes who is a legal
	# target, so the roster is refreshed on that edge rather than every frame.
	var alive_now := members_alive()
	if alive_now != _last_alive:
		_last_alive = alive_now
		_refresh_enemy_targets()
	# The ramp and the elite roll both read this minute off the run clock.
	spawner.minute = clock.time / 60.0
	var living := _living_bodies()
	spawner.arena_center = spawner._centroid(living)
	spawner.tick(delta, kill_rate(), clock.paused, HpRamp.at(clock.time), living, _boss == null)
	# One clamped step for movement, regen and the shield clock: a long hitch
	# frame must not buy extra movement or regen, and must not expire a barrier
	# before the clock has actually spent its duration.
	var step := minf(delta, RunClock.MAX_STEP)
	_tick_numbers(step)
	var movement := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	# A downed body stays where it fell: input is for the living, and a body that
	# is dead on this machine must not walk while its host says it is down.
	var local := _local_member()
	if local == null or local.is_alive():
		move_hero(player, movement, step)
	_tick_arena(step)
	if _finished:
		return
	# The class's regen rate credits in the same clamped step the movement uses,
	# so a long frame cannot restore more than the clock advanced. A healed hero
	# never passes `max_health`, which is what stops regen at the cap.
	player.heal(_regen * step)
	# A barrier's shield lasts exactly its row's duration on its caster's own
	# clock, then that body's shield drops away. Other bodies' clocks are not
	# touched by a cast, so a guest's Warding Light cannot extend the host's.
	for id in _shield_times.keys():
		var left := float(_shield_times[id]) - step
		if left > 0.0:
			_shield_times[id] = left
			continue
		_shield_times.erase(id)
		var owner := party.member(int(id)) if party != null else null
		if owner != null and owner.wizard != null:
			owner.wizard.shield = 0.0
	# A downed body is picked back up by contact, so this runs on the same
	# clamped step the rest of the party's state uses.
	_tick_revives(step)
	# Ground effects share the same clamped step as movement: a long frame buys
	# them exactly one pulse, never a burst of catch-up healing or damage.
	_tick_auras(step)
	for refreshed in bard_music.tick(step, party):
		_sync_build_stats_for(refreshed)
	_tick_runes(step)
	# Fields outlive the cast that placed them, so they age on the same clamped
	# step as every other ground effect.
	spell_zones.tick(step, spawner.get_children(), _living_bodies())
	_sync_effect_visuals()
	_wrap_world()
	_track_camera(step)
	if world != null:
		world.update(player.position)
	if field != null:
		field.position = Vector3(player.position.x, 0.0, player.position.z)
	_collect_scrolls(delta)
	_collect_experience(delta)
	if gem_view != null:
		gem_view.sync(gems.gems)

	# Every member's slots tick, and a cast is only wanted when that slot's own
	# rule agrees. The context is that member's missing health and what their
	# cast *would* land; the trigger then compares the gap against that
	# potential, so a heal is not spent on a gap smaller than the heal itself.
	if party != null:
		for member in party.members:
			var body := member.wizard
			if body == null or not member.is_alive():
				continue
			for slot in member.abilities:
				var who := slot as Ability
				if who == null:
					continue
				who.origin = body.global_position if body.is_inside_tree() else body.position
				if who.definition != null:
					var level := member.build.level_of(who.definition.id)
					if level > 0:
						who.level = level
				who.apply_modifiers(effective_mods())
				if who.emitter_kind() == "revive":
					var downed := _rally_target(member, who.origin, who.cast_area())
					var target := Vector3.INF
					if downed != null:
						var ally := downed.wizard
						target = ally.global_position if ally.is_inside_tree() else ally.position
					who.tick(delta, [], {"revive_target": target})
					continue
				if who.emitter_kind() in ["song", "piper"]:
					var support_target := Vector3.INF
					if who.ready_this_tick(delta):
						support_target = _bard_cast_target(member, who)
					who.tick(delta, [], {"support_target": support_target})
					continue
				var missing := body.max_health - body.health
				var context := {
					"missing_hp": missing,
					"landing_heal": HealMath.potential(who.definition,
						heal_mult(who.rank(Aspects.STRENGTH), member),
							_in_own_zone(member), 0) if who.definition != null else 0.0,
				}
				who.tick(delta, spawner.get_children(), context)
	blessing.tick(delta)
	# The bar follows the fight: one tick of the boss's own health. An Enemy
	# keeps `health`/`max_health`, not the definition's `hp_fraction`.
	if is_instance_valid(_boss) and is_instance_valid(hud):
		var boss := _boss as Enemy
		if boss != null:
			hud.show_boss(boss.boss_name,
					clampf(boss.health / maxf(boss.max_health, 1.0), 0.0, 1.0))
			if boss is HollowKing:
				hud.show_boss_cast(boss.fight_phase(), HollowKing.attack_title(boss.current_attack))
	_push_partner_line()

## A guest's frame: the local body walks through the same `move` call the host
## uses, the replicated bodies catch up, and the camera follows. The clock,
## spawner, abilities and XP all belong to the host and are never touched here.
func _remote_tick(delta: float) -> void:
	var step := minf(delta, RunClock.MAX_STEP)
	_tick_numbers(step)
	var movement := Vector2.ZERO
	# A guest only walks while the host says its own body may: a paused pause, a
	# downed body or a lost run all stop the input at the source.
	if guest != null and guest.local_move_allowed():
		movement = Input.get_vector("move_left", "move_right", "move_up", "move_down")
		move_hero(player, movement, step)
		_send_input(delta)
	if guest != null:
		guest.interpolate(delta)
		_apply_remote_clock()
		_sync_remote_boss()
	_push_partner_line()
	_wrap_world()
	_track_camera(step)
	if world != null:
		world.update(player.position)
	if field != null:
		field.position = Vector3(player.position.x, 0.0, player.position.z)

## The host owns the run clock; the guest only mirrors the newest snapshot. The
## HUD reads `clock` in `_process`, so this updates it on the tick that also
## catches the bodies up, before the next HUD frame renders.
func _track_camera(step: float) -> void:
	if not player.is_inside_tree():
		return
	if not _rig_attached:
		rig.attach_to(player)
		_rig_attached = true
	var king := _boss as HollowKing
	if remote and guest != null:
		king = guest.king_body()
	var at := player.global_position
	var camera := rig.get_node_or_null("Camera3D") as Camera3D
	if is_instance_valid(king):
		var focus := Torus.wrap_point(king.global_position - at, arena_span)
		at += focus.limit_length(8.0) * 0.28
	rig.global_position = at
	if camera != null:
		var framing := 25.5 if is_instance_valid(king) else 18.5
		camera.size = lerpf(camera.size, framing, minf(step * 4.0, 1.0))

func _sync_remote_boss() -> void:
	if not is_instance_valid(hud):
		return
	if guest.boss.get("encounter", "") != HollowKing.ENCOUNTER:
		if hud.boss_name != "":
			hud.hide_boss()
		return
	var hp: Variant = guest.boss.get("health_fraction")
	var phase: Variant = guest.boss.get("phase")
	if CoopProtocol.is_number(hp) and phase is int:
		hud.show_boss("The Hollow King", clampf(float(hp), 0.0, 1.0))
		hud.show_boss_cast(clampi(phase, 1, 3), HollowKing.attack_title(str(guest.boss.get("attack", ""))))

func _apply_remote_clock() -> void:
	if guest.last_state.is_empty():
		return
	var tick_row: Variant = guest.last_state.get("tick", 0.0)
	if tick_row is int or tick_row is float:
		clock.time = clampf(float(tick_row), 0.0, RunClock.RUN_LENGTH)
	clock.paused = guest.paused
	var arena_clock: Variant = guest.last_state.get("map_time")
	if (arena_clock is int or arena_clock is float) and is_finite(float(arena_clock)):
		map_time = maxf(0.0, float(arena_clock))
		_update_arena_floor()

## Guest movement is sent at a fixed 20 Hz rather than every rendered frame: the
## accumulator carries the leftover time, and the last frame of a banked interval
## carries the direction the player is holding now.
func _send_input(delta: float) -> void:
	if guest == null:
		return
	_input_accum += delta
	var interval := 1.0 / 20.0
	if _input_accum < interval:
		return
	# Keep the remainder: throwing it away makes the rate drift below 20 Hz on
	# displays whose frame time does not divide the interval, and the host then
	# walks the guest body slower than the guest walks its own.
	_input_accum -= interval
	guest.send_input(Input.get_vector("move_left", "move_right", "move_up", "move_down"), clock.time)

## Folds the player and everything else into the torus together, so the lap
## looks like walking and never like teleporting: every position moves by the
## same rule, so the gaps between bodies survive the seam.
func _wrap_world() -> void:
	var shift := Torus.wrap_shift(player.position, arena_span)
	if shift == Vector3.ZERO:
		return
	player.position += shift
	for child in get_children():
		if child == player:
			continue
		if child is Boulder:
			child.rebase(shift)
		elif child is Wizard or child is Projectile or child is PlacedRune or child is ScrollPickup or child is BoltImpact:
			child.position += shift
	for body in spawner.get_children():
		if body is Enemy:
			body.rebase(shift)
	for gem in gems.gems:
		gem["position"] += shift
	for aura: Dictionary in auras.values():
		aura["center"] += shift
	if guest != null:
		guest.rebase(shift)
	if world != null:
		world.rebase(shift)
	if gem_view != null:
		gem_view.sync(guest.gems if guest != null else gems.gems)
	if spell_zones != null:
		spell_zones.rebase(shift)
	if numbers != null:
		numbers.rebase(shift)
	if fx != null:
		fx.rebase(shift)
	if spell_fx != null:
		spell_fx.rebase(shift)

func _finish(survived: bool) -> void:
	if _finished:
		return
	_finished = true
	_cue("run_survived" if survived else "run_fell")
	_duck_music(6.0)
	_stop_pause_ticker()
	pause_reason = ""
	if is_instance_valid(_card_view):
		_card_view.hide()
		_card_view.queue_free()
		_card_view = null
	screen = null
	_pending_drafts = 0
	var personal := score_for_member(_local_member())
	var seconds := score_elapsed()
	var gold := bank_gold(false)
	meta.history.record(class_id, survived, seconds, xp.level, gold, personal)
	var unlocked_arena := _record_arena_victory(map_id, survived)
	meta.save_to(profile_path)
	var summary: Dictionary = {}
	if coop_host != null and coop_host.transport != null:
		summary = coop_host.summary_for(self, survived)
	clock.pause()
	# A run torn down outside the scene tree (a test driving Main directly) has
	# no tree to pause and a HUD that never ran _ready, so neither is assumed.
	if is_inside_tree():
		get_tree().paused = true
		# A finished run needs no pause driver; leave the node's normal mode so a
		# restart scene does not inherit an always-processing Main.
		process_mode = Node.PROCESS_MODE_INHERIT
	if is_instance_valid(hud) and hud.is_inside_tree():
		hud.show_result(survived, _kills, personal, gold, seconds, unlocked_arena)
	if not summary.is_empty():
		coop_host.transport.send(0, CoopProtocol.encode(summary))
	run_finished.emit()

func _return_to_play() -> void:
	var tree := get_tree()
	if tree.change_scene_to_file(TITLE_SCENE) == OK:
		tree.paused = false
		TitleScreen.open_play_on_ready = true

func _restart() -> void:
	var tree := get_tree()
	if tree.reload_current_scene() == OK:
		tree.paused = false

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and event.keycode == KEY_ESCAPE:
		if ask_leave():
			get_viewport().set_input_as_handled()
		return
	if OS.is_debug_build() and event.is_pressed() and not event.is_echo() and event.keycode == KEY_F6:
		var elements := ImbueEffects.offered_elements(ability.definition.event_kinds)
		if elements.is_empty():
			return
		_debug_element_index = (_debug_element_index + 1) % elements.size()
		build.imbue = elements[_debug_element_index]
		# The cycle bypasses the deck, so the hud line has to be pushed here.
		_push_ability_line()
		get_viewport().set_input_as_handled()

func kill_rate() -> float:
	var window := 5.0
	var recent := 0
	for stamp in kill_times:
		if clock.time - stamp <= window:
			recent += 1
	return float(recent) / window

func on_enemy_died(position: Vector3, xp_value: float = 1.0) -> void:
	if _finished:
		return
	_kills += 1
	kill_times.append(clock.time)
	# The kill drops its worth on the ground; the player has to walk into it.
	gems.drop(position, xp_value * XP_PER_KILL)
	kill_times.assign(kill_times.filter(func(stamp): return clock.time - stamp <= 5.0))

func _collect_experience(delta: float) -> void:
	var collectors: Array[GemField.Collector] = []
	if not gems.gems.is_empty():
		for member in party.living():
			var body := member.wizard
			if is_instance_valid(body) and body.health > 0.0:
				var at := body.global_position if body.is_inside_tree() else body.position
				collectors.append(GemField.Collector.new(at, pickup_radius(member)))
	var gathered := gems.tick_collectors(delta, collectors, arena_span)
	if gathered > 0.0:
		_cue("gem_pickup", 0.06)
	grant_xp(gathered)

func pickup_radius(member: PartyMember = null) -> float:
	var stats := member.build if member != null else build
	var reach := BASE_PICKUP * (1.0 + stats.stat_total("Pickup Range") / 100.0)
	return reach * mods.mult("pickup_radius_mult")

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
	_cue("level_up", 0.2)
	begin_party_pause()

## Every member who still draws a card at a party pause: alive and downed do,
## an out member does not. Ascending so the host's own id leads the draw order.
## A guest draws only for its own member: the host's slot is replicated here and
## the host owns that player's pick.
func picker_ids() -> Array[int]:
	var ids: Array[int] = []
	if party == null:
		return ids
	var me := _local_member()
	for member in party.members:
		if member.state == PartyMember.State.OUT:
			continue
		if remote and member != me:
			continue
		ids.append(member.id)
	ids.sort()
	return ids

## Draws one offer set per picker, starts the vote and the real-time deadline,
## and pauses the run. The local card screen is only built when a tree exists:
## a headless run keeps the model and never touches the view.
func begin_party_pause() -> void:
	if party == null or session == null:
		return
	_offers_by_member.clear()
	var me := _local_member()
	for id in picker_ids():
		session.add_player(id)
		var member := party.member(id)
		if member == null or member.build == null:
			continue
		var offers: Array[Dictionary] = []
		# The local player's locked cards are the only ones the draft can hold,
		# so only that picker skips the draw.
		if member == me:
			for card in draft.take_locked():
				offers.append(card)
		if offers.is_empty():
			offers = _draw_offers(member.build.as_context(), member)
		_offers_by_member[member.id] = offers
	# A member who is already out no longer drafts, and the vote only waits for
	# pickers: leaving them in the session would wait forever on a pick that
	# submit_pick refuses.
	for id in session.players.duplicate():
		if not _offers_by_member.has(id):
			session.remove_player(id)
	session.begin(_offers_by_member)
	_pick_time_left = pick_seconds
	clock.pause()
	pause_reason = "cards"
	_duck_music(6.0)
	# The guest cannot draw its own offers: they are host authority, so each
	# remote picker gets its own set with the host's 20 s deadline already running.
	_broadcast_offers()
	screen = CardScreenModel.new()
	var local_offers: Array[Dictionary] = []
	local_offers.assign(_offers_by_member.get(me.id if me != null else 1, []))
	screen.open(local_offers, build.as_context(), pick_seconds)
	screen.picked.connect(_on_local_card_picked)
	screen.timed_out.connect(_on_local_card_picked)
	if picker_ids().is_empty():
		# `session.begin({})` is already resolved: pause and unpause in the same
		# frame rather than leaving the run frozen on a vote nobody can finish.
		if is_inside_tree():
			get_tree().paused = true
		_resolve_party_pause()
		return
	if not is_inside_tree():
		return
	get_tree().paused = true
	# The world must stop for the pause, so this node stays INHERIT; a small
	# ALWAYS child carries the deadline instead.
	_start_pause_ticker()
	_bind_local_card_screen()

## The party deadline has to keep real time while the tree is paused, and Main
## must not process, so this child is the only clock the pause leaves running.
func _start_pause_ticker() -> void:
	_stop_pause_ticker()
	_pause_ticker = PAUSE_TICKER.new()
	add_child(_pause_ticker)
	_pause_ticker.ticked.connect(tick_pick_timer)

func _stop_pause_ticker() -> void:
	if is_instance_valid(_pause_ticker):
		# A queued free happens at the end of the frame; stop processing now so
		# the old ticker cannot tick alongside a new one opened this frame.
		_pause_ticker.set_process(false)
		_pause_ticker.queue_free()
	_pause_ticker = null

## One offers frame per remote picker. The local member already has its model;
## every other picker is a guest that cannot draw for itself. Control messages go
## reliably: a draft that is lost cannot be recovered from the next state.
func _broadcast_offers() -> void:
	if coop_host == null or coop_host.transport == null:
		return
	var me := _local_member()
	var local_id := me.id if me != null else 1
	for raw_id in _offers_by_member.keys():
		var id := int(raw_id)
		if id == local_id:
			continue
		var member := party.member(id) if party != null else null
		if member == null or member.build == null:
			continue
		var message := CoopProtocol.offers_message(
				id, _offers_by_member[raw_id], member.build.as_context(), clock.time)
		message["level"] = xp.level
		message["xp_fraction"] = xp_fraction()
		_send_to_member(id, message)

func _send_to_member(id: int, message: Dictionary) -> void:
	var peer_id := coop.peer_for_member(id) if coop != null else 0
	if coop == null or peer_id > 0:
		coop_host.transport.send(peer_id, CoopProtocol.encode(message))

## Shows the current pause's offers to the local player. The guest sees the
## same shell without the draft toolbox: its pick is the only action it owns.
func _bind_local_card_screen() -> void:
	if is_instance_valid(_card_view):
		_card_view.queue_free()
	_card_view = CARD_SCREEN_SCENE.instantiate()
	add_child(_card_view)
	_card_view.reroll_requested.connect(_on_reroll_requested)
	_card_view.banish_requested.connect(_on_banish_requested)
	_card_view.lock_requested.connect(_on_lock_requested)
	_card_view.finalise_requested.connect(_on_finalise_requested)
	_card_view.set_actions_visible(draft_actions_visible())
	_card_view.bind(screen)

## Opens the host's offer set on a guest. The card screen's pick is the only
## action; reroll/banish/lock stay hidden and the host's forced pick is the only
## close the guest can trust.
func _open_guest_offers(offers: Array, build_state: Dictionary, _tick: float) -> void:
	if _finished or not remote or offers.is_empty():
		return
	_close_guest_offers()
	screen = CardScreenModel.new()
	var typed: Array[Dictionary] = []
	typed.assign(offers)
	screen.open(typed, build_state, pick_seconds)
	screen.picked.connect(_on_guest_card_picked)
	# Deliberately no `timed_out` handler: the guest sends only a real press,
	# and the host's `forced` frame closes a screen whose owner stayed idle.
	clock.pause()
	pause_reason = "cards"
	_duck_music(6.0)
	if is_inside_tree():
		get_tree().paused = true
		_bind_local_card_screen()

## Tears down whatever the guest's quiet pause showed. Safe with nothing open,
## which is what lets every unpaused state frame call it unconditionally.
func _close_guest_offers() -> void:
	if screen == null and not is_instance_valid(_card_view):
		return
	if screen != null:
		screen.resolved = true
		if screen.picked.is_connected(_on_guest_card_picked):
			screen.picked.disconnect(_on_guest_card_picked)
	if is_instance_valid(_card_view):
		_card_view.hide()
		_card_view.queue_free()
	_card_view = null
	screen = null
	pause_reason = ""
	_stop_pause_ticker()
	clock.resume()
	if is_inside_tree():
		get_tree().paused = false
		process_mode = Node.PROCESS_MODE_INHERIT

## The guest pressed one of the host's offers. The pick goes up; the close waits
## for the host's forced frame or the first unpaused state, never for this node.
func _on_guest_card_picked(card: Dictionary) -> void:
	if _finished or guest == null or screen == null:
		return
	var index := screen.offers.find(card)
	if index >= 0:
		guest.send_pick(index, clock.time)

## The local player's card became a pick. A real session records it; a bare
## model (a test or a screen without a party) keeps the old single-player path.
func _on_local_card_picked(card: Dictionary) -> void:
	if _finished:
		return
	var member := _local_member()
	if member == null:
		_apply_and_resume(card)
		return
	var offers: Array = _offers_by_member.get(member.id, [])
	var index := offers.find(card)
	if index < 0 and screen != null:
		index = screen.offers.find(card)
	if index >= 0 and submit_pick(member.id, index):
		return
	# A picker whose card could not be recorded (already picked, or an out
	# member's empty screen) leaves the party pause to the other pickers. Only a
	# screen with no session at all keeps the old immediate single-player path:
	# once a vote exists, a refused pick must not apply a second card.
	if session == null:
		_apply_and_resume(card)

func pick_offers(id: int) -> Array:
	return _offers_by_member.get(id, [])

## Records one picker's choice. Refuses anything the picker could not have
## chosen, and resolves the party's pause only once every pick is in.
func submit_pick(id: int, index: int) -> bool:
	if _finished or party == null or session == null:
		return false
	var member := party.member(id)
	if member == null or member.state == PartyMember.State.OUT:
		return false
	var offers: Array = _offers_by_member.get(id, [])
	if index < 0 or index >= offers.size():
		return false
	if not session.submit(id, index):
		return false
	if session.resolved():
		_resolve_party_pause()
	return true

## Real time spent in the pause, so a hiccup frame does not buy a picker extra
## seconds. Once the session has resolved there is no deadline left to run.
func tick_pick_timer(delta: float) -> void:
	if _finished or session == null or session.resolved():
		return
	# Solo keeps the CardScreenModel's own 20 s AutoPick: a party-wide deadline
	# here would spend a random card (and possibly an irreversible imbue) on a
	# player who never saw a vote. Only co-op runs this clock.
	if not (remote or (party != null and party.members.size() > 1)):
		return
	_pick_time_left -= delta
	if _pick_time_left <= 0.0:
		_force_picks()

## Twenty seconds is up: the owner's rule is a random card, not the auto-pick
## heuristic. Every idle picker is recorded, and the host echoes the index to
## the guests so their screens close on the same card.
func _force_picks() -> void:
	if _finished or session == null:
		return
	var idle: Array[int] = []
	for id in session.players:
		if int(session.picks.get(id, -1)) == -1:
			idle.append(id)
	for id in idle:
		var offers: Array = _offers_by_member.get(id, [])
		if offers.is_empty():
			continue
		# The run's seeded rng, not the global one, so a seed reproduces the pick.
		var index := rng.randi_range(0, offers.size() - 1)
		if not submit_pick(id, index):
			continue
		if coop_host != null and coop_host.transport != null:
			# Reliable: a forced pick that never lands leaves a guest screen open
			# after the poll already resolved.
			_send_to_member(id, coop_host.forced_pick(id, index, clock.time))
		if session.resolved():
			break

## Everyone has picked: apply each pick to its own member, close the local
## screen, and either start the next draft or hand the clock back to the run.
func _resolve_party_pause() -> void:
	if _finished or session == null or not session.is_pending():
		return
	# Retire the ticker before anything else: the pause is over, so nothing may
	# keep spending real time on this vote.
	_stop_pause_ticker()
	pause_reason = ""
	_duck_music(0.0)
	var picks := session.take_picks()
	if coop != null and coop_host != null and coop_host.transport != null:
		coop_host.transport.send(0, CoopProtocol.encode({"kind": CoopProtocol.KIND_DRAFT_DONE, "tick": clock.time}))
	for key in picks.keys():
		var id := int(key)
		var index := int(picks[key])
		var offers: Array = _offers_by_member.get(id, [])
		if index < 0 or index >= offers.size():
			continue
		_apply_card_for(party.member(id), offers[index])
	# The local model may still be alive on a dropped screen and would emit a
	# second timed_out. Retire it first and cut the run's signal connections, then
	# drop the screen. Its model reference stays valid until the view is freed:
	# a screen's own `_process` can be inside `model.tick` right now.
	if screen != null:
		screen.resolved = true
		if screen.picked.is_connected(_on_local_card_picked):
			screen.picked.disconnect(_on_local_card_picked)
		if screen.timed_out.is_connected(_on_local_card_picked):
			screen.timed_out.disconnect(_on_local_card_picked)
	if is_instance_valid(_card_view):
		_card_view.hide()
		_card_view.queue_free()
	_card_view = null
	screen = null
	# An empty picker set has no vote to serve; leave queued drafts banked for
	# the next living body instead of opening a pause nobody can finish.
	if _pending_drafts > 0 and not picker_ids().is_empty():
		open_level_up()
		return
	clock.resume()
	if is_inside_tree():
		get_tree().paused = false
		process_mode = Node.PROCESS_MODE_INHERIT

## A picker left the run (defeat or disconnect). Its pending pick can never
## arrive, so drop it from the vote and finish the pause if nobody is left to
## wait on. Safe to call when nothing is pending.
func on_member_left(id: int) -> void:
	if session == null:
		return
	session.remove_player(id)
	if session.is_pending() and session.resolved():
		_resolve_party_pause()

## Applies one card to one member. A skipped card (a timeout with no offers)
## applies nothing, and an out member is no longer drafting at all.
func _apply_card_for(member: PartyMember, card: Dictionary) -> void:
	if member == null or member.is_out() or card.is_empty() or member.build == null:
		return
	_cue("card_pick", 0.05)
	member.build.apply(card)
	# The pick may have added or replaced a slot; a skipped card must not
	# resync, so this stays inside the applied branch.
	_sync_member(member)
	_sync_build_stats_for(member)
	# A remote member's bar and levels live on that player's machine; the host
	# owns this build, so the change has to travel once per card.
	_send_member_build(member)

func draft_actions_visible() -> bool:
	return not remote

func _draw_offers(context: Dictionary, member: PartyMember = null) -> Array[Dictionary]:
	# Every member draws from its own class: the host's `ability`/`ability_pool`
	# are host-flavoured, so a cleric guest would otherwise be offered wizard
	# cards it can never use. Player 1 is the host and keeps the alias pool.
	var kinds: Array = ability.definition.event_kinds
	var pool: Array = ability_pool
	var draw_class := class_id
	if member != null:
		draw_class = member.class_id
		if member.id != 1:
			pool = []
			for row in ClassKit.rows_for(member.class_id):
				if row is Dictionary and str(row.get("id", "")) != "":
					pool.append(str(row["id"]))
			if not member.abilities.is_empty():
				var first := member.abilities[0] as Ability
				if first != null and first.definition != null:
					kinds = first.definition.event_kinds
	# The deck owns the four-card rule and already excludes banished ids; the
	# draw is not retried, so a banish costs that card instead of a slot on every
	# later screen.
	if session == null or session.players.size() < 2:
		pool = pool.filter(func(id): return not bool(ClassKit.any_row(str(id)).get("coop_only", false)))
	return CardDeck.level_up(context, rng, kinds, pool, draw_class, draft.banished_ids())

func _reroll_offers() -> void:
	if screen == null:
		return
	var context := build.as_context()
	var offers := _draw_offers(context)
	# The pause validates the host's pick against this set, so a reroll has to
	# replace what the vote accepts, not just what the screen shows.
	_offers_by_member[1] = offers
	screen.open(offers, context, pick_seconds)
	# The displayed countdown and the deadline that forces a pick are two
	# separate clocks; a reroll restarts both or they silently disagree.
	_pick_time_left = pick_seconds
	if is_instance_valid(_card_view):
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
	_stop_pause_ticker()
	pause_reason = ""
	_duck_music(0.0)
	_apply_card_for(_local_member(), card)
	if screen != null:
		screen.resolved = true
	if is_instance_valid(_card_view):
		_card_view.hide()
		_card_view.queue_free()
	_card_view = null
	screen = null
	if _pending_drafts > 0:
		open_level_up()
	else:
		clock.resume()
		# A free-standing Main (tests) is not in a tree, so there is nothing to
		# unpause; the run loop itself is not paused either.
		if is_inside_tree():
			get_tree().paused = false
			process_mode = Node.PROCESS_MODE_INHERIT

## Applies the host's build stats. No-argument because every solo seam calls it
## that way; a guest goes through `_sync_build_stats_for`.
func _sync_build_stats() -> void:
	if party == null or party.members.is_empty():
		return
	_sync_build_stats_for(party.members[0])

## Applies one member's build stats to that member's body and live abilities.
## The character DPS uses the member's own class damage, so a cleric's kit does
## not borrow the wizard's number.
func _sync_build_stats_for(member: PartyMember) -> void:
	if member == null or member.wizard == null or member.build == null:
		return
	var body := member.wizard
	var stats_build := member.build
	body.armour = stats_build.stat_total("Armour") + bard_music.amount_for(member.id, "Armour")
	body.speed_multiplier = 1.0 + stats_build.stat_total("Move Speed") / 100.0
	body.set_max_health(member.base_health * (1.0 + stats_build.stat_total("Max HP") / 100.0))
	for slot in member.abilities:
		var who := slot as Ability
		if who == null:
			continue
		who.cast_speed_multiplier = 1.0 + (stats_build.stat_total("Cast Speed") + bard_music.amount_for(member.id, "Cast Speed")) / 100.0
		who.character_dps = DamageModel.char_dps(member.damage)
		who.damage_bonus = (stats_build.stat_total("Damage") + bard_music.amount_for(member.id, "Damage")) / 100.0
		who.crit_chance = BASE_CRIT_CHANCE + (stats_build.stat_total("Critical Chance") + bard_music.amount_for(member.id, "Critical Chance")) / 100.0
		who.crit_damage = (stats_build.stat_total("Critical Damage") + bard_music.amount_for(member.id, "Critical Damage")) / 100.0

## Fires a bolt from `origin` toward `target` on behalf of `caster`. The element
## is the host's imbue for this slice: the run has one card deck, so a guest's
## casts inherit the host's element until per-member imbues land.
func cast_at(origin: Vector3, target: Vector3, damage: float, caster: Wizard = null,
		crit := false, ability_id := "") -> void:
	if _finished:
		return
	var body := caster if caster != null else player
	if body == null:
		return
	var element := build.imbue
	var start := origin + Vector3.UP * BOLT_HEIGHT
	var aim := target + Vector3.UP * BOLT_HEIGHT
	if start.is_equal_approx(aim):
		aim += body.facing
	var projectile := _spawn_bolt(start, aim, damage, element, crit)
	var owner_id := _score_owner()
	for member in party.members:
		if member.wizard == body:
			owner_id = member.id
			if ability_id.is_empty() and not member.abilities.is_empty():
				ability_id = member.abilities[0].definition.id
			break
	projectile.hit.connect(_on_bolt_hit.bind(damage, element, crit, owner_id, ability_id))

func _on_bolt_hit(victim: Enemy, impact: Vector3, damage: float, element: String,
		crit := false, owner_id := 0, ability_id := "") -> void:
	if _finished:
		return
	var origin := victim.global_position
	_spawn_impact(impact, element)
	var result := CombatWiring.resolve_hit(victim, damage, element, "hit", crit, _report_dealt, _report_arc, _report_burst,
			_score_damage_dealt.bind(owner_id if owner_id > 0 else _score_owner(), ability_id))
	for position: Vector3 in result.get("chain_targets", []):
		position += Vector3.UP * BOLT_HEIGHT
		_spawn_bolt(origin + Vector3.UP * BOLT_HEIGHT, position, 0.0, element)
		_spawn_impact(position, element)

func _spawn_bolt(origin: Vector3, target: Vector3, damage: float, element: String,
		crit := false) -> Projectile:
	var projectile: Projectile = PROJECTILE_SCENE.instantiate()
	add_child(projectile)
	projectile.launch(origin, target, damage)
	# With no imbue the bolt still belongs to somebody: the caster's own tint,
	# not the shared cyan every class used to get.
	projectile.tint(element, SpellRecipes.CLASS_TINTS.get(class_id, Projectile.DEFAULT_COLOR))
	return projectile

func _spawn_impact(at: Vector3, element: String) -> void:
	var impact := BoltImpact.new()
	add_child(impact)
	impact.global_position = at
	impact.tint(Projectile.color_for(element))
