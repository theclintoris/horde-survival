extends RefCounted
class_name ArenaCatalog

enum Map { MEADOW, FEN, CALDERA }

const SPANS := [Torus.SPAN, 480.0, 600.0]
const NAMES := ["Briar Meadow", "Moonfen", "Ashglass Caldera"]
const NOTES := [
	"Open grassland with a balanced horde.",
	"Shallow pools slow movement. Fast hunters stalk the reeds.",
	"Watch for vents before they erupt. Armoured enemies hold the field.",
]
const PREVIEW_LOOK_AT := [
	Vector3(8.0, 0.0, 7.0), Vector3(52.0, 0.0, 54.0), Vector3(54.0, 0.0, 53.0),
]

const BIAS := [["Fire", "Poison"], ["Ice", "Water", "Lightning"], ["Acid", "Light", "Death"]]
# The three legacy ids stay at the beginning of each table. The early phase
# keeps the first rush readable. Later phases unlock the specialists.
const ARRIVAL_MINUTE := [0.0, 0.8, 1.4, 1.8, 1.3, 2.8, 3.4, 4.8, 5.0, 5.8, 6.7, 7.4]
const WEIGHTS := [
	[41, 16, 11, 9, 7, 5, 5, 4, 4, 3, 2, 3],
	[24, 18, 6, 8, 18, 13, 11, 2, 6, 4, 2, 8],
	[28, 8, 16, 7, 4, 3, 6, 12, 10, 10, 10, 5],
]
const FEN_POOL := Vector2(52.0, 54.0)
const FEN_RADII := Vector2(7.0, 4.4)
const VENT := Vector2(54.0, 53.0)
const VENT_RADIUS := 3.35
const VENT_PERIOD := 9.0
const VENT_WARNING := 5.75
const VENT_ERUPTION := 7.25
const VENT_END := 8.15

static func valid(id: int) -> bool:
	return id >= 0 and id < NAMES.size()

static func unlock_hint(map_id: int) -> String:
	return "Defeat the final boss in %s to unlock %s." % [NAMES[map_id - 1], NAMES[map_id]]

static func span_for(map_id: int) -> float:
	return SPANS[map_id]

static func archetype(map_id: int, minute: float, roll: float) -> int:
	var weights: Array = WEIGHTS[map_id]
	var total := 0
	for i in weights.size():
		if minute >= ARRIVAL_MINUTE[i]:
			total += int(weights[i])
	var slot := clampf(roll, 0.0, 0.999999) * total
	for i in weights.size():
		if minute < ARRIVAL_MINUTE[i]:
			continue
		slot -= int(weights[i])
		if slot < 0.0:
			return i
	return 0

static func local_point(at: Vector3) -> Vector2:
	return Vector2(fposmod(at.x, Torus.CELL), fposmod(at.z, Torus.CELL))

static func movement_scale(map_id: int, at: Vector3) -> float:
	if map_id == Map.FEN and ((local_point(at) - FEN_POOL) / FEN_RADII).length_squared() <= 1.0:
		return 0.65
	return 1.0

static func vent_active(at: Vector3, time: float) -> bool:
	var beat := fposmod(time, VENT_PERIOD)
	return beat >= VENT_ERUPTION and beat < VENT_END \
		and local_point(at).distance_squared_to(VENT) <= VENT_RADIUS * VENT_RADIUS
