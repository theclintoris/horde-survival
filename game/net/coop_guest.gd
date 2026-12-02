extends RefCounted
class_name CoopGuest

## The guest half of a co-op run. It owns no simulation: every position, every
## health bar and every enemy it shows arrived in a host state message. Its job
## is to turn those rows into bodies, keep the local hero responsive, and let
## every other body catch up to the newest row instead of teleporting.

## A body further than this from the host's position in one state is snapped:
## small differences are interpolated, a real disagreement is corrected.
const CORRECTION_DISTANCE := 0.75
## How hard a replicated body chases the newest position each second. The clamp
## covers a hitch frame; at twenty hertz this reads as motion, not a teleport.
const POSE_RATE := 10.0
## A body that vanished from the state stays hidden this long, so one dropped
## datagram does not pop it out of the world, and is then freed.
const MISSING_SECONDS := 2.0

var transport: Transport = null
var local_id := 0
var main: Main = null
## Enemy bodies by the host's enemy wire id.
var actors: Dictionary = {}
var gems: Array = []
var last_state: Dictionary = {}
## Interpolation state per replicated body. Enemies are keyed `e<wire id>` and
## remote players `p<player id>` because the host numbers those two id spaces
## independently; one shared key would let a player pose overwrite an enemy.
var posers: Dictionary = {}
## Runes and the boss row are stored for the HUD; the guest does not resolve
## them. A boss is ignored until the HUD line learns to draw one.
var runes: Array = []
var boss: Dictionary = {}
var paused := false

var _missing_at: Dictionary = {}
## Seconds of `interpolate` time each hidden enemy has already spent missing.
## The wall clock alone cannot be advanced by a test, and the frame clock is the
## one that actually runs while the guest is waiting for the next state.
var _missing_for: Dictionary = {}
var _remote_bodies: Dictionary = {}
var _actor_root: Node3D = null
## The guest's own input sequence, so the host can tell a late datagram from a
## fresh one even though the slice does not yet reorder them.
var _seq := 0
## The highest cast seq this guest has drawn. Host casts only ever grow, so a
## repeated or late datagram draws nothing. -1 means the run has drawn none.
var last_cast_seq := -1

func attach(main_node: Main, t: Transport) -> void:
	main = main_node
	transport = t
	if main != null:
		# `Main` drives the guest through this field: the remote tick calls
		# `interpolate` and mirrors the snapshot clock only when it is set.
		main.guest = self
	if t != null and not t.received.is_connected(_on_received):
		# `received` carries the sender as well as the bytes; the transport's
		# signal arity is fixed, so the guest adapts to it instead of asking it
		# to drop the peer id. `on_bytes` stays the public byte entry point.
		t.received.connect(_on_received)
	if main != null and main.coop == null:
		if t == null or t.local_id > 0:
			assign_member_id(CoopSession.GUEST_MEMBER_ID)

## Lobby sessions use the host's reliable seat assignment. A bare reducer
## without a lobby retains the original two-seat defaults for local fixtures.
func assign_member_id(member_id: int) -> void:
	local_id = member_id
	if main != null and main.party != null and not main.party.members.is_empty():
		main.party.members[0].id = member_id
		ensure_host_member()

func _adopt_transport_id() -> void:
	if local_id == 0 and main != null and main.coop == null and transport != null and transport.local_id > 0:
		assign_member_id(CoopSession.GUEST_MEMBER_ID)

## The host slot is seeded until the first snapshot supplies its actual class.
func ensure_host_member() -> void:
	if main == null or main.party == null or main.party.members.is_empty():
		return
	if main.party.member(CoopSession.HOST_MEMBER_ID) != null:
		return
	var host_class := main.party.members[0].class_id
	if main.coop != null and main.coop.local_class != "":
		host_class = main.coop.local_class
	var member := main.make_member(CoopSession.HOST_MEMBER_ID, host_class)
	if member == null:
		return
	# The slot is not a body: a guessed class would draw the wrong hero on the
	# other player for the first frames, and a real body would need freeing when
	# the first row disagrees. The first state row owns that body instead.
	if member.wizard != null:
		member.wizard.free()
		member.wizard = null
	main.party.add(member)

func _on_received(peer_id: int, bytes: PackedByteArray) -> void:
	# Before the transport links there is no mapping to trust: row 1 (the host)
	# must not be attached to this guest's only body.
	if peer_id != 1 or (transport != null and transport.local_id <= 0):
		return
	_adopt_transport_id()
	if main != null and main.coop != null and local_id == 0:
		return
	on_bytes(bytes)

func on_bytes(bytes: PackedByteArray) -> void:
	var decoded := CoopProtocol.decode(bytes)
	if not bool(decoded.get("ok", false)):
		return
	var state: Dictionary = decoded.get("state", {})
	if CoopProtocol.kind_of(state) != CoopProtocol.KIND_STATE:
		return
	apply(state)

func apply(state: Dictionary) -> void:
	if main == null:
		last_state = state
		return
	if main.party == null or (main.coop != null and local_id == 0):
		return
	var arena: Variant = state.get("arena", ArenaCatalog.Map.MEADOW)
	if arena is int and ArenaCatalog.valid(arena):
		if not main.allow_guest_arena(arena):
			return
		if arena != main.map_id:
			main.set_arena(arena)
	last_state = state
	# Every container is wire data: a malformed one must cost its own section,
	# never the rest of the state or the frame.
	var player_rows: Variant = state.get("players", [])
	if player_rows is Array:
		_apply_players(player_rows)
	var boss_row: Variant = state.get("boss", {})
	boss = boss_row if boss_row is Dictionary else {}
	var enemy_rows: Variant = state.get("enemies", [])
	if enemy_rows is Array:
		_apply_enemies(enemy_rows)
	var gem_rows: Variant = state.get("gems", [])
	if gem_rows is Array:
		_apply_gems(gem_rows)
	var rune_rows: Variant = state.get("runes", [])
	runes = rune_rows if rune_rows is Array else []
	var event_rows: Variant = state.get("events", [])
	if event_rows is Array:
		_show_combat_events(event_rows)
	var paused_row: Variant = state.get("paused", false)
	if paused_row is bool:
		paused = paused_row
	_expire_missing()

func _show_combat_events(rows: Array) -> void:
	for index in mini(rows.size(), DamageNumbers.DOT_LIMIT + Boulder.MAX_SHOT_EVENTS):
		var row: Variant = rows[index]
		if not row is Array or row.is_empty():
			continue
		if row[0] == "enemy_shot":
			_show_enemy_shot(row)
			continue
		if row.size() != 5 or row[0] != "dot":
			continue
		if not (_is_number(row[1]) and _is_number(row[2]) and _is_number(row[3])):
			continue
		var at := Vector3(float(row[1]), 0.0, float(row[2]))
		if at.is_finite() and row[4] is String:
			main._show_status_damage(_near_local(at), float(row[3]), row[4])

func _show_enemy_shot(row: Array) -> void:
	if row.size() != 4 or not row[1] is Vector3 or not row[2] is Vector3 or not row[3] is String:
		return
	var from: Vector3 = row[1]
	var to: Vector3 = row[2]
	var style: String = row[3]
	if not from.is_finite() or not to.is_finite() or from.distance_squared_to(to) > 400.0:
		return
	if style != "rock" and not Boulder.SPECIAL.has(style):
		return
	var shot := Boulder.new()
	shot.style = style
	shot.cosmetic = true
	shot.arena_span = main.arena_span
	main.add_child(shot)
	var origin := _near_local(from)
	if not shot.launch(origin, origin + to - from, 0.0):
		shot.free()

## The local body is corrected against the host; every other body takes the row
## as an interpolation target. A body created by this state is placed at once so
## the first frame after a join is already in the right room.
func _apply_players(rows: Array) -> void:
	for row in rows:
		if not row is Array or row.size() < 13:
			continue
		# Parse every field the row is used for before touching the party: a
		# half-built member from a malformed row would be worse than no row.
		if (
			not _is_number(row[0])
			or not _is_number(row[2])
			or not _is_number(row[3])
			or not _is_number(row[4])
			or not _is_number(row[5])
			or not _is_number(row[6])
			or not _is_number(row[9])
			or not _is_number(row[10])
			or not _is_number(row[11])
		):
			continue
		var id := int(row[0])
		if id <= 0:
			continue
		# Before the transport links, a row for the provisional local member
		# cannot be attributed to this body: skip it rather than drag the guest's
		# own body to a position that was meant for someone else.
		if local_id == 0 and not main.party.members.is_empty() and id == main.party.members[0].id:
			continue
		var member: PartyMember = main.party.member(id)
		# The host's slot is seeded before its class is known, and a host that
		# changes class reports it in the row. Rebuild a replicated slot whose
		# body is missing or whose class no longer matches.
		if member != null and id != _my_id() and (member.wizard == null or member.class_id != str(row[1])):
			_drop_member(member)
			member = null
		var fresh := member == null
		if fresh:
			member = main.make_member(id, str(row[1]))
			if member == null:
				continue
			main.party.add(member)
		var body := member.wizard
		if body == null:
			continue
		if body.get_parent() == null:
			main.add_child(body)
		var at := _near_local(Vector3(float(row[2]), 0.0, float(row[3])))
		if id == _my_id():
			_set_place(body, correction_for(id, _place(body), at))
			_sync_xp(row[7], row[8])
		else:
			_remote_bodies[id] = body
			if fresh:
				_set_place(body, at)
			_remember_pose("p%d" % id, body, at)
		body.max_health = float(row[5])
		body.health = float(row[4])
		body.shield = float(row[6])
		member.state = clampi(int(row[9]), PartyMember.State.ALIVE, PartyMember.State.OUT)
		member.deaths = int(row[10])
		member.revive_progress = float(row[11])
		body.visible = member.state == PartyMember.State.ALIVE
		if body.rig != null:
			body.rig.set_debuff_mask(row[13] if row.size() > 13 and row[13] is int else 0)

func _sync_xp(level: Variant, fraction: Variant) -> void:
	if main == null or main.xp == null or not _is_number(level) or not _is_number(fraction):
		return
	var received := int(clampf(float(level), 1.0, 10000.0))
	if received < main.xp.level:
		return
	main.xp.level = received
	main.xp.experience = clampf(float(fraction), 0.0, 1.0) * main.xp.next_threshold()

## Removes a replicated slot before its rebuilt replacement is added. The body is
## freed here, not left to the party: a rebuilt member must never keep two bodies.
func _drop_member(member: PartyMember) -> void:
	if member == null:
		return
	_remote_bodies.erase(member.id)
	var body := member.wizard
	if body != null:
		if body.get_parent() == null:
			body.free()
		else:
			body.queue_free()
	main.party.members.erase(member)

## Enemy bodies are presentation only: no collision, no AI, no spawner. A body
## missing from the newest state is hidden and kept for two seconds so a single
## lost datagram does not make the horde flicker.
func _apply_enemies(rows: Array) -> void:
	var seen: Dictionary = {}
	for row in rows:
		if not row is Array or row.size() < 7:
			continue
		if (
			not _is_number(row[0])
			or not _is_number(row[1])
			or not _is_number(row[2])
			or not _is_number(row[3])
			or not _is_number(row[4])
			or not (row[5] is bool)
			or not _is_number(row[6])
		):
			continue
		var id := int(row[0])
		if id <= 0:
			continue
		seen[id] = true
		_missing_at.erase(id)
		_missing_for.erase(id)
		var at := _near_local(Vector3(float(row[2]), 0.0, float(row[3])))
		var body: Node3D = _live_body(actors.get(id))
		if body == null:
			actors.erase(id)
			body = _make_actor(id, row)
			if body == null:
				continue
			actors[id] = body
			_set_place(body, at)
		_remember_pose("e%d" % id, body, at)
		body.visible = true
		var enemy := body as Enemy
		if enemy != null:
			enemy.health = enemy.max_health * clampf(float(row[4]), 0.0, 1.0)
			enemy.remote_attack = -1.0
			enemy.remote_warning = PackedFloat32Array()
			if enemy is HollowKing:
				var attack: Variant = boss.get("attack", "")
				enemy.remote_attack_id = attack if attack is String and HollowKing.ATTACKS.has(attack) else ""
			if row.size() > 9 and row[8] is int and row[9] is int:
				enemy.remote_attack = clampf(float(row[8]) / 100.0, 0.0, 1.0)
				var angle := float(clampi(row[9], -128, 128)) * TAU / 256.0
				enemy.remote_heading = Vector3(sin(angle), 0.0, cos(angle))
				if row.size() > 10:
					enemy.remote_warning = EnemyFootprint.from_wire(row[10])
			if enemy.rig != null:
				enemy.rig.set_debuff_mask(row[7] if row.size() > 7 and row[7] is int else 0)
	for id in actors.keys():
		if seen.has(int(id)):
			continue
		var body: Node3D = _live_body(actors[id])
		if body == null:
			actors.erase(id)
			continue
		body.visible = false
		if not _missing_at.has(int(id)):
			_missing_at[int(id)] = Time.get_ticks_msec()
			_missing_for[int(id)] = 0.0

func king_body() -> HollowKing:
	if boss.get("encounter", "") != HollowKing.ENCOUNTER:
		return null
	return _live_body(actors.get(boss.get("id"))) as HollowKing

func _make_actor(id: int, row: Array) -> Enemy:
	var king: bool = boss.get("encounter", "") == HollowKing.ENCOUNTER and boss.get("id") == id
	var scene := Main.HOLLOW_KING_SCENE if king else Main.ENEMY_SCENE
	var body := scene.instantiate() as Enemy
	if body == null:
		return null
	body.name = "Enemy%d" % id
	body.configure(int(row[1]))
	body.map_id = main.map_id
	body.set_physics_process(false)
	body.collision_layer = 0
	body.collision_mask = 0
	if bool(row[5]):
		var index := clampi(int(row[6]), 0, Spawner.ELEMENTS.size() - 1)
		body.make_elite(Spawner.ELEMENTS[index])
	else:
		body.max_health = body.base_health
		body.health = body.max_health
	_actor_root_node().add_child(body)
	return body

func _actor_root_node() -> Node3D:
	if is_instance_valid(_actor_root):
		return _actor_root
	_actor_root = Node3D.new()
	_actor_root.name = "GuestActors"
	main.add_child(_actor_root)
	return _actor_root

func _apply_gems(rows: Array) -> void:
	if main.gem_view == null:
		return
	gems.clear()
	for row in rows:
		if not row is Array or row.size() < 3:
			continue
		if not _is_number(row[0]) or not _is_number(row[1]) or not _is_number(row[2]):
			continue
		gems.append({
			"position": _near_local(Vector3(float(row[0]), 0.0, float(row[1]))),
			"value": float(row[2]),
		})
	main.gem_view.sync(gems)

## One frame of catch-up for every visible replicated body. The weight is the
## exponential approach the latency budget wants: at twenty hertz a body crosses
## roughly a third of its remaining gap per state, so 100 ms reads as motion. The
## step that placement takes is also what poses the body, so a host body walks,
## turns and plays out a replay on the guest's own frames.
func interpolate(delta: float) -> void:
	# A paused run holds the replicated bodies too: the host owns the pause, and a
	# guest watching a card must not see a host halo or performance spend itself on
	# frames where the local bodies and the spell effects are frozen.
	if paused or (main != null and main.clock != null and main.clock.paused):
		delta = 0.0
	if delta > 0.0:
		for id in _missing_for.keys():
			_missing_for[id] = float(_missing_for[id]) + delta
	var weight := clampf(delta * POSE_RATE, 0.0, 1.0)
	if weight > 0.0:
		for key in posers.keys():
			var body := _posed_body(str(key))
			if body == null or not body.visible:
				continue
			var pose: Dictionary = posers[key]
			var to: Vector3 = pose.get("to", _place(body))
			pose["at"] = float(pose.get("at", 0.0)) + delta
			var before := _place(body)
			_set_place(body, before.lerp(to, weight))
			var after := _place(body)
			# The step the place just took is the only motion this machine knows
			# about a replicated body, so it is what the body's own pose runs on:
			# a host body turns as it walks and plays out a replayed cast here.
			var moved := after.distance_to(before)
			var speed := moved / delta if delta > 0.0 else 0.0
			var heading := Vector3.ZERO
			if moved > 0.001:
				var flat := Vector3(after.x - before.x, 0.0, after.z - before.z)
				if not flat.is_zero_approx():
					heading = flat.normalized()
			if body is Wizard:
				(body as Wizard).tick_remote(delta, speed, heading)
			elif body is Enemy:
				(body as Enemy).tick_remote_pose(delta, speed, heading)
	# The frame clock is what expires a hidden enemy, so a body disappears even
	# when no new state arrives to run the check.
	_expire_missing()

## True while the guest's own body may be driven locally: the local body is
## alive and the host has not paused the run. A guest whose body is downed or
## out still watches the host's camera but cannot steer.
func local_move_allowed() -> bool:
	if main == null or main.party == null or main.party.members.is_empty():
		return false
	if paused or (main.clock != null and main.clock.paused):
		return false
	var mine := main._local_member()
	return mine != null and mine.is_alive()

## Sends the guest's steering intent. The host clamps it again; the client-side
## limit only keeps an obviously bad vector off the wire.
func send_input(move: Vector2, tick: float) -> void:
	if transport == null or (main != null and main.coop != null and local_id == 0):
		return
	_seq += 1
	var clamped := move.limit_length(1.0)
	transport.send_unreliable(0, CoopProtocol.encode(CoopProtocol.input_message(clamped, tick, _seq)))

## Sends the guest's card choice. The host accepts it only for the member this
## peer owns and only while that member's own offers are pending.
func send_pick(index: int, tick := 0.0) -> void:
	if transport == null:
		return
	var id := _my_id()
	if id <= 0:
		return
	transport.send(0, CoopProtocol.encode(CoopProtocol.pick_message(id, index, tick)))

## Opens the host's offers in a pick-only card screen. Returns false for a
## message that is not for this guest or is malformed, so `Main` can ignore it
## without changing the run.
func on_offers(main_node: Main, message: Dictionary) -> bool:
	if main_node == null or CoopProtocol.kind_of(message) != CoopProtocol.KIND_OFFERS:
		return false
	_adopt_transport_id()
	var picker: Variant = message.get("picker")
	var offers_row: Variant = message.get("offers")
	if not CoopProtocol.is_number(picker) or not (offers_row is Array):
		return false
	if int(picker) != _my_id():
		return false
	var offers: Array = []
	for offer in offers_row:
		if offer is Dictionary:
			offers.append(offer)
	if offers.is_empty():
		return false
	var build_row: Variant = message.get("build", {})
	var build: Dictionary = build_row if build_row is Dictionary else {}
	var tick_row: Variant = message.get("tick", 0.0)
	var tick := float(tick_row) if CoopProtocol.is_number(tick_row) else 0.0
	_sync_xp(message.get("level"), message.get("xp_fraction"))
	main_node._open_guest_offers(offers, build, tick)
	return true

## The host forced this pick (its own twenty second deadline). The guest does
## not apply the card itself: the host's state carries the result. This only
## closes the pause the guest is looking at, so the run can resume.
func on_forced(main_node: Main, message: Dictionary) -> bool:
	if main_node == null or CoopProtocol.kind_of(message) != CoopProtocol.KIND_FORCED:
		return false
	var player: Variant = message.get("player")
	var index: Variant = message.get("index")
	if not CoopProtocol.is_number(player) or not CoopProtocol.is_number(index):
		return false
	if int(player) != _my_id():
		return false
	main_node._close_guest_offers()
	return true

## The host's copy of this guest's build: same rows, same derived levels. This
## is display-only; the host still owns every cast this body makes, so the
## mirror never feeds damage or cooldowns back into the simulation.
func on_build(main_node: Main, message: Dictionary) -> bool:
	if main_node == null or CoopProtocol.kind_of(message) != CoopProtocol.KIND_BUILD:
		return false
	var player: Variant = message.get("player")
	if not CoopProtocol.is_number(player) or int(player) != _my_id():
		return false
	var rows: Variant = message.get("abilities")
	if not (rows is Array) or (rows as Array).is_empty():
		return false
	return main_node._load_member_build(int(player), rows as Array)

## Forgets the last drawn cast seq. `start_run` calls this so a reused Main does
## not drop a new run's first casts because they number lower than the old run's.
func reset_casts() -> void:
	last_cast_seq = -1

## Draws one host cast on this machine. `CoopProtocol.cast_row` is the only
## validation seam: it names the seq, the member, the ability and the numbers,
## and anything it refuses never reaches the run. The replay is visual only, so
## the caller is `Main._replay_cast` and nothing else.
func on_cast(main_node: Main, message: Dictionary) -> void:
	if main_node == null or main_node.party == null:
		return
	var row := CoopProtocol.cast_row(message)
	if row.is_empty():
		return
	var seq := int(row["seq"])
	# A host's cast seq only grows within a run, so the same or an older seq is
	# a duplicate the guest has already drawn.
	if seq <= last_cast_seq:
		return
	var member: PartyMember = main_node.party.member(int(row["member"]))
	if member == null:
		return
	var origin: Vector3 = row["origin"]
	var aim: Vector3 = row["aim"]
	var target: Vector3 = row["target"]
	var local_origin := _near_local(origin)
	if not main_node._replay_cast(member, str(row["ability"]), local_origin, aim, target + local_origin - origin,
			float(row["radius"]), float(row["reach"]), float(row["duration"]),
			float(row["delay"]), str(row["element"])):
		# A row this machine could not draw has not spent its seq: when the body
		# or the recipe arrives, the same seq still replays.
		return
	last_cast_seq = seq

func _my_id() -> int:
	if local_id > 0:
		return local_id
	if main != null and main.party != null and not main.party.members.is_empty():
		return main.party.members[0].id
	return 0

func correction_for(_id: int, local_position: Vector3, host_position: Vector3) -> Vector3:
	var flat := Vector2(host_position.x - local_position.x, host_position.z - local_position.z)
	return host_position if flat.length() > CORRECTION_DISTANCE else local_position

func _posed_body(key: String) -> Node3D:
	var id := int(key.substr(1))
	if key.begins_with("e"):
		return _live_body(actors.get(id))
	if key.begins_with("p"):
		return _live_body(_remote_bodies.get(id))
	return null

## A dictionary lookup can return an object the rest of the game already freed.
## Relying on the typed assignment to reject it raises instead of returning
## null, so every wire-id lookup goes through this guard.
func _live_body(value: Variant) -> Node3D:
	if typeof(value) != TYPE_OBJECT or not is_instance_valid(value):
		return null
	return value if value is Node3D else null

func _is_number(value: Variant) -> bool:
	# NaN and infinity survive var_to_bytes; a non-finite position or health must
	# not reach a body.
	return CoopProtocol.is_number(value)

func _near_local(at: Vector3) -> Vector3:
	if main == null or main.player == null:
		return at
	return Torus.near(at, main.player.position, main.arena_span)

func rebase(shift: Vector3) -> void:
	for node in actors.values():
		if is_instance_valid(node):
			(node as Enemy).rebase(shift)
	for pose: Dictionary in posers.values():
		pose["from"] += shift
		pose["to"] += shift
	for gem: Dictionary in gems:
		gem["position"] += shift

func _remember_pose(key: String, body: Node3D, at: Vector3) -> void:
	posers[key] = {"from": _place(body), "to": at, "at": 0.0}

func _place(body: Node3D) -> Vector3:
	return body.global_position if body.is_inside_tree() else body.position

func _set_place(body: Node3D, at: Vector3) -> void:
	if body.is_inside_tree():
		body.global_position = at
	else:
		body.position = at

func _expire_missing() -> void:
	var now := float(Time.get_ticks_msec())
	for id in _missing_at.keys():
		var by_wall := now - float(_missing_at[id]) >= MISSING_SECONDS * 1000.0
		var by_frame := float(_missing_for.get(id, 0.0)) >= MISSING_SECONDS
		if not by_wall and not by_frame:
			continue
		var body: Node3D = _live_body(actors.get(id))
		if body != null:
			body.queue_free()
		actors.erase(id)
		posers.erase("e%d" % int(id))
		_missing_at.erase(id)
		_missing_for.erase(id)
