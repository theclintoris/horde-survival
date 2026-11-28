extends RefCounted
class_name CoopProtocol

# Wire protocol for the co-op slice. Everything on the wire is a Dictionary
# that Snapshot encodes; `kind` is what the receiver switches on.
#
# Rows travel as plain Arrays because their indices are the contract: position
# 4 is health on every peer, not "whichever field the sender appended". Appending
# a field at the end is safe; inserting or reordering one silently reinterprets
# every peer's row, so don't.
#
# Every message - state and the six non-state kinds alike - carries the host's
# clock in `tick`. Snapshot.decode requires a numeric tick, so a tickless
# message cannot be framed; the six non-state kinds frame exactly the way a
# state does.
#
# Player row (13):
#     0 id             1 class_id        2 x                3 z
#     4 health         5 max_health      6 shield           7 level
#     8 xp_fraction    9 state          10 deaths          11 revive_progress
#    12 ability_line
# Enemy row (7):
#     0 id             1 archetype       2 x                3 z
#     4 health_fraction                  5 elite            6 element_index
# An enemy row carries the fraction of max health, not an absolute: the host
# stays authoritative over tuning, and the client cannot infer max health from
# it. Player rows send both health and max_health because the HUD shows both.

const KIND_STATE := "state"
const KIND_INPUT := "input"
const KIND_OFFERS := "offers"
const KIND_PICK := "pick"
const KIND_FORCED := "forced"
const KIND_BUILD := "build"
const KIND_SUMMARY := "summary"
const KIND_HELLO := "hello"

const STATE_ALIVE := 0
const STATE_DOWNED := 1
const STATE_OUT := 2

static func encode(message: Dictionary) -> PackedByteArray:
	return Snapshot.encode(message)

static func decode(bytes: PackedByteArray) -> Dictionary:
	return Snapshot.decode(bytes)

static func kind_of(state: Dictionary) -> String:
	var kind := str(state.get("kind", ""))
	match kind:
		KIND_STATE, KIND_INPUT, KIND_OFFERS, KIND_PICK, KIND_FORCED, KIND_BUILD, KIND_SUMMARY, KIND_HELLO:
			return kind
	return ""

## True for a wire number this slice may act on. NaN and infinity survive JSON
## and `var_to_bytes`, so an unchecked float can poison a position; every
## receiver checks before converting.
static func is_number(value: Variant) -> bool:
	if not (value is int or value is float):
		return false
	return is_finite(float(value))

static func input_message(move: Vector2, tick: float, seq: int) -> Dictionary:
	return {"kind": KIND_INPUT, "tick": tick, "x": move.x, "z": move.y, "seq": seq}

static func offers_message(picker: int, offers: Array, build: Dictionary, tick: float) -> Dictionary:
	return {"kind": KIND_OFFERS, "tick": tick, "picker": picker, "offers": offers, "build": build}

static func pick_message(player: int, index: int, tick: float) -> Dictionary:
	return {"kind": KIND_PICK, "tick": tick, "player": player, "index": index}

## One member's whole build: the rows a peer needs to draw the same bar and
## levels. Sent once per change, not per frame.
static func build_message(player: int, abilities: Array, tick: float) -> Dictionary:
	return {"kind": KIND_BUILD, "tick": tick, "player": player, "abilities": abilities}

static func hello_message(class_id: String) -> Dictionary:
	return {"kind": KIND_HELLO, "tick": 0.0, "class_id": class_id}

static func player_row(
	id: int,
	class_id: String,
	at: Vector3,
	health: float,
	max_health: float,
	shield: float,
	level: int,
	xp_fraction: float,
	state: int,
	deaths: int,
	revive_progress: float,
	ability_line: String
) -> Array:
	return [
		id, class_id, at.x, at.z,
		health, max_health, shield, level,
		xp_fraction, state, deaths, revive_progress,
		ability_line,
	]

static func enemy_row(
	id: int,
	archetype: int,
	at: Vector3,
	health_fraction: float,
	elite: bool,
	element_index: int
) -> Array:
	return [id, archetype, at.x, at.z, health_fraction, elite, element_index]

static func state_message(
	tick: float,
	players: Array,
	enemies: Array,
	gems: Array,
	runes: Array,
	boss: Dictionary,
	events: Array,
	paused: bool,
	reason: String
) -> Dictionary:
	return {
		"kind": KIND_STATE,
		"tick": tick,
		"players": players,
		"enemies": enemies,
		"gems": gems,
		"runes": runes,
		"boss": boss,
		"events": events,
		"paused": paused,
		"reason": reason,
	}
