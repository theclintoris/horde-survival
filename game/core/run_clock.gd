extends RefCounted
class_name RunClock

const RUN_LENGTH := 900.0
const MAX_STEP := 0.10
## Stepping at MAX_STEP lands a few picoseconds short of the nominal time, so
## an event whose `at` is exactly on the boundary still counts as reached.
const EVENT_EPSILON := 0.000001

var time := 0.0
var paused := false
var events_fired: Array = []

func advance(delta: float) -> void:
	if paused:
		return
	time = minf(time + minf(delta, MAX_STEP), RUN_LENGTH)

func pause() -> void:
	paused = true

func resume() -> void:
	paused = false

func target_ttk() -> float:
	return 1.80 - 0.90 * (time / RUN_LENGTH)

## Every event the clock has reached since the previous call, in table order.
## Each event is remembered so it only ever fires once.
func due_events(events: Array) -> Array:
	var due := []
	for event in events:
		var at: float = event["at"]
		if at > time + EVENT_EPSILON:
			continue
		if events_fired.has(event):
			continue
		events_fired.append(event)
		due.append(event)
	return due
