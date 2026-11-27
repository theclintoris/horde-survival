class_name Timeline
extends RefCounted

## The run's event table and the queries the clock and the arena need.
##
## An event is `{"at": float, "kind": String, "payload": Dictionary}`. The
## table is data (`game/run/timeline.json`) and the clock decides when an
## event is due; nothing here knows about the arena.

const RUN_END := 900.0

static func load_events(path: String) -> Array:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return []
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Array:
		return []
	var events: Array = parsed
	events.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] < b["at"])
	return events

## Half-open in time: the lower bound is included, the upper bound is not.
static func events_between(events: Array, from_s: float, to_s: float) -> Array:
	var between := []
	for event in events:
		var at: float = event["at"]
		if at >= from_s and at < to_s:
			between.append(event)
	return between
