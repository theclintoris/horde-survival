extends RefCounted
class_name EnemyRoster

## Extra archetypes are in wire-id order, immediately after the three meadow originals.
const FIRST := 3
const ENTRIES := [
	{"name": "Bone Archer", "family": "undead", "hp": 24.0, "speed": 2.7, "damage": 7.0,
		"mode": "arrow", "ring": 7.0, "reach": 9.0, "windup": 0.60, "cadence": 3.1, "capsule": Vector2(0.33, 1.72)},
	{"name": "Mire Skitter", "family": "beast", "hp": 17.0, "speed": 4.65, "damage": 4.5,
		"mode": "flank", "ring": 2.6, "windup": 0.24, "cadence": 0.75, "capsule": Vector2(0.37, 0.77)},
	{"name": "Bog Toad", "family": "beast", "hp": 36.0, "speed": 2.55, "damage": 8.0,
		"mode": "glob", "ring": 4.1, "reach": 7.0, "windup": 0.5, "cadence": 3.2, "capsule": Vector2(0.54, 1.08)},
	{"name": "Lantern Wisp", "family": "undead", "hp": 23.0, "speed": 3.45, "damage": 8.0,
		"mode": "wisp", "reach": 2.10, "windup": 0.86, "cadence": 1.85, "capsule": Vector2(0.35, 1.53)},
	{"name": "Granite Sentinel", "family": "construct", "hp": 76.0, "speed": 1.8, "damage": 16.0,
		"mode": "slam", "reach": 3.55, "windup": 1.15, "cadence": 2.05, "capsule": Vector2(0.67, 2.48)},
	{"name": "Rootbound Mender", "family": "construct", "hp": 39.0, "speed": 2.35, "damage": 6.0,
		"mode": "heal", "ring": 4.8, "reach": 10.0, "windup": 0.85, "cadence": 5.0, "capsule": Vector2(0.44, 1.90)},
	{"name": "Shardback", "family": "beast", "hp": 58.0, "speed": 2.8, "damage": 10.0,
		"mode": "shard", "reach": 3.35, "windup": 0.6, "cadence": 1.35, "capsule": Vector2(0.61, 1.24)},
	{"name": "Cinder Imp", "family": "demon", "hp": 26.0, "speed": 3.15, "damage": 11.0,
		"mode": "ember", "ring": 6.2, "reach": 8.0, "windup": 0.74, "cadence": 3.75, "capsule": Vector2(0.31, 1.23)},
	{"name": "Dusk Stalker", "family": "demon", "hp": 37.0, "speed": 3.7, "damage": 8.0,
		"mode": "blink", "reach": 5.8, "windup": 0.67, "cadence": 2.5, "capsule": Vector2(0.43, 2.04)},
]

static func info(kind: int) -> Dictionary:
	var index := kind - FIRST
	return ENTRIES[index] if index >= 0 and index < ENTRIES.size() else {}
