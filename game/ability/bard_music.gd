extends RefCounted
class_name BardMusic

## One live copy of each song per recipient. A new performance refreshes it.
var _songs: Dictionary = {}
var _trains: Dictionary = {}

func recipients(party: Party, caster: PartyMember, origin: Vector3, radius: float,
		span: float, definition: AbilityDef) -> Array[PartyMember]:
	var allies: Array[PartyMember] = []
	for member in party.living():
		var body := member.wizard
		if member == caster or not is_instance_valid(body):
			continue
		if Torus.wrap_point(body.position - origin, span).length_squared() > radius * radius:
			continue
		if (definition.base_heal > 0.0 or definition.song_stat == "Regeneration") and body.health >= body.max_health:
			continue
		allies.append(member)
	return allies

func apply_song(who: Ability, source: PartyMember, ally: PartyMember) -> void:
	var def := who.definition
	var body := ally.wizard
	if def.base_heal > 0.0:
		body.heal(who.heal_base() * source.heal_mult, source.id)
	for status in def.cleanse:
		body.statuses.erase(status)
	if not def.cleanse.is_empty():
		body.sync_debuff_icons()
	var stat := def.song_stat
	var amount := def.song_amount
	if def.reduction > 0.0:
		stat = "Reduction"
		amount = who.reduction_value()
	if not stat.is_empty():
		var active: Dictionary = _songs.get_or_add(ally.id, {})
		active[def.id] = {"time": who.effect_duration(), "stat": stat, "amount": amount, "source": source.id}

func remove_member(id: int, party: Party) -> Array[PartyMember]:
	_songs.erase(id)
	var changed: Array[PartyMember] = []
	for recipient: int in _songs.keys():
		var active: Dictionary = _songs[recipient]
		for spell: String in active.keys():
			if active[spell]["source"] == id:
				active.erase(spell)
				var ally := party.member(recipient)
				if ally != null and not changed.has(ally):
					changed.append(ally)
		if active.is_empty():
			_songs.erase(recipient)
	return changed

func amount_for(id: int, stat: String) -> float:
	var total := 0.0
	for song: Dictionary in _songs.get(id, {}).values():
		if song["stat"] == stat:
			total += float(song["amount"])
	return total

## Run time owns both effects, so a card-screen pause freezes the clocks.
func tick(delta: float, party: Party) -> Array[PartyMember]:
	var changed: Array[PartyMember] = []
	for id: int in _songs.keys():
		var member := party.member(id)
		var active: Dictionary = _songs[id]
		for spell: String in active.keys():
			var song: Dictionary = active[spell]
			var left := float(song["time"])
			if song["stat"] == "Regeneration" and member != null and member.is_alive():
				member.wizard.heal(float(song["amount"]) * minf(left, delta), int(song["source"]))
			left -= delta
			if left <= RunClock.EVENT_EPSILON:
				active.erase(spell)
				if member != null and not changed.has(member):
					changed.append(member)
			else:
				song["time"] = left
		if active.is_empty():
			_songs.erase(id)
	_tick_trains(delta)
	return changed

func nearby_enemies(enemies: Array, origin: Vector3, radius: float, span: float) -> Array[Enemy]:
	var found: Array[Enemy] = []
	for node in enemies:
		var enemy := node as Enemy
		if enemy != null and enemy.health > 0.0 and not enemy.is_queued_for_deletion() and not enemy.is_piped():
			if Torus.wrap_point(enemy.position - origin, span).length_squared() <= radius * radius:
				found.append(enemy)
	return found

func play_piper(caster: Wizard, near: Array[Enemy], origin: Vector3, span: float, duration: float) -> void:
	if near.is_empty() or _trains.has(caster):
		return
	near.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		return Torus.wrap_point(a.position - origin, span).length_squared() < Torus.wrap_point(b.position - origin, span).length_squared())
	var lead: Node3D = caster
	for enemy in near:
		enemy.begin_piper(caster, lead)
		lead = enemy
	_trains[caster] = {"enemies": near, "time": duration}

func _tick_trains(delta: float) -> void:
	for caster in _trains.keys():
		var train: Dictionary = _trains[caster]
		var left := float(train["time"]) - delta
		var playing: bool = is_instance_valid(caster) and caster.health > 0.0 and left > RunClock.EVENT_EPSILON
		var lead: Node3D = caster if is_instance_valid(caster) else null
		var survivors: Array[Enemy] = []
		for enemy: Enemy in train["enemies"]:
			if not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
				continue
			if playing and enemy.health > 0.0:
				enemy.piper_leader = lead
				lead = enemy
				survivors.append(enemy)
			else:
				enemy.end_piper()
		if survivors.is_empty():
			_trains.erase(caster)
		else:
			train["enemies"] = survivors
			train["time"] = left
