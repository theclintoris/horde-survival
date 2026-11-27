extends RefCounted
class_name Torus

## The world is a doughnut: walk far enough in one direction and you arrive back
## where you started. Everything lives inside `SPAN` metres on each axis, and a
## position that leaves one edge appears on the opposite one — the same trick a
## tube shooter uses, applied to a meadow.
##
## `SPAN` is the only number that matters for feel: at the wizard's 5 m/s a lap
## takes `SPAN / 5` seconds. 360 m is 72 s, a shade over the minute the owner
## asked for, and big enough that the six `CELL`-wide bands never repeat inside
## one screen.

const SPAN := 360.0
const CELL := 60.0

## Folds a single axis into [-SPAN / 2, SPAN / 2). Written against `floor` rather
## than `fmod` so negatives wrap the same way positives do.
static func wrap_value(value: float) -> float:
	return value - floorf(value / SPAN + 0.5) * SPAN

## Folds a position, leaving height alone: the meadow is flat, so `y` is never a
## wrap axis.
static func wrap_point(point: Vector3) -> Vector3:
	return Vector3(wrap_value(point.x), point.y, wrap_value(point.z))

## Cell coordinates of a position. A cell is `CELL` metres on a side and its
## contents are a pure function of the wrapped coordinate, so the same cell
## repeats every lap.
static func cell_of(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / CELL), floori(point.z / CELL))

## Cell coordinate folded into [0, cells_per_lap), which is what makes a lap
## return the same scenery.
static func wrap_cell(cell: Vector2i) -> Vector2i:
	var span := cells_per_lap()
	return Vector2i(posmod(cell.x, span), posmod(cell.y, span))

static func cells_per_lap() -> int:
	return int(round(SPAN / CELL))

## The offset that takes a wrapped point back to the far side of the map.
static func wrap_shift(point: Vector3) -> Vector3:
	return wrap_point(point) - point

## A stable seed for a cell's contents: the same cell always grows the same
## grass, and a lap brings the meadow you left.
static func cell_seed(cell: Vector2i) -> int:
	var wrapped := wrap_cell(cell)
	return wrapped.x * 7919 + wrapped.y * 104729 + 613
