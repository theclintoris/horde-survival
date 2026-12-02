extends RefCounted
class_name MetaProgress

## The player's progression saved between runs: gold plus one purchased level
## per stat.
##
## Each stat belongs to a cost tier; the first level costs the tier base and
## every further level costs 1.5x the previous one, so `cost()` is derived from
## the current level rather than stored. An unknown stat has no tier, costs 0
## and can never be bought.
##
## `load_from` always leaves either the parsed profile or a fresh one; a
## missing, unreadable or malformed file returns false and never crashes.
## Parsing goes through `JSON.new().parse()` on purpose: `JSON.parse_string`
## pushes an `ERROR:` line for garbage, and this project treats any `ERROR:`
## output as a failed run.

const MAX_LEVEL := 10

# Temporary unlock rules until class-specific requirements are designed.
const STARTER_HEROES := ["wizard", "cleric", "knight", "ranger", "bard"]
const HERO_UNLOCK_COST := 500

const OFFENCE_BASE := 130
const DEFENCE_BASE := 90
const UTILITY_BASE := 60

const OFFENCE_STATS := [
	"Damage",
	"Critical Damage",
	"Cast Speed",
	"Ability Size",
	"Critical Chance",
	"Luck",
]
const DEFENCE_STATS := [
	"Max HP",
	"Armour",
	"Regen",
	"Move Speed",
	"Dodge",
]
const UTILITY_STATS := [
	"Exp Gain",
	"Bounty",
	"Reroll",
	"Banish",
	"Lock",
	"Pickup Range",
]

## What one purchased level is worth, in the run's own units: percent for most
## stats, whole points for Armour/Regen and the charge counts. Kept beside the
## tiers so the shop screen and the run can never disagree about a level.
const BONUS := {
	"Damage": 5.0,
	"Critical Damage": 10.0,
	"Cast Speed": 5.0,
	"Ability Size": 5.0,
	"Critical Chance": 1.0,
	"Luck": 4.0,
	"Max HP": 6.0,
	"Armour": 2.0,
	"Regen": 0.5,
	"Move Speed": 2.5,
	"Dodge": 1.5,
	"Exp Gain": 5.0,
	"Bounty": 5.0,
	"Reroll": 1.0,
	"Banish": 1.0,
	"Lock": 1.0,
	"Pickup Range": 6.0,
}

const GOLD_PER_MINUTE := 10.0
const MINIBOSS_BONUS := 250
const BOSS_SPAWN_BONUS := 150
const BOSS_KILL_BONUS := 400

var gold := 0
var levels: Dictionary = {}
var history := AccountHistory.new()
var _unlocked_heroes: Dictionary = {}
var _last_arena_cleared := -1

## The tier base for `stat`, or 0 when the stat has no tier.
func _base_cost(stat: String) -> int:
	if stat in OFFENCE_STATS:
		return OFFENCE_BASE
	if stat in DEFENCE_STATS:
		return DEFENCE_BASE
	if stat in UTILITY_STATS:
		return UTILITY_BASE
	return 0

func level(stat: String) -> int:
	return int(levels.get(stat, 0))

## The total a stat's purchased levels are worth right now.
func bonus(stat: String) -> float:
	return float(level(stat)) * float(BONUS.get(stat, 0.0))

func cost(stat: String) -> int:
	var base := _base_cost(stat)
	if base == 0:
		return 0
	return roundi(base * pow(1.5, level(stat)))

func buy(stat: String) -> bool:
	var current := level(stat)
	if current >= MAX_LEVEL:
		return false
	var price := cost(stat)
	if price <= 0 or gold < price:
		return false
	gold -= price
	levels[stat] = current + 1
	return true

func hero_unlocked(class_id: String) -> bool:
	return class_id in STARTER_HEROES or bool(_unlocked_heroes.get(class_id, false))

func buy_hero(class_id: String) -> bool:
	if gold < HERO_UNLOCK_COST or hero_unlocked(class_id) or not ClassRegistry.has_class(class_id):
		return false
	gold -= HERO_UNLOCK_COST
	_unlocked_heroes[class_id] = true
	return true

func arena_unlocked(id: int) -> bool:
	return ArenaCatalog.valid(id) and id <= _last_arena_cleared + 1

## A victory can advance the route only at its current frontier.
func clear_arena(id: int) -> bool:
	if not arena_unlocked(id) or id != _last_arena_cleared + 1:
		return false
	_last_arena_cleared = id
	return true

## The gold a finished run pays out. The boss-spawn and boss-kill bonuses are
## independent flags, so a loss after the boss appears pays the spawn bonus but
## never the kill bonus.
func run_payout(kills: int, bounty: float, minibosses: int, boss_spawned: bool, boss_killed: bool,
		survival_seconds := 0.0) -> int:
	var survival_gold := clampf(survival_seconds, 0.0, RunClock.RUN_LENGTH) * GOLD_PER_MINUTE / 60.0
	var payout := floori(survival_gold + kills * bounty + RunClock.EVENT_EPSILON) + minibosses * MINIBOSS_BONUS
	if boss_spawned:
		payout += BOSS_SPAWN_BONUS
	if boss_killed:
		payout += BOSS_KILL_BONUS
	return payout

func save_to(path: String) -> bool:
	# Replace the profile only once the Gold and its matching history are written.
	var draft_path := "%s.%d.tmp" % [path, OS.get_process_id()]
	var file := FileAccess.open(draft_path, FileAccess.WRITE)
	if file == null:
		return false
	var stored := file.store_string(JSON.stringify({
		"gold": gold, "levels": levels, "history": history.to_dict(), "unlocked_heroes": _unlocked_heroes,
		"last_arena_cleared": _last_arena_cleared,
	}))
	file.close()
	var target := ProjectSettings.globalize_path(path)
	var draft := ProjectSettings.globalize_path(draft_path)
	if stored and DirAccess.rename_absolute(draft, target) == OK:
		return true
	DirAccess.remove_absolute(draft)
	return false

func load_from(path: String) -> bool:
	gold = 0
	levels = {}
	history.load_data(null)
	_unlocked_heroes.clear()
	_last_arena_cleared = -1
	if not FileAccess.file_exists(path):
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var text := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK:
		return false
	if not (json.data is Dictionary):
		return false
	var parsed: Dictionary = json.data
	var parsed_gold: Variant = parsed.get("gold")
	var parsed_levels: Variant = parsed.get("levels")
	if not (parsed_gold is int or parsed_gold is float):
		return false
	if not (parsed_levels is Dictionary):
		return false
	gold = int(parsed_gold)
	for stat in parsed_levels:
		if stat is String and (parsed_levels[stat] is int or parsed_levels[stat] is float):
			levels[stat] = int(parsed_levels[stat])
	history.load_data(parsed.get("history"))
	var last_clear: Variant = parsed.get("last_arena_cleared")
	if CoopProtocol.is_number(last_clear) and float(last_clear) == int(last_clear) and ArenaCatalog.valid(int(last_clear)):
		_last_arena_cleared = int(last_clear)
	var heroes: Variant = parsed.get("unlocked_heroes")
	if heroes is Dictionary:
		for id in heroes:
			if id is String and heroes[id] == true:
				_unlocked_heroes[id] = true
	return true
