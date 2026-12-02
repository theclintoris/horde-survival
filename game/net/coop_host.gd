class_name CoopHost
extends RefCounted

## Streams the host's run state to the guests at a fixed rate. It decides what a
## state says and when it goes out; the wire shape is CoopProtocol's and the
## delivery is the transport's, so this class never touches the peer itself.

var transport: Transport
var send_hz := 20.0
var max_bytes := Snapshot.MAX_STATE_BYTES

var _accum := 0.0
var _next_id := 0
## Instance id -> wire id. Ids only ever grow, so a dead enemy's id is never
## reused by the next one that spawns.
var _ids: Dictionary = {}
## Per member: the last accepted input seq, and the run-clock window that caps
## how many accepted steps one second may carry. A guest that sends faster than
## `send_hz` buys no extra distance; an out-of-order datagram buys nothing.
var _input_seq: Dictionary = {}
var _input_window: Dictionary = {}


func attach(t: Transport) -> void:
	transport = t

## Sends at most one state per `1 / send_hz` seconds and returns how many bytes
## went out. An oversize frame is dropped whole, never truncated.
func tick(main: Main, delta: float) -> int:
	if transport == null:
		return 0
	_accum += delta
	var interval := 1.0 / send_hz
	var sent := 0
	while _accum >= interval:
		_accum -= interval
		var frame := _collect_state(main)
		if main.coop == null:
			sent += _send_frame(main, frame, _party_center(main), 0)
			continue
		for member in main.party.members:
			var peer_id := main.coop.peer_for_member(member.id)
			if peer_id > 0 and is_instance_valid(member.wizard):
				sent += _send_frame(main, frame, member.wizard.position, peer_id)
	return sent

func _send_frame(main: Main, frame: Dictionary, focus: Vector3, peer_id: int) -> int:
	var bytes := CoopProtocol.encode(_fit_state(main, frame, focus))
	if bytes.size() > max_bytes:
		return 0
	transport.send_unreliable(peer_id, bytes)
	return bytes.size()

func state_for(main: Main) -> Dictionary:
	return _fit_state(main, _collect_state(main), _party_center(main))

## Collect shared data once. Each guest's packed snapshot favors enemies and
## gems near that guest, including when teammates are spread around the arena.
func _collect_state(main: Main) -> Dictionary:
	var players: Array = []
	var host: PartyMember = main.party.members[0] if not main.party.members.is_empty() else null
	for member in main.party.members:
		players.append(_player_row(main, member, member == host))
	var enemies: Array = []
	for node in main.spawner.get_children():
		var enemy: Enemy = node as Enemy
		if enemy == null or enemy.health <= 0.0:
			continue
		enemies.append(CoopProtocol.enemy_row(
				wire_id(enemy.get_instance_id()),
				enemy.archetype,
				enemy.position,
				_fraction(enemy.health, enemy.max_health),
				enemy.is_elite,
				Spawner.ELEMENTS.find(enemy.element)))
		enemies.back().append(IconSet.debuff_mask(enemy.statuses))
		var attack := enemy.attack_pose()
		if attack >= 0.0:
			var head := enemy.pose_heading()
			enemies.back().append(roundi(clampf(attack, 0.0, 1.0) * 100.0))
			enemies.back().append(roundi(atan2(head.x, head.z) / TAU * 256.0))
			var warning := enemy.attack_warning()
			if not warning.is_empty():
				enemies.back().append(warning)
	var runes: Array = []
	for rune in main.runes:
		if not is_instance_valid(rune):
			continue
		runes.append([rune.position.x, rune.position.z, rune.radius, rune.time_left])
	var boss: Dictionary = {}
	if is_instance_valid(main._boss) and main._boss is Enemy:
		var boss_enemy := main._boss as Enemy
		boss = {
			"id": wire_id(boss_enemy.get_instance_id()),
			"health_fraction": _fraction(boss_enemy.health, boss_enemy.max_health),
		}
		if boss_enemy is HollowKing:
			boss["encounter"] = HollowKing.ENCOUNTER
			boss["phase"] = boss_enemy.fight_phase()
			boss["attack"] = boss_enemy.current_attack
	var events: Array = main.take_net_events()
	var gems: Array = main.gems.snapshot()
	return _state_message(main, players, enemies, gems, runes, boss, events)

func _fit_state(main: Main, frame: Dictionary, focus: Vector3) -> Dictionary:
	if CoopProtocol.encode(frame).size() <= max_bytes:
		return frame
	var message := frame.duplicate()
	var enemies: Array = frame["enemies"].duplicate()
	var gems: Array = frame["gems"].duplicate()
	var boss_id := int(frame["boss"].get("id", 0))
	enemies.sort_custom(func(a: Array, b: Array) -> bool:
		if (int(a[0]) == boss_id) != (int(b[0]) == boss_id):
			return int(a[0]) == boss_id
		return _distance_squared(a, 2, focus, main.arena_span) < _distance_squared(b, 2, focus, main.arena_span))
	gems.sort_custom(func(a: Array, b: Array) -> bool:
		return _distance_squared(a, 0, focus, main.arena_span) < _distance_squared(b, 0, focus, main.arena_span))
	message["enemies"] = []
	message["gems"] = []
	var events: Array = frame["events"]
	var runes: Array = frame["runes"]
	# Preserve the core party rows even during a burst of projectile events.
	# Leave room for the nearest threats and collectable gems first.
	message["events"] = []
	message["runes"] = []
	_fit_rows(message, "enemies", enemies, 5)
	_fit_rows(message, "gems", gems, 4)
	_fit_rows(message, "enemies", enemies, 12)
	_fit_rows(message, "events", events, events.size())
	_fit_rows(message, "enemies", enemies, enemies.size())
	_fit_rows(message, "gems", gems, gems.size())
	_fit_rows(message, "runes", runes, runes.size())
	return message

func _fit_rows(message: Dictionary, key: String, rows: Array, limit: int) -> void:
	var low: int = message[key].size()
	var high := mini(limit, rows.size())
	while low < high:
		var n := (low + high + 1) >> 1
		message[key] = rows.slice(0, n)
		if CoopProtocol.encode(message).size() <= max_bytes:
			low = n
		else:
			high = n - 1
	message[key] = rows.slice(0, low)

static func _distance_squared(row: Array, start: int, focus: Vector3, span: float) -> float:
	var offset := Vector3(float(row[start]), 0.0, float(row[start + 1])) - focus
	return Torus.wrap_point(offset, span).length_squared()

func _state_message(main: Main, players: Array, enemies: Array, gems: Array, runes: Array,
		boss: Dictionary, events: Array) -> Dictionary:
	var state := CoopProtocol.state_message(
			main.clock.time,
			players,
			enemies,
			gems,
			runes,
			boss,
			events,
			main.clock.paused,
			main.pause_reason)
	state["arena"] = main.map_id
	if main.map_id != ArenaCatalog.Map.MEADOW:
		state["map_time"] = main.map_time
	return state

func _party_center(main: Main) -> Vector3:
	var total := Vector3.ZERO
	var count := 0
	for member in main.party.members:
		if is_instance_valid(member.wizard):
			total += member.wizard.position
			count += 1
	return total / float(count) if count > 0 else Vector3.ZERO

## Handles one inbound message from one peer. The host stays authoritative: the
## peer only names an intent, and this class decides whether the member it maps
## to may act. Every field is type-checked before it becomes a position or a
## pick, and an unknown kind is ignored rather than answered.
func on_message(main: Main, from_peer: int, message: Dictionary) -> bool:
	if main == null or main.clock == null or message.is_empty():
		return false
	if main._finished:
		return false
	match CoopProtocol.kind_of(message):
		CoopProtocol.KIND_INPUT:
			return _apply_input(main, from_peer, message)
		CoopProtocol.KIND_PICK:
			return _apply_pick(main, from_peer, message)
	return false

func _apply_input(main: Main, from_peer: int, message: Dictionary) -> bool:
	if main.clock.paused:
		return false
	var x: Variant = message.get("x")
	var z: Variant = message.get("z")
	if not CoopProtocol.is_number(x) or not CoopProtocol.is_number(z):
		return false
	var seq_row: Variant = message.get("seq")
	if not CoopProtocol.is_number(seq_row):
		return false
	var member := _member_for(main, from_peer)
	if member == null or not member.is_alive() or not is_instance_valid(member.wizard):
		return false
	# The step is fixed, so only the accepted steps move the body: a peer that
	# floods datagrams cannot outrun `send_hz`, and a late datagram with an old
	# seq cannot apply twice.
	if not _accept_step(main, member.id, int(seq_row)):
		return false
	var step := 1.0 / send_hz if send_hz > 0.0 else 0.05
	# Clamp before the float32 conversion: a finite double like 1e308 becomes
	# infinity in a Vector2, and `limit_length` on that writes NaN into the body.
	var dx := clampf(float(x), -1.0, 1.0)
	var dz := clampf(float(z), -1.0, 1.0)
	var move := Vector2(dx, dz).limit_length(1.0)
	if not move.is_finite():
		return false
	main.move_hero(member.wizard, move, step)
	return true

## Drops a member's input history so a reconnected peer can steer again.
func reset_input(member_id: int) -> void:
	_input_seq.erase(member_id)
	_input_window.erase(member_id)

## Accepts at most `send_hz` steps in any one second of run clock, and only a
## strictly newer seq than the last one accepted. A refused step is not recorded,
## so the excess never blocks a later legitimate packet.
func _accept_step(main: Main, member_id: int, seq: int) -> bool:
	if seq <= int(_input_seq.get(member_id, 0)):
		return false
	var now := main.clock.time
	var window: Dictionary = _input_window.get(member_id, {})
	var start := float(window.get("start", now))
	var count := int(window.get("count", 0))
	if now < start or now - start >= 1.0:
		start = now
		count = 0
	var limit := int(ceil(maxf(send_hz, 1.0)))
	if count >= limit:
		return false
	_input_seq[member_id] = seq
	_input_window[member_id] = {"start": start, "count": count + 1}
	return true

func _apply_pick(main: Main, from_peer: int, message: Dictionary) -> bool:
	var claimed: Variant = message.get("player")
	var index: Variant = message.get("index")
	if not CoopProtocol.is_number(claimed) or not CoopProtocol.is_number(index):
		return false
	var member := _member_for(main, from_peer)
	if member == null:
		return false
	# The peer -> member mapping is the authority, not the id the guest writes:
	# an ENet unique id is not a party member id, and the host only ever submits
	# the pick for the member this peer owns.
	return main.submit_pick(member.id, int(index))

## Peer id -> party member. A live session owns the mapping (the first peer is
## member 2); bare tests with no session may address the member by peer id.
func _member_for(main: Main, from_peer: int) -> PartyMember:
	if main.party == null:
		return null
	var id := 0
	if main.coop != null:
		id = main.coop.member_id_for_peer(from_peer)
	elif main.party.member(from_peer) != null:
		id = from_peer
	if id <= 0:
		return null
	return main.party.member(id)

func forced_pick(player_id: int, index: int, tick := 0.0) -> Dictionary:
	return {
		"kind": CoopProtocol.KIND_FORCED,
		"tick": tick,
		"player": player_id,
		"index": index,
	}

func summary_for(main: Main, survived: bool) -> Dictionary:
	var scores := {}
	for member in main.party.members:
		scores[member.id] = main.score_for_member(member)
	return {
		"kind": CoopProtocol.KIND_SUMMARY,
		"tick": main.clock.time,
		"survived": survived,
		"gold": main.bank_gold(),
		"kills": main._kills,
		"clock": main.clock.time,
		"elapsed": main.score_elapsed(),
		"level": main.xp.level,
		"arena": main.map_id,
		"scores": scores,
	}

## A process-stable id for one instance. `_ids` keeps the mapping, and
## `_next_id` only grows, so ids are never reused within a run.
func wire_id(instance_id: int) -> int:
	if _ids.has(instance_id):
		return int(_ids[instance_id])
	_next_id += 1
	_ids[instance_id] = _next_id
	return _next_id

func _player_row(main: Main, member: PartyMember, is_host: bool) -> Array:
	var body: Wizard = member.wizard if is_instance_valid(member.wizard) else null
	var at := body.position if body != null else Vector3.ZERO
	var health := body.health if body != null else 0.0
	var max_health := body.max_health if body != null else 0.0
	var shield := body.shield if body != null else 0.0
	var ability_line := main._ability_line() if is_host else ""
	var row := CoopProtocol.player_row(
			member.id,
			member.class_id,
			at,
			health,
			max_health,
			shield,
			main.xp.level,
			main.xp_fraction(),
			member.state,
			member.deaths,
			member.revive_progress,
			ability_line)
	row.append(IconSet.debuff_mask(body.statuses) if body != null else 0)
	return row

func _fraction(value: float, maximum: float) -> float:
	if maximum <= 0.0:
		return 0.0
	return clampf(value / maximum, 0.0, 1.0)
