extends RefCounted
class_name Torus

## The world repeats with each map's span. The defaults preserve Briar Meadow.

const SPAN := 360.0
const CELL := 60.0

## Folds a single axis into [-SPAN / 2, SPAN / 2). Written against `floor` rather
## than `fmod` so negatives wrap the same way positives do.
static func wrap_value(value: float, span := SPAN) -> float:
	return value - floorf(value / span + 0.5) * span

## Folds a position, leaving height alone: the meadow is flat, so `y` is never a
## wrap axis.
static func wrap_point(point: Vector3, span := SPAN) -> Vector3:
	return Vector3(wrap_value(point.x, span), point.y, wrap_value(point.z, span))

static func near(point: Vector3, anchor: Vector3, span := SPAN) -> Vector3:
	return anchor + wrap_point(point - anchor, span)

## Cell coordinates of a position. A cell is `CELL` metres on a side and its
## contents are a pure function of the wrapped coordinate, so the same cell
## repeats every lap.
static func cell_of(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / CELL), floori(point.z / CELL))

## Cell coordinate folded into [0, cells_per_lap), which is what makes a lap
## return the same scenery.
static func wrap_cell(cell: Vector2i, span := SPAN) -> Vector2i:
	var tiles := cells_per_lap(span)
	return Vector2i(posmod(cell.x, tiles), posmod(cell.y, tiles))

static func cells_per_lap(span := SPAN) -> int:
	return int(round(span / CELL))

## The offset that takes a wrapped point back to the far side of the map.
static func wrap_shift(point: Vector3, span := SPAN) -> Vector3:
	return wrap_point(point, span) - point

## A stable seed for a cell's contents: the same cell always grows the same
## grass, and a lap brings the meadow you left.
static func cell_seed(cell: Vector2i, span := SPAN) -> int:
	var wrapped := wrap_cell(cell, span)
	return wrapped.x * 7919 + wrapped.y * 104729 + 613
