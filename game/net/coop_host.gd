class_name CoopHost
extends RefCounted

## Streams the host's run state to the guests at a fixed rate. It decides what a
## state says and when it goes out; the wire shape is CoopProtocol's and the
## delivery is the transport's, so this class never touches the peer itself.

var transport: Transport
var send_hz := 20.0
var max_bytes := Snapshot.MAX_BYTES

var _accum := 0.0
var _next_id := 0
## Instance id -> wire id. Ids only ever grow, so a dead enemy's id is never
## reused by the next one that spawns.
var _ids: Dictionary = {}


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
		var bytes := CoopProtocol.encode(state_for(main))
		if bytes.size() > max_bytes:
			continue
		transport.send_unreliable(0, bytes)
		sent += bytes.size()
	return sent

## One frame of the run as the guest sees it: both bodies, live enemies, the
## gems and runes on the ground, the boss, and the wire events queued since the
## last frame.
func state_for(main: Main) -> Dictionary:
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
	return CoopProtocol.state_message(
			main.clock.time,
			players,
			enemies,
			main.gems.snapshot(),
			runes,
			boss,
			main.take_net_events(),
			main.clock.paused,
			main.pause_reason)

func forced_pick(player_id: int, index: int) -> Dictionary:
	return {
		"kind": CoopProtocol.KIND_FORCED,
		"tick": 0.0,
		"player": player_id,
		"index": index,
	}

func summary_for(main: Main, survived: bool) -> Dictionary:
	return {
		"kind": CoopProtocol.KIND_SUMMARY,
		"tick": main.clock.time,
		"survived": survived,
		"gold": main.bank_gold(),
		"clock": main.clock.time,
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
	return CoopProtocol.player_row(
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

func _fraction(value: float, maximum: float) -> float:
	if maximum <= 0.0:
		return 0.0
	return clampf(value / maximum, 0.0, 1.0)
